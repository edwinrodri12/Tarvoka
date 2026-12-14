#!/usr/bin/env python3
"""Recompute the pinned API36 platform matrix from archived raw evidence.

Host only: no emulator, installation, game modification or release promotion.
"""
import argparse
import hashlib
import json
import re
import stat
import struct
import zipfile
import zlib
from pathlib import Path, PurePosixPath

import api36_platform_edge_control as platform
import api36_platform_counterbalanced_edge as matrix

SOURCE = "6c6322f923f9145c5d0f3190a0ba7e22b777a858"
ARCHIVE_SHA = "3a3c7ec01612d51a2d8276a733f458eb81e101d8e32140df0a8b384e90548987"
ARTIFACT = 16782039974
ORDERS = (("normal", "status-hidden", "immersive", "navigation-hidden"),
          ("navigation-hidden", "immersive", "status-hidden", "normal"))
EXPECTED = {"normal": ["DELIVERED"] * 2, "status-hidden": ["DELIVERED"] * 2,
            "navigation-hidden": ["NOT_DISPATCHED"] * 2,
            "immersive": ["NOT_DISPATCHED"] * 2}
CALLBACK = ["started edge=1", "progress", "committed"]
HASH = re.compile(r"[a-f0-9]{64}")


def require(ok, message):
    if not ok:
        raise ValueError(message)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def unique_json(data):
    def pairs(items):
        out = {}
        for key, val in items:
            require(key not in out, "Duplicate JSON key: " + key)
            out[key] = val
        return out
    return json.loads(data, object_pairs_hook=pairs)


def safe_name(name):
    p = PurePosixPath(name)
    require(name and not name.startswith("/") and "\\" not in name and
            not re.match(r"^[A-Za-z]:", name) and
            all(part not in ("", ".", "..") for part in name.rstrip("/").split("/")) and
            p.as_posix() == name.rstrip("/"), "Unsafe ZIP path: " + name)
    return p


def load_archive(path):
    require(path.stat().st_size <= 20 * 1024 * 1024, "Archive too large")
    raw = path.read_bytes()
    require(digest(raw) == ARCHIVE_SHA, "External artifact SHA256 mismatch")
    files = {}
    seen = set()
    total = 0
    with zipfile.ZipFile(path) as z:
        for row in z.infolist():
            safe_name(row.filename)
            require(row.filename not in seen, "Duplicate ZIP entry")
            seen.add(row.filename)
            require(not stat.S_ISLNK(row.external_attr >> 16), "ZIP contains symlink")
            require(not row.flag_bits & 1, "Encrypted ZIP entry")
            total += row.file_size
            require(row.file_size <= 16 * 1024 * 1024 and total <= 128 * 1024 * 1024,
                    "ZIP expansion exceeds bound")
            if not row.is_dir():
                files[row.filename] = z.read(row)  # verifies entry CRC
    if files and all(name.startswith("evidence/") for name in files):
        files = {name.removeprefix("evidence/"): value for name, value in files.items()}
    # The pinned external SHA binds the complete original inventory. Do not
    # confuse an earlier manual count with this archive: required evidence is
    # checked by exact filename below; supplemental files still undergo CRC.
    require(len(files) > 0, "Empty archive")
    import sys
    print(f"Verified archive inventory: {len(files)} files; {total} uncompressed bytes", file=sys.stderr)
    return files


def hash_manifest(raw):
    entries = {}
    for line in raw.decode("utf-8").splitlines():
        m = re.fullmatch(r"([a-f0-9]{64}) [ *](.+)", line)
        require(m is not None, "Malformed hash manifest")
        sha, name = m.groups()
        safe_name(name)
        require(name not in entries, "Duplicate hash path")
        entries[name] = sha
    return entries


def verify_provenance(files, checkout):
    require(files["harness_commit.txt"].decode().strip() == SOURCE, "Wrong source commit")
    source = hash_manifest(files["source.sha256"])
    source_names = {"lab/control.apk", "lab/AndroidManifest.xml", "lab/ControlActivity.java"}
    require(set(source) == source_names, "Wrong lab source inventory")
    for path, sha in source.items():
        require(digest(files[PurePosixPath(path).name]) == sha, "Lab source mismatch: " + path)
    harness = hash_manifest(files["harness.sha256"])
    names = {"tools/qa/api36_platform_edge_control.py",
             "tools/qa/api36_platform_counterbalanced_edge.py",
             ".github/workflows/api36-platform-edge-control.yml"}
    require(set(harness) == names, "Wrong harness inventory")
    for path, sha in harness.items():
        require(digest((checkout / path).read_bytes()) == sha, "Harness source mismatch: " + path)
    require("Success" in files["install.txt"].decode().splitlines(), "Install receipt missing")
    device = files["device.txt"].decode().splitlines()
    require(len(device) >= 2 and "x86_64" in device[0].split(",") and
            device[-1] in ("4096", "16384"), "Unexpected emulator ABI/page size")
    return source, harness


