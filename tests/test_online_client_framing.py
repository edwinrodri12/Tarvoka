#!/usr/bin/env python3
"""Local TCP client regression against a controlled peer, not Godot acceptance."""
import json
import socket
import threading
import unittest

from online_process_acceptance import MAX_REPLY, exchange, submit, view


class FramingTests(unittest.TestCase):
    def exercise(self, response, *, split=False, valid=True):
        received = []
        errors = []
        with socket.socket() as server:
            server.bind(("127.0.0.1", 0))
            server.listen(1)
            server.settimeout(4)
            port = server.getsockname()[1]

            def handle():
                try:
                    with server.accept()[0] as connection:
                        connection.settimeout(4)
                        request = bytearray()
                        while not request.endswith(b"\n"):
                            chunk = connection.recv(1024)
                            if not chunk:
                                raise RuntimeError("incomplete test request")
                            request.extend(chunk)
                        received.append(json.loads(request))
                        try:
                            connection.sendall(response)
                        except (BrokenPipeError, ConnectionResetError):
                            if valid:
                                raise
                except BaseException as exc:
                    errors.append(exc)

            worker = threading.Thread(target=handle, daemon=True)
            worker.start()
            request = view("a" * 64)
            try:
                if valid:
                    self.assertEqual(exchange(port, request, split=split), {"ok": True})
                else:
                    with self.assertRaises((RuntimeError, ValueError)):
                        exchange(port, request, split=split)
            finally:
                worker.join(5)
            self.assertFalse(worker.is_alive())
            self.assertFalse(errors, errors)
            self.assertEqual(received, [request])

    def test_normal(self):
        self.exercise(b'{"ok":true}\n')

    def test_split_request(self):
        self.exercise(b'{"ok":true}\n', split=True)

    def test_array_response(self):
        self.exercise(b'[]\n', valid=False)

    def test_missing_newline(self):
        self.exercise(b'{"ok":true}', valid=False)

    def test_invalid_json(self):
        self.exercise(b'{bad}\n', valid=False)

    def test_oversized_response(self):
        self.exercise(b'x' * (MAX_REPLY + 1), valid=False)

    def test_order_envelope(self):
        self.assertEqual(submit('t', 'id', 3, 'end_turn'), {
            'op': 'submit', 'token': 't', 'id': 'id',
            'order': {'version': 1, 'revision': 3, 'kind': 'end_turn', 'args': {}},
        })


if __name__ == '__main__':
    unittest.main(verbosity=2)
