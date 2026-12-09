"""Execute the actual embedded A08 provenance checks without exporting Godot."""
import hashlib
import json
import os
import re
import subprocess
import tempfile
import textwrap
import unittest
from pathlib import Path

ROOT=Path(__file__).resolve().parents[1]
WORKFLOW=(ROOT/'.github/workflows/tarvoka-3d-pages.yml').read_text()
BROWSER=(ROOT/'tools/check_a08_shared_webgl.cjs').read_text()
MODEL='scripts/ui/A08BomberV1.gd'
FINISH='scripts/ui/A08InspectionFinishV110.gd'
EXHAUST='scripts/ui/A08ExhaustInspectionReview.gd'
NEUTRAL='scripts/ui/A08NeutralPanelFinishReview.gd'


def section(source,start,end):
    assert source.count(start)==1 and source.count(end)==1, 'Ambiguous source section'
    a=source.index(start); b=source.index(end,a)
    return textwrap.dedent(source[a:b])


BUILD=section(WORKFLOW,"          bomber_source = Path(","          landing_adapter = Path(")
PUBLIC=section(WORKFLOW,"                  if a08:\n","                  with fetch('index.pck', attempt) as response:")
JS_LOCAL=section(BROWSER,'  const finish=manifest.a08_finish_source_sha256;','  const revision=manifest.a08.split(')
JS_SERVED=section(BROWSER,"  for(const key of ['source_commit','bundle_sha256','a08','a08_source_sha256','a08_finish_source_sha256','a08_exhaust_source_sha256'])",'  const browser=await chromium.launch(')
DIGEST='c'*64


