"""Read-only save inspection for one disposable GitHub-hosted release emulator.
Never run on a phone, existing player installation, or production package.
Root is provisioned by the isolated emulator launcher, not requested here.
"""
import json
import os
import re
import subprocess

from android_x86_page_device import DeviceContract, RELEASE, require

SLOTS={'tarvoka_autosave_v1.json','tarvoka_battle_v1.json'}


class ReleaseObserver:
    def __init__(self, contract, query, read, refuse_run_as, *, environment=None):
        self.contract=contract
        self.query=query
        self.read=read
        self.refuse_run_as=refuse_run_as
        self.env=os.environ if environment is None else environment
        self.verified=False

    def device(self):
        require(self.env.get('GITHUB_ACTIONS')=='true' and self.env.get('RUNNER_ENVIRONMENT')=='github-hosted','Release observation requires disposable hosted CI')
        require(isinstance(self.contract,DeviceContract) and self.contract.package==RELEASE and self.contract.sdk==36 and self.env.get('ANDROID_SERIAL')==self.contract.serial=='emulator-5554','Wrong isolated release contract')
        self.contract.inspect(self.query)
        require(self.query('shell','id','-u')=='0','Expected root of disposable emulator, not an app permission change')

    def verify(self):
        self.verified=False
        self.device()
        dump=self.query('shell','dumpsys','package',RELEASE)
        require(re.findall(r'^\s*targetSdk=(\d+)\s*$',dump,re.M)==['36'] or re.search(r'\btargetSdk=36(?:\s|$)',dump),'Installed target API mismatch')
        flags=re.findall(r'^\s*(?:pkgFlags|flags)=\[\s*([^\]]*)\]\s*$',dump,re.M)
        require(bool(flags) and all('DEBUGGABLE' not in line.split() and 'TEST_ONLY' not in line.split() for line in flags),'Installed release is debuggable/test-only or flags unavailable')
        refusal=self.refuse_run_as()
        require(refusal['returncode']!=0 and 'not debuggable' in refusal['message'].lower(),'run-as did not positively reject non-debuggable release')
        self.verified=True
        return dict(status='PASS',package=RELEASE,serial=self.contract.serial,root_uid=0,run_as=refusal,
                    scope='Read-only save observation on a newly provisioned emulator; no app debuggability or permissions changed')

    def snapshot(self,name):
        require(self.verified and name in SLOTS,'Unverified observer or unknown save slot')
        self.device()
        path='/data/user/0/'+RELEASE+'/files/'+name
        data=self.read('exec-out','cat',path)
        require(0<len(data)<=262144 and isinstance(json.loads(data),dict),'Invalid release save')
        return data


def run_as_refusal():
    p=subprocess.run(['adb','shell','run-as',RELEASE,'id'],stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=30)
    return dict(returncode=p.returncode,message=(p.stdout+p.stderr).decode('utf-8',errors='replace').strip())
