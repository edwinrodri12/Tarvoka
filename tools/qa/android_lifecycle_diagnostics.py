#!/usr/bin/env python3
"""Summarize archived API-33 menu diagnostics; not a functional or FPS gate."""
import argparse
import hashlib
import json
import math
import re
import sys
import tempfile
from pathlib import Path, PurePosixPath
from zipfile import ZipFile, BadZipFile

PACKAGE = 'com.edwinrodri12.tarvoka.playableqa'
APK = 'TARVOKA-playable-emulator-qa.apk'
STAGES = ('launch', 'cycle-01/resume', 'cycle-02/resume', 'cycle-03/resume', 'relaunch')
NETWORK_STAGES = ('before-launch', 'launch', 'launch-after', 'relaunch', 'relaunch-after', 'final') + tuple(
    f'cycle-{i:02d}/{stage}' for i in range(1, 4)
    for stage in ('resume', 'resume-after', 'before-navigation', 'settings', 'return'))
BACK_NETWORK_STAGES = tuple('system-back/' + stage for stage in ('before-navigation', 'settings', 'return'))
NETWORK_SUFFIXES = ('-airplane.txt', '-wifi.txt', '-connectivity.txt')
MANIFEST_REQUIRED = {'project.godot', 'scenes/Main.tscn', 'scripts/ui/Main.gd', 'scripts/ui/TouchBoard.gd',
                     'scripts/ui/HomeMenu.gd', 'scripts/ui/SettingsHomeScreen.gd', 'scripts/core/SaveStore.gd'}


def require(ok, message):
    if not ok:
        raise ValueError(message)


def match(text, pattern):
    rows = re.findall(pattern, text, re.M)
    require(len(rows) == 1, 'Missing or ambiguous diagnostic field: ' + pattern)
    return rows[0]


def stream_sha256(stream):
    h = hashlib.sha256()
    for chunk in iter(lambda: stream.read(1024 * 1024), b''):
        h.update(chunk)
    return h.hexdigest()


def sha256(path):
    with Path(path).open('rb') as stream:
        return stream_sha256(stream)


def verify_sha(value):
    require(isinstance(value, str) and re.fullmatch(r'(?:sha256:)?[0-9a-f]{64}', value),
            'Invalid expected SHA-256')
    return value.removeprefix('sha256:')


def strict_receipt(text):
    """Reject ambiguous or nonfinite JSON before evaluating evidence."""
    def unique(pairs):
        result = {}
        for key, value in pairs:
            require(key not in result, 'Duplicate JSON receipt key: ' + key)
            result[key] = value
        return result

    def nonfinite(value):
        raise ValueError('Nonfinite JSON receipt value: ' + value)

    def finite_float(value):
        number = float(value)
        require(math.isfinite(number), 'Nonfinite JSON receipt value: ' + value)
        return number

    return json.loads(text, object_pairs_hook=unique, parse_constant=nonfinite, parse_float=finite_float)


def navigation_stages(has_back):
    stages = tuple(f'cycle-{i:02d}/{name}' for i in range(1, 4) for name in ('settings', 'return'))
    return stages + (('system-back/settings', 'system-back/return') if has_back else ())


def readiness(z, stage, pid, trace):
    name = stage.split('/')[-1]
    prefix = stage[:-len(name)]
    require(isinstance(trace, dict) and trace.get('stage') == name and
            trace.get('expected_pid') == pid and trace.get('status') == 'PASS' and
            trace.get('timeout_seconds') == 120 and trace.get('interval_seconds') == 5 and
            trace.get('required_consecutive') == 2, 'Invalid readiness receipt: ' + stage)
    rows = trace.get('samples')
    require(isinstance(rows, list) and 2 <= len(rows) <= 25, 'Invalid readiness samples')
    expected = set()
    elapsed, streak = 0, 0
    modern = any(isinstance(r, dict) and ('pid' in r or 'capture_sha256' in r) for r in rows)
    for i, row in enumerate(rows, 1):
        filename = f'{name}-attempt-{i:02d}.png'
        require(isinstance(row, dict) and type(row.get('attempt')) is int and row['attempt'] == i and
                row.get('file') == filename, 'Invalid readiness attempt identity: ' + stage)
        t = row.get('elapsed_seconds')
        require(type(t) in (int, float) and elapsed <= t <= 120 and math.isfinite(t),
                'Invalid readiness chronology: ' + stage)
        elapsed = t
        member = prefix + filename
        expected.add(member)
        capture = image_sha(z, member)
        if modern:
            require(row.get('pid') == pid and row.get('capture_sha256') == capture,
                    'Readiness capture PID or digest mismatch: ' + member)
        if row.get('status') == 'REJECT':
            require(isinstance(row.get('reason'), str) and bool(row['reason'].strip()) and
                    'evidence' not in row and 'consecutive' not in row,
                    'Invalid rejected attempt: ' + member)
            streak = 0
        else:
            streak += 1
            evidence = row.get('evidence')
            require(row.get('status') == 'READY' and type(row.get('consecutive')) is int and
                    row['consecutive'] == streak and 'reason' not in row and
                    isinstance(evidence, dict) and evidence.get('sha256') == capture and
                    evidence.get('width') == 2280 and evidence.get('height') == 1080,
                    'Invalid accepted attempt: ' + member)
            require(streak < 2 or i == len(rows), 'Trace continued after acceptance: ' + stage)
    require(streak == 2, 'Missing consecutive readiness: ' + stage)
    observed = {n for n in z.namelist() if n.startswith(prefix + name + '-attempt-') and n.endswith('.png')}
    require(observed == expected, 'Unexpected readiness capture inventory: ' + stage)
    require(image_sha(z, stage + '.png') == capture, 'Final readiness capture mismatch: ' + stage)
    return elapsed, len(rows), modern


