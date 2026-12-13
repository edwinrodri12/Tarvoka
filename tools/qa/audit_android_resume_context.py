#!/usr/bin/env python3
"""Bind historical resume diagnostics to declared APK, reference and saves.

Archive-only analysis. The APK digest is a declaration, not a rehash of an
APK absent from the archive. Missing post-resume saves remain unverified.
"""
import argparse
import json
import re
import zipfile
from pathlib import Path

from analyze_android_resume_archive import MAX_MEMBER, classify, frame, need, sha


def digest_line(raw, filename):
    match = re.fullmatch(r"([0-9a-f]{64})  " + re.escape(filename) + r"\n?", raw.decode("ascii"))
    need(match is not None, "Invalid digest declaration: " + filename)
    return match[1]


def canonical(value):
    return json.dumps(value, sort_keys=True, separators=(",", ":"), allow_nan=False).encode()


def audit(path):
    result = classify(path)
    with zipfile.ZipFile(path) as z:
        names = set(z.namelist())
        stage = result["stage"]
        trace = next(n for n in names if n.endswith("/" + stage + "-trace.json"))
        prefix = trace.rsplit("/", 1)[0] + "/"

        def read(name):
            member = z.getinfo(name)
            need(member.file_size <= MAX_MEMBER, "Oversized context member: " + name)
            return z.read(member)

        def local(name):
            return read(prefix + name)

        apk = digest_line(read("apk.sha256"), "TARVOKA-playable-emulator-qa.apk")
        source = read("source_commit.txt").decode("ascii").strip()
        need(re.fullmatch(r"[0-9a-f]{40}", source), "Invalid source commit")
        pending = stage == "battle-resumed-pending"
        refname = "pending-reference.json" if pending else "battle-reference.json"
        reference_raw = read(refname)
        reference_sha = sha(reference_raw)
        if refname.replace(".json", ".sha256") in names:
            need(digest_line(read(refname.replace(".json", ".sha256")), refname) == reference_sha,
                 "Reference digest mismatch")
        expected = canonical(json.loads(reference_raw)["baseline" if pending else "after_first"])
        before_stage = "battle-restaged-a" if pending else "battle-saved"
        before = ["restaged-a.json"] if pending else ["first-auto.json", "first-manual.json"]
        after = ["resumed-a.json"] if pending else ["resume-auto.json", "resume-manual.json"]
        need(all(local(n) == expected for n in before), "Pre-resume save differs from reference")
        present = [n for n in after if prefix + n in names]
        need(all(local(n) == expected for n in present), "Post-resume save differs from reference")
        if result["visual_outcome"] == "accepted_resume":
            need(present == after, "Accepted resume lacks expected save checkpoints")
        prior = frame(local(before_stage + ".png"))
        trace_rows = json.loads(local(before_stage + "-trace.json"))
        need(isinstance(trace_rows, list) and len(trace_rows) >= 2, "Missing pre-resume trace pair")
        for row in trace_rows[-2:]:
            need(row["pid"] == result["pid"] and row["status"] == "READY", "Pre-resume trace PID/status mismatch")
        need(trace_rows[-1]["evidence"]["sha256"] == prior["sha256"] and not prior["uniform"],
             "Pre-resume final frame mismatch")
        need(json.loads(local("home-tap.json"))["pid"] == result["pid"], "Home tap PID mismatch")
        resumed = result["sample_evidence"][-1]["sha256"] if result["visual_outcome"] == "accepted_resume" else None
        mode = local("network-mode.txt").decode("ascii").strip() if prefix + "network-mode.txt" in names else None
        need(mode in (None, "normal", "offline"), "Invalid network mode")
        return dict(result, declared_apk_sha256=apk, source_commit=source,
                    reference_sha256=reference_sha, declared_network_mode=mode,
                    reference_state_sha256=sha(expected), pre_resume_frame_sha256=prior["sha256"],
                    post_resume_frame_equal=(resumed == prior["sha256"]) if resumed else None,
                    post_resume_saves_verified=len(present), post_resume_saves_expected=len(after))


def bind_apk_archive(result, apk_archive):
    """Cross-check an evidence result against an independently archived signed APK."""
    from audit_qa_apk_signatures import audit_archive

    verified = audit_archive(apk_archive)
    need(verified["apk_sha256"] == result["declared_apk_sha256"], "Evidence/APK digest mismatch")
    refname = "pending-reference.json" if result["stage"] == "battle-resumed-pending" else "battle-reference.json"
    with zipfile.ZipFile(apk_archive) as z:
        def read(name):
            member = z.getinfo(name)
            need(member.file_size <= MAX_MEMBER, "Oversized APK context member: " + name)
            return z.read(member)
        source = read("source_commit.txt").decode("ascii").strip()
        need(source == result["source_commit"], "Evidence/APK source mismatch")
        reference = read(refname)
        need(sha(reference) == result["reference_sha256"], "Evidence/APK reference mismatch")
        need(digest_line(read(refname.replace(".json", ".sha256")), refname) == sha(reference),
             "APK reference declaration mismatch")
    return dict(result, verified_apk_sha256=verified["apk_sha256"],
                verified_certificate_sha256=verified["v2"]["certificate_sha256"],
                apk_archive_context_verified=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archives", type=Path, nargs="+")
    parser.add_argument("--apk-archive", type=Path, help="Independently archived signed build shared by all evidence inputs")
    args = parser.parse_args()
    try:
        rows = []
        for p in args.archives:
            result = audit(p)
            if args.apk_archive is not None:
                result = bind_apk_archive(result, args.apk_archive)
            rows.append(dict(archive=p.name, **result))
        print(json.dumps(rows, indent=2))
    except (OSError, ValueError, KeyError, TypeError, IndexError, zipfile.BadZipFile) as exc:
        parser.exit(1, "Resume context audit failed: " + str(exc) + "\n")


if __name__ == "__main__":
    main()
