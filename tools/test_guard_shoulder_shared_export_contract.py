"""Static deployment contract: do not equate this with a real browser run."""
import ast, copy, hashlib, json, re, shlex, subprocess, tempfile, unittest
from pathlib import Path
import yaml
ROOT=Path(__file__).resolve().parents[1]
FILE=ROOT/'.github/workflows/tarvoka-3d-pages.yml'
SHARED='Verify optional Guard shoulder panel in actual shared export'
SAVE='Preserve exact tested Guard shoulder panel replay for public confirmation'
LOAD='Retrieve exact tested Guard shoulder panel replay'
PUBLIC='Confirm actual public Guard shoulder panel desktop and landscape'
ARCHIVE='Archive public Guard shoulder panel confirmation'
ARTIFACT='tarvoka-guard-shoulder-panel-replay'
FIELD='guard_shoulder_panel_sha256'
def require(ok,msg):
    if not ok:raise ValueError(msg)
def get(steps,name):
    rows=[s for s in steps if s.get('name')==name]
    require(len(rows)==1,'missing/duplicate gate '+name)
    return rows[0],steps.index(rows[0])
def expanded(doc):
    doc=copy.deepcopy(doc)
    for job,name,file in (('build',SHARED,'run_guard_shoulder_shared.sh'),('deploy',PUBLIC,'run_guard_shoulder_public.sh')):
        step,_=get(doc['jobs'][job]['steps'],name)
        require('bash ' in step['run'] and file in step['run'],'missing delegated gate')
        require('sha256sum -c SHA256SUMS' in step['run'],'missing delegated checksum')
        key='guard_shoulder_'+('shared' if job=='build' else 'public')+'_gate_sha256'
        manifest='build/web/studio-version.json' if job=='build' else '/tmp/guard-public-evidence/studio-version.json'
        lines=step['run'].splitlines()
        commands=[line for line in lines if line.startswith('python3 -c ') and key in line]
        require(len(commands)==1 and manifest in commands[0] and file in commands[0] and lines.index(commands[0])<next(i for i,line in enumerate(lines) if line.startswith('bash ') and file in line),'missing '+('shared' if job=='build' else 'public')+' executable binding')
        script=(ROOT/'tools'/file).read_text()
        require(script.startswith('#!/usr/bin/env bash\nset -euo pipefail'),'unsafe delegated script')
        step['run']=script.split('\n',1)[1]
    return doc