class FinishIdentityTests(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory()
        self.cwd=os.getcwd(); os.chdir(self.temp.name)
        Path(MODEL).parent.mkdir(parents=True)
    def tearDown(self):
        os.chdir(self.cwd); self.temp.cleanup()
    def manifest(self,model=True,dependency=True,finish=b'valid finish',exhaust_dependency=False,exhaust=b'valid exhaust'):
        if model:
            Path(MODEL).write_bytes(b'const REVISION := "1.10.3"\n'+(b'preload("res://'+FINISH.encode()+b'")' if dependency else b'')+(b'\npreload("res://'+EXHAUST.encode()+b'")' if exhaust_dependency else b''))
        if finish is not None: Path(FINISH).write_bytes(finish)
        if exhaust is not None: Path(EXHAUST).write_bytes(exhaust)
        info={}; exec(BUILD,dict(Path=Path,hashlib=hashlib,re=re,info=info)); return info
    def test_no_model(self): self.assertEqual(self.manifest(model=False),{})
    def test_legacy(self): self.assertNotIn('a08_finish_source_sha256',self.manifest(dependency=False))
    def test_modern(self): self.assertEqual(self.manifest()['a08_finish_source_sha256'],hashlib.sha256(b'valid finish').hexdigest())
    def test_missing_and_empty(self):
        for finish in (None,b''):
            with self.subTest(finish=finish),self.assertRaisesRegex(AssertionError,'Missing A08 inspection'):
                self.manifest(finish=finish)
    def public(self,expected,served,expected_exhaust='',served_exhaust=None):
        m=dict(a08='V1.10.3 EN REVISION',a08_source_sha256='b'*64)
        if served is not None: m['a08_finish_source_sha256']=served
        if served_exhaust is not None: m['a08_exhaust_source_sha256']=served_exhaust
        exec(PUBLIC,dict(a08_ventral='',a08_ventral_review='',a08_wing_seated='',a08_wing='',a08_wing_review='',a08_neutral='',a08_neutral_review='',a08_engine_macro='',a08_exhaust_review='',a08_exhaust=expected_exhaust,a08=m['a08'],a08_source=m['a08_source_sha256'],a08_finish=expected,manifest=m,page='href="?unidad=a08" '+m['a08']))
    def test_public_ventral_identity(self):
        manifest=dict(a08='V1.10.3 EN REVISION',a08_source_sha256='b'*64,
            a08_ventral_source_sha256=DIGEST,a08_ventral_review='ventral-v1')
        env=dict(a08_ventral=DIGEST,a08_ventral_review='ventral-v1',a08_wing_seated='',a08_wing='',
            a08_wing_review='',a08_neutral='',a08_neutral_review='',a08_engine_macro='',
            a08_exhaust_review='',a08_exhaust='',a08=manifest['a08'],a08_source=manifest['a08_source_sha256'],
            a08_finish='',page='href="?unidad=a08" '+manifest['a08'])
        exec(PUBLIC,dict(env,manifest=manifest))
        for key in ('a08_ventral_source_sha256','a08_ventral_review'):
            for value in (None,'wrong',''):
                bad=dict(manifest)
                if value is None:bad.pop(key)
                else:bad[key]=value
                with self.subTest(key=key,value=value),self.assertRaisesRegex(AssertionError,'Public A08 ventral'):
                    exec(PUBLIC,dict(env,manifest=bad))
        with self.assertRaisesRegex(AssertionError,'Public A08 ventral'):
            exec(PUBLIC,dict(env,manifest=manifest,a08_ventral='',a08_ventral_review=''))

    def test_public_legacy_and_modern(self):
        self.public('',None); self.public(DIGEST,DIGEST)
    def test_public_wrong_or_missing(self):
        for expected,served in ((DIGEST,None),(DIGEST,'d'*64),('',DIGEST)):
            with self.subTest(expected=expected,served=served),self.assertRaisesRegex(AssertionError,'Public A08 finish'):
                self.public(expected,served)
    def browser(self,expected,local,served,expected_exhaust='',local_exhaust=None,served_exhaust=None):
        m=dict(a08='V1.10.3 EN REVISION',a08_source_sha256='b'*64,source_commit='a'*40,bundle_sha256='d'*64)
        left,right=dict(m),dict(m)
        if local is not None: left['a08_finish_source_sha256']=local
        if served is not None: right['a08_finish_source_sha256']=served
        if local_exhaust is not None: left['a08_exhaust_source_sha256']=local_exhaust
        if served_exhaust is not None: right['a08_exhaust_source_sha256']=served_exhaust
        env=dict(os.environ,EXPECTED_A08_FINISH=expected,EXPECTED_A08_EXHAUST=expected_exhaust)
        return subprocess.run(['node','-e','const manifest='+json.dumps(left)+';const served='+json.dumps(right)+';\n'+JS_LOCAL+'\n'+JS_SERVED],env=env,capture_output=True,text=True)
    def test_browser_legacy_and_modern(self):
        for expected,local,served in (('',None,None),(DIGEST,DIGEST,DIGEST)):
            result=self.browser(expected,local,served); self.assertEqual(result.returncode,0,result.stderr)
    def test_browser_rejects_bad_receipts(self):
        for expected,local,served in ((DIGEST,None,None),(DIGEST,'d'*64,'d'*64),('',DIGEST,None),('',None,DIGEST),('','bad','bad')):
            with self.subTest(expected=expected,local=local,served=served):
                self.assertNotEqual(self.browser(expected,local,served).returncode,0)
    def test_exhaust_dependency(self):
        self.assertNotIn('a08_exhaust_source_sha256',self.manifest())
        self.assertEqual(self.manifest(exhaust_dependency=True)['a08_exhaust_source_sha256'],hashlib.sha256(b'valid exhaust').hexdigest())
    def test_missing_exhaust_dependency(self):
        for exhaust in (None,b''):
            with self.subTest(exhaust=exhaust),self.assertRaisesRegex(AssertionError,'Missing A08 exhaust'):
                self.manifest(exhaust_dependency=True,exhaust=exhaust)
    def test_public_exhaust(self):
        self.public(DIGEST,DIGEST,DIGEST,DIGEST)
        for expected,served in ((DIGEST,None),(DIGEST,'d'*64),('',DIGEST)):
            with self.subTest(expected=expected,served=served),self.assertRaisesRegex(AssertionError,'Public A08 exhaust'):
                self.public(DIGEST,DIGEST,expected,served)
    def test_browser_exhaust(self):
        result=self.browser(DIGEST,DIGEST,DIGEST,DIGEST,DIGEST,DIGEST)
        self.assertEqual(result.returncode,0,result.stderr)
        for expected,local,served in ((DIGEST,None,None),(DIGEST,DIGEST,None),(DIGEST,DIGEST,'d'*64),('',DIGEST,DIGEST),('bad','bad','bad')):
            with self.subTest(expected=expected,local=local,served=served):
                self.assertNotEqual(self.browser(DIGEST,DIGEST,DIGEST,expected,local,served).returncode,0)
        self.assertNotEqual(self.browser('',None,None,DIGEST,DIGEST,DIGEST).returncode,0)
    def test_fourth_capability_requires_complete_source(self):
        adapter=Path('scripts/ui/BastionStudioAdapter.gd')
        finish=b'const STRUCTURE_FLAG:String="a08_structural_panel_review"\nconst COCKPIT_FLAG:String="a08_cockpit_intake_review"'
        exhaust=b'const FLAG:String="a08_exhaust_conformal_review"'
        prior=b'func _a08_review_key(\nfunc _a08_set_review_mode(\nrevision-cabina'
        adapter.write_bytes(prior)
        self.assertNotIn('a08_exhaust_review',self.manifest(finish=finish,exhaust_dependency=True,exhaust=exhaust))
        adapter.write_bytes(prior+b'\nrevision-motores')
        with self.assertRaisesRegex(AssertionError,'Incomplete exhaust Studio'):
            self.manifest(finish=finish,exhaust_dependency=True,exhaust=exhaust)
        adapter.write_bytes(prior+b'\nrevision-motores\n_a08_exhaust_requested')
        self.assertEqual(self.manifest(finish=finish,exhaust_dependency=True,exhaust=exhaust)['a08_exhaust_review'],'conformal-v1')
        with self.assertRaisesRegex(AssertionError,'Missing predecessor cockpit'):
            self.manifest(finish=b'legacy',exhaust_dependency=True,exhaust=exhaust)

    def test_fourth_browser_capability(self):
        base=dict(a08='V1.10.3 EN REVISION',a08_source_sha256='b'*64,source_commit='a'*40,bundle_sha256='d'*64,a08_finish_source_sha256=DIGEST,a08_exhaust_source_sha256='f'*64,a08_optional_review='structural-v1',a08_cockpit_review='conformal-v1',a08_exhaust_review='conformal-v1')
        env=dict(os.environ,EXPECTED_A08_FINISH=DIGEST,EXPECTED_A08_EXHAUST='f'*64)
        def run(left,right):
            return subprocess.run(['node','-e','const manifest='+json.dumps(left)+';const served='+json.dumps(right)+';\n'+JS_LOCAL+'\n'+JS_SERVED],env=env,capture_output=True,text=True)
        result=run(base,base)
        self.assertEqual(result.returncode,0,result.stderr)
        for k,value in [('a08_exhaust_review','other'),('a08_cockpit_review','other')]:
            bad=dict(base,**{k:value})
            self.assertNotEqual(run(bad,bad).returncode,0)
        bad=dict(base);del bad['a08_exhaust_review']
        self.assertNotEqual(run(base,bad).returncode,0)
    def test_required_fourth_browser_capability(self):
        base=dict(a08='V1.10.3 EN REVISION',a08_source_sha256='b'*64,source_commit='a'*40,bundle_sha256='d'*64,a08_finish_source_sha256=DIGEST,a08_exhaust_source_sha256='f'*64,a08_optional_review='structural-v1',a08_cockpit_review='conformal-v1',a08_exhaust_review='conformal-v1')
        env=dict(os.environ,EXPECTED_A08_FINISH=DIGEST,EXPECTED_A08_EXHAUST='f'*64,EXPECTED_A08_EXHAUST_REVIEW='conformal-v1')
        def run(m):
            return subprocess.run(['node','-e','const manifest='+json.dumps(m)+';const served='+json.dumps(m)+';\n'+JS_LOCAL+'\n'+JS_SERVED],env=env,capture_output=True,text=True)
        self.assertEqual(run(base).returncode,0)
        bad=dict(base);del bad['a08_exhaust_review']
        self.assertNotEqual(run(bad).returncode,0)
        env['EXPECTED_A08_EXHAUST_REVIEW']=''
        self.assertNotEqual(run(base).returncode,0)
        self.assertEqual(run(bad).returncode,0)

    def test_macro_source_contract(self):
        adapter=Path('scripts/ui/BastionStudioAdapter.gd')
        finish=b'const STRUCTURE_FLAG:String="a08_structural_panel_review"\nconst COCKPIT_FLAG:String="a08_cockpit_intake_review"'
        exhaust=b'const FLAG:String="a08_exhaust_conformal_review"'
        prior=b'func _a08_review_key(\nfunc _a08_set_review_mode(\nrevision-cabina\nrevision-motores\n_a08_exhaust_requested'
        macro=b'\nfunc _a08_engine_bounds()\nvar a08_view:Variant=\n_a08_look("engines")\nresult["focus"]="engines"'
        adapter.write_bytes(prior)
        self.assertNotIn('a08_engine_macro',self.manifest(finish=finish,exhaust_dependency=True,exhaust=exhaust))
        adapter.write_bytes(prior+macro.split(b'\nvar a08_view')[0])
        with self.assertRaisesRegex(AssertionError,'Incomplete A08 macro camera'):
            self.manifest(finish=finish,exhaust_dependency=True,exhaust=exhaust)
        adapter.write_bytes(prior+macro)
        self.assertEqual(self.manifest(finish=finish,exhaust_dependency=True,exhaust=exhaust)['a08_engine_macro'],'rear-pair-v1')

    def test_macro_browser_contract(self):
        base=dict(a08='V1.10.3 EN REVISION',a08_source_sha256='b'*64,source_commit='a'*40,bundle_sha256='d'*64,a08_finish_source_sha256=DIGEST,a08_exhaust_source_sha256='f'*64,a08_optional_review='structural-v1',a08_cockpit_review='conformal-v1',a08_exhaust_review='conformal-v1',a08_engine_macro='rear-pair-v1')
        env=dict(os.environ,EXPECTED_A08_FINISH=DIGEST,EXPECTED_A08_EXHAUST='f'*64,EXPECTED_A08_ENGINE_MACRO='rear-pair-v1')
        def run(left,right):
            return subprocess.run(['node','-e','const manifest='+json.dumps(left)+';const served='+json.dumps(right)+';\n'+JS_LOCAL+'\n'+JS_SERVED],env=env,capture_output=True,text=True)
        result=run(base,base)
        self.assertEqual(result.returncode,0,result.stderr)
        bad=dict(base);del bad['a08_engine_macro']
        self.assertNotEqual(run(bad,bad).returncode,0)
        self.assertNotEqual(run(base,bad).returncode,0)
        wrong=dict(base,a08_engine_macro='other')
        self.assertNotEqual(run(wrong,wrong).returncode,0)
        no_exhaust=dict(base);del no_exhaust['a08_exhaust_review']
        self.assertNotEqual(run(no_exhaust,no_exhaust).returncode,0)

    def test_neutral_source_contract(self):
        adapter=Path('scripts/ui/BastionStudioAdapter.gd')
        finish=b'const STRUCTURE_FLAG:String="a08_structural_panel_review"\nconst COCKPIT_FLAG:String="a08_cockpit_intake_review"'
        exhaust=b'const FLAG:String="a08_exhaust_conformal_review"'
        adapter.write_bytes(b'func _a08_review_key(\nfunc _a08_set_review_mode(\nrevision-cabina\nrevision-motores\n_a08_exhaust_requested')
        info=self.manifest(finish=finish,exhaust_dependency=True,exhaust=exhaust)
        self.assertNotIn('a08_neutral_review',info)
        with Path(MODEL).open('ab') as f:f.write(b'\npreload("res://'+NEUTRAL.encode()+b'")')
        def run():
            result={};exec(BUILD,dict(Path=Path,hashlib=hashlib,re=re,info=result));return result
        with self.assertRaisesRegex(AssertionError,'Missing A08 neutral panel dependency'):run()
        Path(NEUTRAL).write_bytes(b'const FLAG:String="a08_neutral_panel_finish_review"')
        self.assertNotIn('a08_neutral_review',run())
        with adapter.open('ab') as f:f.write(b'\nrevision-paneles')
        with self.assertRaisesRegex(AssertionError,'Incomplete A08 neutral Studio'):run()
        with adapter.open('ab') as f:f.write(b'\n_a08_neutral_requested\nA08NeutralReview.FLAG')
        result=run()
        self.assertEqual(result['a08_neutral_review'],'neutral-v1')
        self.assertEqual(result['a08_neutral_source_sha256'],hashlib.sha256(Path(NEUTRAL).read_bytes()).hexdigest())

    def test_neutral_browser_contract(self):
        base=dict(a08='V1.10.3 EN REVISION',a08_source_sha256='b'*64,source_commit='a'*40,bundle_sha256='d'*64,a08_finish_source_sha256=DIGEST,a08_exhaust_source_sha256='f'*64,a08_optional_review='structural-v1',a08_cockpit_review='conformal-v1',a08_exhaust_review='conformal-v1',a08_neutral_review='neutral-v1',a08_neutral_source_sha256='e'*64)
        env=dict(os.environ,EXPECTED_A08_FINISH=DIGEST,EXPECTED_A08_EXHAUST='f'*64,EXPECTED_A08_NEUTRAL='e'*64,EXPECTED_A08_NEUTRAL_REVIEW='neutral-v1')
        def run(left,right):
            return subprocess.run(['node','-e','const manifest='+json.dumps(left)+';const served='+json.dumps(right)+';\n'+JS_LOCAL+'\n'+JS_SERVED],env=env,capture_output=True,text=True)
        result=run(base,base)
        self.assertEqual(result.returncode,0,result.stderr)
        for key in ('a08_neutral_review','a08_neutral_source_sha256','a08_exhaust_review'):
            bad=dict(base);del bad[key]
            self.assertNotEqual(run(bad,bad).returncode,0)
            self.assertNotEqual(run(base,bad).returncode,0)

    def test_wing_source_contract(self):
        adapter=Path('scripts/ui/BastionStudioAdapter.gd')
        finish=b'const STRUCTURE_FLAG:String="a08_structural_panel_review"\nconst COCKPIT_FLAG:String="a08_cockpit_intake_review"'
        exhaust=b'const FLAG:String="a08_exhaust_conformal_review"'
        adapter.write_bytes(b'func _a08_review_key(\nfunc _a08_set_review_mode(\nrevision-cabina\nrevision-motores\n_a08_exhaust_requested\nrevision-paneles\n_a08_neutral_requested\nA08NeutralReview.FLAG')
        self.manifest(finish=finish,exhaust_dependency=True,exhaust=exhaust)
        Path(NEUTRAL).write_bytes(b'const FLAG:String="a08_neutral_panel_finish_review"')
        paths=[["scripts/ui/A08SeatedWingJoinReview.gd","a08_wing_seated_source_sha256","a08_seated_wing_join_review"],["scripts/ui/A08WingJoinFinishReview.gd","a08_wing_source_sha256","a08_wing_join_detail_review"]]
        with Path(MODEL).open('ab') as stream:
            for path in [NEUTRAL,paths[0][0]]:
                stream.write(b'\npreload("res://'+path.encode()+b'")')
        def run():
            result={};exec(BUILD,dict(Path=Path,hashlib=hashlib,re=re,info=result));return result
        with self.assertRaisesRegex(AssertionError,'Incomplete A08 wing model'):run()
        with Path(MODEL).open('ab') as stream:stream.write(b'\npreload("res://'+paths[1][0].encode()+b'")')
        with self.assertRaisesRegex(AssertionError,'Missing A08 wing dependency'):run()
        for path,key,flag in paths:
            Path(path).write_bytes(('const FLAG:String="'+flag+'"').encode())
        self.assertNotIn('a08_wing_review',run())
        with adapter.open('ab') as stream:stream.write(b'\nrevision-alas')
        with self.assertRaisesRegex(AssertionError,'Incomplete A08 wing Studio'):run()
        with adapter.open('ab') as stream:stream.write(b'\n_a08_wing_requested\nA08WingReview.FLAG\nA08SeatedWingReview.FLAG')
        info=run()
        self.assertEqual(info['a08_wing_review'],'wing-v1')
        for path,key,flag in paths:self.assertEqual(info[key],hashlib.sha256(Path(path).read_bytes()).hexdigest())
        # Seventh mode depends on the exact sixth mode and actual module.
        self.assertNotIn('a08_ventral_review',info)
        with adapter.open('ab') as stream:stream.write(b'\nrevision-ventral')
        with self.assertRaisesRegex(AssertionError,'Incomplete A08 ventral Studio'):run()
        with adapter.open('ab') as stream:stream.write(b'\nres://scripts/ui/A08VentralServiceReview.gd\n_a08_ventral_requested\nA08VentralReview.FLAG\nA08VentralReview.apply\n_a08_ventral_fitting_evidence')
        with self.assertRaisesRegex(AssertionError,'Missing A08 ventral dependency'):run()
        ventral=Path('scripts/ui/A08VentralServiceReview.gd')
        ventral.write_bytes(b'wrong module')
        with self.assertRaisesRegex(AssertionError,'Wrong A08 ventral source'):run()
        ventral.write_bytes(b'const FLAG:String="a08_ventral_service_review"')
        actual=run()
        self.assertEqual(actual['a08_ventral_review'],'ventral-v1')
        self.assertEqual(actual['a08_ventral_source_sha256'],hashlib.sha256(ventral.read_bytes()).hexdigest())
        adapter.write_bytes(adapter.read_bytes().replace(b'revision-alas',b'not-wing'))
        with self.assertRaisesRegex(AssertionError,'Missing wing predecessor'):run()

    def test_wing_browser_contract(self):
        base=dict(a08='V1.10.3 EN REVISION',a08_source_sha256='b'*64,source_commit='a'*40,bundle_sha256='d'*64,a08_finish_source_sha256=DIGEST,a08_exhaust_source_sha256='f'*64,a08_optional_review='structural-v1',a08_cockpit_review='conformal-v1',a08_exhaust_review='conformal-v1',a08_neutral_review='neutral-v1',a08_neutral_source_sha256='e'*64,a08_wing_review='wing-v1',a08_wing_source_sha256='1'*64,a08_wing_seated_source_sha256='2'*64)
        env=dict(os.environ,EXPECTED_A08_WING='1'*64,EXPECTED_A08_WING_SEATED='2'*64,EXPECTED_A08_WING_REVIEW='wing-v1')
        def run(left,right):
            return subprocess.run(['node','-e','const manifest='+json.dumps(left)+';const served='+json.dumps(right)+';\n'+JS_LOCAL+'\n'+JS_SERVED],env=env,capture_output=True,text=True)
        valid=run(base,base)
        self.assertEqual(valid.returncode,0,valid.stderr)
        for key in ('a08_wing_review','a08_wing_source_sha256','a08_wing_seated_source_sha256','a08_neutral_review'):
            bad=dict(base);del bad[key]
            self.assertNotEqual(run(bad,bad).returncode,0)
            self.assertNotEqual(run(base,bad).returncode,0)
        for key in ('a08_wing_source_sha256','a08_wing_seated_source_sha256'):
            bad=dict(base);bad[key]='9'*64
            self.assertNotEqual(run(base,bad).returncode,0)
            self.assertNotEqual(run(bad,bad).returncode,0)

    def test_served_package_byte_contract(self):
        helper=section(BROWSER,'async function verifyPackage(', '// A total triangle count could be forged')
        payload=b'actual synthetic Godot package'
        expected=hashlib.sha256(payload).hexdigest()
        script="const {createHash}=require('node:crypto');\n"+helper+"""
(async()=>{
  const good=Buffer.from('actual synthetic Godot package');
  const digest='"""+expected+"""';
  const body=async function*(data){yield data.subarray(0,4);yield data.subarray(4);};
  const ok=await verifyPackage({ok:true,body:body(good)},digest);
  if(ok.sha256!==digest||ok.bytes!==good.length)throw Error('invalid proof');
  for(const [response,expected] of [
      [{ok:true,body:body(Buffer.from('forged'))},digest],
      [{ok:true,body:body(Buffer.alloc(0))},digest],
      [{ok:false,body:body(good)},digest],
      [{ok:true,body:body(good)},'invalid'],
      [{ok:true,body:null},digest]]){
    let rejected=false;
    try{await verifyPackage(response,expected);}catch{rejected=true;}
    if(!rejected)throw Error('accepted invalid package');
  }
})().catch(e=>{console.error(e);process.exitCode=1;});
"""
        result=subprocess.run(['node','-e',script],capture_output=True,text=True)
        self.assertEqual(result.returncode,0,result.stderr)

    def test_wing_hardware_receipt(self):
        helper=section(BROWSER,'function verifyWingFittings(info)', '\nmodule.exports=')
        script=helper+"""
const names=[['LeadingEdgeArmor','ReviewLeadingJoint'],['DorsalShoulder','ReviewShoulderService'],['OuterWing','ReviewOuterService']];
const parts=[-1,1].flatMap(side=>names.map(([support,name])=>({path:'Airframe/Wing_'+side+'/'+support+'/'+name,triangles:28,vertices:84,uv_count:84,opaque:true,visible:true,support_visible:true,albedo_size:[64,64],roughness_size:[64,64]})));
const good={wing_fittings:{parts,triangles:168,materials:2,atlases:2,visible_count:6}};
verifyWingFittings(good);
const cases=[
  x=>delete x.wing_fittings,
  x=>x.wing_fittings.parts.pop(),
  x=>x.wing_fittings.parts[1].path=x.wing_fittings.parts[0].path,
  x=>x.wing_fittings.parts[0].visible=false,
  x=>x.wing_fittings.parts[0].support_visible=false,
  x=>x.wing_fittings.parts[0].uv_count=0,
  x=>x.wing_fittings.parts[0].opaque=false,
  x=>x.wing_fittings.parts[0].albedo_size=[128,128],
  x=>x.wing_fittings.atlases=6
];
for(const mutate of cases){
  const bad=JSON.parse(JSON.stringify(good));mutate(bad);
  let rejected=false;try{verifyWingFittings(bad);}catch{rejected=true;}
  if(!rejected)throw Error('accepted invalid wing hardware');
}
"""
        result=subprocess.run(['node','-e',script],capture_output=True,text=True)
        self.assertEqual(result.returncode,0,result.stderr)

    def test_projected_wing_raster_filter(self):
        rect=section(BROWSER,'function a08ValidRect(', 'async function auditA08NativeControls(')
        raster=section(BROWSER,'function compareA08WingRaster(', '// Independent byte proof;')
        script=rect+raster+"""
const assert=require('node:assert/strict');
const width=240,height=200,canvas={x:0,y:0,width,height};
const frame=()=>{const data=Buffer.alloc(width*height*4);for(let i=0;i<data.length;i+=4){data[i]=(i/4)%251;data[i+1]=81;data[i+2]=111;data[i+3]=255;}return {width,height,data};};
const holder=[.1,.1,.9,.9];
const parts=Array.from({length:6},(_,i)=>({path:'part'+i,screen_rect:[.15+i*.1,.35,.19+i*.1,.39]}));
const neutral={model_holder:holder},wing={model_holder:holder,wing_fittings:{holder,parts}};
const before=frame(),after=frame();
function change(image,x,y,w,h){for(let v=y;v<y+h;v++)for(let u=x;u<x+w;u++){const i=(v*width+u)*4;image.data[i+1]=200;}}
change(after,37,71,7,7);
const valid=compareA08WingRaster(before,after,neutral,wing,canvas);
assert.equal(valid.inside,49);assert.equal(valid.outside,0);
const uiOnly=frame();change(uiOnly,0,0,20,15);
assert.throws(()=>compareA08WingRaster(before,uiOnly,neutral,wing,canvas),/not local/);
const nonlocal=frame();change(nonlocal,37,71,7,7);change(nonlocal,80,120,10,10);
assert.throws(()=>compareA08WingRaster(before,nonlocal,neutral,wing,canvas),/not local/);
const wrongHolder={...neutral,model_holder:[.2,.1,.9,.9]};
assert.throws(()=>compareA08WingRaster(before,after,wrongHolder,wing,canvas),/changed viewport/);
const invalid={...wing,wing_fittings:{holder,parts:parts.map((p,i)=>i===0?{...p,screen_rect:[0,0,.1,.1]}:p)}};
assert.throws(()=>compareA08WingRaster(before,after,neutral,invalid,canvas),/Invalid projected/);
"""
        result=subprocess.run(['node','-e',script],capture_output=True,text=True)
        self.assertEqual(result.returncode,0,result.stderr)

    def test_native_pointer_geometry_filters(self):
        helper=section(BROWSER,'function a08ValidRect(', 'async function auditA08NativeControls(')
        script=helper+"""
const assert=require('node:assert/strict');
const b={x:10,y:20,width:800,height:400};
assert.deepEqual(a08Center([0.2,0.25,0.4,0.75],b),{x:250.00000000000003,y:220});
assert.equal(a08Inside([0,0,1,1]),true);
assert.equal(a08Inside([0,-0.1,1,1]),false);
assert.equal(a08Inside([0,0,0,1]),false);
const bar={rect:[.95,.1,.98,.9],value:0,min:0,max:1000,page:300};
const down=a08ScrollbarDrag(bar,b,1);
assert(down.end>down.start);
const up=a08ScrollbarDrag({...bar,value:700},b,-1);
assert(up.end<up.start);
for(const invalid of [null,{...bar,page:1000},{...bar,rect:[0,0,2,1]}])assert.throws(()=>a08ScrollbarDrag(invalid,b,1));
assert.throws(()=>a08ScrollbarDrag(bar,b,-1));
"""
        result=subprocess.run(['node','-e',script],capture_output=True,text=True)
        self.assertEqual(result.returncode,0,result.stderr)

    def test_actual_browser_runtime_filters(self):
        helper=section(BROWSER,'function observeA08Canvas(', '// Native Godot Control coordinates')
        script="const {createHash}=require('node:crypto');\n"+helper+"""
const assert=require('node:assert/strict');
class GL{
  drawArrays(...args){return args;}
  drawElements(){throw Error('native failure');}
}
class Canvas{
  constructor(id){this.id=id;this.context=new GL();this.handlers={};}
  getContext(type){return type==='webgl2'?this.context:null;}
  addEventListener(name,fn){this.handlers[name]=fn;}
}
const host={HTMLCanvasElement:Canvas,WebGL2RenderingContext:GL};
observeA08Canvas(host);
const canvas=new Canvas('canvas'),other=new Canvas('other');
const gl=canvas.getContext('webgl2');
assert.equal(canvas.getContext('webgl2'),gl);
assert.equal(other.getContext('webgl2').drawArrays(1).length,1);
assert.equal(host.__a08CanvasAudit.draws,0);
assert.deepEqual(gl.drawArrays(1,2,3),[1,2,3]);
assert.throws(()=>gl.drawElements(),/native failure/);
assert.equal(host.__a08CanvasAudit.draws,1);
assert.equal(host.__a08CanvasAudit.contexts,1);
canvas.handlers.webglcontextlost();
assert.equal(host.__a08CanvasAudit.lost,1);
const start={contexts:1,draws:16,lost:0},end={contexts:1,draws:32,lost:0};
assert.equal(verifyA08Render(start,end).delta,16);
for(const invalid of [{...end,draws:31},{...end,contexts:2},{...end,lost:1},null]){
  assert.throws(()=>verifyA08Render(start,invalid),/not sustained/);
}
(async()=>{
  const base='https://example.test/Tarvoka/',source='a'.repeat(40),bytes=Buffer.from('exact native package');
  const digest=createHash('sha256').update(bytes).digest('hex');
  const response={url:()=>base+'index.pck?rev='+source,status:()=>200,fromServiceWorker:()=>false,body:async()=>bytes};
  const result=await verifyBrowserPackage(response,digest,base,source);
  assert.equal(result.bytes,bytes.length);
  for(const bad of [{...response,url:()=>base+'other.pck'},{...response,url:()=> 'https://other.test/Tarvoka/index.pck'},{...response,url:()=>base+'index.pck?rev=wrong'},{...response,status:()=>206},{...response,fromServiceWorker:()=>true},{...response,body:async()=>Buffer.alloc(0)},{...response,body:async()=>Buffer.from('forged')}]){
    await assert.rejects(()=>verifyBrowserPackage(bad,digest,base,source));
  }
  const {EventEmitter}=require('node:events');
  class FakeNetwork extends EventEmitter{
    async send(method,args){
      if(method==='Network.enable')assert(args.maxResourceBufferSize>=128*1024*1024);
      if(method==='Network.getResponseBody')return {body:bytes.toString('base64'),base64Encoded:args.requestId!=='nonbinary'};
    }
  }
  const agent=new FakeNetwork(),loaded=await watchA08Packages(agent,source,digest,base);
  const receive=(id,extra={})=>agent.emit('Network.responseReceived',{requestId:id,response:{url:base+'index.pck',status:200,...extra}});
  const finish=id=>agent.emit('Network.loadingFinished',{requestId:id});
  receive('other',{url:base+'index.wasm'});finish('other');assert.equal(loaded.length,0);
  receive('exact');finish('exact');assert.equal((await requireA08Package(loaded,0)).bytes,bytes.length);
  receive('cached',{fromDiskCache:true});finish('cached');await assert.rejects(()=>requireA08Package(loaded,1),/cached/);
  receive('nonbinary');finish('nonbinary');await assert.rejects(()=>requireA08Package(loaded,2),/binary/);
  receive('failed');agent.emit('Network.loadingFailed',{requestId:'failed',errorText:'test failure'});await assert.rejects(()=>requireA08Package(loaded,3),/test failure/);
  await assert.rejects(()=>requireA08Package(loaded,0),/exactly one/);
})().catch(e=>{console.error(e);process.exitCode=1;});
"""
        result=subprocess.run(['node','-e',script],capture_output=True,text=True)
        self.assertEqual(result.returncode,0,result.stderr)

    def test_production_preview_keeps_public_gates(self):
        a08=WORKFLOW.index('      - name: Verify A08 in the same native WebGL Studio')
        engineer=WORKFLOW.index('      - name: Capture real Engineer WebGL canvas in Chromium')
        deploy=WORKFLOW.index('\n  deploy:')
        self.assertLess(a08,engineer)
        self.assertIn('npm install --no-save playwright-core pngjs',WORKFLOW[a08:engineer])
        self.assertIn('test "$EXPECTED_A08_WING_REVIEW" = wing-v1',WORKFLOW[a08:engineer])
        self.assertIn('name: tarvoka-a08-priority-candidate-package',WORKFLOW[a08:engineer])
        self.assertIn("github.event_name == 'pull_request' && steps.studio_identity.outputs.source_commit == github.event.pull_request.head.sha",WORKFLOW[a08:engineer])
        self.assertNotIn('qa/a08-wing-web-priority-20261207',WORKFLOW)
        self.assertNotIn('staging/a08-wing-guard-three-comparisons-20261207',WORKFLOW)
        self.assertNotIn('integration/a08-wing-web-provenance-20261207',WORKFLOW)
        # A08 and its evidence gates deliberately moved before Engineer.
        # Verify every required production gate across the complete pre-deploy span.
        later=WORKFLOW[a08:deploy]
        for gate in ["Verify real Guard grip entry in desktop and mobile WebGL","Verify actual Guard experimental comparison pointer input","Archive real Guard experimental WebGL pointer comparison","Preserve tested Guard browser replay for public deployment","Archive actual Guard WebGL entry evidence","Verify actual medical model on desktop and landscape mobile","Verify actual V97 sniper on desktop and landscape mobile","Archive actual V97 sniper browser evidence","Independently verify actual medical PNGs and native bundle before deployment","Preserve independent medical auditor and exact pre-deploy receipt","Archive exact medical WebGL proof and reusable test","Verify actual logistic model in desktop and landscape mobile WebGL","Archive exact logistic browser evidence","Archive V95 candidate browser evidence","Archive real G05 WebGL evidence","Verify A02 direct links in the real shared WebGL studio","Verify M01 in the actual shared WebGL studio and archive reusable proof","Archive exact M01 reusable WebGL proof","Verify M07 in the actual shared WebGL Studio","Archive M07 candidate native WebGL evidence","Archive verified M07 review bundle without public deployment","Verify M03 in the actual shared WebGL Studio","Archive M03 candidate native WebGL evidence","Verify A07 is the actual native fighter in unified WebGL","Verify A08 in the same native WebGL Studio","Preserve exact A08 browser replay for public deployment","Archive A08 shared native and browser evidence","Archive real A07 unified WebGL proof","Archive A02 shared native selector and controls evidence","Archive A02 shared browser proof","Archive native destroyer WebGL evidence","Archive M01 native WebGL evidence","Upload GitHub Pages web site"]:
            self.assertIn('      - name: '+gate,later)
        self.assertIn("if: github.event_name != 'pull_request' && (github.ref == 'refs/heads/main' || github.event_name == 'workflow_run')",WORKFLOW[deploy:])
        self.assertIn('timeout-minutes: 90',WORKFLOW)

    def test_ventral_replay_wiring(self):
        for key,env in [('a08_ventral_source_sha256','EXPECTED_A08_VENTRAL'),('a08_ventral_review','EXPECTED_A08_VENTRAL_REVIEW')]:
            self.assertEqual(WORKFLOW.count(key+': ${{ steps.studio_identity.outputs.'+key+' }}'),1)
            self.assertEqual(WORKFLOW.count(env+': ${{ needs.build.outputs.'+key+' }}'),2)
        build=section(WORKFLOW,'      - name: Verify A08 in the same native WebGL Studio','      - name: Preserve exact A08 browser replay for public deployment')
        public=section(WORKFLOW,'      - name: Confirm A08 opens in the actual public all-unit Studio','      - name: Archive actual PUBLIC A08 desktop and mobile evidence')
        for marker in ('node build/qa/a08-browser/check-ventral.cjs','files+=(check-ventral.cjs ventral/receipt.json)','sha256sum -c SHA256SUMS','replay_sha256=%s'):
            self.assertIn(marker,build)
        for marker in ('EXPECTED_A08_REPLAY','sha256sum -c SHA256SUMS','check-ventral.cjs
        for key,env in [('a08_wing_seated_source_sha256','EXPECTED_A08_WING_SEATED'),('a08_wing_source_sha256','EXPECTED_A08_WING'),('a08_wing_review','EXPECTED_A08_WING_REVIEW')]:
            self.assertEqual(WORKFLOW.count(key+': ${{ steps.studio_identity.outputs.'+key+' }}'),1)
            self.assertEqual(WORKFLOW.count(env+': ${{ needs.build.outputs.'+key+' }}'),2)
        self.assertEqual(WORKFLOW.count('a08_neutral_review: ${{ steps.studio_identity.outputs.a08_neutral_review }}'),1)
        self.assertEqual(WORKFLOW.count('EXPECTED_A08_NEUTRAL_REVIEW: ${{ needs.build.outputs.a08_neutral_review }}'),2)
        self.assertEqual(WORKFLOW.count('a08_engine_macro: ${{ steps.studio_identity.outputs.a08_engine_macro }}'),1)
        self.assertEqual(WORKFLOW.count('EXPECTED_A08_ENGINE_MACRO: ${{ steps.studio_identity.outputs.a08_engine_macro }}'),1)
        self.assertEqual(WORKFLOW.count('EXPECTED_A08_ENGINE_MACRO: ${{ needs.build.outputs.a08_engine_macro }}'),2)
        self.assertEqual(WORKFLOW.count('a08_finish_source_sha256: ${{ steps.studio_identity.outputs.a08_finish_source_sha256 }}'),1)
        self.assertEqual(WORKFLOW.count('EXPECTED_A08_FINISH: ${{ steps.studio_identity.outputs.a08_finish_source_sha256 }}'),1)
        self.assertEqual(WORKFLOW.count('EXPECTED_A08_FINISH: ${{ needs.build.outputs.a08_finish_source_sha256 }}'),2)
        self.assertIn("output.write('a08_finish_source_sha256=' + info.get('a08_finish_source_sha256', '')",WORKFLOW)
        self.assertEqual(WORKFLOW.count('a08_exhaust_source_sha256: ${{ steps.studio_identity.outputs.a08_exhaust_source_sha256 }}'),1)
        self.assertEqual(WORKFLOW.count('EXPECTED_A08_EXHAUST: ${{ needs.build.outputs.a08_exhaust_source_sha256 }}'),2)
        self.assertIn("output.write('a08_exhaust_source_sha256=' + info.get('a08_exhaust_source_sha256', '')",WORKFLOW)


if __name__=='__main__': unittest.main()
,'ventral/receipt.json
        for key,env in [('a08_wing_seated_source_sha256','EXPECTED_A08_WING_SEATED'),('a08_wing_source_sha256','EXPECTED_A08_WING'),('a08_wing_review','EXPECTED_A08_WING_REVIEW')]:
            self.assertEqual(WORKFLOW.count(key+': ${{ steps.studio_identity.outputs.'+key+' }}'),1)
            self.assertEqual(WORKFLOW.count(env+': ${{ needs.build.outputs.'+key+' }}'),2)
        self.assertEqual(WORKFLOW.count('a08_neutral_review: ${{ steps.studio_identity.outputs.a08_neutral_review }}'),1)
        self.assertEqual(WORKFLOW.count('EXPECTED_A08_NEUTRAL_REVIEW: ${{ needs.build.outputs.a08_neutral_review }}'),2)
        self.assertEqual(WORKFLOW.count('a08_engine_macro: ${{ steps.studio_identity.outputs.a08_engine_macro }}'),1)
        self.assertEqual(WORKFLOW.count('EXPECTED_A08_ENGINE_MACRO: ${{ steps.studio_identity.outputs.a08_engine_macro }}'),1)
        self.assertEqual(WORKFLOW.count('EXPECTED_A08_ENGINE_MACRO: ${{ needs.build.outputs.a08_engine_macro }}'),2)
        self.assertEqual(WORKFLOW.count('a08_finish_source_sha256: ${{ steps.studio_identity.outputs.a08_finish_source_sha256 }}'),1)
        self.assertEqual(WORKFLOW.count('EXPECTED_A08_FINISH: ${{ steps.studio_identity.outputs.a08_finish_source_sha256 }}'),1)
        self.assertEqual(WORKFLOW.count('EXPECTED_A08_FINISH: ${{ needs.build.outputs.a08_finish_source_sha256 }}'),2)
        self.assertIn("output.write('a08_finish_source_sha256=' + info.get('a08_finish_source_sha256', '')",WORKFLOW)
        self.assertEqual(WORKFLOW.count('a08_exhaust_source_sha256: ${{ steps.studio_identity.outputs.a08_exhaust_source_sha256 }}'),1)
        self.assertEqual(WORKFLOW.count('EXPECTED_A08_EXHAUST: ${{ needs.build.outputs.a08_exhaust_source_sha256 }}'),2)
        self.assertIn("output.write('a08_exhaust_source_sha256=' + info.get('a08_exhaust_source_sha256', '')",WORKFLOW)


if __name__=='__main__': unittest.main()
,'node /tmp/a08-tested/check-ventral.cjs','test -s "$A08_VENTRAL_EVIDENCE_DIR/receipt.json"'):
            self.assertIn(marker,public)
        self.assertLess(public.index('sha256sum -c SHA256SUMS'),public.index('node /tmp/a08-tested/check-ventral.cjs'))
        self.assertIn('a08_replay_sha256: ${{ steps.a08_browser.outputs.replay_sha256 }}',WORKFLOW)

    def test_workflow_wiring(self):
        for key,env in [('a08_wing_seated_source_sha256','EXPECTED_A08_WING_SEATED'),('a08_wing_source_sha256','EXPECTED_A08_WING'),('a08_wing_review','EXPECTED_A08_WING_REVIEW')]:
            self.assertEqual(WORKFLOW.count(key+': ${{ steps.studio_identity.outputs.'+key+' }}'),1)
            self.assertEqual(WORKFLOW.count(env+': ${{ needs.build.outputs.'+key+' }}'),2)
        self.assertEqual(WORKFLOW.count('a08_neutral_review: ${{ steps.studio_identity.outputs.a08_neutral_review }}'),1)
        self.assertEqual(WORKFLOW.count('EXPECTED_A08_NEUTRAL_REVIEW: ${{ needs.build.outputs.a08_neutral_review }}'),2)
        self.assertEqual(WORKFLOW.count('a08_engine_macro: ${{ steps.studio_identity.outputs.a08_engine_macro }}'),1)
        self.assertEqual(WORKFLOW.count('EXPECTED_A08_ENGINE_MACRO: ${{ steps.studio_identity.outputs.a08_engine_macro }}'),1)
        self.assertEqual(WORKFLOW.count('EXPECTED_A08_ENGINE_MACRO: ${{ needs.build.outputs.a08_engine_macro }}'),2)
        self.assertEqual(WORKFLOW.count('a08_finish_source_sha256: ${{ steps.studio_identity.outputs.a08_finish_source_sha256 }}'),1)
        self.assertEqual(WORKFLOW.count('EXPECTED_A08_FINISH: ${{ steps.studio_identity.outputs.a08_finish_source_sha256 }}'),1)
        self.assertEqual(WORKFLOW.count('EXPECTED_A08_FINISH: ${{ needs.build.outputs.a08_finish_source_sha256 }}'),2)
        self.assertIn("output.write('a08_finish_source_sha256=' + info.get('a08_finish_source_sha256', '')",WORKFLOW)
        self.assertEqual(WORKFLOW.count('a08_exhaust_source_sha256: ${{ steps.studio_identity.outputs.a08_exhaust_source_sha256 }}'),1)
        self.assertEqual(WORKFLOW.count('EXPECTED_A08_EXHAUST: ${{ needs.build.outputs.a08_exhaust_source_sha256 }}'),2)
        self.assertIn("output.write('a08_exhaust_source_sha256=' + info.get('a08_exhaust_source_sha256', '')",WORKFLOW)


if __name__=='__main__': unittest.main()
