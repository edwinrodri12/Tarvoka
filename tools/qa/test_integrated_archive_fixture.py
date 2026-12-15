#!/usr/bin/env python3
"""Synthetic end-to-end ZIP/Git/metadata wiring. Stub auditors, not Godot evidence."""
import copy
import json
from pathlib import Path
import subprocess
import tempfile
import warnings
import zipfile
import verify_integrated_native as v


def git(root, *args):
    return subprocess.check_output(['git', '-C', str(root), *args], stderr=subprocess.DEVNULL).decode().strip()


def main():
    with tempfile.TemporaryDirectory() as d:
        root = Path(d)
        candidate = root / 'candidate'
        candidate.mkdir()
        git(candidate, 'init', '-q')
        git(candidate, 'config', 'user.name', 'Fixture')
        git(candidate, 'config', 'user.email', 'fixture@example.invalid')
        files = {
            'project.godot': 'fixture only\n',
            'docs/sfx_pcm_v32_reference.json': '{}\n',
            'tools/audit_sfx_baked_pcm.py': "import sys\nfrom pathlib import Path\nPath(sys.argv[sys.argv.index('--output')+1]).write_text('fixture pcm\\n')\n",
            'tools/audit_sfx_mix_headroom.py': "import sys\nfrom pathlib import Path\n(Path(sys.argv[1])/'headroom-independent.json').write_text('fixture headroom\\n')\n",
        }
        for n, data in files.items():
            p = candidate / n
            p.parent.mkdir(parents=True, exist_ok=True)
            p.write_text(data)
        git(candidate, 'add', '.')
        git(candidate, 'commit', '-qm', 'source')
        v.SOURCE = git(candidate, 'rev-parse', 'HEAD')
        v.TREE = git(candidate, 'rev-parse', 'HEAD^{tree}')
        names = ['test_sfx_%02d' % i for i in range(23)] + ['test_sfx_isolated_core'] + ['test_other_%02d' % i for i in range(17)] + ['test_display_preferences']
        workflow = '\n'.join("          native %s 'PASS sample' display" % n for n in names)
        for n, data in [(v.WORKFLOW, workflow), (v.LAUNCH, json.dumps(dict(schema=1,status='ready',source_commit=v.SOURCE,source_tree=v.TREE)))]:
            p = candidate / n
            p.parent.mkdir(parents=True, exist_ok=True)
            p.write_text(data)
        git(candidate, 'add', '.')
        git(candidate, 'commit', '-qm', 'control')
        control = git(candidate, 'rev-parse', 'HEAD')
        v.CONTROL_BLOB = git(candidate, 'rev-parse', control + ':' + v.WORKFLOW)
        git(candidate, 'checkout', '-q', '--detach', v.SOURCE)
        ev = {n + '.log': 'Godot Engine v4.3.stable\nPASS sample\n' for n in names}
        ev.update({n + '.log': 'Godot Engine v4.3.stable\n' for n in v.PREP})
        for n in ('bake', 'isolated-bake'):
            ev[n + '.log'] += 'PASS SFX baked resources: 67 cues, 18 loops, 3352912 PCM bytes\n'
        ev['atlas.log'] += 'PASS TARVOKA atlas\n'
        ev['test_display_preferences.log'] += 'PASS persistent display preferences:\n'
        ev['planned-suites.txt'] = ev['executed-suites.txt'] = '\n'.join(sorted(names)) + '\n'
        ev['suite-summary.txt'] = '\n'.join('PASS ' + n for n in names) + '\n'
        ev['deferred-suites.txt'] = v.DEFERRED + '\n'
        ev['all-required-suites.txt'] = '\n'.join(sorted(names + [v.DEFERRED])) + '\n'
        ev['sfx-suite-inventory.txt'] = '\n'.join(sorted(n for n in names + [v.DEFERRED] if n.startswith('test_sfx_'))) + '\n'
        ev['test_sfx_isolated_core.log'] += '\n'.join(v.CORE_MARKERS) + '\n'
        ev['missing-suites.txt'] = ''
        ev['source-commit.txt'] = v.SOURCE + '\n'
        ev['source-tree.txt'] = v.TREE + '\n'
        ev['source.sha256'] = ''.join(v.file_sha(candidate / n) + '  ' + n + '\n' for n in sorted(files))
        master = {'legacy': False, 'failures': 0, 'physical_audio_tested': False, 'layout': {'parent': 1, 'sfx': 2, 'ambience': 3, 'music': 4, 'ui': 5}, 'windows': []}
        for bus, cue in [('TarvokaSFX', 'engine_tracked'), ('TarvokaAmbience', 'rain')]:
            for level in (100, 50, 25, 0):
                master['windows'].append(dict(bus=bus,cue=cue,master=level,rate=44100,frames=52920,rms=level*.001,peak=level*.002))
        ev['master-gain.json'] = json.dumps(master)
        ev['isolated-receipts/pcm-identity.json'] = ev['isolated-pcm/replayed-pcm-identity.json'] = 'fixture pcm\n'
        ev['isolated-receipts/headroom-independent.json'] = 'fixture headroom\n'
        archive = root / 'evidence.zip'
        run = dict(id=123,head_sha=control,head_branch=v.BRANCH,path=v.WORKFLOW,event='push',status='completed',conclusion='success')
        artifact = dict(id=456,name=v.ARTIFACT,expired=False,workflow_run=dict(id=123,head_sha=control,head_branch=v.BRANCH))
        def pack(rows, prefix='evidence/', manifest=None, extra=None):
            index = manifest if manifest is not None else ''.join(v.sha(data.encode())+'  ./'+name+'\n' for name,data in sorted(rows.items()))
            with zipfile.ZipFile(archive,'w',compression=zipfile.ZIP_DEFLATED) as z:
                for name,data in rows.items():
                    z.writestr(prefix+name,data)
                z.writestr(prefix+'evidence.sha256',index)
                if extra:
                    z.writestr(*extra)
            artifact.update(size_in_bytes=archive.stat().st_size,digest='sha256:'+v.file_sha(archive))
        def verify(r=None,a=None):
            return v.verify(candidate,archive,run if r is None else r,artifact if a is None else a,control)
        def reject(fn):
            try: fn()
            except (ValueError,KeyError,FileNotFoundError): return 1
            raise AssertionError('invalid fixture accepted')
        positives = 0
        negative = 0
        for prefix in ('evidence/', ''):
            pack(ev,prefix)
            result=verify()
            assert result['native_suites']==42 and result['total_required_suites']==43 and result['deferred_composed_suites']==[v.DEFERRED] and result['composed_host_approved'] is False
            positives+=1
        pack(ev)
        for k,val in [('status','queued'),('conclusion','failure'),('head_sha','0'*40),('head_branch','main'),('event','workflow_dispatch'),('path','elsewhere')]:
            bad=dict(run,**{k:val});negative+=reject(lambda:verify(r=bad))
        for k,val in [('expired',True),('digest','sha256:'+'0'*64),('size_in_bytes',0),('name','wrong'),('workflow_run',{})]:
            bad=dict(artifact,**{k:val});negative+=reject(lambda:verify(a=bad))
        for name,data in [('source-commit.txt','wrong'),('source-tree.txt','wrong'),('source.sha256',ev['source.sha256'].replace('project.godot','missing.godot')),('isolated-pcm/replayed-pcm-identity.json','changed'),('isolated-receipts/headroom-independent.json','changed')]:
            bad=dict(ev,**{name:data});pack(bad);negative+=reject(verify)
        for name,data in [('deferred-suites.txt',''),('all-required-suites.txt',ev['planned-suites.txt']),('test_sfx_isolated_core.log',ev['test_sfx_isolated_core.log'].replace(v.CORE_MARKERS[0],'')), ('test_sfx_isolated_core.log',ev['test_sfx_isolated_core.log'].replace(v.CORE_MARKERS[2],''))]:
            bad=dict(ev,**{name:data});pack(bad);negative+=reject(verify)
        pack(ev,manifest='0'*64+'  ./source-commit.txt\n');negative+=reject(verify)
        pack(ev,extra=('../unsafe','x'));negative+=reject(verify)
        pack(ev,extra=('evidence.sha256','x'));negative+=reject(verify)
        with warnings.catch_warnings():
            warnings.simplefilter('ignore',UserWarning)
            pack(ev,extra=('evidence/source-commit.txt','duplicate'))
        negative+=reject(verify)
        symlink=zipfile.ZipInfo('evil-link');symlink.create_system=3;symlink.external_attr=0o120777<<16
        pack(ev,extra=(symlink,'/tmp'));negative+=reject(verify)
        pack(ev)
        (candidate/'project.godot').write_text('modified')
        negative+=reject(verify)
        print('PASS synthetic full archive/Git/metadata pipeline:',positives,'positive;',negative,'negative; stub auditors only')


if __name__ == '__main__':
    main()
