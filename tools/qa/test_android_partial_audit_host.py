"""Synthetic archive-gate orchestration; no device or gameplay test."""
import os, tempfile, subprocess, json, hashlib, pathlib, sys, shlex
script=pathlib.Path(__file__).with_name('android_partial_audit.sh')

def run(case, envchanges=None, breakfile=None, expected_fail=None, expected_cases=None, stale=False):
 with tempfile.TemporaryDirectory() as tmp:
  root=pathlib.Path(tmp);bin=root/'bin';bin.mkdir(); (bin/'git').write_text('#!/bin/sh\nprintf "fixture-sha\\n"\n');(bin/'git').chmod(0o755)
  (bin/'python').write_text('''#!/bin/bash
if [[ "$1" == '-m' && "$2" == 'pip' ]]; then exit 0; fi
if [[ "$1" == 'tools/qa/audit_android_active_battle.py' ]]; then
  if [[ "$4" == archive/active-normal && "$FAIL_NORMAL" == '1' ]]; then echo bad >&2; exit 1; fi
  if [[ "$4" == archive/active-offline && "$BAD_JSON" == '1' ]]; then echo 'not-json'; exit 0; fi
  if [[ "$4" == archive/active-offline && "$NON_PASS" == '1' ]]; then echo '{"status":"FAIL"}'; exit 0; fi
  if [[ ! -f "$4/available" ]]; then exit 1; fi
  echo '{"status":"PASS"}'; exit 0
fi
if [[ "$1" == 'tools/qa/audit_android_pending_order.py' ]]; then echo '{"status":"PASS"}'; exit 0; fi
exec '''+shlex.quote(sys.executable)+''' "$@"
''');(bin/'python').chmod(0o755)
  apk=root/'archive/apk';apk.mkdir(parents=True);(apk/'TARVOKA-playable-emulator-qa.apk').write_bytes(b'fixture');(apk/'pending-reference.json').write_bytes(b'{}');(apk/'pending-reference.sha256').write_text(hashlib.sha256(b'{}').hexdigest()+'  pending-reference.json\n')
  for n in ('source_commit.txt','main-source.sha256','apk.sha256'):(apk/n).write_text('fixture')
  for scope in ('pending','pending-back'):
   d=root/'archive'/scope;d.mkdir();(d/'android').mkdir()
   for n in ('source_commit.txt','main-source.sha256','apk.sha256','pending-reference.sha256','pending-reference.json'):(d/n).write_bytes((apk/n).read_bytes())
  for scope in ('active-normal','active-offline'):
   d=root/'archive'/scope;d.mkdir();(d/'available').touch()
  d=root/'archive/menu-audit';d.mkdir();(d/'replay.json').write_text(json.dumps(dict(status='PASS',checkout='fixture-sha',apk_sha256=hashlib.sha256(b'fixture').hexdigest())))
  for mode in ('normal','offline'):
   for k in ('identity','hud-clear','taps'):(d/f'{mode}-menu-{k}.json').write_text('{"status":"PASS"}')
  if breakfile:(root/breakfile).unlink()
  env=os.environ|{'PATH':str(bin)+':'+os.environ['PATH'],'BUILD_RESULT':'success','MENU_RESULT':'success','ACTIVE_RESULT':'success','PENDING_RESULT':'success','FAIL_NORMAL':'0','BAD_JSON':'0','NON_PASS':'0'}|(envchanges or {})
  if stale:
   (root/'evidence').mkdir();(root/'evidence/active-battle-normal.json').write_text('{"status":"PASS"}')
  p=subprocess.run(['bash',str(script)],cwd=root,env=env,capture_output=True,text=True,timeout=30)
  if stale:
   assert p.returncode!=0 and not (root/'evidence/audit-status.json').exists(),(case,p.stdout,p.stderr)
   print(case,'PASS');return
  report=json.loads((root/'evidence/audit-status.json').read_text())
  expected_cases=set(expected_cases or []); actual={k for k,v in report['archive_audits'].items() if v=='FAIL'}
  assert actual==expected_cases,(case,actual,p.stdout,p.stderr)
  assert (p.returncode!=0)==bool(expected_fail),(case,p.returncode,report)
  assert report['status']==('FAIL' if expected_fail else 'PASS'),(case,report)
  if env.get('BAD_JSON')=='1' or env.get('NON_PASS')=='1':
   log=(root/'evidence/active-battle-offline.log').read_text()
   assert 'JSONDecodeError' in log or 'Audit did not emit a PASS report' in log,(case,log)
  print(case,'PASS')
CASES = [
    lambda: run('all pass'),
    lambda: run('normal failure isolates other reports',{'FAIL_NORMAL':'1','ACTIVE_RESULT':'failure'},expected_fail=True,expected_cases=['active-battle-normal']),
    lambda: run('cancelled job never green',{'ACTIVE_RESULT':'cancelled'},expected_fail=True),
    lambda: run('missing menu handoff',{'MENU_RESULT':'skipped'},'archive/menu-audit/replay.json',True,['menu-handoff']),
    lambda: run('missing offline archive',{},'archive/active-offline/available',True,['active-battle-offline']),
    lambda: run('wrong pending reference',{},'archive/pending-back/pending-reference.json',True,['pending-native-back']),
    lambda: run('malformed output',{'BAD_JSON':'1'},expected_fail=True,expected_cases=['active-battle-offline']),
    lambda: run('non-PASS receipt',{'NON_PASS':'1'},expected_fail=True,expected_cases=['active-battle-offline']),
    lambda: run('upstream pending failure even with valid receipts',{'PENDING_RESULT':'failure'},expected_fail=True),
    lambda: run('stale evidence refused',stale=True),

]

if __name__ == "__main__":
    selected = [int(v) for v in sys.argv[1:]] or range(len(CASES))
    for i in selected:
        CASES[i]()