def image_sha(z, name):
    entry = z.getinfo(name)
    require(0 < entry.file_size <= 32 * 1024 * 1024, 'Invalid capture size: ' + name)
    with z.open(entry) as stream:
        return stream_sha256(stream)


def source_manifest_info(z):
    """Check receipt syntax; exact source coverage belongs to the build auditor."""
    entry = z.getinfo('main-source.sha256')
    require(0 < entry.file_size <= 1024 * 1024, 'Invalid source manifest size')
    raw = z.read(entry)
    paths = set()
    for line in raw.decode('utf-8').splitlines():
        found = re.fullmatch(r'([0-9a-f]{64})  ([A-Za-z0-9_./-]+)', line)
        require(found is not None, 'Invalid source manifest entry')
        name = found.group(2)
        path = PurePosixPath(name)
        require(not path.is_absolute() and path.as_posix() == name and '..' not in path.parts and
                name != '.' and name not in paths, 'Unsafe or duplicate source manifest path: ' + name)
        paths.add(name)
    require(MANIFEST_REQUIRED <= paths, 'Missing core source manifest entries')
    return hashlib.sha256(raw).hexdigest(), len(paths)


def network_evidence(z, mode, read):
    """Classify only the archived boundaries, not continuous connectivity."""
    names = set(z.namelist())
    has_back = any(name.startswith('system-back/') for name in names)
    if has_back:
        require(read('system-back/return-method.txt') == 'KEYCODE_BACK', 'Invalid system Back method')
    stages = NETWORK_STAGES + (BACK_NETWORK_STAGES if has_back else ())
    expected = {stage + suffix for stage in stages for suffix in NETWORK_SUFFIXES}
    observed = {name for name in names if name.endswith(NETWORK_SUFFIXES)}
    require(observed == (expected if mode == 'offline' else set()), 'Unexpected network receipt inventory')
    if mode == 'offline':
        for stage in stages:
            require(read(stage + '-airplane.txt') == 'enabled', 'Airplane mode not enabled: ' + stage)
            require(read(stage + '-wifi.txt') == '0', 'Wi-Fi not disabled: ' + stage)
            active = [line.strip() for line in read(stage + '-connectivity.txt').splitlines()
                      if line.strip().startswith('Active default network:')]
            require(active == ['Active default network: none'], 'Default network not uniquely disconnected: ' + stage)
    return dict(offline_snapshots=len(stages) if mode == 'offline' else 0,
                system_back_trial=has_back,
                scope='Archived offline boundaries only' if mode == 'offline' else 'Normal mode; connectivity not measured')


