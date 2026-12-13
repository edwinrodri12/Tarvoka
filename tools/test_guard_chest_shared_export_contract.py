"""Static deployment contract: do not equate this with a real browser run."""
import ast, copy, re, subprocess, unittest
from pathlib import Path
import yaml
ROOT=Path(__file__).resolve().parents[1]
FILE=ROOT/'.github/workflows/tarvoka-3d-pages.yml'
HELPER=ROOT/'tools/guard_pages_legacy_replay.sh'
SHARED='Verify optional Guard chest panel in actual shared export'
SAVE='Preserve exact tested Guard chest replay for public confirmation'
LOAD='Retrieve exact tested Guard chest panel replay'
PUBLIC='Confirm actual public Guard chest panel desktop and landscape'
ARCHIVE='Archive public Guard chest panel confirmation'
ARTIFACT='tarvoka-guard-chest-panel-replay'
FIELD='guard_chest_panel_sha256'
def require(ok,msg):
    if not ok:raise ValueError(msg)
def get(steps,name):
    rows=[s for s in steps if s.get('name')==name]
    require(len(rows)==1,'missing/duplicate gate '+name)
    return rows[0],steps.index(rows[0])
def gate_body(helper,mode):
    matches=re.findall(r'^'+re.escape(mode)+r'\)\n(.*?)^;;
    jobs=doc['jobs'];build=jobs['build'];deploy=jobs['deploy'];bs=build['steps'];ds=deploy['steps']
    for event in ('push','pull_request'):
        paths=doc['on'][event]['paths']
        require(all(x in paths for x in ('tools/check_guard_chest_panel_webgl.cjs','tools/review_guard_chest_panel_webgl.py','tools/guard_pages_legacy_replay.sh')),'missing trigger')
    require(FIELD in build['outputs'] and 'steps.studio_identity.outputs.'+FIELD in build['outputs'][FIELD],'missing identity output')
    require(deploy['needs']=='build' and "github.event_name != 'pull_request'" in deploy['if'],'unsafe preview publication')
    shared,i=get(bs,SHARED);save,j=get(bs,SAVE);load,k=get(ds,LOAD);public,l=get(ds,PUBLIC);archive,m=get(ds,ARCHIVE)
    require(i<j and k<l<m,'incorrect gate order')
    require(get(bs,'Verify optional Guard optical visor in actual shared export')[1]<i,'prior optical gate missing')
    shared_body=gate_body(helper,'build-chest');public_body=gate_body(helper,'public-chest')
    require('bash /tmp/tarvoka-guard-legacy-replay.sh build-chest' in shared['run'] and 'sha256sum -c /tmp/tarvoka-guard-legacy-replay.sha256' in shared['run'],'missing verified build helper')
    require('bash "$root/guard_pages_legacy_replay.sh" public-chest' in public['run'] and 'sha256sum -c SHA256SUMS' in public['run'],'missing verified public helper')
    require('cp /tmp/tarvoka-guard-legacy-replay.sh "$replay/guard_pages_legacy_replay.sh"' in shared_body and '*.sh > SHA256SUMS' in shared_body,'missing helper archive')
    for s,body in ((shared,shared_body),(public,public_body)):
        require(s.get('shell')=='bash' and s.get('continue-on-error','false')=='false' and s['run'].startswith('set -euo pipefail'),'gate can ignore failure')
        require('PASS GUARD CHEST PANEL REAL WEBGL POINTER' in body and 'review_guard_chest_panel_webgl.py' in body and '==32' in body,'missing actual browser or PCK gate')
        require('sha256sum -c SHA256SUMS' in body,'missing replay checksum')
        for code in re.findall(r"python3 - <<'PY'\n(.*?)\nPY",body,re.S):ast.parse(code)
        syntax=subprocess.run(['bash','-n'],input=body,text=True,capture_output=True)
        require(syntax.returncode==0,'shell syntax')
    require('if grep -Fq \'InfantryGuardChestPanelReview.gd\'' in shared_body and 'exit 1' in shared_body,'missing fail-closed source gate')
    require('build/web/index.pck' in shared_body and 'guard_visor_laminate_audit_sha256' in shared_body,'missing local package or dependency')
    require(save['with']['name']==load['with']['name']==ARTIFACT and save['with']['if-no-files-found']=='error','archive mismatch')
    require(FIELD in save['if'] and FIELD in load['if'] and FIELD in public['if'],'missing activation identity')
    require('needs.build.outputs.studio_bundle' in public['env']['EXPECTED_BUNDLE'] and public['env']['GUARD_MODE_PCK']=='/tmp/guard-public-index.pck','public package not bound')
    for name in ('CHEST','VISOR','HELMET','EAR'):
        require('EXPECTED_'+name in public['env'] and "os.environ['EXPECTED_"+name+"']" in public_body,'missing public source '+name)
    require("post['packed_scripts']==pre['packed_scripts']" in public_body and 'guard-public-evidence/studio-version.json' in public_body,'missing public equality')
    require(archive['with']['if-no-files-found']=='error','missing public evidence')
    return True
class SharedExportContract(unittest.TestCase):
    def setUp(self):self.doc=yaml.load(FILE.read_text(),Loader=yaml.BaseLoader)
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
        helper=HELPER.read_text().replace('==32','==30')
        with self.assertRaisesRegex(ValueError,'PCK gate'):validate(self.doc,helper)
    def test_missing_helper_archive(self):
        helper=HELPER.read_text().replace('*.sh > SHA256SUMS','> SHA256SUMS')
        with self.assertRaisesRegex(ValueError,'helper archive'):validate(self.doc,helper)
    def test_unverified_public_helper(self):
        s=get(self.doc['jobs']['deploy']['steps'],PUBLIC)[0];s['run']=s['run'].replace('sha256sum -c SHA256SUMS','true')
        with self.assertRaisesRegex(ValueError,'verified public helper'):validate(self.doc)
    def test_wrong_archive(self):
        get(self.doc['jobs']['deploy']['steps'],LOAD)[0]['with']['name']='stale'
        with self.assertRaisesRegex(ValueError,'archive mismatch'):validate(self.doc)
    def test_no_public_package(self):
        get(self.doc['jobs']['deploy']['steps'],PUBLIC)[0]['env']['GUARD_MODE_PCK']='/tmp/unverified.pck'
        with self.assertRaisesRegex(ValueError,'package not bound'):validate(self.doc)
    def test_preview_deploy(self):
        self.doc['jobs']['deploy']['if']='true'
        with self.assertRaisesRegex(ValueError,'unsafe preview'):validate(self.doc)
    def test_missing_public_ear_source(self):
        s=get(self.doc['jobs']['deploy']['steps'],PUBLIC)[0];del s['env']['EXPECTED_EAR']
        with self.assertRaisesRegex(ValueError,'missing public source'):validate(self.doc)
if __name__=='__main__':unittest.main()
,helper,re.M|re.S)
    require(len(matches)==1,'missing/duplicate helper gate '+mode)
    return matches[0]
