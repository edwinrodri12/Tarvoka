"""Bind three historical Surface trials to actual APK binaries; no causal or release claim."""
import hashlib
import io
import json
import re
import sys
import zipfile
from pathlib import Path
from PIL import Image
from audit_surface_lifecycle_order import timeline

APK_NAME = 'TARVOKA-playable-emulator-qa.apk'
REF = '1f244a0e790bed5bdb35c74e99b5100269e8cba9d89425804efdf92504d290d5'
SAVE = '1a3e3a6b2a5bf09da052755575eab69977de9ee4b44ad766194a02e390caf471'
VISIBLE = '252d7ad2ec847fb09b82a106a96acc635475e1b34703be970b3a269ca4309b07'
BLACK = 'ae1de107dc9ca678fef66280fe4b7b0d235a4c746875f2e12c4cb15f9c2333ec'
COMPONENT = 'com.edwinrodri12.tarvoka.playableqa/com.godot.game.GodotApp'
BUILDS = {
    'prior': ('98c2eda6a10878fda2df3f4404858158df8fdc73', '5007764605adb8ae9b35aabf884f8d1d66627a61d224acb468fa15bc090a1076', '19e84985c12203c4d6a09580d639f32298bb0f35263a160167d456479c962826', 33983038, 6, 'e7b2fe235aabcfddd702827d412879be574b5eca7940eb3f7ba9389455d54abb'),
    'combined': ('316bf5bba4decab83ae7ad96eca7dca09daade0e', '934cb1d239df2a6fa656419833c52bfe7cd1e589fec6ecadf3f3a47a44c1dccf', '1e25e3d5c7fc67c637e17f7ad59b0b04e3470d90aac1dac2dcfdd26ee0902e3f', 37101532, 8, 'b18367a3cca45c2783bb086583f901a4c969b6852ce2e5c19672db96dc11e660'),
}
TRIALS = {
    'prior-failure': ('prior', '7f1bcda76f4a68ae82e14ce5ae789bfaac5dcb47e869dc726ac4abd780efe4a9', 98, '5040', 25, False),
    'combined-normal': ('combined', '828cf978887b4822a3dde65fe0525067e087860346fc7d5af692a2e5289f3185', 138, '5126', 25, False),
    'combined-offline': ('combined', 'c2f54229a61c11096df7b9b9d4f0d776570a87d724d2972fbfd80b59b828c689', 200, '4808', 2, True),
}


def need(ok, message):
    if not ok:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def archive(path, digest, count):
    data = Path(path).read_bytes()
    need(sha(data) == digest, 'Archive SHA mismatch')
    z = zipfile.ZipFile(io.BytesIO(data))
    names = z.namelist()
    need(len(names) == len(set(names)) == count and z.testzip() is None, 'Inventory/CRC mismatch')
    return z


def bind(z, build):
    source, apk, manifest, *_ = BUILDS[build]
    need(z.read('source_commit.txt').decode().strip() == source, 'Source mismatch')
    need(z.read('apk.sha256').decode().split() == [apk, APK_NAME], 'APK receipt mismatch')
    need(sha(z.read('main-source.sha256')) == manifest, 'Source manifest mismatch')
    need(z.read('battle-reference.sha256').decode().split() == [REF, 'battle-reference.json'] and sha(z.read('battle-reference.json')) == REF, 'Battle reference mismatch')
    return {name: z.read(name) for name in ('source_commit.txt', 'apk.sha256', 'main-source.sha256', 'battle-reference.sha256', 'battle-reference.json')}


def binary(path, build):
    source, apk, manifest, size, count, digest = BUILDS[build]
    with archive(path, digest, count) as z:
        receipts = bind(z, build)
        data = z.read(APK_NAME)
        need(len(data) == size and sha(data) == apk, 'APK binary mismatch')
        with zipfile.ZipFile(io.BytesIO(data)) as package:
            names = package.namelist()
            need(len(names) == len(set(names)) and package.testzip() is None, 'APK ZIP invalid')
            need('AndroidManifest.xml' in names and 'lib/x86_64/libgodot_android.so' in names, 'Wrong native QA package')
            payload = {name: sha(package.read(name)) for name in names}
        return receipts, dict(source=source, apk_sha256=apk, apk_bytes=size, apk_zip_entries=len(names), archive_sha256=digest, source_manifest_sha256=manifest, reference_sha256=REF), payload


