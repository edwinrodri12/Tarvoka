"""Private actor-scoped feedback; no public reviewer or ranking authority."""
import json
from map_admission import unique_object, reject_constant
from workshop_service import uid, fail, RULESET

REASONS = frozenset({'inappropriate_title', 'copied_content', 'unplayable', 'other'})
MAX_FEEDBACK_BODY = 256
MAX_RATINGS = 1_000_000


def parse_feedback(raw, operation):
    if type(raw) is not bytes or not 2 <= len(raw) <= MAX_FEEDBACK_BODY:
        raise ValueError('feedback size')
    data = json.loads(raw.decode('utf-8'), object_pairs_hook=unique_object, parse_constant=reject_constant)
    if type(data) is not dict:
        raise ValueError('feedback envelope')
    if operation == 'rate' and set(data) == {'rating'} and type(data['rating']) is int and 1 <= data['rating'] <= 5:
        return data['rating']
    if operation == 'report' and set(data) == {'reason'} and type(data['reason']) is str and data['reason'] in REASONS:
        return data['reason']
    raise ValueError('feedback fields')


class FeedbackStore:
    def __init__(self, call):
        self.call = call

    def summary(self, actor, ruleset, entry):
        return self.call('SELECT tarvoka_online.get_workshop_rating(%s::uuid,%s,%s::uuid)', (actor, ruleset, entry))

    def rate(self, actor, ruleset, entry, rating):
        return self.call('SELECT tarvoka_online.rate_workshop_map(%s::uuid,%s,%s::uuid,%s::integer)', (actor, ruleset, entry, rating))

    def report(self, actor, ruleset, entry, reason):
        return self.call('SELECT tarvoka_online.report_workshop_map(%s::uuid,%s,%s::uuid,%s)', (actor, ruleset, entry, reason))


class WorkshopFeedback:
    def __init__(self, store, ruleset):
        if type(ruleset) is not str or not RULESET.fullmatch(ruleset):
            raise ValueError('ruleset')
        self.store, self.ruleset = store, ruleset

    @staticmethod
    def _summary(result, entry, requested=None):
        if type(result) is not dict or set(result) != {'ok','id','count','total','own_rating','can_rate'} or result['ok'] is not True or result['id'] != entry:
            return fail()
        count,total,own,allowed = (result[k] for k in ('count','total','own_rating','can_rate'))
        if (type(count) is not int or not 0 <= count <= MAX_RATINGS or type(total) is not int
                or not count <= total <= count * 5 or type(allowed) is not bool):
            return fail()
        if own is not None and (type(own) is not int or not 1 <= own <= 5 or not allowed
                                or count < 1 or not count-1 <= total-own <= (count-1)*5):
            return fail()
        if requested is not None and own != requested:
            return fail()
        return result

    def handle(self, operation, actor, entry, body=b''):
        try:
            actor, entry = uid(actor), uid(entry)
            if operation == 'summary' and body == b'':
                value = None
            else:
                value = parse_feedback(body, operation)
        except (ValueError, TypeError, RecursionError, AttributeError):
            return fail('invalid_request')
        try:
            if operation == 'summary':
                result = self.store.summary(actor, self.ruleset, entry)
            elif operation == 'rate':
                result = self.store.rate(actor, self.ruleset, entry, value)
            else:
                result = self.store.report(actor, self.ruleset, entry, value)
            if type(result) is dict and result.get('ok') is False:
                return fail('feedback_limit' if result.get('code') == 'feedback_limit' else 'unavailable')
            if operation == 'report':
                return result if result == {'ok':True,'id':entry,'code':'reported'} and result.get('ok') is True else fail()
            return self._summary(result, entry, value)
        except Exception:
            return fail()
