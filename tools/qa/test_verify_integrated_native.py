#!/usr/bin/env python3
"""Synthetic verifier regressions; never native Godot evidence."""
import copy
import json
from pathlib import Path
import tempfile
import verify_integrated_native as v


def rejects(fn):
    try:
        fn()
    except (ValueError, KeyError, FileNotFoundError):
        return 1
    raise AssertionError('invalid fixture accepted')


def main():
    negative = 0
    for name in ('', '.', '..', '../x', 'a/../b', '/x', 'a//b', 'a/./b', 'a\\b', 'a\nb'):
        assert not v.safe(name), name
        negative += 1
    assert v.safe('isolated-pcm/wavs/engine.wav')
    d = 'a' * 64
    assert v.hashes(d + '  ./a\n', './') == {'a': d}
    for s in ('', 'x  ./a', d + '  a', d + '  ./../a', (d + '  ./a\n') * 2):
        negative += rejects(lambda: v.hashes(s, './'))
    names = ['test_sfx_%02d' % i for i in range(23)] + ['test_sfx_isolated_core'] + ['test_other_%02d' % i for i in range(17)] + ['test_display_preferences']
    workflow = '\n'.join("          native %s 'PASS sample' display" % n for n in names)
    specs = v.suite_specs(workflow)
    for s in (workflow + '\n' + workflow.splitlines()[0], '\n'.join(workflow.splitlines()[:-1]), workflow.replace('test_sfx_00', 'test_other_99')):
        negative += rejects(lambda: v.suite_specs(s))
    with tempfile.TemporaryDirectory() as d:
        root = Path(d)
        files = {n + '.log': 'Godot Engine v4.3.stable.official\nPASS sample\n' for n in names}
        files.update({n + '.log': 'Godot Engine v4.3.stable.official\n' for n in v.PREP})
        for n in ('bake', 'isolated-bake'):
            files[n + '.log'] += 'PASS SFX baked resources: 67 cues, 18 loops, 3352912 PCM bytes\n'
        files['atlas.log'] += 'PASS TARVOKA atlas\n'
        files['test_display_preferences.log'] += 'PASS persistent display preferences:\n'
        files['planned-suites.txt'] = files['executed-suites.txt'] = '\n'.join(sorted(names)) + '\n'
        files['suite-summary.txt'] = '\n'.join('PASS ' + n for n in names) + '\n'
        files['deferred-suites.txt'] = v.DEFERRED + '\n'
        files['all-required-suites.txt'] = '\n'.join(sorted(names + [v.DEFERRED])) + '\n'
        files['sfx-suite-inventory.txt'] = '\n'.join(sorted(n for n in names + [v.DEFERRED] if n.startswith('test_sfx_'))) + '\n'
        files['test_sfx_isolated_core.log'] += '\n'.join(v.CORE_MARKERS) + '\n'
        files['missing-suites.txt'] = ''
        for n, data in files.items():
            (root / n).write_text(data)
        v.validate_logs(root, specs)
        cases = [('test_sfx_00.log', 'ERROR: playback outside tree\n'), ('test_sfx_00.log', 'ObjectDB instances leaked\n'), ('test_sfx_00.log', 'Godot Engine v4.3.stable\nnot PASS sample\n'), ('test_sfx_00.log', 'Godot Engine v4.4\nPASS sample\n'), ('suite-summary.txt', files['suite-summary.txt'] + 'PASS fake\n'), ('executed-suites.txt', files['executed-suites.txt'].replace('test_sfx_00\n','')), ('missing-suites.txt', 'test_sfx_00\n'), ('atlas.log', 'Godot Engine v4.3.stable\n'), ('bake.log', files['bake.log'].replace('67 cues', '66 cues')), ('test_display_preferences.log', 'Godot Engine v4.3.stable\nPASS sample\n'), ('isolated-import.log', files['isolated-import.log']+'resources still in use\n')]
        cases += [('deferred-suites.txt', ''), ('deferred-suites.txt', 'test_sfx_00\n'), ('all-required-suites.txt', files['planned-suites.txt']), ('sfx-suite-inventory.txt', files['sfx-suite-inventory.txt'].replace(v.DEFERRED+'\n','')), ('test_sfx_isolated_core.log', files['test_sfx_isolated_core.log'].replace(v.CORE_MARKERS[1],'')), ('test_sfx_isolated_core.log', files['test_sfx_isolated_core.log'].replace(v.CORE_MARKERS[2],''))]
        for name, data in cases:
            (root / name).write_text(data)
            negative += rejects(lambda: v.validate_logs(root, specs))
            (root / name).write_text(files[name])
        (root / 'test_sfx_00.log').unlink()
        negative += rejects(lambda: v.validate_logs(root, specs))
        (root / 'test_sfx_00.log').write_text(files['test_sfx_00.log'])
        (root / 'test_extra.log').write_text('x')
        negative += rejects(lambda: v.validate_logs(root, specs))
    master = {'legacy': False, 'failures': 0, 'physical_audio_tested': False, 'layout': {'parent': 1, 'sfx': 2, 'ambience': 3, 'music': 4, 'ui': 5}, 'windows': []}
    for bus, cue in [('TarvokaSFX', 'engine_tracked'), ('TarvokaAmbience', 'rain')]:
        for level in (100, 50, 25, 0):
            master['windows'].append(dict(bus=bus, cue=cue, master=level, rate=44100, frames=52920, rms=level*.001, peak=level*.002))
    v.validate_master(master)
    changes = [lambda r:r.update(legacy=True), lambda r:r.update(failures=1), lambda r:r['layout'].update(parent=3), lambda r:r['layout'].update(ui=3), lambda r:r['windows'].pop(), lambda r:r['windows'][0].update(cue='wrong'), lambda r:r['windows'][1].update(rms=.1), lambda r:r['windows'][3].update(rms=.01,peak=.02), lambda r:r['windows'][0].update(rms=float('nan')), lambda r:r['windows'][0].update(peak=1.1), lambda r:r['windows'][0].update(frames=10), lambda r:r['windows'][0].update(rms=0)]
    for change in changes:
        row = copy.deepcopy(master)
        change(row)
        negative += rejects(lambda: v.validate_master(row))
    print('PASS synthetic path, checksum, 42-game-plus-one-composed suite log and 8-window master verifier:', negative, 'invalid fixtures rejected')


if __name__ == '__main__':
    main()
