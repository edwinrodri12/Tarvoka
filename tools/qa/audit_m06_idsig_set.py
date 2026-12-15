#!/usr/bin/env python3
"""Replay v2/v3/v4 for the three immutable M06 QA exports, without rebuilding."""
import argparse
from itertools import permutations
import io
import json
from pathlib import Path
import zipfile

from audit_m06_idsig import APK, ARCHIVE, SOURCE, APK_HASH, IDSIG_HASH, CERT, need, sha, verify

PINS = {
    'hud': ('6b4f662ad091333dbf1bb5bc327c9eac2adfcc7da6134188e1ba66e4c4a473d6',
            '12089d35dac479dfd7ccda359397281dc0862682',
            '7409aba0e034245fd0168ef7bafc4bc31ec1a08a5c1874aff383772d40c3a643',
            '2c223a5575362018a4061099e0810184a6735992506ce41152e29824ee81e239',
            'eb394b2031bf3e8fc2a9c71b5e6a2b1b687abe27b521fdd03f8f6980844d3df1'),
    'menu': ('e60643d9365753537f35715f44d72a62dd3b3f5a19575bb19e733c81ea43f875',
             '8018697ab61ee8b5cc7d11a36e2c2024245f623a',
             '3b4449c171d69aecaa971478e3547a10ae575b13b1dd2e6c14bc870ac0120ca5',
             'e4a50ad3214f7db191ec1cd014a15fa4e2c30777fc322408a623ed0b7b20327b',
             '3d736d06a858f539916bd2daa2004d73452ffc1e41bfd32a339355a4daba7ea4'),
    'resize': (ARCHIVE, SOURCE, APK_HASH, IDSIG_HASH, CERT),
}
REFERENCES = {'battle-reference.json', 'pending-reference.json'}


def audit(paths):
    reports, pairs, references = {}, {}, {}
    for role, (outer, source, apk_pin, idsig_pin, cert) in PINS.items():
        raw = Path(paths[role]).read_bytes()
        need(sha(raw) == outer, 'Wrong exact archive: '+role)
        with zipfile.ZipFile(io.BytesIO(raw)) as z:
            names = z.namelist()
            need(len(names) == len(set(names)) and z.testzip() is None, 'Invalid ZIP: '+role)
            need(z.read('source_commit.txt').decode().strip() == source, 'Wrong source: '+role)
            a, s = z.read(APK), z.read(APK+'.idsig')
            need(sha(a) == apk_pin and sha(s) == idsig_pin, 'Wrong APK or idsig: '+role)
            declared = {}
            for line in z.read('payload.sha256').decode().splitlines():
                digest, name = line.split()
                need(name in REFERENCES | {APK} and name not in declared and sha(z.read(name)) == digest,
                     'Invalid payload receipt: '+role)
                declared[name] = digest
            need(set(declared) == REFERENCES | {APK}, 'Incomplete payload: '+role)
            references[role] = {name: declared[name] for name in sorted(REFERENCES)}
        result = verify(a, s)
        need(result['v4_certificate_sha256'] == cert, 'Wrong signer: '+role)
        reports[role] = {'source':source, 'archive_sha256':outer, **result}
        pairs[role] = a, s
    need(all(x == references['resize'] for x in references.values()), 'Battle references differ')
    need(len({r['v4_certificate_sha256'] for r in reports.values()}) == len(PINS), 'Unexpected signer reuse')
    rejected = []
    for a, s in permutations(PINS, 2):
        try:
            verify(pairs[a][0], pairs[s][1])
        except ValueError as exc:
            need(str(exc) in ('Invalid v4 signature', 'V4 Merkle root mismatch'), 'Unexpected mismatch reason')
            rejected.append({'apk':a, 'idsig':s, 'reason':str(exc)})
        else:
            raise ValueError('Mismatched APK and idsig accepted')
    return {'status':'PASS', 'candidates':reports, 'references':references['resize'],
            'signatures_verified':9, 'mismatched_pairs_rejected':rejected,
            'distinct_disposable_signers':True, 'update_test_certified':False,
            'runtime_certified':False, 'production_approved':False}


if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__)
    for role in PINS:
        p.add_argument(role, type=Path)
    print(json.dumps(audit(vars(p.parse_args())), indent=2))