def navigation_diagnostics(z, pid, has_back, read):
    """Replay transition receipts; actual visual identity belongs to the visual auditor."""
    stages = navigation_stages(has_back)
    names = set(z.namelist())
    observed = {name for name in names if name.endswith(('/settings-trace.json', '/return-trace.json'))}
    if not observed:
        # Earlier minimal diagnostic fixtures may contain readiness only.
        require(not any(re.fullmatch(r'.+/(?:settings|return)(?:-attempt-\d+)?\.png', n) for n in names),
                'Navigation captures without traces')
        return dict(coverage='absent', stages=[])
    require(observed == {stage+'-trace.json' for stage in stages}, 'Navigation trace inventory mismatch')
    report = []
    for stage in stages:
        name = stage.split('/')[-1]
        prefix = stage[:-len(name)]
        trace = strict_receipt(read(stage+'-trace.json'))
        require(isinstance(trace, dict) and trace.get('stage') == name and
                trace.get('status') == 'PASS' and trace.get('expected_pid') == pid,
                'Invalid navigation receipt: '+stage)
        rows = trace.get('samples')
        require(isinstance(rows, list) and 2 <= len(rows) <= 16, 'Invalid navigation samples: '+stage)
        modern = any(isinstance(r, dict) and ('pid' in r or 'capture_sha256' in r) for r in rows)
        elapsed, streak, first_match = 0, 0, None
        expected = set()
        for i, row in enumerate(rows, 1):
            filename = f'{name}-attempt-{i:02d}.png'
            require(isinstance(row, dict) and row.get('file') == filename,
                    'Invalid navigation attempt identity: '+stage)
            t = row.get('elapsed_seconds')
            require(type(t) in (int, float) and elapsed <= t <= 45 and math.isfinite(t),
                    'Invalid navigation chronology: '+stage)
            elapsed = t
            member = prefix+filename
            expected.add(member)
            capture = image_sha(z, member)
            if modern:
                require(row.get('pid') == pid and row.get('capture_sha256') == capture,
                        'Navigation capture PID or digest mismatch: '+member)
            if 'reason' in row:
                require(row.get('status') == 'REJECT' and isinstance(row['reason'], str) and
                        bool(row['reason'].strip()) and 'fraction' not in row and 'evidence' not in row,
                        'Invalid rejected navigation receipt: '+member)
                streak, first_match = 0, None
            else:
                fraction, evidence = row.get('fraction'), row.get('evidence')
                require(type(fraction) in (int, float) and 0 <= fraction <= 1 and math.isfinite(fraction) and
                        isinstance(evidence, dict) and evidence.get('sha256') == capture and
                        evidence.get('width') == 2280 and evidence.get('height') == 1080,
                        'Invalid navigation evidence: '+member)
                matches = fraction >= .20 if name == 'settings' else fraction <= .08
                require(row.get('status') == ('MATCH' if matches else 'REJECT'),
                        'Navigation status contradicts recorded fraction: '+member)
                if matches:
                    if streak == 0:
                        first_match = elapsed
                    streak += 1
                else:
                    streak, first_match = 0, None
            require(type(row.get('consecutive')) is int and row['consecutive'] == streak,
                    'Invalid navigation streak: '+member)
            require(streak < 2 or i == len(rows), 'Navigation trace continued after acceptance: '+stage)
        require(streak == 2, 'Missing consecutive navigation matches: '+stage)
        actual = {n for n in names if n.startswith(prefix+name+'-attempt-') and n.endswith('.png')}
        require(actual == expected, 'Navigation capture inventory mismatch: '+stage)
        require(image_sha(z, stage+'.png') == capture, 'Final navigation capture mismatch: '+stage)
        report.append(dict(stage=stage, pid=pid, attempts=len(rows), first_stable_match_seconds=first_match,
                           completion_seconds=elapsed, capture_pid_digests=modern))
    return dict(coverage='recorded_transition_receipts', stages=report)


def summarize(path, expected_sha256=None):
    with Path(path).open('rb') as source:
        actual = stream_sha256(source)
        if expected_sha256 is not None:
            require(actual == verify_sha(expected_sha256), 'Archive SHA-256 mismatch: ' + str(path))
        source.seek(0)
        result = summarize_zip(source, actual, expected_sha256 is not None)
        source.seek(0)
        require(stream_sha256(source) == actual, 'Archive changed during diagnostics')
        return result


