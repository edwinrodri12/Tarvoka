"""Raw activity/window focus receipts for the disposable Android battle QA.

The evidence proves consistency of sampled focus/PID, not continuous
observation or cryptographic attestation of the emulator runner.
"""
import hashlib
import json
import re
from pathlib import Path


def require(ok, message):
    if not ok:
        raise ValueError(message)


def validate(sample, expected, package):
    require(isinstance(sample,dict) and set(sample)=={"pid","activities","windows"}
            and all(isinstance(v,str) for v in sample.values()), "Invalid focus evidence shape")
    require(re.fullmatch(r"[1-9][0-9]*",expected) and sample["pid"]==expected,
            "Unexpected process identity")
    lines=[l.strip() for l in sample["windows"].splitlines()
           if l.strip().startswith("mCurrentFocus=")]
    require(len(lines)==1, "Missing or ambiguous current window focus")
    line=lines[0]
    if "Application Not Responding:" in line or "Application Error:" in line:
        if package in line:
            raise ValueError("TARVOKA_RUNTIME_FAILURE: "+line)
        raise ValueError("EMULATOR_INFRASTRUCTURE_FAILURE: "+line)
    component=r"(?<![\w.])"+re.escape(package)+r"/[\w.$]+(?=[\s}])"
    require(line.startswith("mCurrentFocus=Window{") and re.search(component,line),
            "Game not focused")
    resumed=[l.strip() for l in sample["activities"].splitlines()
             if re.match(r"\s*(?:mResumedActivity|topResumedActivity|ResumedActivity)\s*[:=]",l)]
    require(resumed and all(re.search(component,l+" ") for l in resumed),
            "Game not resumed or conflicting resumed activities")
    return True


def save(path, sample, expected, package):
    # Preserve even a failed sample for diagnosis; a failed capture must
    # never be counted as an accepted screenshot or input boundary.
    path.write_text(json.dumps(sample,indent=2))
    validate(sample,expected,package)


def manifest(root):
    return {p.name:hashlib.sha256(p.read_bytes()).hexdigest()
            for p in sorted(Path(root).glob("focus-*.json"))}


def audit(root, recorded, expected, package):
    require(isinstance(recorded,dict) and set(recorded)==set(expected),
            "Focus receipt inventory mismatch")
    actual=manifest(root)
    require(actual==recorded,"Focus evidence digest/inventory mismatch")
    for filename,pid in expected.items():
        try:
            validate(json.loads((root/filename).read_text()),pid,package)
        except ValueError as exc:
            raise ValueError("Archived focus failed at "+filename+": "+str(exc)) from exc
    return len(expected)
