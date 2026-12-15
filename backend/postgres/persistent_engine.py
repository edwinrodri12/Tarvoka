"""Bounded reusable trusted worker processes; private local mailbox IPC only."""
import json
import os
from pathlib import Path
import queue
import secrets
import subprocess
import tempfile
import threading
import time

MAX_BYTES = 6291456


class Worker:
    def __init__(self, command, startup_timeout, timeout, max_jobs):
        self.command = command
        self.startup_timeout = startup_timeout
        self.timeout = timeout
        self.max_jobs = max_jobs
        self.jobs = 0
        self.process = self.folder = None

    def stop(self):
        if self.process is not None:
            if self.process.poll() is None:
                self.process.terminate()
                try:
                    self.process.wait(timeout=1)
                except subprocess.TimeoutExpired:
                    self.process.kill()
                    self.process.wait(timeout=2)
            self.process = None
        if self.folder is not None:
            self.folder.cleanup()
            self.folder = None
        self.jobs = 0

    def _wait(self, path, deadline):
        while time.monotonic() < deadline:
            if self.process.poll() is not None:
                raise RuntimeError("worker exited")
            if path.is_symlink():
                raise RuntimeError("invalid mailbox")
            if path.is_file():
                with path.open("rb") as source:
                    data = source.read(MAX_BYTES + 1)
                if len(data) > MAX_BYTES:
                    raise RuntimeError("oversized worker response")
                return data
            time.sleep(0.005)
        raise TimeoutError("worker deadline")

    def start(self):
        self.stop()
        self.folder = tempfile.TemporaryDirectory(prefix="tarvoka-pool-")
        root = Path(self.folder.name)
        self.process = subprocess.Popen([*self.command, str(root)], stdin=subprocess.DEVNULL,
                                        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        if self._wait(root / "ready", time.monotonic() + self.startup_timeout) != b"v1":
            raise RuntimeError("invalid worker handshake")

    def call(self, payload):
        job = secrets.token_hex(16)
        data = json.dumps({"job": job, "payload": payload}, ensure_ascii=False,
                          allow_nan=False).encode("utf-8")
        if len(data) > MAX_BYTES:
            raise ValueError("oversized worker request")
        try:
            if self.process is None or self.process.poll() is not None:
                self.start()
            root = Path(self.folder.name)
            request, response = root / "request.json", root / "reply.json"
            if request.exists() or response.exists():
                raise RuntimeError("mailbox not empty")
            temporary = root / "request.tmp"
            fd = os.open(temporary, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
            with os.fdopen(fd, "wb") as target:
                target.write(data)
            os.replace(temporary, request)
            result = json.loads(self._wait(response, time.monotonic() + self.timeout))
            if (type(result) is not dict or set(result) != {"job", "result"}
                    or result["job"] != job or type(result["result"]) is not dict
                    or request.exists()):
                raise RuntimeError("invalid worker receipt")
            response.unlink()
            self.jobs += 1
            if self.jobs >= self.max_jobs:
                self.stop()
            return result["result"]
        except BaseException:
            self.stop()
            raise


class PersistentEngine:
    """One lease per worker, bounded admission and replacement after faults.

    Close waits for active calls (bounded by their configured deadlines).
    A failed invocation is not automatically retried or committed.
    """
    def __init__(self, command, size=2, startup_timeout=15, timeout=10, acquire_timeout=0.25,
                 max_waiters=None, max_jobs=256):
        if max_waiters is None:
            max_waiters = size
        if (not command or type(size) is not int or not 1 <= size <= 16
                or type(max_waiters) is not int or not 0 <= max_waiters <= 64
                or type(max_jobs) is not int or not 1 <= max_jobs <= 10000
                or not 0 < startup_timeout <= 60 or not 0 < timeout <= 60
                or not 0 <= acquire_timeout <= 5):
            raise ValueError("invalid pool configuration")
        self.acquire_timeout = acquire_timeout
        self.max_active = size + max_waiters
        self.workers = [Worker(tuple(command), startup_timeout, timeout, max_jobs) for _ in range(size)]
        self.available = queue.Queue(maxsize=size)
        for worker in self.workers:
            self.available.put_nowait(worker)
        self.condition = threading.Condition()
        self.closed = False
        self.active = 0

    def apply(self, snapshot, seat, revision, raw):
        return self._invoke({"snapshot": snapshot, "seat": seat, "revision": revision, "order": raw})

    def view(self, snapshot, seat, revision):
        return self._invoke({"snapshot": snapshot, "seat": seat, "revision": revision, "op": "view"})

    def _invoke(self, payload):
        with self.condition:
            if self.closed:
                raise RuntimeError("pool closed")
            if self.active >= self.max_active:
                raise TimeoutError("pool admission full")
            self.active += 1
        worker = None
        try:
            try:
                worker = self.available.get(timeout=self.acquire_timeout)
            except queue.Empty:
                raise TimeoutError("pool busy") from None
            return worker.call(payload)
        finally:
            if worker is not None:
                self.available.put_nowait(worker)
            with self.condition:
                self.active -= 1
                self.condition.notify_all()

    def close(self):
        with self.condition:
            self.closed = True
            self.condition.wait_for(lambda: self.active == 0)
            for worker in self.workers:
                worker.stop()

    def __enter__(self):
        return self

    def __exit__(self, *args):
        self.close()