def validate(doc):
    jobs=doc['jobs'];build=jobs['build'];deploy=jobs['deploy'];bs=build['steps'];ds=deploy['steps']
    for event in ('push','pull_request'):
        paths=doc['on'][event]['paths']
        require(all(x in paths for x in ('tools/check_guard_shoulder_panel_webgl.cjs','tools/review_guard_shoulder_panel_webgl.py')),'missing trigger')
    require(FIELD in build['outputs'] and 'steps.studio_identity.outputs.'+FIELD in build['outputs'][FIELD],'missing identity output')
    require(deploy['needs']=='build' and "github.event_name != 'pull_request'" in deploy['if'],'unsafe preview publication')
    shared,i=get(bs,SHARED);save,j=get(bs,SAVE);load,k=get(ds,LOAD);public,l=get(ds,PUBLIC);archive,m=get(ds,ARCHIVE)
    require(i<j and k<l<m,'incorrect gate order')
    require(get(bs,'Verify optional Guard pack textile in actual shared export')[1]<i,'prior pack gate missing')
    for s in (shared,public):
        require(s.get('shell')=='bash' and s.get('continue-on-error','false')=='false' and s['run'].startswith('set -euo pipefail'),'gate can ignore failure')
        require('PASS GUARD SHOULDER PANEL REAL WEBGL POINTER' in s['run'] and 'review_guard_shoulder_panel_webgl.py' in s['run'] and '==36' in s['run'],'missing actual browser or PCK gate')
        require('sha256sum -c SHA256SUMS' in s['run'],'missing replay checksum')
        for code in re.findall(r"python3 - <<'PY'\n(.*?)\nPY",s['run'],re.S):ast.parse(code)
        syntax=subprocess.run(['bash','-n'],input=s['run'],text=True,capture_output=True)
        require(syntax.returncode==0,'shell syntax')
    require('if grep -Fq \'InfantryGuardShoulderPanelReview.gd\'' in shared['run'] and 'exit 1' in shared['run'],'missing fail-closed source gate')
    require('build/web/index.pck' in shared['run'] and 'guard_chest_panel_audit_sha256' in shared['run'],'missing local package or dependency')
    require('guard_pack_textile_audit_sha256' in shared['run'] and 'guard_pack_textile_audit_sha256' in public['run'],'missing pack replay binding')
    require('InfantryGuardPackTextileReview.gd' in shared['run'] and 'PackTextileReview' in public['run'],'missing pack source archive')
    require(save['with']['name']==load['with']['name']==ARTIFACT and save['with']['if-no-files-found']=='error','archive mismatch')
    require(FIELD in save['if'] and FIELD in load['if'] and FIELD in public['if'],'missing activation identity')
    require('needs.build.outputs.studio_bundle' in public['env']['EXPECTED_BUNDLE'] and public['env']['GUARD_MODE_PCK']=='/tmp/guard-public-index.pck','public package not bound')
    for name in ('SHOULDER','TEXTILE','CHEST','VISOR','HELMET','EAR'):
        require('EXPECTED_'+name in public['env'] and "os.environ['EXPECTED_"+name+"']" in public['run'],'missing public source '+name)
    require("post['packed_scripts']==pre['packed_scripts']" in public['run'] and 'guard-public-evidence/studio-version.json' in public['run'],'missing public equality')
    require('--source-root .' in shared['run'] and 'r["source_checked"] is True' in shared['run'],'missing shared trusted source binding')
    require('--source-root "$root"' in public['run'] and "pre['source_checked'] is True" in public['run'] and "post['source_checked'] is True" in public['run'],'missing public trusted source binding')
    require('mkdir -p "$root/scripts/ui"' in public['run'] and 'cp "$root/InfantryGuard$piece.gd" "$root/scripts/ui/"' in public['run'],'missing archived source reconstruction')
    require(archive['with']['if-no-files-found']=='error','missing public evidence')
    return True