def summarize_zip(source, actual_sha256, verified):
    with ZipFile(source) as z:
        names = z.namelist()
        require(len(names) == len(set(names)), 'Duplicate archive member')

        def read(name):
            entry = z.getinfo(name)
            require(entry.file_size <= 2 * 1024 * 1024, 'Oversized diagnostic: ' + name)
            return z.read(entry).decode('utf-8').strip()

        mode = read('network-mode.txt')
        checkout = read('source_commit.txt')
        apk = read('apk.sha256').split()
        require(mode in ('normal', 'offline') and read('requested-cycles.txt') == '3', 'Wrong lifecycle mode/cycles')
        require(re.fullmatch(r'[0-9a-f]{40}', checkout) and len(apk) == 2 and
                re.fullmatch(r'[0-9a-f]{64}', apk[0]) and apk[1] == APK, 'Invalid build provenance')
        source_manifest, source_count = source_manifest_info(z)
        network = network_evidence(z, mode, read)
        require('1' in read('device-qemu.txt').splitlines() and read('device-sdk.txt') == '33' and
                'x86_64' in read('device-abis.txt').split(','), 'Not the pinned QA emulator')
        rows = []
        for stage in STAGES:
            pid = read(stage + '-pid.txt')
            require(re.fullmatch(r'[1-9][0-9]*', pid), 'Invalid PID: ' + stage)
            mem, gfx = (read(stage + suffix) for suffix in ('-meminfo.txt', '-gfxinfo.txt'))
            for text, header in ((mem, 'MEMINFO in'), (gfx, 'Graphics info for')):
                identity = match(text, r'^\*\* ' + header + r' pid (\d+) \[([^\]]+)\] \*\*$')
                require(identity == (pid, PACKAGE), 'Wrong diagnostic process: ' + stage)
            pss, rss, swap = map(int, match(mem, r'^\s*TOTAL PSS:\s+(\d+)\s+TOTAL RSS:\s+(\d+)\s+TOTAL SWAP PSS:\s+(\d+)\s*$'))
            heap = list(map(int, match(mem, r'^\s*Native Heap\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)\s*$')))
            epoch = int(match(gfx, r'^Stats since: (\d+)ns$'))
            frames = int(match(gfx, r'^Total frames rendered: (\d+)$'))
            jank = int(match(gfx, r'^Janky frames: (\d+) \([\d.]+%\)$'))
            require(jank <= frames, 'Impossible jank count')
            trace = strict_receipt(read(stage + '-readiness.json'))
            elapsed, attempts, modern = readiness(z, stage, pid, trace)
            row = dict(stage=stage, pid=pid, readiness_seconds=elapsed, attempts=attempts,
                       capture_pid_digests=modern,
                       pss_kib=pss, rss_kib=rss, swap_pss_kib=swap, native_heap_alloc_kib=heap[6],
                       android_ui_epoch_ns=epoch, android_ui_frames=frames, android_ui_janky_frames=jank)
            if rows and rows[-1]['pid'] == pid and rows[-1]['android_ui_epoch_ns'] == epoch:
                prev = rows[-1]
                df, dj = frames-prev['android_ui_frames'], jank-prev['android_ui_janky_frames']
                require(0 <= dj <= df, 'Inconsistent cumulative Android UI counters')
                row['android_ui_interval'] = dict(frames=df, janky_frames=dj)
            rows.append(row)
        require(len({r['pid'] for r in rows[:4]}) == 1 and rows[4]['pid'] != rows[0]['pid'],
                'Lifecycle PID continuity mismatch')
        resumes = rows[1:4]
        navigation = navigation_diagnostics(z, rows[0]['pid'], network['system_back_trial'], read)
        return dict(mode=mode, checkout=checkout, apk_sha256=apk[0], archive_sha256=actual_sha256,
                    archive_sha256_verified=verified, source_manifest_sha256=source_manifest,
                    source_manifest_entries=source_count, network=network, stages=rows, navigation=navigation,
                    resume_pss_change_kib=resumes[-1]['pss_kib']-resumes[0]['pss_kib'],
                    resume_native_alloc_change_kib=resumes[-1]['native_heap_alloc_kib']-resumes[0]['native_heap_alloc_kib'],
                    resume_peak_swap_pss_kib=max(r['swap_pss_kib'] for r in resumes))


def compare(normal, offline, expected_sha256=None):
    if expected_sha256 is None:
        expected_sha256 = (None, None)
    require(isinstance(expected_sha256, (list, tuple)) and len(expected_sha256) == 2 and
            (all(v is not None for v in expected_sha256) or tuple(expected_sha256) == (None, None)),
            'Expected two archive digests')
    a, b = summarize(normal, expected_sha256[0]), summarize(offline, expected_sha256[1])
    require(a['mode'] == 'normal' and b['mode'] == 'offline', 'Expected normal then offline archives')
    require((a['checkout'], a['apk_sha256']) == (b['checkout'], b['apk_sha256']), 'Archives use different builds')
    require(a['source_manifest_sha256'] == b['source_manifest_sha256'], 'Archives use different source manifests')
    require(a['network']['system_back_trial'] == b['network']['system_back_trial'],
            'Different system Back trial protocols')
    require(a['navigation']['coverage'] == b['navigation']['coverage'], 'Different navigation receipt coverage')
    require([r['capture_pid_digests'] for r in a['stages']+a['navigation']['stages']] ==
            [r['capture_pid_digests'] for r in b['stages']+b['navigation']['stages']],
            'Different capture receipt protocols')
    return dict(schema=1, scope='Diagnostic only: emulator samples, Android ViewRoot counters, not Godot FPS or leak certification',
                normal=a, offline=b)