def validate(doc,helper=None):
    if helper is None:helper=HELPER.read_text()
    require(subprocess.run(['bash','-n'],input=helper,text=True,capture_output=True).returncode==0,'helper shell syntax')
    jobs=doc['jobs'];build=jobs['build'];deploy=jobs['deploy'];bs=build['steps'];ds=deploy['steps']
    for event in ('push','pull_request'):
        paths=doc['on'][event]['paths']
        require(all(x in paths for x in ('tools/check_guard_chest_panel_webgl.cjs','tools/review_guard_chest_panel_webgl.py')),'missing trigger')
    require(FIELD in build['outputs'] and 'steps.studio_identity.outputs.'+FIELD in build['outputs'][FIELD],'missing identity output')
    require(deploy['needs']=='build' and "github.event_name != 'pull_request'" in deploy['if'],'unsafe preview publication')
    shared,i=get(bs,SHARED);save,j=get(bs,SAVE);load,k=get(ds,LOAD);public,l=get(ds,PUBLIC);archive,m=get(ds,ARCHIVE)
    require(i<j and k<l<m,'incorrect gate order')
    require(get(bs,'Verify optional Guard optical visor in actual shared export')[1]<i,'prior optical gate missing')
    for s in (shared,public):
        require(s.get('shell')=='bash' and s.get('continue-on-error','false')=='false' and s['run'].startswith('set -euo pipefail'),'gate can ignore failure')
        require('PASS GUARD CHEST PANEL REAL WEBGL POINTER' in s['run'] and 'review_guard_chest_panel_webgl.py' in s['run'] and '==32' in s['run'],'missing actual browser or PCK gate')
        require('sha256sum -c SHA256SUMS' in s['run'],'missing replay checksum')
        for code in re.findall(r"python3 - <<'PY'\n(.*?)\nPY",s['run'],re.S):ast.parse(code)
        syntax=subprocess.run(['bash','-n'],input=s['run'],text=True,capture_output=True)
        require(syntax.returncode==0,'shell syntax')
    require('if grep -Fq \'InfantryGuardChestPanelReview.gd\'' in shared['run'] and 'exit 1' in shared['run'],'missing fail-closed source gate')
    require('build/web/index.pck' in shared['run'] and 'guard_visor_laminate_audit_sha256' in shared['run'],'missing local package or dependency')
    require(save['with']['name']==load['with']['name']==ARTIFACT and save['with']['if-no-files-found']=='error','archive mismatch')
    require(FIELD in save['if'] and FIELD in load['if'] and FIELD in public['if'],'missing activation identity')
    require('needs.build.outputs.studio_bundle' in public['env']['EXPECTED_BUNDLE'] and public['env']['GUARD_MODE_PCK']=='/tmp/guard-public-index.pck','public package not bound')
    for name in ('CHEST','VISOR','HELMET','EAR'):
        require('EXPECTED_'+name in public['env'] and "os.environ['EXPECTED_"+name+"']" in public['run'],'missing public source '+name)
    require("post['packed_scripts']==pre['packed_scripts']" in public['run'] and 'guard-public-evidence/studio-version.json' in public['run'],'missing public equality')
    require(archive['with']['if-no-files-found']=='error','missing public evidence')
    return True
class SharedExportContract(unittest.TestCase):
    def setUp(self):self.doc=yaml.load(FILE.read_text(),Loader=yaml.BaseLoader)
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
        s=get(self.doc['jobs']['build']['steps'],SHARED)[0];s['run']=s['run'].replace('==32','==30')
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
    def test_missing_public_ear_source(self):
        s=get(self.doc['jobs']['deploy']['steps'],PUBLIC)[0];del s['env']['EXPECTED_EAR']
        with self.assertRaisesRegex(ValueError,'missing public source'):validate(self.doc)
if __name__=='__main__':unittest.main()
