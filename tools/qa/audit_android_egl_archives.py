#!/usr/bin/env python3
"""Bind archived matched EGL APKs and a successful historical battle trial.

Not a fresh device test, signature/class audit, pixel audit or causal comparison.
"""
import argparse
from contextlib import contextmanager
import hashlib
import io
import json
from pathlib import Path
import re
from zipfile import BadZipFile, ZipFile

from android_lifecycle_diagnostics import require, stream_sha256, strict_receipt, verify_sha

DEX = 'classes2.dex'
SIGNATURES = {'META-INF/ANDROIDD.SF', 'META-INF/ANDROIDD.RSA', 'META-INF/MANIFEST.MF'}
RECEIPTS = ('apks.sha256', 'battle-reference.sha256', 'battle-reference.json', 'class-splice.json', 'variant-comparison.json')
FRAMES = ('launch', 'battle-initial', 'battle-first', 'command', 'battle-saved', 'battle-resumed',
          'battle-second', 'cold-home', 'battle-cold', 'battle-third')
TOUCHES = ('home', 'end_initial', 'menu_after_first', 'save', 'resume', 'end_after_first', 'home_relaunch', 'end_relaunch')
CHECKPOINTS = {'resume-auto':'first', 'resume-manual':'manual', 'second-manual':'manual',
               'cold-auto':'second', 'cold-manual':'manual', 'third-manual':'manual'}
# The original 295a8b6 harness checks every boundary in this order.
NETWORK_ORDER = (
    'before-launch', 'after-launch-initial', 'frame-launch',
    'before-tap-home', 'after-tap-home', 'frame-battle-initial',
    'before-tap-end_initial', 'after-tap-end_initial', 'save-first',
    'frame-battle-first', 'before-tap-menu_after_first',
    'after-tap-menu_after_first', 'frame-command',
    'before-tap-save', 'after-tap-save', 'save-manual',
    'before-tap-resume', 'after-tap-resume', 'frame-battle-saved',
    'before-background', 'background', 'before-launch-resume',
    'after-launch-resume', 'frame-battle-resumed',
    'checkpoint-resume-auto', 'checkpoint-resume-manual',
    'before-tap-end_after_first', 'after-tap-end_after_first', 'save-second',
    'checkpoint-second-manual', 'frame-battle-second',
    'before-force-stop', 'after-force-stop', 'before-launch-cold',
    'after-launch-cold', 'frame-cold-home', 'checkpoint-cold-auto',
    'checkpoint-cold-manual', 'before-tap-home_relaunch',
    'after-tap-home_relaunch', 'frame-battle-cold',
    'before-tap-end_relaunch', 'after-tap-end_relaunch', 'save-third',
    'checkpoint-third-manual', 'frame-battle-third', 'final',
)
NETWORK = frozenset(NETWORK_ORDER)


def is_offline(value):
    require(isinstance(value, dict) and set(value) == {'airplane', 'wifi', 'connectivity'} and
            all(isinstance(v, str) for v in value.values()), 'Invalid network evidence fields/types')
    active = re.findall(r'^\s*Active default network:\s*(.*?)\s*$', value['connectivity'], re.M)
    return value['airplane'].strip() == 'enabled' and value['wifi'].strip() == '0' and active == ['none']


def audit_network(run, proof, mode):
    """Separate bounded rejected preflight from all mandatory offline boundaries."""
    require(mode in ('normal', 'offline') and isinstance(proof, dict) and set(proof) == {'mode', 'snapshots'} and
            proof['mode'] == mode and isinstance(proof['snapshots'], dict), 'Invalid network receipt')
    snapshots = proof['snapshots']
    if mode == 'normal':
        require(not snapshots and not any(n.startswith('android/network-') and n.endswith('.json')
                    for n in run.namelist()), 'Unexpected normal-mode network evidence')
        return 0, 0
    require(tuple(snapshots) == NETWORK_ORDER, 'Network inventory/order mismatch')
    expected = {'android/network-'+n+'.json' for n in NETWORK_ORDER}
    observed = {n for n in run.namelist() if n.startswith('android/network-') and n.endswith('.json')}
    extras = observed - expected
    # The harness attempts at most 30 times and must eventually succeed.
    # Rejected pre-launch snapshots are not included in its positive receipts.
    require(expected <= observed and len(extras) <= 29 and
            extras == {f'android/network-preflight-reject-{i:02d}.json' for i in range(1, len(extras)+1)},
            'Network inventory or preflight sequence mismatch')
    for name in sorted(extras):
        require(not is_offline(obj(run, name)), 'Preflight rejection is already offline: '+name)
    for name, digest in snapshots.items():
        raw = read(run, 'android/network-'+name+'.json')
        value = strict_receipt(raw.decode())
        require(sha(raw) == digest and is_offline(value), 'Invalid offline receipt: '+name)
    return len(snapshots), len(extras)

