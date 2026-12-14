#!/usr/bin/env python3
"""Host-only tests for the one-shell emulator wrapper using two pinned APKs.

The adb and gameplay harness are deliberate doubles. No Android runtime claim.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import tempfile
import zipfile

PINS = {
    'tactical': '6b4f662ad091333dbf1bb5bc327c9eac2adfcc7da6134188e1ba66e4c4a473d6',
    'menu': 'e60643d9365753537f35715f44d72a62dd3b3f5a19575bb19e733c81ea43f875',
}
WRAPPER = 'a26f113f1070009d2d194ce208178740d6490b2a'


def need(condition, message):
    if not condition:
        raise AssertionError(message)


def test(script, archives):
    raw = script.read_bytes()
    need(hashlib.sha1(b'blob '+str(len(raw)).encode()+b'\0'+raw).hexdigest()==WRAPPER, 'Wrong wrapper')
    subprocess.run(['bash','-n',str(script)],check=True)
    with tempfile.TemporaryDirectory(prefix='tarvoka runtime test ') as temp:
        root=Path(temp); binary=root/'bin';binary.mkdir();h=root/'harness with spaces';h.mkdir()
        (h/'android_pending_order_trial.py').write_text('import sys,json\nfrom pathlib import Path\np=Path(sys.argv[3]);p.mkdir();(p/"invocation.json").write_text(json.dumps(sys.argv[1:]))\n')
        adb=binary/'adb';adb.write_text('''#!/usr/bin/env bash
set -eu
case "$*" in
 'shell getprop ro.build.version.sdk') printf '%s\\r\\n' "${SDK:-36}"; exit "${ADB_EXIT:-0}";;
 'shell settings get secure navigation_mode') printf '%s\\r\\n' "${NAV:-2}";;
 'shell getprop ro.product.cpu.abilist') printf '%s\\r\\n' "${ABI:-x86_64,x86}";;
 'shell getconf PAGE_SIZE') printf '%s\\r\\n' "${PAGE:-4096}";;
 *) exit 99;;
esac
''');adb.chmod(0o755)
        env=dict(os.environ,PATH=str(binary)+':'+os.environ['PATH'])
        for name in ('SDK','NAV','ABI','PAGE','ADB_EXIT'):
            env.pop(name,None)
        payloads={}
        for scope,archive in archives.items():
            need(hashlib.sha256(archive.read_bytes()).hexdigest()==PINS[scope],'Wrong archive: '+scope)
            p=root/(scope+' payload');p.mkdir();payloads[scope]=p
            with zipfile.ZipFile(archive) as z:
                need(len(z.namelist())==len(set(z.namelist()))==7 and z.testzip() is None,'ZIP inventory or CRC')
                for name in ('TARVOKA-playable-emulator-qa.apk','pending-reference.json'):
                    (p/name).write_bytes(z.read(name))
        def invoke(name,scope,p,extras=None,expected=True,prior=False):
            d=root/name;d.mkdir()
            if prior:(d/'android').mkdir()
            result=subprocess.run(['bash',str(script),str(d),str(p),str(h),scope],env={**env,**(extras or {})},capture_output=True,text=True,timeout=15)
            receipt=d/'android/invocation.json'
            if expected:
                need(result.returncode==0,(name,result.stdout,result.stderr))
                expected_args=[str(p/'TARVOKA-playable-emulator-qa.apk'),str(p/'pending-reference.json'),str(d/'android'),'--cancel-with-edge','--expected-sdk','36','--safe-layout-proof']+(['--safe-menu-proof'] if scope=='menu' else [])
                need(json.loads(receipt.read_text())==expected_args,'Wrong arguments: '+name)
                for filename,value in [('sdk','36'),('navigation-mode','2'),('abi','x86_64,x86'),('page-size','4096')]:
                    need((d/'device'/f'{filename}.txt').read_text()==value+'\n','Wrong device evidence: '+filename)
            else:
                need(result.returncode!=0 and not receipt.exists(),'Invalid invocation reached harness: '+name)
            print('PASS',name,'rc',result.returncode)
        for scope,p in payloads.items():invoke(scope,scope,p)
        p=payloads['tactical']
        for name,extra in [('wrong SDK',{'SDK':'35'}),('wrong nav',{'NAV':'0'}),('wrong ABI',{'ABI':'arm64-v8a'}),('wrong page',{'PAGE':'16384'}),('adb fails but prints 36',{'ADB_EXIT':'1'})]:
            invoke(name,'tactical',p,extra,False)
        invoke('invalid scope','unknown',p,expected=False)
        invoke('swapped payload','menu',p,expected=False)
        invoke('prior evidence','tactical',p,expected=False,prior=True)
        (p/'pending-reference.json').write_text('{}')
        invoke('modified reference','tactical',p,expected=False)
    print('PASS two authenticated payloads and nine rejected invalid invocations; host doubles only')


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--tactical-archive',type=Path,required=True)
    parser.add_argument('--menu-archive',type=Path,required=True)
    parser.add_argument('--script',type=Path,default=Path(__file__).with_name('run_m06_safe_runtime_retry.sh'))
    args=parser.parse_args()
    test(args.script.resolve(),{'tactical':args.tactical_archive,'menu':args.menu_archive})