def png(data, black):
    need(sha(data) == (BLACK if black else VISIBLE), 'Historical screenshot bytes changed')
    with Image.open(io.BytesIO(data)) as im:
        need(im.format == 'PNG' and im.size == (2280,1080), 'PNG geometry mismatch')
        extrema = im.convert('RGB').getextrema()
        need(all(v == (0,0) for v in extrema) == black, 'PNG pixels inconsistent')
    return sha(data)


def historical_diagnostics(z, pid):
    prefix = 'android/failure-diagnostics/'
    read = lambda n: z.read(prefix + n)
    r = json.loads(read('receipt.json'))
    need(r['status'] == 'FAILURE_DIAGNOSTICS' and r['original_failure'] == 'Surface did not recover: battle-resumed' and r['physical_phone'] is False, 'Wrong diagnostic receipt')
    commands = r['commands']
    need(len(commands) == 14 and set(commands) == {n[len(prefix):] for n in z.namelist() if n.startswith(prefix)} - {'receipt.json'}, 'Diagnostic inventory mismatch')
    for name, row in commands.items():
        data = read(name)
        need(row['status'] == 'OK' and row['size'] == len(data) and row['sha256'] == sha(data), 'Diagnostic digest mismatch')
        need(row['truncated'] is (name == 'logcat.txt'), 'Unexpected truncation')
    need(read('pid.txt').decode().strip() == pid and not read('crash-logcat.txt'), 'Failure PID/crash log mismatch')
    window = re.findall(r'^\s*mCurrentFocus=(.*)$', read('displays.txt').decode(), re.M)
    need(len(window) == 1 and re.fullmatch(r'Window\{\w+ u0 ' + re.escape(COMPONENT) + r'\}', window[0]), 'Diagnostic focus mismatch')
    sf = read('surface-flinger.txt').decode()
    blocks = re.split(r'(?m)^\+ ', sf)
    def layer(pattern):
        selected = [b for b in blocks if re.fullmatch(pattern, b.splitlines()[0])]
        need(len(selected) == 1, 'Missing or ambiguous SurfaceFlinger layer')
        values = re.findall(r'activeBuffer=\[\s*(\d+)x\s*(\d+):\s*(\d+),([^\]]+)\]', selected[0])
        need(len(values) == 1, 'Ambiguous active buffer')
        return selected[0], list(values[0])
    surface, b = layer(r'BufferStateLayer \(SurfaceView\[' + re.escape(COMPONENT) + r'\]\(BLAST\)#\d+\) uid=\d+')
    activity, a = layer(r'BufferStateLayer \(' + re.escape(COMPONENT) + r'#\d+\) uid=\d+')
    need(b == ['0','0','0','Unknown/None'] and a[:2] == ['2280','1080'] and a[3] == 'RGBA_8888' and 'ownerPID:' + pid + ',' in activity, 'Unexpected compositor buffers')
    for label in ('auto','manual'):
        need(sha(read('save-' + label + '.json')) == SAVE and r['save_comparison'][label]['sha256'] == SAVE, 'Failure save changed')
    png(read('screen.png'), True)
    c = r['classification']
    need(c['classification'] == 'SAME_PID_BLACK_RESUME' and c['certifies_recovery'] is False and c['receipt_present'] is False, 'Wrong failure classification')
    need(c['resume']['black_frames'] == [dict(file=f'battle-resumed-attempt-{i:02d}.png', sha256=BLACK) for i in range(1,26)], 'Diagnostic frame receipt mismatch')
    return dict(commands_verified=14, crash_log_empty=True, blast_buffer=b, activity_buffer=a, screenshot_sha256=BLACK, full_log_truncated=True)


