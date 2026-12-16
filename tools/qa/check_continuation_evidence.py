"""Verify a TARVOKA QA bundle against the checked-out ledger and the trial APK."""
import argparse
import csv
import hashlib
import json
from pathlib import Path
import zipfile

ROOT = Path(__file__).resolve().parents[2]
LEDGER = "docs/REVISION_PRUEBAS_43.tsv"


def verify(bundle, apk):
    ledger = (ROOT / LEDGER).read_bytes()
    runs = [r for r in csv.reader(ledger.decode().splitlines(), delimiter="\t", quoting=csv.QUOTE_NONE)
            if len(r) == 5 and r[1] == "Continuación 43"]
    if not runs or len({(r[0], r[2]) for r in runs}) != len(runs):
        raise ValueError("Missing ledger or ambiguous test/variant")
    with zipfile.ZipFile(bundle) as z:
        if len(set(z.namelist())) != len(z.infolist()) or sum(i.file_size for i in z.infolist()) > 128*1024*1024:
            raise ValueError("Unexpected archive size or duplicate path")
        if z.testzip() or z.read(LEDGER) != ledger:
            raise ValueError("Corrupt archive or different ledger revision")
        logs = {}
        for entry in z.namelist():
            if entry.startswith(("godot/", "iniciativa/")) and entry.endswith(".log"):
                raw = z.read(entry)
                logs[hashlib.sha256(raw).hexdigest()] = raw.decode()
        for script, _, mode, outcome, digest in runs:
            evidence = logs.get(digest, "")
            if outcome not in evidence.splitlines() or "PASS " not in evidence or "ERROR:" in evidence:
                raise ValueError(f"Missing or failed run: {script} {mode}")
        if len(logs) != len(runs):
            raise ValueError("Unexpected or repeated receipt")
        if "PASS isolated PostgreSQL and Godot lab" not in z.read("red/lab.log").decode().splitlines():
            raise ValueError("Missing integrated server receipt")
        if "OK" not in z.read("android/pruebas.log").decode().splitlines():
            raise ValueError("Missing Android tools receipt")
        identity = json.loads(z.read("android/trial/identity.json"))
        final = json.loads(z.read("android/trial/final.json"))
        with apk.open("rb") as stream:
            sha = hashlib.file_digest(stream, "sha256").hexdigest()
        reference = (ROOT / "docs/REVISION_CONTINUA_43.md").read_text()
        if not (sha == identity["apk_sha256"] == final["apk_sha256"] and
                f"| TARVOKA QA | `{sha}` |" in reference and
                identity["package"] == "com.edwinrodri12.tarvoka.playableqa" and
                final["page_size"] == identity["page_alignment"] == 16384):
            raise ValueError("Trial identity or digest mismatch")
        return len(runs)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("bundle", type=Path)
    parser.add_argument("apk", type=Path)
    args = parser.parse_args()
    try:
        count = verify(args.bundle, args.apk)
    except (ValueError, OSError, KeyError, zipfile.BadZipFile) as exc:
        parser.exit(1, f"Evidence check failed: {exc}\n")
    print(f"PASS evidence: {count} Godot logs, server and Android receipts, exact trial APK")