def png_digest(data):
    require(data[:8] == b"\x89PNG\r\n\x1a\n", "Not a PNG")
    pos = 8
    chunks = []
    while pos < len(data):
        require(pos + 12 <= len(data), "Truncated PNG chunk")
        n = struct.unpack_from(">I", data, pos)[0]
        end = pos + 12 + n
        require(end <= len(data), "Truncated PNG payload")
        kind, payload = data[pos+4:pos+8], data[pos+8:pos+8+n]
        crc = struct.unpack_from(">I", data, pos+8+n)[0]
        require(zlib.crc32(kind + payload) == crc, "PNG chunk CRC mismatch")
        if not chunks:
            require(kind == b"IHDR" and n == 13 and
                    struct.unpack_from(">II", payload) == (2280, 1080), "Wrong capture dimensions")
        chunks.append(kind)
        pos = end
        if kind == b"IEND":
            require(n == 0 and pos == len(data), "Invalid PNG end")
            break
    require(chunks.count(b"IHDR") == 1 and b"IDAT" in chunks and chunks[-1:] == [b"IEND"],
            "Incomplete PNG")
    return digest(data)


def derive_delivery(events, dispatches, before_sha, after_sha):
    if events == CALLBACK and type(dispatches) is int and dispatches == 1 and before_sha != after_sha:
        return "DELIVERED"
    if events == [] and type(dispatches) is int and dispatches == 0:
        return "NOT_DISPATCHED"
    raise ValueError("Partial, contradictory or unproven gesture")


def check_row(files, row, block, ordinal, mode):
    prefix = f"b{block}-t{ordinal}-{mode}"
    def data(suffix):
        return files[prefix + "-" + suffix]
    def txt(suffix):
        return data(suffix).decode("utf-8")
    require(unique_json(data("receipt.json")) == row, "Summary/individual receipt mismatch")
    require(row["block"] == block and row["ordinal"] == ordinal and row["mode"] == mode and
            row["valid"] is True and row["dispatched_input"] is True and
            row["swipe"] == [2240,540,1940,540,450], "Invalid trial order/action")
    require(type(row["pid"]) is str and re.fullmatch(r"[1-9][0-9]*", row["pid"]), "Invalid PID")
    pid = row["pid"]
    require("Status: ok" in txt("launch.txt").splitlines(), "Launch failed")
    status_hidden, navigation_hidden = platform.MODES[mode]
    for phase in ("stable1", "stable2", "dispatch", "after"):
        displays = txt(phase + "-displays.txt")
        platform.verify_focus(txt(phase + "-activities.txt"), displays)
        require(matrix.window_id(displays) == row["window"], "Window identity changed")
        if phase != "after":
            require(platform.verify_bars(displays, status_hidden, navigation_hidden) == row["bars"],
                    "Bar receipt mismatch")
            require(platform.right_region(displays) == row["right_region"], "Gesture inset mismatch")
        else:
            for kind in ("statusBars", "navigationBars"):
                values = set(re.findall(r"type=" + kind + r"\b[^\n]*?visible=(true|false)\b", displays))
                require(values == {row["bars_after"][kind]}, "Post-swipe bars mismatch")
    baseline = ["ready mode=" + mode]
    for phase in ("stable1", "stable2"):
        require(platform.messages(txt(phase + "-log.txt"), pid) == baseline,
                "App baseline does not match pinned single registration")
    require(type(row["ready_records"]) is int and row["ready_records"] == 1, "Wrong ready count")
    messages = platform.messages(txt("after-log.txt"), pid)
    require(messages[:1] == baseline and messages[1:] == row["events"], "App callback mismatch")
    pre = matrix.system_counts(txt("before-core.txt"), row["window"])
    post = matrix.system_counts(txt("after-core.txt"), row["window"])
    require(pre == {"registered": True, "dispatches": 0} and post["registered"] is True,
            "Registration/dispatch proof missing")
    require(type(row["system_dispatches"]) is int and post["dispatches"] == row["system_dispatches"],
            "System dispatch count mismatch")
    images = {phase: png_digest(data(phase + ".png")) for phase in ("before", "after")}
    require(images == row["screenshots"], "Screenshot digest mismatch")
    if status_hidden or navigation_hidden:
        education = row["education"]
        require(type(education["observed"]) is bool and type(education["tap_count"]) is int and
                education["tap_count"] == int(education["observed"]), "Invalid education receipt")
        if education["observed"]:
            require(unique_json(data("education-action.json")) == education, "Education action mismatch")
            require(platform.overlay_focused(txt("education-before-displays.txt")),
                    "Education overlay not focused")
            require(platform.education_button(txt("education-xml")) == education["point"],
                    "Education point not derived from system UI")
            png_digest(data("education-before.png"))
            png_digest(data("education-after.png"))
    delivery = derive_delivery(messages[1:], post["dispatches"], images["before"], images["after"])
    require(row["delivery"] == delivery, "Gesture classification mismatch")
    return delivery