class SharedExportContract(unittest.TestCase):
    def setUp(self):self.doc=expanded(yaml.load(FILE.read_text(),Loader=yaml.BaseLoader))
    def test_workflow_size_budget(self):
        self.assertLess(FILE.stat().st_size,512000,"keep workflow below observed registration boundary")
    def test_delegated_gate_binding(self):
        doc=yaml.load(FILE.read_text(),Loader=yaml.BaseLoader)
        step,_=get(doc['jobs']['deploy']['steps'],PUBLIC)
        step['run']=step['run'].replace('guard_shoulder_public_gate_sha256','unbound')
        with self.assertRaisesRegex(ValueError,'public executable binding'):expanded(doc)
    def test_shared_gate_binding(self):
        doc=yaml.load(FILE.read_text(),Loader=yaml.BaseLoader)
        step,_=get(doc['jobs']['build']['steps'],SHARED)
        step['run']=step['run'].replace('guard_shoulder_shared_gate_sha256','unbound')
        with self.assertRaisesRegex(ValueError,'shared executable binding'):expanded(doc)
    def test_executable_digest_real_subprocess(self):
        doc=yaml.load(FILE.read_text(),Loader=yaml.BaseLoader)
        for job,name,key in (('build',SHARED,'guard_shoulder_shared_gate_sha256'),('deploy',PUBLIC,'guard_shoulder_public_gate_sha256')):
            step,_=get(doc['jobs'][job]['steps'],name)
            line=next(l for l in step['run'].splitlines() if l.startswith('python3 -c ') and key in l)
            command=shlex.split(line)[:3]
            with self.subTest(job=job),tempfile.TemporaryDirectory() as d:
                p=Path(d)/'gate.sh';m=Path(d)/'manifest.json'
                p.write_bytes(b'original gate')
                m.write_text(json.dumps({key:hashlib.sha256(p.read_bytes()).hexdigest()}))
                args=command+[str(p),str(m),key]
                self.assertEqual(subprocess.run(args,capture_output=True).returncode,0)
                p.write_bytes(b'changed gate')
                self.assertNotEqual(subprocess.run(args,capture_output=True).returncode,0)
                p.write_bytes(b'original gate');m.write_text('{}')
                self.assertNotEqual(subprocess.run(args,capture_output=True).returncode,0)
    def test_actual_workflow(self):self.assertTrue(validate(self.doc))
    def test_missing_gate(self):
        self.doc['jobs']['build']['steps']=[s for s in self.doc['jobs']['build']['steps'] if s.get('name')!=SHARED]
        with self.assertRaisesRegex(ValueError,'missing/duplicate'):validate(self.doc)
    def test_duplicate_gate(self):
        steps=self.doc['jobs']['build']['steps'];steps.append(copy.deepcopy(get(steps,SHARED)[0]))
        with self.assertRaisesRegex(ValueError,'missing/duplicate'):validate(self.doc)
    def test_ignored_failure(self):
        get(self.doc['jobs']['build']['steps'],SHARED)[0]['continue-on-error']='true'
        with self.assertRaisesRegex(ValueError,'ignore failure'):validate(self.doc)
    def test_incomplete_pack(self):
        s=get(self.doc['jobs']['build']['steps'],SHARED)[0];s['run']=s['run'].replace('==36','==32')
        with self.assertRaisesRegex(ValueError,'PCK gate'):validate(self.doc)
    def test_wrong_archive(self):
        get(self.doc['jobs']['deploy']['steps'],LOAD)[0]['with']['name']='stale'
        with self.assertRaisesRegex(ValueError,'archive mismatch'):validate(self.doc)
    def test_no_public_package(self):
        get(self.doc['jobs']['deploy']['steps'],PUBLIC)[0]['env']['GUARD_MODE_PCK']='/tmp/unverified.pck'
        with self.assertRaisesRegex(ValueError,'package not bound'):validate(self.doc)
    def test_preview_deploy(self):
        self.doc['jobs']['deploy']['if']='true'
        with self.assertRaisesRegex(ValueError,'unsafe preview'):validate(self.doc)
    def test_missing_shared_trusted_source(self):
        s=get(self.doc['jobs']['build']['steps'],SHARED)[0];s['run']=s['run'].replace('--source-root .','')
        with self.assertRaisesRegex(ValueError,'shared trusted source'):validate(self.doc)
    def test_missing_public_trusted_source(self):
        s=get(self.doc['jobs']['deploy']['steps'],PUBLIC)[0];s['run']=s['run'].replace('--source-root "$root"','')
        with self.assertRaisesRegex(ValueError,'public trusted source'):validate(self.doc)
    def test_missing_prior_source_receipt(self):
        s=get(self.doc['jobs']['deploy']['steps'],PUBLIC)[0];s['run']=s['run'].replace("pre['source_checked'] is True","True")
        with self.assertRaisesRegex(ValueError,'public trusted source'):validate(self.doc)
    def test_missing_archived_source_reconstruction(self):
        s=get(self.doc['jobs']['deploy']['steps'],PUBLIC)[0];s['run']=s['run'].replace('mkdir -p "$root/scripts/ui"','true')
        with self.assertRaisesRegex(ValueError,'archived source reconstruction'):validate(self.doc)
    def test_missing_pack_binding(self):
        s=get(self.doc['jobs']['build']['steps'],SHARED)[0];s['run']=s['run'].replace('guard_pack_textile_audit_sha256','unbound')
        with self.assertRaisesRegex(ValueError,'pack replay binding'):validate(self.doc)
    def test_missing_pack_source(self):
        s=get(self.doc['jobs']['build']['steps'],SHARED)[0];s['run']=s['run'].replace('InfantryGuardPackTextileReview.gd','missing.gd')
        with self.assertRaisesRegex(ValueError,'pack source archive'):validate(self.doc)
    def test_missing_public_ear_source(self):
        s=get(self.doc['jobs']['deploy']['steps'],PUBLIC)[0];del s['env']['EXPECTED_EAR']
        with self.assertRaisesRegex(ValueError,'missing public source'):validate(self.doc)
if __name__=='__main__':unittest.main()