def trial(path, label, receipts):
    build, digest, count, pid, frames, passed = TRIALS[label]
    with archive(path, digest, count) as z:
        need(bind(z, build) == receipts, 'Evidence differs from actual APK archive')
        read = lambda n: z.read('android/' + n)
        need(read('device-sdk.txt').decode().strip() == '33' and read('device-abis.txt').decode().strip() == 'x86_64' and read('device-qemu.txt').decode().splitlines() == ['1','1'], 'Wrong emulator')
        pid_names = ('launch-initial-pid.txt','launch-resume-pid.txt') if build == 'prior' else ('initial-pid.txt','resume-pid.txt')
        need(all(read(n).decode().strip() == pid for n in pid_names), 'PID not preserved')
        need(all(sha(read(n)) == SAVE for n in ('first-auto.json','first-manual.json')), 'First save mismatch')
        png(read('battle-saved.png'), False)
        trace = json.loads(read('battle-resumed-trace.json'))
        need(len(trace) == frames, 'Frame count mismatch')
        for i, row in enumerate(trace, 1):
            name = f'battle-resumed-attempt-{i:02d}.png'
            need(row['pid'] == pid and row['file'] == name and row['status'] == ('READY' if passed else 'REJECT'), 'Trace mismatch')
            png(read(name), not passed)
        receipt = 'android/active-battle-receipt.json' in z.namelist()
        need(receipt is passed, 'Incorrect runtime verdict')
        if passed:
            need(json.loads(read('active-battle-receipt.json'))['status'] == 'PASS', 'Offline receipt invalid')
            need(all(sha(read(n)) == SAVE for n in ('resume-auto.json','resume-manual.json')), 'Offline resumed save mismatch')
        t = timeline(read('final-logcat.txt').decode(), pid)
        need(t['surface_phase_relative_to_final_resume'] == ('before' if passed else 'after') and len(t['not_ready_to_draw_after_resume']) == (0 if passed else 1) and t['egl_stats_after_resume'] == (15 if passed else 2), 'Chronology changed')
        out = dict(label=label, build=build, archive_sha256=digest, pid=pid, historical_pass=passed, black_frames=0 if passed else frames, visible_frames=frames if passed else 0, pre_resume_frame_sha256=VISIBLE, resume_frame_sha256=VISIBLE if passed else BLACK, save_sha256=SAVE, timeline=t)
        if build == 'prior':
            out['failure_diagnostics'] = historical_diagnostics(z, pid)
        return out


def payload_delta(prior, combined):
    common = set(prior) & set(combined)
    changed = {name for name in common if prior[name] != combined[name]}
    added, removed = set(combined) - set(prior), set(prior) - set(combined)
    core = {'AndroidManifest.xml','resources.arsc','classes.dex','classes2.dex','classes3.dex','classes4.dex',
            'lib/x86_64/libc++_shared.so','lib/x86_64/libgodot_android.so','assets/scripts/ui/Main.gdc'}
    signatures = {'META-INF/ANDROIDD.RSA','META-INF/ANDROIDD.SF','META-INF/MANIFEST.MF'}
    need(core <= common and not core & changed, 'Android engine/core payload changed')
    need((len(common),len(common-changed),len(changed),len(added),len(removed)) == (1320,760,560,100,0), 'Unexpected payload inventory delta')
    need({n for n in changed if not n.startswith('assets/')} == signatures and all(n.startswith('assets/') for n in added), 'Unexpected non-asset delta')
    return dict(common_paths=len(common), unchanged_paths=len(common-changed), changed_paths=len(changed), added_paths=len(added), removed_paths=len(removed),
                identical_core_sha256={n:prior[n] for n in sorted(core)}, changed_non_asset_paths=sorted(signatures),
                native_engine_same=True, android_dex_same=True, main_bytecode_same=True,
                full_payload_equal=False, runtime_equivalence_proven=False)


def compare(prior_apk, combined_apk, prior_failure, normal, offline):
    pa, p, pp = binary(prior_apk, 'prior')
    ca, c, cp = binary(combined_apk, 'combined')
    return dict(schema=1, scope='two exact builds, three historical emulator trials; no new runtime', builds=[p,c], payload_delta=payload_delta(pp,cp), trials=[trial(prior_failure,'prior-failure',pa),trial(normal,'combined-normal',ca),trial(offline,'combined-offline',ca)], network_causality_proven=False, root_cause_proven=False, release_certified=False, physical_certified=False)


if __name__ == '__main__':
    if len(sys.argv) != 6:
        raise SystemExit('Usage: audit_surface_cross_build.py PRIOR_APK COMBINED_APK PRIOR_FAIL NORMAL OFFLINE')
    print(json.dumps(compare(*sys.argv[1:]), indent=2))
