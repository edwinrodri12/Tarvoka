"""Validate actual delegated programs and fail-closed archive provenance."""
import ast
import copy
import hashlib
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
import yaml

ROOT=Path(__file__).resolve().parents[1]
FILE=ROOT/'.github/workflows/tarvoka-3d-pages.yml'
PROGRAMS=ROOT/'tools/studio_shared_browser'
DIR='/tmp/tarvoka-guard-gate-programs'
NAMES={
    'mask': ('Verify optional Guard four-mode mask using actual shared export','Confirm actual public Guard four-mode mask desktop and landscape'),
    'ear': ('Verify optional Guard ear and helmet PBR in actual shared export','Confirm actual public Guard ear and helmet PBR desktop and landscape'),
    'visor': ('Verify optional Guard optical visor in actual shared export','Confirm actual public Guard optical visor desktop and landscape'),
    'chest': ('Verify optional Guard chest panel in actual shared export','Confirm actual public Guard chest panel desktop and landscape'),
    'pack': ('Verify optional Guard pack textile in actual shared export','Confirm actual public Guard pack textile desktop and landscape'),
}
FILES={f'{slug}-{mode}.sh' for slug in NAMES for mode in ('shared','public')}|{'source-prep.sh','independent-manifest.py','pointer-shared.sh','full-body-shared.sh'}
OLD='2a83203dda428642cea948172c71777c192eaaf4'
PREVIOUS='fd422991afde6b43b1967fc5cea9726f5ed5a281'
def need(ok,msg):
    if not ok:raise ValueError(msg)
def get(steps,name):
    hits=[s for s in steps if s.get('name')==name]
    need(len(hits)==1,'missing/duplicate '+name)
    return hits[0],steps.index(hits[0])
def read(path=FILE):
    return yaml.load(path.read_text(),Loader=yaml.BaseLoader)
def wrapper(file):
    return f'set -euo pipefail\n(cd {DIR} && sha256sum -c SHA256SUMS)\nbash {DIR}/{file}'
