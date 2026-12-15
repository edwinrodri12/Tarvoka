#!/usr/bin/env python3
"""Independent package/receipt replay; never rebuilds or modifies approved APKs."""
import argparse
import json
import re
import zipfile
from pathlib import Path, PurePosixPath
from audit_godot43_abi_parity import ABIS, audit as parity
from audit_packaged_audio_loop_contract import check as loop_contract
from audit_native_audio_pcm import sha, require

MUSIC_ID = 'ac84953c60f1c7106c826ce7b643cf27cb7a1337d41630d806e54c1944a50c83'
SFX_ID = 'd134a4239abe4e5b492a7aff60477e6e217922d1cef777346f23a24083ad8661'


def checksums(raw):
    rows = {}
    for line in raw.splitlines():
        match = re.fullmatch(r'([0-9a-f]{64})  ([A-Za-z0-9_./-]+)', line)
        require(match is not None, 'malformed checksum line')
        digest, name = match.groups(); p = PurePosixPath(name)
        require(not p.is_absolute() and '..' not in p.parts and str(p) == name and name not in rows, 'unsafe or duplicate checksum path')
        rows[name] = digest
    require(bool(rows), 'empty checksum manifest')
    return rows


def music_identity(music, source_hashes):
    resources = music['resources']
    require(music['status'] == 'PASS_ORIGINAL_MUSIC_APK_RESOURCES' and music['count'] == len(resources) == 12, 'original music receipt count')
    rows = {name: {key: row[key] for key in ('original_git_blob','original_sha256','pcm_sha256','frames')} for name, row in resources.items()}
    identity = sha(json.dumps(rows, sort_keys=True, separators=(',', ':')).encode())
    require(identity == MUSIC_ID and sum(row['frames'] for row in rows.values()) == music['pcm_frames'] == 1528948, 'pinned original music identity differs')
    require(all(source_hashes.get('assets/audio/v1/'+name) == row['original_sha256'] for name,row in rows.items()), 'music source receipt differs')
    return identity


