"""Controlled loopback fixture; native Godot client is invoked only with --godot."""
import argparse
import hashlib
from http.server import BaseHTTPRequestHandler, HTTPServer
import http.client
import json
from pathlib import Path
import subprocess
import tempfile
import threading
import unittest

from map_admission import canonical_map
from test_map_admission import sample, raw

ID = '00000000-0000-0000-0000-000000000003'
SUB = '/v1/workshop/submissions/' + ID
OWN = '/v1/workshop/submissions'
CAT = '/v1/workshop/maps'
TOKEN1 = 'Bearer qa.token.one'
TOKEN2 = 'Bearer qa.token.two'
DOC = canonical_map(raw(sample(40, 30)))[0]
HASH = hashlib.sha256(DOC).hexdigest()


class Fixture:
    def __init__(self):
        self.step = 0
        self.errors = []

    def dispatch(self, method, path, token, body):
        expected = [('POST', SUB, TOKEN1), ('GET', OWN, TOKEN1),
                    ('GET', CAT, TOKEN1), ('GET', CAT + '/' + ID, TOKEN1),
                    ('GET', OWN, TOKEN2), ('GET', CAT + '/' + ID, TOKEN2)]
        if self.step >= len(expected) or (method, path, token) != expected[self.step]:
            raise ValueError('unexpected request')
        step = self.step
        if step == 0:
            if len(body) <= 4096 or canonical_map(body)[0] != DOC:
                raise ValueError('unexpected authored map')
        elif body:
            raise ValueError('unexpected body')
        self.step += 1
        item = {'id': ID, 'map_id': HASH, 'title': 'Valle del río', 'width': 40, 'height': 30}
        if step == 0:
            return {'ok': True, 'id': ID, 'map_id': HASH, 'status': 'pending'}
        if step in (1, 2, 4):
            items = [dict(item, status='pending')] if step == 1 else [item] if step == 2 else []
            return {'ok': True, 'items': items, 'next': None}
        # The second account receives deliberately corrupted bytes with the
        # original digest. The native client must reject this response.
        return {'ok': True, 'id': ID, 'map_id': HASH, 'document': DOC.decode() + (' ' if step == 5 else '')}


def serve(fixture):
    class Handler(BaseHTTPRequestHandler):
        def setup(self):
            super().setup()
            self.connection.settimeout(5)

        def log_message(self, *args):
            pass

        def request(self):
            try:
                length = int(self.headers.get('Content-Length', '0'))
                if not 0 <= length <= 65536:
                    raise ValueError('body limit')
                body = self.rfile.read(length)
                if len(body) != length:
                    raise ValueError('short body')
                result = fixture.dispatch(self.command, self.path, self.headers.get('Authorization'), body)
                status = 200
            except Exception:
                fixture.errors.append('unexpected request')
                status, result = 400, {'ok': False, 'code': 'invalid_request'}
            encoded = json.dumps(result, ensure_ascii=True).encode('ascii')
            self.send_response(status)
            self.send_header('Content-Type', 'application/json')
            self.send_header('Cache-Control', 'no-store')
            self.send_header('Content-Length', str(len(encoded)))
            self.end_headers()
            self.wfile.write(encoded)

        do_GET = do_POST = request

    return HTTPServer(('127.0.0.1', 0), Handler)


def run(godot, root):
    fixture = Fixture()
    with tempfile.TemporaryDirectory(prefix='tarvoka-workshop-client-') as folder, serve(fixture) as server:
        worker = threading.Thread(target=server.serve_forever, daemon=True)
        worker.start()
        try:
            downloads, journal = Path(folder)/'downloads', Path(folder)/'journal'
            command = [str(godot), '--headless', '--path', str(root), '--script',
                       'res://tests/test_workshop_client_http.gd', '--',
                       f'http://127.0.0.1:{server.server_port}', str(downloads), str(journal)]
            process = subprocess.run(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                     timeout=100, text=True, check=False)
            print(process.stdout)
            assert process.returncode == 0
            assert 'PASS Workshop client HTTP: large upload, scoped history, verified download and offline play state' in process.stdout.splitlines()
            assert not any(x in process.stdout for x in ('SCRIPT ERROR:', 'ERROR:', 'Assertion failed'))
            assert fixture.step == 6 and not fixture.errors
            assert not list(downloads.glob('*.json')) and not list(downloads.glob('*.tmp'))
        finally:
            server.shutdown()
            worker.join(5)
        assert not worker.is_alive()
    print('PASS Workshop client fixture: six HTTP requests and verified offline download lifecycle')


class FixtureTests(unittest.TestCase):
    def test_sequence_and_corruption(self):
        f = Fixture()
        self.assertGreater(len(DOC), 4096)
        self.assertEqual(f.dispatch('POST', SUB, TOKEN1, DOC)['status'], 'pending')
        self.assertEqual(f.dispatch('GET', OWN, TOKEN1, b'')['items'][0]['status'], 'pending')
        self.assertEqual(f.dispatch('GET', CAT, TOKEN1, b'')['items'][0]['map_id'], HASH)
        first = f.dispatch('GET', CAT+'/'+ID, TOKEN1, b'')
        self.assertEqual(hashlib.sha256(first['document'].encode()).hexdigest(), HASH)
        self.assertEqual(f.dispatch('GET', OWN, TOKEN2, b'')['items'], [])
        bad = f.dispatch('GET', CAT+'/'+ID, TOKEN2, b'')
        self.assertNotEqual(hashlib.sha256(bad['document'].encode()).hexdigest(), bad['map_id'])
        self.assertEqual(f.step, 6)

    def test_wrong_actor_and_map_rejected(self):
        f = Fixture()
        for token, body in ((TOKEN2, DOC), (TOKEN1, b'{}'), (TOKEN1, b' '*5000)):
            with self.assertRaises(ValueError):
                f.dispatch('POST', SUB, token, body)
        self.assertEqual(f.step, 0)

    def test_real_loopback(self):
        f = Fixture()
        with serve(f) as server:
            worker = threading.Thread(target=server.serve_forever, daemon=True)
            worker.start()
            try:
                client = http.client.HTTPConnection('127.0.0.1', server.server_port, timeout=3)
                try:
                    client.request('POST', SUB, DOC, {'Authorization': TOKEN1, 'Content-Type': 'application/json'})
                    result = client.getresponse()
                    self.assertEqual(result.status, 200)
                    self.assertEqual(result.getheader('Cache-Control'), 'no-store')
                    self.assertEqual(json.loads(result.read())['map_id'], HASH)
                finally:
                    client.close()
            finally:
                server.shutdown()
                worker.join(5)
            self.assertFalse(worker.is_alive())
        self.assertEqual(f.step, 1)
        self.assertEqual(f.errors, [])


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--godot', type=Path)
    parser.add_argument('--root', type=Path, default=Path.cwd())
    parser.add_argument('--self-test', action='store_true')
    args = parser.parse_args()
    if args.self_test:
        unittest.main(argv=[__file__], verbosity=2)
    else:
        if args.godot is None:
            parser.error('--godot is required without --self-test')
        run(args.godot.resolve(), args.root.resolve())