def validate(doc):
    build,deploy=doc['jobs']['build'],doc['jobs']['deploy']
    bs,ds=build['steps'],deploy['steps']
    need(deploy['needs']=='build' and "github.event_name != 'pull_request'" in deploy['if'],'preview isolation')
    need(FILE.stat().st_size<500000,'workflow byte budget')
    checkout,ci=get(bs,'Retrieve exact workflow revision infantry browser helpers')
    seal,si=get(bs,'Seal extracted infantry browser helpers before source assembly')
    prepare,pi=get(bs,'Include V15 source PNGs in the HQ 3D showroom before import')
    archive,ai=get(bs,'Archive exact independent Guard gate programs')
    confirm,fi=get(bs,'Confirm sealed Guard programs before archiving')
    download,di=get(ds,'Retrieve exact independent Guard gate programs')
    verify,vi=get(ds,'Verify independent Guard executable archive')
    need(ci<si<pi<fi<ai and di<vi,'program stage order')
    need(checkout['with']['ref']=='${{ github.workflow_sha }}' and checkout['with']['persist-credentials']=='false','exact workflow revision')
    need(set(FILES)<=set(p.removeprefix('tools/studio_shared_browser/') for p in checkout['with']['sparse-checkout'].splitlines()),'missing sparse program')
    need(seal['id']=='guard_gate_programs' and seal['env']['EXPECTED_WORKFLOW_SHA']=='${{ github.workflow_sha }}','program seal identity')
    need('git -C studio-browser-workflow-source show "HEAD:$rel" | cmp - "$source"' in seal['run'] and 'sha256sum *.sh *.py > SHA256SUMS' in seal['run'] and '>> "$GITHUB_OUTPUT"' in seal['run'],'missing original seal')
    need(build['outputs']['guard_independent_programs_sha256']=='${{ steps.guard_gate_programs.outputs.sha256 }}','archive output')
    need(archive['with']['name']==download['with']['name']=='tarvoka-guard-independent-gate-programs' and archive['with']['if-no-files-found']=='error','archive identity')
    need(archive['with']['path']==DIR+'/' and download['with']['path']==DIR,'archive directory')
    need(confirm['env']['EXPECTED_GUARD_PROGRAMS']=='${{ steps.guard_gate_programs.outputs.sha256 }}' and verify['env']['EXPECTED_GUARD_PROGRAMS']=='${{ needs.build.outputs.guard_independent_programs_sha256 }}','archive digest binding')
    for step in (confirm,verify):
        need(step['run'].startswith('set -euo pipefail') and 'test "$(sha256sum SHA256SUMS | cut -d\' \' -f1)" = "$EXPECTED_GUARD_PROGRAMS"' in step['run'] and 'test "$(wc -l < SHA256SUMS)" -eq 14' in step['run'] and 'sha256sum -c SHA256SUMS' in step['run'],'archive checksum')
    prior=-1; public_prior=vi
    for slug,(shared,public) in NAMES.items():
        for mode,steps,name in (('shared',bs,shared),('public',ds,public)):
            step,index=get(steps,name)
            need(step['run'].strip()==wrapper(f'{slug}-{mode}.sh') and step['shell']=='bash' and step.get('continue-on-error','false')=='false','wrong gate executable '+name)
            if mode=='shared':
                need(prior<index<fi,'shared gate order')
                prior=index
            else:
                need(public_prior<index,'public gate order')
                public_prior=index
    for name,file in (('Verify actual Guard experimental comparison pointer input','pointer-shared.sh'),('Verify all twelve Guard finishes on the exact combined Pages package','full-body-shared.sh')):
        step,index=get(bs,name)
        need(step['run'].strip()==wrapper(file) and index<prior,'existing guard gate lost')
    shoulder,shi=get(bs,'Verify optional Guard shoulder panel in actual shared export')
    shoulder_public,spi=get(ds,'Confirm actual public Guard shoulder panel desktop and landscape')
    need(prior<shi<fi and public_prior<spi,'shoulder gate order')
    need(f'bash {DIR}/source-prep.sh' in prepare['run'],'missing replay preparation')
    identity,_=get(bs,'Verify and expose exact Engineer web build identity')
    program=PROGRAMS/'studio-identity.py'
    need('sha256sum -c /tmp/tarvoka-studio-identity.sha256' in identity['run'] and 'python3 /tmp/tarvoka-studio-browser-helpers/studio-identity.py' in identity['run'],'identity program unbound')
    need('tools/studio_shared_browser/studio-identity.py' in checkout['with']['sparse-checkout'].splitlines() and 'sha256sum "$dest" > /tmp/tarvoka-studio-identity.sha256' in seal['run'],'identity program not sealed')
    body=program.read_text()
    need(f"program=Path('{DIR}/independent-manifest.py')" in body and "exec(compile(program.read_bytes(),str(program),'exec'),globals())" in body,'manifest program missing')
    return True
