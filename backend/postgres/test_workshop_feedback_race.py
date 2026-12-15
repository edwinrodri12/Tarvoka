"""Real concurrent feedback transactions; only a fresh local Workshop QA DB."""
from concurrent.futures import ThreadPoolExecutor
import hashlib
import os
import threading
import uuid

from authority_worker import PostgresStore
from map_admission import canonical_map
from test_map_admission import raw, sample
from test_workshop_joint import connection
from workshop_feedback import FeedbackStore, WorkshopFeedback
from workshop_service import WorkshopStore

RULESET = 'workshop-feedback-race-v1'


def concurrent(*actions):
    barrier = threading.Barrier(len(actions))

    def invoke(action):
        barrier.wait(timeout=5)
        return action()

    with ThreadPoolExecutor(max_workers=len(actions)) as pool:
        return [future.result(timeout=30) for future in [pool.submit(invoke, action) for action in actions]]


def run():
    if os.environ.get('PGHOST') != '127.0.0.1' or os.environ.get('PGDATABASE') != 'tarvoka_workshop_qa':
        raise RuntimeError('isolated local QA database required')
    store = WorkshopStore(PostgresStore(lambda: connection('service'))._call)
    reviewer = PostgresStore(lambda: connection('reviewer'))
    feedback = WorkshopFeedback(FeedbackStore(PostgresStore(lambda: connection('service'))._call), RULESET)
    creator, a, b, c, entry = [str(uuid.uuid4()) for _ in range(5)]
    doc = canonical_map(raw(sample()))[0]
    digest = hashlib.sha256(doc).hexdigest()
    assert store.submit(entry, creator, RULESET, digest, doc.decode())['status'] == 'pending'

    def review(action):
        return reviewer._call('SELECT tarvoka_online.review_workshop_map(%s::uuid,%s)', (entry, action))

    assert review('approve')['status'] == 'approved'

    def rate(actor, rating):
        return feedback.handle('rate', actor, entry, ('{"rating":%d}' % rating).encode())

    replies = concurrent(lambda: rate(a, 4), lambda: rate(a, 4), lambda: rate(b, 5))
    assert all(reply['ok'] for reply in replies), replies
    expected = {'ok': True, 'id': entry, 'count': 2, 'total': 9, 'own_rating': 4, 'can_rate': True}
    assert feedback.handle('summary', a, entry) == expected
    assert rate(a, 2) == dict(expected, total=7, own_rating=2)

    reports = concurrent(lambda: feedback.handle('report', a, entry, b'{"reason":"other"}'),
                         lambda: feedback.handle('report', a, entry, b'{"reason":"unplayable"}'))
    assert all(reply == {'ok': True, 'id': entry, 'code': 'reported'} for reply in reports)
    inspected = reviewer._call('SELECT tarvoka_online.inspect_workshop_reports(%s::uuid)', (entry,))
    assert inspected['reasons'] in ({'other': 1}, {'unplayable': 1}), inspected

    rating, revoked = concurrent(lambda: rate(c, 3), lambda: review('revoke'))
    assert rating.get('ok') is True or rating == {'ok': False, 'code': 'unavailable'}
    assert revoked['status'] == 'revoked'
    assert feedback.handle('summary', a, entry) == {'ok': False, 'code': 'unavailable'}
    assert feedback.handle('report', b, entry, b'{"reason":"other"}')['ok'] is False
    print('PASS Workshop feedback race: exact vote replay, aggregate integrity, private report deduplication and revocation')


if __name__ == '__main__':
    run()