def sha(raw):
    return hashlib.sha256(raw).hexdigest()


@contextmanager
def verified_zip(path, expected):
    with Path(path).open('rb') as stream:
        expected = verify_sha(expected)
        require(stream_sha256(stream) == expected, 'Archive digest mismatch')
        stream.seek(0)
        with ZipFile(stream) as archive:
            require(len(archive.namelist()) == len(set(archive.namelist())), 'Duplicate archive member')
            require(archive.testzip() is None, 'Corrupted archive')
            yield archive
        stream.seek(0)
        require(stream_sha256(stream) == expected, 'Archive changed during audit')


def read(z, name, limit=4*1024*1024):
    entry = z.getinfo(name)
    require(0 < entry.file_size <= limit, 'Invalid archive member size: '+name)
    return z.read(entry)


def obj(z, name):
    return strict_receipt(read(z, name).decode('utf-8'))


def audit(build_path, runtime_path, build_digest, runtime_digest, variant, *, verify_visual=False, network_mode="offline"):
    require(variant in ('control','patched'), 'Unknown EGL variant')
    with verified_zip(build_path, build_digest) as build, verified_zip(runtime_path, runtime_digest) as run:
        require(read(run,'variant.txt').decode().strip() == variant and read(run,'exit-code.txt').decode().strip() == '0',
                'Wrong variant or unsuccessful trial')
        for name in RECEIPTS:
            require(read(build,name) == read(run,name), 'Mismatched build/runtime receipt: '+name)
        ref = obj(build,'battle-reference.json')
        require(read(build,'battle-reference.sha256').decode().split() == [sha(read(build,'battle-reference.json')), 'battle-reference.json'], 'Reference digest mismatch')
        comparison, splice = obj(build,'variant-comparison.json'), obj(build,'class-splice.json')
        require(all(r.get('status') == 'PASS' and r.get('target_dex') == DEX for r in (comparison,splice)), 'Missing splice/compare receipt')
        hashes = {}
        manifests = {}
        for mode in ('control','patched'):
            name = mode+'.apk'
            raw = read(build,name,1024*1024*1024)
            hashes[mode] = sha(raw)
            require(hashes[mode] == comparison[mode+'_sha256'], 'APK receipt mismatch: '+mode)
            with ZipFile(io.BytesIO(raw)) as apk:
                names = apk.namelist()
                require(len(names) == len(set(names)) and apk.testzip() is None, 'Invalid nested APK')
                require(SIGNATURES | {DEX,'AndroidManifest.xml','lib/x86_64/libgodot_android.so','assets/project.binary'} <= set(names), 'Missing APK resources')
                manifests[mode] = {n:sha(apk.read(n)) for n in names}
        require(read(build,'apks.sha256').decode().split() == [hashes['control'],'control.apk',hashes['patched'],'patched.apk'], 'APK checksum inventory mismatch')
        a,b = manifests['control'],manifests['patched']
        require(a.keys() == b.keys(), 'Different APK member inventories')
        changed = {n for n in a if a[n] != b[n]}
        require(DEX in changed and changed <= SIGNATURES | {DEX}, 'Unexpected matched APK differences')
        require(a[DEX] == splice['control_target_sha256'] and b[DEX] == splice['patched_target_sha256'], 'Target DEX receipt mismatch')
        other_dex = {n for n in a if re.fullmatch(r'classes\d*\.dex', n)} - {DEX}
        require(len(other_dex) == comparison['unchanged_other_dex'] == splice['unchanged_other_dex'] == 3, 'Unexpected other DEX inventory')
        receipt = obj(run,'android/active-battle-receipt.json')
        require(receipt.get('schema') == 3 and receipt.get('status') == 'PASS' and receipt.get('physical_phone') is False and receipt.get('apk_sha256') == hashes[variant], 'Runtime APK or result mismatch')
        pid,cold = receipt['original_pid'],receipt['cold_pid']
        require(all(isinstance(p,str) and re.fullmatch(r'[1-9][0-9]*',p) for p in (pid,cold)) and pid != cold, 'Invalid runtime PID continuity')
        require(network_mode in ('normal', 'offline') and read(run,'android/network-mode.txt').decode().strip() == network_mode, 'Wrong network mode')
        require(read(run,'android/device-sdk.txt').decode().strip() == '33' and '1' in read(run,'android/device-qemu.txt').decode().splitlines() and 'x86_64' in read(run,'android/device-abis.txt').decode().strip().split(','), 'Wrong QA emulator')
        saves = {'first':('first-auto','after_first'),'manual':('first-manual','after_first'), 'second':('second-auto','after_second'),'third':('third-auto','after_third')}
        require(set(receipt['saves']) == set(saves) and set(receipt['checkpoints']) == set(CHECKPOINTS), 'Save receipt inventory mismatch')
        for key,(name,state) in saves.items():
            raw = read(run,'android/'+name+'.json')
            require(sha(raw) == receipt['saves'][key] and strict_receipt(raw.decode()) == ref[state], 'Committed save mismatch: '+key)
        require(receipt['saves']['first'] == receipt['saves']['manual'], 'First manual save differs')
        for key,source in CHECKPOINTS.items():
            require(sha(read(run,'android/'+key+'.json')) == receipt['checkpoints'][key] == receipt['saves'][source], 'Save checkpoint mismatch: '+key)
        snapshot_count, preflight_count = audit_network(run, receipt['network'], network_mode)
        count, rejected = 0,0
        for stage in FRAMES:
            trace = obj(run,'android/'+stage+'-trace.json')
            require(isinstance(trace,list) and 2 <= len(trace) <= 60, 'Invalid frame trace')
            files, streak = set(),0
            for i,row in enumerate(trace,1):
                name = f'android/{stage}-attempt-{i:02d}.png'
                require(row['file'] == name.removeprefix('android/') and row['pid'] == (cold if stage in FRAMES[-3:] else pid), 'Frame identity mismatch')
                raw = read(run,name,32*1024*1024)
                files.add(name)
                if row['status'] == 'READY':
                    require(row['evidence']['sha256'] == sha(raw) and (row['evidence']['width'],row['evidence']['height']) == (2280,1080), 'Frame digest or geometry mismatch')
                    streak += 1
                else:
                    require(row['status'] == 'REJECT' and isinstance(row.get('reason'),str) and row['reason'].strip(), 'Invalid rejected frame')
                    streak = 0
                    rejected += 1
                require(streak < 2 or i == len(trace), 'Trace continued after acceptance')
            require(streak == 2 and sha(read(run,'android/'+stage+'.png',32*1024*1024)) == sha(raw), 'Final frame mismatch')
            require(files == {n for n in run.namelist() if n.startswith('android/'+stage+'-attempt-') and n.endswith('.png')}, 'Frame inventory mismatch')
            count += len(trace)
        log = read(run,'android/final-logcat.txt',16*1024*1024).decode('utf-8',errors='replace').splitlines()
        errors = [i for i,line in enumerate(log) if re.search(r'W/GLThread\(\s*'+pid+r'\):.*EGL_BAD_SURFACE',line)]
        renewals = [i for i,line in enumerate(log) if re.search(r'I/TARVOKA_EGL_QA\(\s*'+pid+r'\): renew surface generation \d+',line)]
        visual = dict(coverage='not_requested')
        if verify_visual:
            try:
                from android_egl_visual_replay import replay
            except ImportError as error:
                raise ValueError("Visual replay requires Pillow and its replay module") from error
            visual = replay(run, ref, pid, cold)
        return dict(visual_replay=visual, scope='Archived matched APK and receipt integrity; not pixel, signature, causal or hardware certification', variant=variant,
                    apk_sha256=hashes, apk_entries=len(a), changed_entries=sorted(changed), other_dex=len(other_dex),
                    original_pid=pid,cold_pid=cold,network_mode=network_mode,network_scope='Archived offline boundaries only' if network_mode == 'offline' else 'Normal mode; connectivity not measured',
                    offline_snapshots=snapshot_count,offline_preflight_rejections=preflight_count,save_receipts=len(saves)+len(CHECKPOINTS),
                    frame_stages=len(FRAMES),frame_attempts=count,rejected_attempts=rejected,
                    resumed_frame_sha256=sha(read(run,'android/battle-resumed.png',32*1024*1024)),
                    egl_bad_surface_warnings=len(errors),renewal_markers=len(renewals),renewal_after_warning=any(e<r for e in errors for r in renewals))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('build'); parser.add_argument('runtime')
    parser.add_argument('--sha256',nargs=2,required=True)
    parser.add_argument('--variant',choices=('control','patched'),required=True)
    parser.add_argument('--verify-visual',action='store_true',help='Recompute archived pixels and touch receipts (requires Pillow)')
    parser.add_argument('--network-mode',choices=('normal','offline'),default='offline')
    args=parser.parse_args()
    try:
        print(json.dumps(audit(args.build,args.runtime,*args.sha256,args.variant,verify_visual=args.verify_visual,network_mode=args.network_mode),indent=2))
    except (ValueError,OSError,KeyError,TypeError,BadZipFile,RuntimeError) as error:
        parser.exit(1,f'EGL archive audit failed: {error}\n')


if __name__ == '__main__':
    main()