class IndependentGateTests(unittest.TestCase):
    def setUp(self):self.doc=read()
    def test_real_workflow(self):self.assertTrue(validate(self.doc))
    def test_program_syntax(self):
        for name in sorted(FILES):
            source=PROGRAMS/name
            if name.endswith('.sh'):
                self.assertTrue(source.read_text().startswith('set -euo pipefail\n'))
                subprocess.run(['bash','-n',str(source)],check=True)
            else:ast.parse(source.read_text())
    def test_missing_archive_digest(self):
        step,_=get(self.doc['jobs']['deploy']['steps'],'Verify independent Guard executable archive')
        step['env']['EXPECTED_GUARD_PROGRAMS']='unbound'
        with self.assertRaisesRegex(ValueError,'digest binding'):validate(self.doc)
    def test_wrong_gate_program(self):
        step,_=get(self.doc['jobs']['build']['steps'],NAMES['pack'][0])
        step['run']=wrapper('chest-shared.sh')
        with self.assertRaisesRegex(ValueError,'wrong gate executable'):validate(self.doc)
    def test_gate_cannot_ignore_failure(self):
        step,_=get(self.doc['jobs']['build']['steps'],NAMES['mask'][0])
        step['continue-on-error']='true'
        with self.assertRaisesRegex(ValueError,'wrong gate executable'):validate(self.doc)
    def test_public_without_checksum(self):
        step,_=get(self.doc['jobs']['deploy']['steps'],'Verify independent Guard executable archive')
        step['run']=step['run'].replace('sha256sum -c SHA256SUMS','true')
        with self.assertRaisesRegex(ValueError,'archive checksum'):validate(self.doc)
    def test_actual_archive_shell_rejects_tamper(self):
        step,_=get(self.doc['jobs']['deploy']['steps'],'Verify independent Guard executable archive')
        with tempfile.TemporaryDirectory() as d:
            root=Path(d)
            for name in FILES:(root/name).write_bytes((PROGRAMS/name).read_bytes())
            manifest=root/'SHA256SUMS'
            manifest.write_text(''.join(hashlib.sha256((root/n).read_bytes()).hexdigest()+'  '+n+'\n' for n in sorted(FILES)))
            expected=hashlib.sha256(manifest.read_bytes()).hexdigest()
            script=step['run'].replace('cd '+DIR,'cd "$FIXTURE_ROOT"')
            env=dict(os.environ,FIXTURE_ROOT=d,EXPECTED_GUARD_PROGRAMS=expected)
            def run():return subprocess.run(['bash','-euo','pipefail','-c',script],env=env,capture_output=True).returncode
            self.assertEqual(run(),0)
            target=root/'pack-public.sh';original=target.read_bytes();target.write_bytes(original+b'\n# changed')
            self.assertNotEqual(run(),0)
            target.write_bytes(original)
            manifest.write_bytes(manifest.read_bytes()+b'\n')
            self.assertNotEqual(run(),0)
    def test_history_exact_programs(self):
        # A shallow checkout cannot verify historical extraction. The
        # dedicated CI job explicitly fetches both revisions before running.
        if os.environ.get('TARVOKA_VERIFY_GATE_HISTORY')!='1':self.skipTest('history checkout not requested')
        def doc_at(sha):
            data=subprocess.check_output(['git','show',sha+':.github/workflows/tarvoka-3d-pages.yml'],cwd=ROOT)
            return yaml.load(data,Loader=yaml.BaseLoader),data.decode()
        old,oldtext=doc_at(OLD)
        prior,_=doc_at(PREVIOUS)
        for slug,(shared,public) in NAMES.items():
            for mode,job,name in (('shared','build',shared),('public','deploy',public)):
                step,_=get(old['jobs'][job]['steps'],name)
                self.assertEqual((PROGRAMS/f'{slug}-{mode}.sh').read_text(),step['run'].rstrip('\n')+'\n')
        for name,file in (('Verify actual Guard experimental comparison pointer input','pointer-shared.sh'),('Verify all twelve Guard finishes on the exact combined Pages package','full-body-shared.sh')):
            step,_=get(prior['jobs']['build']['steps'],name)
            self.assertEqual((PROGRAMS/file).read_text(),step['run'].rstrip('\n')+'\n')
        lines=oldtext.splitlines()
        start=lines.index('          rm -rf /tmp/tarvoka-guard-mask-modes')
        end=lines.index('          # Preserve the exact candidate mobile verifier before source overlay cleanup.',start)
        self.assertEqual((PROGRAMS/'source-prep.sh').read_text(),'set -euo pipefail\n'+'\n'.join(s[10:] for s in lines[start:end])+'\n')
        start=lines.index('              if "guard_mask_studio_modes_sha256" in info:')
        end=lines.index('          else:',start)
        self.assertEqual((PROGRAMS/'independent-manifest.py').read_text(),'\n'.join(s[14:] for s in lines[start:end])+'\n')
    def test_exact_identity_extraction(self):
        if os.environ.get('TARVOKA_VERIFY_GATE_HISTORY')!='1':self.skipTest('history checkout not requested')
        historical=subprocess.check_output(['git','show','4e03d45f4f19cab33a9ad5013c8f0e75fe1c581d:.github/workflows/tarvoka-3d-pages.yml'],cwd=ROOT).decode().splitlines()
        i=historical.index('      - name: Verify and expose exact Engineer web build identity')
        start=historical.index("          python3 - <<'PY'",i)+1
        end=historical.index('          PY',start)
        expected='\n'.join(s[10:] for s in historical[start:end])+'\n'
        actual=(PROGRAMS/'studio-identity.py').read_text()
        self.assertEqual(actual,expected)
        ast.parse(actual)
    def test_identity_checksum_required(self):
        step,_=get(self.doc['jobs']['build']['steps'],'Verify and expose exact Engineer web build identity')
        step['run']=step['run'].replace('sha256sum -c /tmp/tarvoka-studio-identity.sha256','true')
        with self.assertRaisesRegex(ValueError,'identity program unbound'):validate(self.doc)
if __name__=='__main__':unittest.main()
