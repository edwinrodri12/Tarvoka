import json
import tempfile
import unittest
from pathlib import Path
from android_release_process_recovery import validate_mode, package_processes, kill_background, memory, background
from android_x86_page_device import DeviceContract, RELEASE
from test_android_x86_page_device import DeviceContractTests

HOME='* Task{a type=home}\n topResumedActivity=ActivityRecord{b u0 com.android.launcher/.Home}'
FOREGROUND='* Task{a type=home}\n topResumedActivity=ActivityRecord{b u0 '+RELEASE+'/.Game}'
PS='PID NAME\n1 init\n222 '+RELEASE+'\n'


class RecoveryTests(unittest.TestCase):
    def setUp(self):
        fixture=DeviceContractTests();fixture.setUp()
        self.rows=fixture.rows
        self.rows['shell','id','-u']='0'
        self.rows['shell','dumpsys','activity','activities']=HOME
        self.env=dict(GITHUB_ACTIONS='true',RUNNER_ENVIRONMENT='github-hosted',ANDROID_SERIAL='emulator-5554')
        self.contract=DeviceContract('emulator-5554',36,16384,RELEASE)
        tmp=tempfile.TemporaryDirectory();self.addCleanup(tmp.cleanup);self.out=Path(tmp.name)
        self.calls=[]
        self.samples=iter([PS,PS,'PID NAME\n1 init'])
        def query(*args):
            if args==('shell','ps','-A','-o','PID,NAME'):return next(self.samples)
            return self.rows[args]
        self.query=query

    def request(self,*args):self.calls.append(args);return ''

    def run_kill(self):
        return kill_background(self.out,self.contract,self.query,self.request,'222',lambda _:None,environment=self.env)

    def test_only_exact_background_package(self):
        row=self.run_kill()
        self.assertEqual(row['status'],'PASS')
        self.assertEqual(self.calls,[('shell','am','kill','--user','0',RELEASE)])
        self.assertEqual([x['pids'] for x in row['samples']],[['222'],[]])
        self.assertEqual(json.loads((self.out/'process-loss-request.json').read_text()),row)

    def test_foreground_or_absent_process_refused(self):
        self.rows['shell','dumpsys','activity','activities']=FOREGROUND
        with self.assertRaisesRegex(ValueError,'foreground'):self.run_kill()
        self.rows['shell','dumpsys','activity','activities']=HOME
        self.samples=iter(['PID NAME\n1 init'])
        with self.assertRaisesRegex(ValueError,'not uniquely alive'):self.run_kill()
        self.assertFalse(self.calls)

    def test_wrong_scope_and_background_evidence(self):
        for mode,contract in (('other',self.contract),('headroom',DeviceContract('emulator-5554',36,4096,RELEASE)),('process-loss',DeviceContract('emulator-5554',36,16384))):
            with self.assertRaises(ValueError):validate_mode(mode,contract,self.env)
        self.env['RUNNER_ENVIRONMENT']='self-hosted'
        with self.assertRaises(ValueError):self.run_kill()
        self.assertFalse(self.calls)
        self.assertTrue(background(HOME))
        self.assertFalse(background(''))
        self.assertFalse(background(FOREGROUND))

    def test_unexpected_replacement_preserves_failure(self):
        self.samples=iter([PS,PS.replace('222','333')])
        with self.assertRaisesRegex(ValueError,'replacement'):self.run_kill()
        self.assertEqual(json.loads((self.out/'process-loss-request.json').read_text())['status'],'FAIL')

    def test_process_inventory_and_memory(self):
        self.assertEqual(package_processes(PS+'444 '+RELEASE+':worker\n555 unrelated'),['222','444'])
        for raw in ('','NAME PID\ninit 1','PID NAME\nbad init','PID NAME\n222 '+RELEASE+'\n222 '+RELEASE):
            with self.assertRaises(ValueError):package_processes(raw)
        calls=[]
        def query(*args):
            calls.append(args)
            if args[-1]=='/proc/pressure/memory':raise OSError('not supported')
            return 'sample'
        row=memory(self.out,'before_home',query,'222')
        self.assertEqual(set(row),{'meminfo','pressure','process_status','oom_score_adj'})
        self.assertEqual(row['pressure']['status'],'ERROR')
        self.assertEqual(row['meminfo']['status'],'OK')
        self.assertTrue(all(args[:2]==('shell','cat') for args in calls))
        with self.assertRaises(ValueError):memory(self.out,'other',query,'222')
        with self.assertRaises(ValueError):memory(self.out,'before_home',query,'../123')