def verify_apk_archive(path, pair, expected_sha256=None):
    """Bind evidence receipts to actual APK bytes, without extraction."""
    require(pair['normal']['checkout'] == pair['offline']['checkout'] and
            pair['normal']['apk_sha256'] == pair['offline']['apk_sha256'] and
            pair['normal']['source_manifest_sha256'] == pair['offline']['source_manifest_sha256'],
            'Incompatible lifecycle pair')
    mode = pair['normal']
    with Path(path).open('rb') as source:
        archive_sha = stream_sha256(source)
        if expected_sha256 is not None:
            require(archive_sha == verify_sha(expected_sha256), 'APK archive SHA-256 mismatch')
        source.seek(0)
        with ZipFile(source) as z:
            names = z.namelist()
            require(len(names) == len(set(names)), 'Duplicate APK archive member')
            def text(name):
                entry = z.getinfo(name)
                require(0 < entry.file_size <= 1024 * 1024, 'Invalid APK receipt size: ' + name)
                return z.read(entry).decode('utf-8').strip()
            require(text('source_commit.txt') == mode['checkout'], 'APK archive checkout mismatch')
            require(text('apk.sha256').split() == [mode['apk_sha256'], APK], 'APK archive receipt mismatch')
            manifest, count = source_manifest_info(z)
            require(manifest == mode['source_manifest_sha256'] and count == mode['source_manifest_entries'],
                    'APK archive source manifest mismatch')
            entry = z.getinfo(APK)
            require(0 < entry.file_size <= 1024 * 1024 * 1024, 'Invalid APK size')
            with z.open(entry) as stream:
                actual = stream_sha256(stream)
            require(actual == mode['apk_sha256'], 'APK binary SHA-256 mismatch')
            size = entry.file_size
        source.seek(0)
        require(stream_sha256(source) == archive_sha, 'APK archive changed during diagnostics')
    return dict(archive_sha256=archive_sha, archive_sha256_verified=expected_sha256 is not None,
                apk_sha256=actual, apk_size_bytes=size, checkout=mode['checkout'],
                source_manifest_sha256=mode['source_manifest_sha256'], source_manifest_entries=count)


NATIVE_BUILD_RECEIPTS = {
    'opaque-navigation-headless.log': (
        'PASS isolated QA profile probe',
        'PASS home branding: imported HD texture identity, 64px fallback and missing-resource denial',
        'PASS opaque navigation visibility: eight full-screen menus suppress tactical layout, overlapping visibility and battle command routes preserved',
        'PASS command center layering: tactical controls behind command, battle state/process preserved',
        'PASS Android Back routing: one deferred navigation, cancel-only modals, unchanged battle and save bytes',
        'PASS official menus profile isolation: production slots confined to temporary player data',
        'PASS official brand home and save selection: fictional planet icon, functional routes, live scenario preview and safe slots',
    ),
    'battle-reference.log': (
        'PASS isolated QA profile probe',
        'PASS active battle reference: real controls, three legal turns, manual and automatic save parity',
    ),
    'pending-reference.log': (
        'PASS isolated QA profile probe',
        'PASS native Back legal order: single cancel, selection preserved, all save bytes unchanged',
        'PASS pending order reference: cancellation, two real moves, uncommitted cold reset and save parity',
    ),
    'export.log': ('Signed', 'export: end'),
    'import.log': (),
}


def verify_native_build_receipts(read, references):
    """Check exact archived host receipts, not independent execution or signing."""
    checked = {}
    for name, markers in NATIVE_BUILD_RECEIPTS.items():
        log = read(name).decode('utf-8')
        require(re.search(r'^Godot Engine v4\.3\.stable\.', log, re.M), 'Missing pinned Godot receipt: '+name)
        require(not re.search(r'SCRIPT ERROR:|Parse Error:|Assertion failed|Import failed|\bERROR:', log),
                'Native build error recorded: '+name)
        lines = log.splitlines()
        require(all(lines.count(marker) == 1 for marker in markers), 'Missing or duplicate native receipt: '+name)
        checked[name] = len(markers)
    badging = read('badging.txt').decode('utf-8')
    require(match(badging, r"^package: name='([^']+)' .*$") == PACKAGE, 'Unexpected QA package')
    require(match(badging, r"^native-code: (.+)$") == "'x86_64'", 'Unexpected badging ABI')
    require(match(badging, r"^targetSdkVersion:'(\d+)'$") == '34', 'Unexpected QA target SDK')
    battle, pending = (references[name] for name in ('battle-reference.json', 'pending-reference.json'))
    for ref in (battle, pending):
        require(type(ref.get('schema')) is int and ref['schema'] == 1 and
                ref.get('canvas') == [1520, 720] and ref.get('physical') == [2280, 1080],
                'Invalid native reference geometry/schema')
    require(isinstance(battle.get('after_first'), dict) and battle['after_first'] and
            battle['after_first'] == pending.get('baseline'), 'Native references disagree on first-turn state')
    return dict(coverage='archived_native_receipts', logs=checked, package=PACKAGE,
                target_sdk=34, abi='x86_64', shared_first_turn_state=True)


# These preview modules are statically preloaded by the shared UnitModels3D.
# A studio-only call path does NOT make its preload safe to remove from Android.
PROTECTED_INFANTRY_PRELOADS = ('UnitModels3D', 'InfantryFamilyV1',
    'MedicStudioSculptReview', 'MedicStudioKitReview', 'SniperStudioSculptReview',
    'SniperStudioKitReview', 'LogisticStudioPackReview')


