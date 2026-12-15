#!/usr/bin/env python3
"""Reconstruct the exact original OST43 Git bundle from a pinned transport commit."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile

TRANSPORT = "bf4b38c7760bde181159cb418f8646e371c527d0"
EXPECTED_BYTES = 77_827_172
EXPECTED_SHA = "0b5f49f6d2f5ede6c9d90d59b9ccf1ff6083103b695de7deb4cd5ee7d75bb7f6"
COUNT = 51

def require(condition, message):
    if not condition:
        raise ValueError(message)

def assemble(read, output, expected_sha=EXPECTED_SHA, expected_bytes=EXPECTED_BYTES, count=COUNT):
    index = json.loads(read("ost43_transfer/index.json"))
    require(index["bundle_sha256"] == expected_sha and index["bundle_bytes"] == expected_bytes,
            "Transport index disagrees with pinned original bundle")
    chunks = index["chunks"]
    require(len(chunks) == count, "Invalid transport chunk count")
    require(not output.exists(), "Refusing to overwrite output")
    digest = hashlib.sha256()
    size = 0
    tmp = None
    try:
        with tempfile.NamedTemporaryFile(dir=output.parent, prefix=".ost43-", delete=False) as out:
            tmp = Path(out.name)
            for i, chunk in enumerate(chunks):
                path = f"ost43_transfer/part-{i:03d}.bin"
                require(chunk["index"] == i and chunk["path"] == path, "Invalid chunk order/path")
                require(re.fullmatch(r"[0-9a-f]{40}", chunk["sha"]) is not None, "Invalid blob ID")
                data = read(path)
                require(len(data) == chunk["bytes"], f"Chunk size mismatch: {i}")
                require(hashlib.sha256(data).hexdigest() == chunk["sha256"], f"Chunk SHA-256 mismatch: {i}")
                git_id = hashlib.sha1(f"blob {len(data)}\0".encode() + data).hexdigest()
                require(git_id == chunk["sha"], f"Git object ID mismatch: {i}")
                size += len(data)
                require(size <= expected_bytes, "Excess bundle bytes")
                digest.update(data)
                out.write(data)
            out.flush()
            os.fsync(out.fileno())
        require(size == expected_bytes and digest.hexdigest() == expected_sha, "Complete bundle checksum mismatch")
        # Link atomically without clobbering an existing path.
        os.link(tmp, output)
    finally:
        if tmp is not None:
            tmp.unlink(missing_ok=True)
    print(f"PASS exact OST43 transport: {count} chunks, {size} bytes, SHA-256 {digest.hexdigest()}")

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    parser.add_argument("--repo", type=Path, default=Path("."))
    args = parser.parse_args()
    def read(path):
        return subprocess.check_output(["git", "-C", str(args.repo), "show", f"{TRANSPORT}:{path}"])
    assemble(read, args.output.resolve())

if __name__ == "__main__":
    main()