def audit(root, evidence, source, reference, output, project=None):
    require(re.fullmatch('[0-9a-f]{40}', source) is not None, 'invalid source commit')
    require((evidence/'source-commit.txt').read_text().strip() == source, 'wrong evidence source commit')
    manifest = (evidence/'source.sha256').read_text(); source_hashes = checksums(manifest)
    required = {'project.godot','scenes/Main.tscn','scripts/ui/Main.gd','scripts/ui/TouchBoard.gd','scripts/ui/SettingsHomeScreen.gd','scripts/ui/M06SubmarineV1.gd','scripts/ui/M06BattleActionsV1.gd','scripts/audio/AudioDirector.gd','scripts/audio/SfxBankV1.gd','scripts/audio/AudioPreferencesV2.gd','scripts/audio/SfxMixerV1.gd'}
    require(required <= set(source_hashes), 'incomplete game source receipt')
    if project is not None:
        for name,digest in source_hashes.items():
            path = project/name
            require(path.is_file() and path.resolve().is_relative_to(project.resolve()) and sha(path.read_bytes()) == digest, 'actual source differs: '+name)
    require(reference['identity_sha256'] == SFX_ID, 'wrong pinned SFX reference')
    main = (evidence/'main.log').read_text(); detached = (evidence/'detached.log').read_text()
    require(re.search(r'(?m)^Unified actual Main: checks=47 failures=0\s*$', main) is not None, 'missing actual Main regression receipt')
    require('PASS persistent audio preferences:' in detached and 'PASS persistent display preferences:' in detached, 'missing detached preference receipts')
    require(not re.search(r'SCRIPT ERROR:|ERROR:|Parse Error:|ObjectDB instances leaked|resources still in use', main+'\n'+detached), 'native regression log contains errors')
    paths=[]; receipts={}; certificates={}
    for abi in ABIS:
        folder=root/abi; name=f'TARVOKA-combined-audio-{abi}.apk'; apk=folder/name
        entries={p.name for p in folder.iterdir()}; expected={name,'apk.sha256','source-commit.txt','source.sha256'}
        require(expected <= entries <= expected | {name+'.idsig'}, 'unexpected immutable package inventory: '+abi)
        sidecar=folder/(name+'.idsig'); sidecar_digest=None
        if sidecar.exists():
            require(sidecar.is_file() and 4 < sidecar.stat().st_size <= 2*1024*1024, 'invalid v4 sidecar size')
            raw=sidecar.read_bytes(); require(raw[:4]==b'\x02\0\0\0','unexpected v4 sidecar format'); sidecar_digest=sha(raw)
        require((folder/'source-commit.txt').read_text().strip() == source and (folder/'source.sha256').read_text() == manifest, 'package source mismatch: '+abi)
        digest=sha(apk.read_bytes()); require(checksums((folder/'apk.sha256').read_text()) == {name:digest}, 'package hash differs: '+abi)
        music=json.loads((evidence/f'{abi}-music-pack.json').read_text()); sfx=json.loads((evidence/f'{abi}-sfx-pack.json').read_text())
        require(music['apk_sha256']==digest and sfx['package']==name, 'audio receipt not bound to package: '+abi)
        music_identity(music,source_hashes)
        require(sfx['count']==len(sfx['resources'])==67 and sfx['loops']==18 and sfx['pcm_bytes']==3352912 and sfx['reference_comparison'] is True and sfx['pcm_identity_sha256']==SFX_ID,'SFX receipt differs: '+abi)
        with zipfile.ZipFile(apk) as z:
            native={n.split('/')[1] for n in z.namelist() if n.startswith('lib/') and not n.endswith('/')}
            require(native=={abi} and f'lib/{abi}/libgodot_android.so' in z.namelist(), 'unexpected native architecture: '+abi)
            for member,row in sfx['resources'].items():
                raw=z.read('assets/'+member); require(len(raw)==row['bytes'] and sha(raw)==row['sha256'],'SFX container receipt differs: '+member)
            for row in music['resources'].values():
                raw=z.read('assets/'+row['native_path']); require(len(raw)==row['native_bytes'] and sha(raw)==row['native_sha256'],'music container receipt differs')
        signature=(evidence/f'{abi}-signature.txt').read_text()
        cert=re.findall(r'(?m)^Signer #1 certificate SHA-256 digest: ([0-9a-f]{64})$',signature)
        require(len(cert)==1 and 'CN=TARVOKA Combined Naval Audio QA' in signature,'missing QA signature receipt: '+abi)
        certificates[abi]=cert[0]
        require('PASS Android playable APK boundary:' in (evidence/f'{abi}-boundary.log').read_text(),'missing playable boundary receipt: '+abi)
        loops=loop_contract(apk,reference,music)
        receipts[abi]={'apk_sha256':digest,'music_identity':MUSIC_ID,'sfx_identity':SFX_ID,'loop_cues':loops['loop_cues'],'music_contexts':loops['original_music_contexts'],'v4_sidecar_sha256':sidecar_digest}
        paths.append(apk)
    require(len(set(certificates.values()))==1,'different QA signer certificates in build receipts')
    output.parent.mkdir(parents=True,exist_ok=True)
    result=parity(paths,source,output.with_name('independent-parity.json'))
    report={'status':'PASS_INDEPENDENT_PACKAGE_REPLAY_ONLY','source_commit':source,'source_manifest_sha256':sha(manifest.encode()),'source_files':len(source_hashes),'source_bytes_independently_verified':project is not None,'packages':receipts,'equivalent_assets':result['equivalent_count'],'exact_assets':result['identical_count'],'unused_padding_only':result['unused_padding_only_count'],'qa_signature_receipts_match':True,'signature_independently_verified':False,'physical_device':False,'audio_output_tested':False,'release_approved':False}
    output.write_text(json.dumps(report,indent=2,sort_keys=True)+'\n'); return report


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('root',type=Path); p.add_argument('evidence',type=Path); p.add_argument('--source',required=True); p.add_argument('--reference',type=Path,required=True); p.add_argument('--output',type=Path,required=True); p.add_argument('--project',type=Path)
    a=p.parse_args(); print(json.dumps(audit(a.root,a.evidence,a.source,json.loads(a.reference.read_text()),a.output,a.project),indent=2))