def verify_export_remaps(binary):
    """Audit the pinned Godot 4.3 compiled export layout, without loading code."""
    entries = binary.infolist()
    require(len(entries) == len({e.filename for e in entries}), 'Duplicate APK member')
    assets = {}
    for entry in entries:
        if not entry.filename.startswith('assets/') or entry.is_dir():
            continue
        name = entry.filename.removeprefix('assets/')
        path = PurePosixPath(name)
        require(name and not path.is_absolute() and path.as_posix() == name and
                '..' not in path.parts and '\\' not in name and not any(ord(c) < 32 for c in name),
                'Unsafe exported resource path: '+name)
        assets[name] = entry
    targets = set()
    scripts, scenes = 0, 0
    for name, entry in sorted(assets.items()):
        if not name.endswith(('.gd.remap', '.tscn.remap')):
            continue
        require(0 < entry.file_size <= 4096, 'Invalid remap size: '+name)
        raw = binary.read(entry).decode('utf-8')
        found = re.fullmatch(r'\[remap\]\n\npath="res://([^"\r\n]+)"\n', raw)
        require(found is not None, 'Invalid remap contents: '+name)
        target = found[1]
        if name.endswith('.gd.remap'):
            require(target == name.removesuffix('.gd.remap')+'.gdc', 'Redirected compiled script: '+name)
            scripts += 1
        else:
            stem = PurePosixPath(name.removesuffix('.tscn.remap')).name
            require(re.fullmatch(r'\.godot/exported/[0-9]+/export-[0-9a-f]{32}-'+re.escape(stem)+r'\.scn', target),
                    'Invalid compiled scene target: '+name)
            scenes += 1
        require(target in assets and assets[target].file_size > 0, 'Missing or empty compiled target: '+target)
        require(target not in targets, 'Duplicate compiled target: '+target)
        targets.add(target)
    compiled = {n for n in assets if n.endswith(('.gdc', '.scn'))}
    require(targets == compiled, 'Orphan compiled resource')
    require('scenes/Main.tscn.remap' in assets and scripts > 0 and scenes > 0, 'Missing compiled Main or scripts')
    protected = ['scripts/ui/'+stem+'.gd.remap' for stem in PROTECTED_INFANTRY_PRELOADS]
    require(all(n in assets for n in protected), 'Missing shared infantry preload dependency')
    return dict(coverage='compiled_export_inventory', scripts=scripts, scenes=scenes,
                protected_preloads=len(protected),
                scope='Compiled targets and known static dependencies only; not runtime or unused-resource certification')


