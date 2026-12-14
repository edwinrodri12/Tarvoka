"""Verify the real M02 browser action acknowledgement trace, not just screenshots."""
import argparse
import json
from pathlib import Path
from zipfile import ZipFile

ACTIONS = ('m02_move', 'm02_attack', 'm02_impact', 'm02_lod6', 'm02_lod13',
           'damage_2', 'damage_3', 'damage_4', 'stop', 'm02_attack',
           'm02_lod6', 'm02_lod13', 'damage_0')
EXPECTED_STATES = {3: (0, 6), 4: (0, 13), 5: (2, 13), 6: (3, 13),
                   7: (4, 13), 8: (4, 13), 9: (4, 13), 10: (4, 6),
                   11: (4, 13), 12: (0, 13)}


def require(ok, message):
    if not ok:
        raise ValueError(message)


def audit(receipt):
    reports = receipt['reports']
    trace = receipt['trace']
    require(len(reports) == 2 and isinstance(trace, list), 'two browser cases and action trace required')
    cursor = 0
    result = []
    for report, (alias, touch) in zip(reports, [('m02', False), ('lancha_misilera', True)]):
        require(report['alias'] == alias and report['touch'] is touch, 'browser case order')
        serial = report['entry']['last']['serial']
        require(type(serial) is int and serial >= 0, 'initial serial')
        missed = 0
        for index, key in enumerate(ACTIONS):
            prior_attempt = -1
            while True:
                require(cursor < len(trace), 'missing action: '+key)
                row = trace[cursor]
                cursor += 1
                require(row['key'] == key and row['touch'] is touch, 'wrong action order: '+key)
                attempt = row['attempt']
                require(type(attempt) is int and prior_attempt < attempt < 35, 'attempt order: '+key)
                prior_attempt = attempt
                require(type(row['before']) is int and row['before'] == serial, 'serial continuity: '+key)
                after = row['after']
                require(type(after['serial']) is int, 'invalid serial: '+key)
                if row['result'] == 'missed':
                    require(after['serial'] == serial, 'missed click changed serial: '+key)
                    missed += 1
                    continue
                require(row['result'] == 'confirmed' and after['serial'] == serial + 1 and after['action'] == key, 'bad acknowledgement: '+key)
                serial += 1
                if index in EXPECTED_STATES:
                    require((row['stage'], row['lod']) == EXPECTED_STATES[index], 'wrong native state: '+key)
                break
        require(report['repaired']['last'] == {'serial': serial, 'action': 'damage_0'}, 'final action receipt')
        result.append({'alias': alias, 'confirmed': len(ACTIONS), 'missed_attempts': missed})
    require(cursor == len(trace), 'unexpected extra action trace')
    return {'pass': True, 'cases': result, 'scope': 'archived native click receipts; not live browser execution'}


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('archive', type=Path)
    args = parser.parse_args()
    with ZipFile(args.archive) as z:
        require(z.namelist().count('receipt.json') == 1, 'unique receipt required')
        print(json.dumps(audit(json.loads(z.read('receipt.json'))), indent=2))
