#!/usr/bin/env python3
"""Preview only the three shared safe-UI/audio files; never modify checkout.

This is not a complete game merge. Other overlapping WebGL paths are excluded.
"""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import tempfile
import unittest

BASE = '8c29590e41847a8343547256dad73e0f7d129ae4'
MAIN = '66acf4a7a2bd46bf085473af66abae6e07bab840'
SAFE = '571731d9b510ff972616cd3faa3f224f6c58d314'
AUDIO = 'b30e03c0fb6d9a85ef1bc30c33ca6fc166f22743'
SHARED = {
    'scripts/ui/SettingsHomeScreen.gd',
    'tests/test_official_brand_menus.gd',
    'scripts/ui/Battle3DMapView.gd',
}


def require(ok, message):
    if not ok:
        raise ValueError(message)


def git(root, *args):
    return subprocess.check_output(['git', '-C', str(root), *args])


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def blob(raw):
    return hashlib.sha1(b'blob '+str(len(raw)).encode()+b'\0'+raw).hexdigest()


def merge(left, base, right):
    with tempfile.TemporaryDirectory() as temp:
        paths = [Path(temp)/name for name in ('left','base','right')]
        for path, raw in zip(paths, (left, base, right)):
            path.write_bytes(raw)
        result = subprocess.run(['git','merge-file','--diff3','-p', *map(str,paths)],
                                capture_output=True, check=False)
        require(result.returncode == 0, 'Git merge-file did not resolve cleanly: '+str(result.returncode))
        return result.stdout


def reconcile(base, main, safe, audio):
    main_audio = merge(main, base, audio)
    staged = merge(main_audio, main, safe)
    direct = merge(safe, base, audio)
    reverse = merge(audio, base, safe)
    require(staged == direct == reverse, 'Merge order changes output; manual reconciliation required')
    return main_audio, staged


def paths(root, base, head):
    return set(filter(None,git(root,'diff','--name-only','-z',base,head).decode().split('\0')))


def preview(root, out):
    root, out = Path(root).resolve(), Path(out).resolve()
    require(not out.is_relative_to(root), 'Evidence must be outside the source checkout')
    require(git(root,'merge-base',MAIN,AUDIO).decode().strip()==BASE, 'Unexpected audio/main merge base')
    require(git(root,'merge-base',MAIN,SAFE).decode().strip()==MAIN, 'Safe UI is not based on exact main')
    require(git(root,'merge-base',SAFE,AUDIO).decode().strip()==BASE, 'Unexpected direct merge base')
    safe_delta = paths(root, MAIN, SAFE)
    audio_delta = paths(root, BASE, AUDIO)
    require(safe_delta & audio_delta == SHARED and len(safe_delta)==37, 'Unexpected safe UI overlap inventory')
    rows = []
    for path in sorted(SHARED):
        source = {k:git(root,'show',ref+':'+path) for k,ref in [('base',BASE),('main',MAIN),('safe',SAFE),('audio',AUDIO)]}
        main_audio, final = reconcile(**source)
        for name, raw in source.items():
            ref = {'base':BASE,'main':MAIN,'safe':SAFE,'audio':AUDIO}[name]
            require(blob(raw)==git(root,'rev-parse',ref+':'+path).decode().strip(), 'Git blob mismatch')
        target = out/'preview'/path
        target.parent.mkdir(parents=True,exist_ok=True)
        target.write_bytes(final)
        rows.append({'path':path,'source_blobs':{k:blob(v) for k,v in source.items()},
                     'main_audio_blob':blob(main_audio),'preview_blob':blob(final),'preview_sha256':sha(final)})
    report = {'status':'PASS','base':BASE,'main':MAIN,'safe':SAFE,'audio':AUDIO,
              'safe_delta_paths':len(safe_delta),'rows':rows,'other_shared_paths':sorted((paths(root,BASE,SAFE)&audio_delta)-SHARED),
              'full_merge_verified':False,'runtime_verified':False,'production_approved':False}
    (out/'report.json').write_text(json.dumps(report,indent=2)+'\n')
    return report


class Tests(unittest.TestCase):
    def test_disjoint(self):
        base=b'a\nb\nc\nd\ne\nf\ng\nh\ni\n'
        main=base.replace(b'a\n',b'alpha\n')
        safe=main.replace(b'e\n',b'epsilon\n')
        audio=base.replace(b'i\n',b'iota\n')
        m,s=reconcile(base,main,safe,audio)
        self.assertEqual(m,main.replace(b'i\n',b'iota\n'))
        self.assertEqual(s,safe.replace(b'i\n',b'iota\n'))

    def test_conflict(self):
        with self.assertRaisesRegex(ValueError,'did not resolve cleanly'):
            reconcile(b'a\nb\nc\n',b'a\nb\nc\n',b'a\nleft\nc\n',b'a\nright\nc\n')

    def test_blob(self):
        self.assertEqual(blob(b'hello\n'),'ce013625030ba8dba906f756967f9e9ca394464a')


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--repo',default='.')
    parser.add_argument('--out')
    parser.add_argument('--self-test',action='store_true')
    args=parser.parse_args()
    if args.self_test:
        return 0 if unittest.TextTestRunner(verbosity=2).run(unittest.defaultTestLoader.loadTestsFromTestCase(Tests)).wasSuccessful() else 1
    if not args.out:
        parser.error('--out is required')
    print(json.dumps(preview(args.repo,args.out),indent=2))
    return 0


if __name__=='__main__':
    raise SystemExit(main())
