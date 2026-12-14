#!/usr/bin/env python3
"""Recompute the pinned API36 platform matrix from archived raw evidence.

Host only: no emulator, installation, game modification or release promotion.
"""
import argparse
import hashlib
import io
import json
import re
import stat
import struct
import zipfile
import zlib
from pathlib import Path, PurePosixPath

from PIL import Image, PngImagePlugin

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
    with zipfile.ZipFile(io.BytesIO(raw)) as z:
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


def pixel_digest(data):
    # Decoded RGBA bytes, not container metadata or compressed byte changes.
    with Image.open(io.BytesIO(data)) as im:
        require(im.format == "PNG" and im.size == (2280, 1080), "Invalid decoded capture")
        im.load()
        return digest(im.convert("RGBA").tobytes())


def exact_inventory(files, rows):
    expected = {"control.apk", "AndroidManifest.xml", "ControlActivity.java",
                "source.sha256", "harness_commit.txt", "harness.sha256",
                "device.txt", "install.txt", "result.json"}
    suffixes = {"launch.txt", "stable1-displays.txt", "stable1-activities.txt",
                "stable1-log.txt", "stable2-displays.txt", "stable2-activities.txt",
                "stable2-log.txt", "before-core.txt", "before.png",
                "dispatch-displays.txt", "dispatch-activities.txt", "after-log.txt",
                "after.png", "after-displays.txt", "after-activities.txt",
                "after-core.txt", "receipt.json"}
    education = {"education-before-displays.txt", "education-before.png", "education-xml",
                 "education-action.json", "education-after-activities.txt",
                 "education-after-displays.txt", "education-after.png"}
    diagnostic_errors = []
    for row in rows:
        prefix = f"b{row['block']}-t{row['ordinal']}-{row['mode']}-"
        expected.update(prefix + suffix for suffix in suffixes)
        if row.get("education", {}).get("observed") is True:
            expected.update(prefix + suffix for suffix in education)
        for phase in ("before", "after"):
            for kind in ("input", "systemui"):
                alternatives = {prefix + phase + "-" + kind + ".txt",
                                prefix + phase + "-" + kind + "-error.txt"}
                found = alternatives & files.keys()
                require(len(found) == 1, "Missing or ambiguous supplemental diagnostic")
                expected.update(found)
                diagnostic_errors.extend(name for name in found if name.endswith("-error.txt"))
    require(set(files) == expected, "Unexpected exact archive inventory: " +
            str(sorted(set(files) ^ expected)))
    return diagnostic_errors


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
            post_education = txt("education-after-displays.txt")
            platform.verify_focus(txt("education-after-activities.txt"), post_education)
            require(matrix.window_id(post_education) == row["window"], "Education changed control window")
            require(platform.verify_bars(post_education, status_hidden, navigation_hidden) == row["bars"],
                    "Education did not restore requested bars")
    pixels = {phase: pixel_digest(data(phase + ".png")) for phase in ("before", "after")}
    delivery = derive_delivery(messages[1:], post["dispatches"], pixels["before"], pixels["after"])
    require(row["delivery"] == delivery, "Gesture classification mismatch")
    return delivery, {"encoded_changed": images["before"] != images["after"],
                      "decoded_changed": pixels["before"] != pixels["after"],
                      "pixel_sha256": pixels}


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
    rasters = {}
    diagnostic_errors = exact_inventory(files, rows)
    for block, modes in enumerate(ORDERS, 1):
        for ordinal, mode in enumerate(modes, 1):
            row = rows[(block - 1)*4 + ordinal - 1]
            state, raster = check_row(files, row, block, ordinal, mode)
            states[mode].append(state)
            rasters[f"b{block}-t{ordinal}-{mode}"] = raster
    require(states == result["delivery_by_mode"] == EXPECTED and result["complete"] is True and
            result["normal_reproducible"] is True and set(result["repeatable_modes"]) == set(EXPECTED),
            "Matrix summary differs from raw replay")
    return {"status":"PASS", "artifact":ARTIFACT, "archive_sha256":ARCHIVE_SHA,
            "source_commit":SOURCE, "files":len(files), "trials":len(rows),
            "source_hashes":len(source), "harness_hashes":len(harness),
            "delivery_by_mode":states, "raster_evidence":rasters,
            "supplemental_diagnostic_errors":diagnostic_errors,
            "game_certified":False, "hardware_certified":False}


