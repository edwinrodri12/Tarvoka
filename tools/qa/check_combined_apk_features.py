#!/usr/bin/env python3
"""Presence gate for M06, safe UI and unified audio in the SAME exported APK.
Not a verifier of audio decoding, runtime behavior, signing or commercial approval.
"""
import argparse
import hashlib
import io
import json
from pathlib import Path
import re
import zipfile

GROUPS = {
    'M06': ('ui', ('M06SubmarineV1', 'M06BattleActionsV1')),
    'safe_ui': ('ui', ('MobileSafeRect', 'MenuSafeLayout', 'OverlaySafeLayout',
                      'EmbeddedDialogSafeLayout', 'InspectionCardLayout')),
    'audio': ('audio', ('AudioDirector', 'AudioPreferences', 'AudioPreferencesV2',
                       'AudioSettingsPanel', 'CampaignAudioRouter', 'MainAudioBridge',
                       'SfxBankV1', 'SfxMixerV1', 'SfxNativeLeaseV1', 'SfxPlayerV1',
                       'SfxProfilesV1', 'SfxRigClockV1')),
}
SOUNDS = ('attack', 'battle_loop', 'campaign_loop', 'defeat', 'impact', 'menu_loop',
          'move', 'turn', 'ui_accept', 'ui_cancel', 'ui_denied', 'victory')


def inspect(names, read):
    names = set(names)
    missing, invalid, counts = [], [], {}
    for group, (directory, scripts) in GROUPS.items():
        count = 0
        for name in scripts:
            path = f'scripts/{directory}/{name}'
            remap, binary = f'assets/{path}.gd.remap', f'assets/{path}.gdc'
            if not {remap, binary} <= names:
                missing.extend(sorted({remap, binary}-names))
                continue
            if read(remap) != f'[remap]\n\npath="res://{path}.gdc"\n'.encode() or not read(binary).startswith(b'GDSC'):
                invalid.append(remap)
                continue
            count += 1
        counts[group] = count
    count = 0
    targets = set()
    for name in SOUNDS:
        path = f'assets/assets/audio/v1/{name}.wav.import'
        if path not in names:
            missing.append(path)
            continue
        text = read(path).rstrip(b'\0').decode('utf-8')
        matches = re.findall(r'^path="res://(\.godot/imported/[^"/]+\.sample)"$', text, re.M)
        if len(matches)!=1 or not matches[0].startswith(f'.godot/imported/{name}.wav-') or 'importer="wav"' not in text or 'type="AudioStreamWAV"' not in text:
            invalid.append(path)
            continue
        target = 'assets/'+matches[0]
        if target in targets:
            invalid.append(path)
            continue
        targets.add(target)
        if target not in names:
            missing.append(target)
            continue
        if not read(target).startswith(b'RSRC'):
            invalid.append(target)
            continue
        count += 1
    counts['audio_samples'] = count
    return {'status':'PASS' if not missing and not invalid else 'FAIL', 'verified_presence':counts,
            'missing':sorted(missing),'invalid':sorted(invalid),'production_approved':False}


def inspect_apk(raw):
    with zipfile.ZipFile(io.BytesIO(raw)) as z:
        names = z.namelist()
        if len(names)!=len(set(names)) or z.testzip() is not None:
            raise ValueError('Duplicate or corrupt APK member')
        result = inspect(names,z.read)
    result['apk_sha256'] = hashlib.sha256(raw).hexdigest()
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('apk', type=Path)
    args = parser.parse_args()
    report = inspect_apk(args.apk.read_bytes())
    print(json.dumps(report,indent=2))
    return 0 if report['status']=='PASS' else 1


if __name__=='__main__':
    raise SystemExit(main())