def replay(files, checkout):
    source, harness = verify_provenance(files, checkout)
    result = unique_json(files["result.json"])
    require(result["schema"] == 1 and result["scope"] == "counterbalanced native emulator diagnostic only" and
            all(result[key] is False for key in ("game_installed", "game_certified", "hardware_certified")),
            "Scope escalation or unknown schema")
    rows = result["trials"]
    require(len(rows) == 8 and len({row["pid"] for row in rows}) == 8 and
            len({row["window"] for row in rows}) == 8, "Repeated or missing trial process/window")
    states = {mode: [] for mode in EXPECTED}
    for block, modes in enumerate(ORDERS, 1):
        for ordinal, mode in enumerate(modes, 1):
            row = rows[(block - 1)*4 + ordinal - 1]
            states[mode].append(check_row(files, row, block, ordinal, mode))
    require(states == result["delivery_by_mode"] == EXPECTED and result["complete"] is True and
            result["normal_reproducible"] is True and set(result["repeatable_modes"]) == set(EXPECTED),
            "Matrix summary differs from raw replay")
    return {"status":"PASS", "artifact":ARTIFACT, "archive_sha256":ARCHIVE_SHA,
            "source_commit":SOURCE, "files":len(files), "trials":len(rows),
            "source_hashes":len(source), "harness_hashes":len(harness),
            "delivery_by_mode":states, "game_certified":False, "hardware_certified":False}


def self_test():
    import unittest
    class Test(unittest.TestCase):
        def test_modes(self):
            self.assertEqual(derive_delivery(CALLBACK, 1, "a", "b"), "DELIVERED")
            self.assertEqual(derive_delivery([], 0, "a", "b"), "NOT_DISPATCHED")
            self.assertEqual(derive_delivery([], 0, "a", "a"), "NOT_DISPATCHED")
            for case in ((CALLBACK,0,"a","b"), (CALLBACK,1,"a","a"), ([],1,"a","b"),
                         (CALLBACK,True,"a","b"), (["committed"],1,"a","b")):
                with self.assertRaises(ValueError):
                    derive_delivery(*case)
        def test_paths_and_json(self):
            self.assertEqual(str(safe_name("evidence/result.json")), "evidence/result.json")
            for path in ("../bad", "/bad", "x/../bad", "x//bad", "C:/bad", "x\\bad", "./bad"):
                with self.assertRaises(ValueError):
                    safe_name(path)
            with self.assertRaises(ValueError):
                unique_json(b'{"x":1,"x":2}')
        def test_manifests(self):
            line = b"a"*64 + b"  lab/control.apk\n"
            self.assertEqual(hash_manifest(line), {"lab/control.apk":"a"*64})
            for raw in (line+line, b"bad\n", b"a"*64+b"  ../unsafe\n"):
                with self.assertRaises(ValueError):
                    hash_manifest(raw)
        def test_png(self):
            def chunk(kind, payload):
                return struct.pack(">I",len(payload))+kind+payload+struct.pack(">I",zlib.crc32(kind+payload))
            raw = (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR",struct.pack(">IIBBBBB",2280,1080,8,2,0,0,0)) +
                   chunk(b"IDAT",b"fixture") + chunk(b"IEND",b""))
            self.assertEqual(png_digest(raw), digest(raw))
            for bad in (raw[:-1], raw+b"x",raw.replace(b"fixture",b"Fixture"), raw.replace(b"IDAT",b"NOPE")):
                with self.assertRaises(ValueError):
                    png_digest(bad)
    result = unittest.TextTestRunner(verbosity=2).run(unittest.defaultTestLoader.loadTestsFromTestCase(Test))
    require(result.wasSuccessful(), "Archive verifier self-test failed")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--archive",type=Path)
    parser.add_argument("--checkout",type=Path,default=Path("."))
    parser.add_argument("--self-test",action="store_true")
    args = parser.parse_args()
    if args.self_test:
        self_test()
    if args.archive:
        print(json.dumps(replay(load_archive(args.archive),args.checkout),indent=2))
    if not args.self_test and not args.archive:
        parser.error("specify --self-test and/or --archive")


if __name__ == "__main__":
    main()
