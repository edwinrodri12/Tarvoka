#!/usr/bin/env python3
"""Execute the three release gates in one isolated, fail-closed transaction.

Requires a trusted checkout, Python 3.11+, JDK 17+, QA dependencies
(Pillow and cryptography), and pinned bundletool.
Does not sign, build, upload or certify Android runtime.
"""
import argparse
import json
import subprocess
import sys
import tempfile
from pathlib import Path

from audit_android_release_receipts import audit, fingerprint, require, sha256

HERE = Path(__file__).resolve().parent
SOURCES = ('audit_android_release_candidate.py', 'VerifyAabUploadSignature.java',
           'audit_android_release_receipts.py', 'audit_android_16k_pages.py',
           'audit_android_ci_receipt.py', 'audit_qa_apk_signatures.py',
           'audit_android_bundle_delivery.py', 'audit_android_generated_universal.py',
           'run_android_release_preflight.py')
OUTPUTS = ('release-preflight.json', 'upload-signature.json',
           'release-receipts.json', 'execution.json')


def run_gate(command, path):
    result = subprocess.run(command, check=True, capture_output=True, timeout=900)
    require(0 < len(result.stdout) <= 2 * 1024 * 1024, 'Invalid gate output size')
    path.write_bytes(result.stdout)


def execute(candidate, jar, certificate, jar_pin, previous, output):
    candidate, jar, output = (Path(p).absolute() for p in (candidate, jar, output))
    require(candidate.is_file() and candidate.suffix == '.aab', 'Expected signed AAB')
    require(jar.is_file() and fingerprint(jar_pin) and sha256(jar) == jar_pin, 'Bundletool pin mismatch')
    require(fingerprint(certificate), 'Invalid independent upload certificate pin')
    require(type(previous) is int and 0 <= previous < 2100000000, 'Invalid previous version code')
    require(output.parent.is_dir() and not output.exists() and not output.is_symlink(), 'Output must be a new directory')
    digest = sha256(candidate)
    sources = {name: sha256(HERE / name) for name in SOURCES}
    with tempfile.TemporaryDirectory(prefix='.tarvoka-preflight-', dir=output.parent) as temp:
        work = Path(temp)
        run_gate([sys.executable, str(HERE / SOURCES[0]), str(candidate),
                  '--previous-version-code', str(previous), '--bundletool', str(jar),
                  '--bundletool-sha256', jar_pin], work / OUTPUTS[0])
        run_gate(['java', str(HERE / SOURCES[1]), str(candidate), certificate], work / OUTPUTS[1])
        bound = audit(candidate, work / OUTPUTS[0], work / OUTPUTS[1], certificate, jar_pin, previous)
        require(bound['aab_sha256'] == digest == sha256(candidate), 'AAB changed during execution')
        require(sha256(jar) == jar_pin, 'Bundletool changed during execution')
        require(sources == {name: sha256(HERE / name) for name in SOURCES}, 'Direct gate source changed during execution')
        (work / OUTPUTS[2]).write_text(json.dumps(bound, indent=2) + '\n', encoding='utf-8')
        record = dict(schema=1, status='PASS', aab_sha256=digest, direct_gate_sources=sources,
                      receipts={name: sha256(work / name) for name in OUTPUTS[:3]},
                      scope='Trusted local static and signature gate execution; no Android runtime or Play approval')
        (work / OUTPUTS[3]).write_text(json.dumps(record, indent=2) + '\n', encoding='utf-8')
        # Reserve the destination exclusively; the final execution marker is written last.
        # A crash can leave an incomplete directory, never a reusable successful marker.
        output.mkdir(mode=0o700, exist_ok=False)
        created = []
        try:
            for name in OUTPUTS:
                with (output / name).open('xb') as stream:
                    created.append(name)
                    stream.write((work / name).read_bytes())
        except BaseException:
            for name in reversed(created):
                (output / name).unlink()
            output.rmdir()
            raise
    return record


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('candidate', type=Path)
    p.add_argument('--bundletool', required=True, type=Path)
    p.add_argument('--bundletool-sha256', required=True)
    p.add_argument('--upload-certificate-sha256', required=True)
    p.add_argument('--previous-version-code', required=True, type=int)
    p.add_argument('--output', required=True, type=Path)
    a = p.parse_args()
    try:
        record = execute(a.candidate, a.bundletool, a.upload_certificate_sha256,
                         a.bundletool_sha256, a.previous_version_code, a.output)
        print(json.dumps(record, indent=2))
        return 0
    except (OSError, ValueError, TypeError, subprocess.SubprocessError) as error:
        p.exit(1, 'Release preflight transaction failed: ' + str(error) + '\n')


if __name__ == '__main__':
    raise SystemExit(main())