def verify_build_evidence(apk_archive, build_archive, apk_digest, build_digest, *,
                          expected_checkout=None, require_native_receipts=False, require_remaps=False):
    """Check the immutable build pair before any device trial; not a runtime pass."""
    with Path(apk_archive).open('rb') as a, Path(build_archive).open('rb') as b:
        for stream, expected in ((a, apk_digest), (b, build_digest)):
            require(stream_sha256(stream) == verify_sha(expected), 'Build archive SHA-256 mismatch')
            stream.seek(0)
        with ZipFile(a) as apk, ZipFile(b) as build:
            for archive in (apk, build):
                names = archive.namelist()
                require(len(names) == len(set(names)), 'Duplicate build archive member')
            def small(archive, name):
                entry = archive.getinfo(name)
                require(0 < entry.file_size <= 2 * 1024 * 1024, 'Invalid build receipt size: '+name)
                return archive.read(entry)
            source = small(apk, 'source_commit.txt')
            require(source == small(build, 'source_commit.txt') and re.fullmatch(rb'[0-9a-f]{40}\n?', source),
                    'Build checkout mismatch')
            if expected_checkout is not None:
                require(isinstance(expected_checkout, str) and re.fullmatch(r'[0-9a-f]{40}', expected_checkout) and
                        source.decode().strip() == expected_checkout, 'Unexpected independently supplied checkout')
            manifest, count = source_manifest_info(apk)
            require((manifest, count) == source_manifest_info(build), 'Build source manifest mismatch')
            checksum = small(apk, 'apk.sha256').decode().split()
            require(len(checksum) == 2 and checksum[1] == APK and re.fullmatch(r'[0-9a-f]{64}', checksum[0]),
                    'Invalid build APK receipt')
            require(small(build, 'apk.sha256').decode().split() == [checksum[0], 'build/'+APK], 'Build APK receipt mismatch')
            references, decoded_references = {}, {}
            for stem in ('battle-reference', 'pending-reference'):
                name = stem+'.json'
                raw = small(apk, name)
                digest = hashlib.sha256(raw).hexdigest()
                require(small(apk, stem+'.sha256').decode().split() == [digest, name], 'Reference digest mismatch: '+name)
                decoded = strict_receipt(raw.decode())
                require(isinstance(decoded, dict), 'Invalid reference JSON: '+name)
                decoded_references[name] = decoded
                references[name] = digest
            native = verify_native_build_receipts(lambda name: small(build, name), decoded_references) if require_native_receipts else dict(coverage='not_requested')
            entry = apk.getinfo(APK)
            require(0 < entry.file_size <= 1024 * 1024 * 1024, 'Invalid APK size')
            # Spooled storage avoids retaining a large APK in memory.
            with tempfile.SpooledTemporaryFile(max_size=8*1024*1024) as nested, apk.open(entry) as reader:
                digest = hashlib.sha256()
                for chunk in iter(lambda: reader.read(1024*1024), b''):
                    digest.update(chunk)
                    nested.write(chunk)
                require(digest.hexdigest() == checksum[0], 'Build APK binary SHA-256 mismatch')
                nested.seek(0)
                with ZipFile(nested) as binary:
                    names = binary.namelist()
                    require(len(names) == len(set(names)), 'Duplicate APK member')
                    require(names == small(build, 'entries.txt').decode().splitlines(), 'APK entry inventory mismatch')
                    require('AndroidManifest.xml' in names and 'assets/project.binary' in names and
                            'lib/x86_64/libgodot_android.so' in names, 'Missing required QA APK entries')
                    require(not any(n.startswith(('lib/arm64-v8a/', 'lib/armeabi-v7a/', 'lib/x86/')) for n in names),
                            'Unexpected QA APK ABI')
                    require(binary.testzip() is None, 'Corrupted APK member')
                    compiled = verify_export_remaps(binary) if require_remaps else dict(coverage='not_requested')
            require(apk.testzip() is None and build.testzip() is None, 'Corrupted build archive member')
        for stream, expected in ((a, apk_digest), (b, build_digest)):
            stream.seek(0)
            require(stream_sha256(stream) == verify_sha(expected), 'Build archive changed during audit')
    return dict(scope='Build artifact consistency only; no signing or runtime certification',
                checkout=source.decode().strip(), apk_sha256=checksum[0], apk_size_bytes=entry.file_size,
                source_manifest_sha256=manifest, source_manifest_entries=count, apk_entries=len(names),
                apk_archive_sha256=verify_sha(apk_digest), build_archive_sha256=verify_sha(build_digest),
                reference_sha256=references, checkout_verified=expected_checkout is not None, native_receipts=native,
                compiled_resources=compiled)


def navigation_delta(old, new):
    """Compare only complete matching navigation protocols; no causal inference."""
    a, b = old['navigation'], new['navigation']
    reasons = []
    if old['network']['system_back_trial'] != new['network']['system_back_trial']:
        reasons.append('different_system_back_protocol')
    if a['coverage'] != b['coverage']:
        reasons.append('different_navigation_coverage')
    elif a['coverage'] != 'recorded_transition_receipts':
        reasons.append('navigation_receipts_absent')
    if [r['stage'] for r in a['stages']] != [r['stage'] for r in b['stages']]:
        reasons.append('different_navigation_stage_inventory')
    elif a['coverage'] == b['coverage'] == 'recorded_transition_receipts' and (
            tuple(r['stage'] for r in a['stages']) != navigation_stages(old['network']['system_back_trial']) or
            tuple(r['stage'] for r in b['stages']) != navigation_stages(new['network']['system_back_trial'])):
        reasons.append('incomplete_navigation_stage_inventory')
    if [r['capture_pid_digests'] for r in a['stages']] != [r['capture_pid_digests'] for r in b['stages']]:
        reasons.append('different_navigation_capture_protocol')
    if not a['stages'] or not b['stages']:
        if not reasons:
            reasons.append('navigation_receipts_absent')
    return dict(reference_coverage=a['coverage'], candidate_coverage=b['coverage'],
                comparable_protocol=not reasons, exclusions=reasons,
                stages=[] if reasons else [dict(stage=x['stage'],
                    attempts=y['attempts']-x['attempts'],
                    first_stable_match_seconds=round(y['first_stable_match_seconds']-x['first_stable_match_seconds'], 3),
                    completion_seconds=round(y['completion_seconds']-x['completion_seconds'], 3))
                    for x, y in zip(a['stages'], b['stages'])])