def mutation_test(files, checkout):
    """Attack copies of the actual pinned archive after its external digest check."""
    import copy
    result = unique_json(files["result.json"])
    rows = result["trials"]
    prefix = "b1-t1-normal-"
    original = rows[0]
    passed = []
    def encode(value):
        return json.dumps(value).encode()
    def rejected(name, fn, reason):
        try:
            fn()
        except (ValueError, RuntimeError, KeyError) as exc:
            require(reason in str(exc), name + " failed for unexpected reason: " + str(exc))
            passed.append(name)
        else:
            raise ValueError("Mutation was accepted: " + name)

    def changed_summary(fn):
        altered = dict(files)
        obj = copy.deepcopy(result)
        fn(obj)
        altered["result.json"] = encode(obj)
        return altered

    altered = dict(files)
    del altered[prefix+"after-core.txt"]
    rejected("missing core evidence", lambda: replay(altered, checkout), "Unexpected exact archive inventory")
    altered = dict(files, **{"unexpected.txt":b"extra"})
    rejected("extra archive member", lambda: replay(altered, checkout), "Unexpected exact archive inventory")
    altered = dict(files, **{"ControlActivity.java":files["ControlActivity.java"]+b"\n// mutation"})
    rejected("changed native source", lambda: replay(altered, checkout), "Lab source mismatch")
    altered = changed_summary(lambda obj: obj.update(game_certified=True))
    rejected("scope escalation", lambda: replay(altered, checkout), "Scope escalation")
    altered = changed_summary(lambda obj: obj["trials"][1].update(pid=original["pid"]))
    rejected("repeated process", lambda: replay(altered, checkout), "Repeated or missing trial process")
    altered = changed_summary(lambda obj: obj["trials"][0].update(ready_records=2))
    rejected("summary receipt disagreement", lambda: replay(altered, checkout), "Summary/individual receipt mismatch")

    def row_case(name, suffix, data, reason, row=None):
        altered = dict(files)
        altered[prefix+suffix] = data
        current = copy.deepcopy(original) if row is None else row
        altered[prefix+"receipt.json"] = encode(current)
        rejected(name, lambda: check_row(altered,current,1,1,"normal"), reason)

    raw = files[prefix+"after-log.txt"].decode()
    no_commit = "\n".join(line for line in raw.splitlines() if not line.endswith(": committed"))
    require(no_commit != raw.strip(), "Fixture lacks committed callback")
    row_case("missing app callback", "after-log.txt", no_commit.encode(), "App callback mismatch")
    row_case("missing system dispatch", "after-core.txt", files[prefix+"before-core.txt"], "System dispatch count mismatch")
    row_case("foreign focused window", "stable1-displays.txt",
             files["b2-t4-normal-stable1-displays.txt"], "Window identity changed")
    row_case("wrong bar visibility", "dispatch-displays.txt",
             files[prefix+"dispatch-displays.txt"].replace(b"type=navigationBars",b"type=unknownBars"),
             "system bar visibility")
    row_case("corrupt PNG payload", "after.png", files[prefix+"after.png"][:-1], "Truncated PNG")
    row = copy.deepcopy(original)
    # Make a new valid PNG with identical rendered pixels and new metadata.
    # Even after recomputing all affected encoded hashes it must not certify delivery.
    with Image.open(io.BytesIO(files[prefix+"before.png"])) as im:
        buf = io.BytesIO()
        meta = PngImagePlugin.PngInfo()
        meta.add_text("qa-mutation", "metadata only")
        im.save(buf, format="PNG", pnginfo=meta)
    fake = buf.getvalue()
    require(digest(fake) != digest(files[prefix+"before.png"]) and
            pixel_digest(fake) == pixel_digest(files[prefix+"before.png"]), "Bad metadata-only mutation")
    row["screenshots"]["after"] = digest(fake)
    row_case("metadata-only visual change", "after.png", fake,
             "Partial, contradictory or unproven gesture", row)
    edu = "b1-t3-immersive-"
    altered = dict(files)
    altered[edu+"education-xml"] = files[edu+"education-xml"].replace(b"Got it",b"Other")
    rejected("foreign education action", lambda: check_row(altered,rows[2],1,3,"immersive"),
             "Exact system education controls")
    return {"mutations_rejected":len(passed), "cases":passed,
            "scope":"in-memory mutations of pinned real archive; no new runtime"}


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
    parser.add_argument("--mutation-test",action="store_true")
    args = parser.parse_args()
    if args.self_test:
        self_test()
    if args.archive:
        files = load_archive(args.archive)
        report = replay(files,args.checkout)
        if args.mutation_test:
            report["mutation_tests"] = mutation_test(files,args.checkout)
        print(json.dumps(report,indent=2))
    elif args.mutation_test:
        parser.error("--mutation-test requires --archive")
    if not args.self_test and not args.archive:
        parser.error("specify --self-test and/or --archive")


if __name__ == "__main__":
    main()
