"""One-shot development engine adapter. No shell, public listener or client paths."""
import json
from pathlib import Path
import subprocess
import tempfile

MAX_FILE_BYTES = 6291456


class GodotProcessEngine:
    def __init__(self, command, timeout=15):
        if not command or not 0 < timeout <= 60:
            raise ValueError("invalid trusted worker configuration")
        self.command = tuple(command)
        self.timeout = timeout

    def apply(self, snapshot, seat, revision, raw):
        return self._invoke({"snapshot": snapshot, "seat": seat, "revision": revision, "order": raw})

    def view(self, snapshot, seat, revision):
        return self._invoke({"snapshot": snapshot, "seat": seat, "revision": revision, "op": "view"})

    def _invoke(self, data):
        payload = json.dumps(data, ensure_ascii=False, allow_nan=False).encode("utf-8")
        if len(payload) > MAX_FILE_BYTES:
            raise ValueError("worker input too large")
        with tempfile.TemporaryDirectory(prefix="tarvoka-engine-") as directory:
            source = Path(directory) / "input.json"
            target = Path(directory) / "output.json"
            with source.open("xb") as file:
                file.write(payload)
            source.chmod(0o600)
            subprocess.run([*self.command, str(source), str(target)],
                           stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                           stderr=subprocess.DEVNULL, check=True, timeout=self.timeout)
            if target.is_symlink() or not target.is_file() or target.stat().st_size > MAX_FILE_BYTES:
                raise ValueError("invalid worker output file")
            with target.open("rb") as file:
                content = file.read(MAX_FILE_BYTES + 1)
            if len(content) > MAX_FILE_BYTES:
                raise ValueError("worker output too large")
            result = json.loads(content)
            if type(result) is not dict:
                raise ValueError("worker response shape")
            return result
