#!/usr/bin/env python3
"""Verify the three exact M06 APK archives and distinguish fresh-install QA.

Narrow RSA v2/v3 replay, not Android package-manager or signer-trust proof.
These disposable keys have no rotation lineage in the supported format.
"""
import argparse
import hashlib
import json
from itertools import combinations
from pathlib import Path
import zipfile

from audit_qa_apk_signatures import APK, audit_apk

PINS = {
    'hud': ('6b4f662ad091333dbf1bb5bc327c9eac2adfcc7da6134188e1ba66e4c4a473d6',
            '12089d35dac479dfd7ccda359397281dc0862682',
            '7409aba0e034245fd0168ef7bafc4bc31ec1a08a5c1874aff383772d40c3a643',
            'eb394b2031bf3e8fc2a9c71b5e6a2b1b687abe27b521fdd03f8f6980844d3df1'),
    'menu': ('e60643d9365753537f35715f44d72a62dd3b3f5a19575bb19e733c81ea43f875',
             '8018697ab61ee8b5cc7d11a36e2c2024245f623a',
             '3b4449c171d69aecaa971478e3547a10ae575b13b1dd2e6c14bc870ac0120ca5',
             '3d736d06a858f539916bd2daa2004d73452ffc1e41bfd32a339355a4daba7ea4'),
    'resize': ('b5afdde92cf21aee994e9e01536e4f0f7a61a17c1a4766c6892aaffb036fa27c',
               '7a7ad67dc21abfbe5dbdb742b3f58a8aaaf5b131',
               '4f02b01c8e87dff433986535fab78f5ab6d89c1cad858c3c697c7100e89ad0ce',
               '5979c4d0d726d2a2964f1179082fb7f21dc1d083ecc145964b2ea14bf5ab6dd0'),
}


def need(ok, why):
    if not ok:
        raise ValueError(why)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def verify_archive(path, pin):
    outer, source, apk_pin, signer_pin = pin
    need(sha(path.read_bytes()) == outer, 'Wrong exact outer archive')
    with zipfile.ZipFile(path) as z:
        names = z.namelist()
        need(len(names) == len(set(names)) and z.testzip() is None, 'Corrupt or duplicate archive')
        need(z.read('source_commit.txt').decode().strip() == source, 'Wrong source commit')
        expected = {APK, 'battle-reference.json', 'pending-reference.json'}
        rows = {}
        for line in z.read('payload.sha256').decode().splitlines():
            digest, name = line.split()
            need(name in expected and name not in rows and sha(z.read(name)) == digest, 'Invalid payload receipt')
            rows[name] = digest
        need(set(rows) == expected and rows[APK] == apk_pin, 'Wrong payload inventory')
        raw = z.read(APK)
    verified = audit_apk(raw)
    need(verified['apk_sha256'] == apk_pin and verified['v2']['certificate_sha256'] == signer_pin
         and verified['v3']['certificate_sha256'] == signer_pin, 'Wrong independently verified signer')
    need(verified['v3']['sdk_range'][0] <= 36 <= verified['v3']['sdk_range'][1], 'SDK 36 outside signature range')
    changed = bytearray(raw)
    changed[100] ^= 1
    try:
        audit_apk(bytes(changed))
    except ValueError as exc:
        need(str(exc) == 'APK content digest mismatch', 'Unexpected tamper rejection: '+str(exc))
    else:
        raise ValueError('Modified APK passed signature replay')
    return dict(source=source, archive_sha256=outer, payload=rows, tamper_rejected=True, **verified)


def audit(paths):
    rows = {role:verify_archive(Path(paths[role]), pin) for role,pin in PINS.items()}
    for name in ('battle-reference.json','pending-reference.json'):
        need(len({row['payload'][name] for row in rows.values()}) == 1, 'Reference bytes differ: '+name)
    pairs = []
    for first, second in combinations(rows, 2):
        a,b = rows[first],rows[second]
        same = a['v2']['certificate_sha256'] == b['v2']['certificate_sha256']
        need(not same, 'Unexpected shared disposable QA signer')
        pairs.append(dict(first=first, second=second, same_signer=same,
                          update_qualification='not_eligible_same_package_distinct_signers_no_rotation'))
    return dict(status='PASS', candidates=rows, pairwise_signer_policy=pairs,
                reference_bytes_identical=True, signatures_verified=6, tamper_mutations_rejected=3,
                update_test_certified=False, runtime_certified=False, production_approved=False)


def main():
    p = argparse.ArgumentParser(description=__doc__)
    for role in PINS:
        p.add_argument(role,type=Path)
    a=p.parse_args()
    print(json.dumps(audit(vars(a)),indent=2))


if __name__ == '__main__':
    main()