def compare_revisions(reference, candidate):
    """Signed diagnostic differences; never infer causality across runners."""
    metrics = ('readiness_seconds', 'attempts', 'pss_kib', 'rss_kib',
               'swap_pss_kib', 'native_heap_alloc_kib')
    result = {}
    for mode in ('normal', 'offline'):
        old, new = reference[mode], candidate[mode]
        require([r['stage'] for r in old['stages']] == list(STAGES) and
                [r['stage'] for r in new['stages']] == list(STAGES), 'Different stage inventory')
        result[mode] = dict(reference_checkout=old['checkout'], candidate_checkout=new['checkout'],
                            reference_apk_sha256=old['apk_sha256'], candidate_apk_sha256=new['apk_sha256'],
                            reference_archive_sha256=old['archive_sha256'],
                            reference_archive_sha256_verified=old['archive_sha256_verified'],
                            candidate_archive_sha256=new['archive_sha256'],
                            candidate_archive_sha256_verified=new['archive_sha256_verified'],
                            reference_system_back_trial=old['network']['system_back_trial'],
                            candidate_system_back_trial=new['network']['system_back_trial'],
                            same_system_back_protocol=old['network']['system_back_trial']==new['network']['system_back_trial'],
                            same_readiness_capture_protocol=[r['capture_pid_digests'] for r in old['stages']]==[r['capture_pid_digests'] for r in new['stages']],
                            navigation=navigation_delta(old, new),
                            stages=[dict(stage=a['stage'], **{m: round(b[m]-a[m], 3) for m in metrics})
                                    for a, b in zip(old['stages'], new['stages'])],
                            resume_native_alloc_change_delta_kib=(new['resume_native_alloc_change_kib']-
                                                                   old['resume_native_alloc_change_kib']))
    return dict(scope='Candidate minus reference; separate emulator runs; no causal or pass/fail inference',
                **result)


def main():
    if len(sys.argv) > 1 and sys.argv[1] == 'build':
        parser = argparse.ArgumentParser(description='Verify the two immutable build archives before device trials')
        parser.add_argument('apk_archive', type=Path)
        parser.add_argument('build_archive', type=Path)
        parser.add_argument('--sha256', nargs=2, required=True, metavar=('APK_ZIP_SHA', 'BUILD_ZIP_SHA'))
        parser.add_argument('--checkout', help='Independently obtained exact merge checkout SHA')
        parser.add_argument('--require-native-receipts', action='store_true')
        parser.add_argument('--require-remaps', action='store_true', help='Verify Godot 4.3 compiled resources and protected preloads')
        args = parser.parse_args(sys.argv[2:])
        try:
            print(json.dumps(verify_build_evidence(args.apk_archive, args.build_archive, *args.sha256,
                expected_checkout=args.checkout, require_native_receipts=args.require_native_receipts,
                require_remaps=args.require_remaps), indent=2))
        except (ValueError, OSError, KeyError, TypeError, BadZipFile, RuntimeError) as error:
            parser.exit(1, f'Build evidence failed: {error}\n')
        return
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('normal', type=Path)
    parser.add_argument('offline', type=Path)
    parser.add_argument('--reference', nargs=2, type=Path, metavar=('NORMAL_ZIP', 'OFFLINE_ZIP'))
    parser.add_argument('--sha256', nargs=2, metavar=('NORMAL_SHA', 'OFFLINE_SHA'))
    parser.add_argument('--reference-sha256', nargs=2, metavar=('NORMAL_SHA', 'OFFLINE_SHA'))
    parser.add_argument('--apk-archive', type=Path)
    parser.add_argument('--apk-archive-sha256')
    parser.add_argument('--reference-apk-archive', type=Path)
    parser.add_argument('--reference-apk-archive-sha256')
    args = parser.parse_args()
    if args.apk_archive_sha256 and not args.apk_archive:
        parser.error('--apk-archive-sha256 requires --apk-archive')
    if args.reference_apk_archive_sha256 and not args.reference_apk_archive:
        parser.error('--reference-apk-archive-sha256 requires --reference-apk-archive')
    if args.reference_apk_archive and not args.reference:
        parser.error('--reference-apk-archive requires --reference')
    if args.reference_sha256 and not args.reference:
        parser.error('--reference-sha256 requires --reference')
    try:
        candidate = compare(args.normal, args.offline, args.sha256)
        if args.apk_archive:
            candidate['apk_binary'] = verify_apk_archive(args.apk_archive, candidate, args.apk_archive_sha256)
        if args.reference:
            reference = compare(*args.reference, expected_sha256=args.reference_sha256)
            candidate['revision_delta'] = compare_revisions(reference, candidate)
            if args.reference_apk_archive:
                candidate['reference_apk_binary'] = verify_apk_archive(args.reference_apk_archive, reference,
                                                                       args.reference_apk_archive_sha256)
        print(json.dumps(candidate, indent=2, allow_nan=False))
    except (ValueError, OSError, KeyError, TypeError, BadZipFile) as error:
        parser.exit(1, f'Lifecycle diagnostics failed: {error}\n')


if __name__ == '__main__':
    main()
