'use strict';
const {audit,RASTERS,ART,SUITES,SHARED,HASH_KEYS,TRACE}=require('./a06_cross_evidence.cjs');
const {verifyEntry,REQUIRED}=require('./a06_webgl_contract.cjs');
const test=require('node:test'),assert=require('node:assert/strict');
function fixture(){
  const digest=i=>i.toString(16).padStart(64,'0');
  const expected={staging:'a'.repeat(40),art:'b'.repeat(40),treeDiff:['.github/workflows/a06-native-art-evidence.yml'],shared:Object.fromEntries(SHARED.map((p,i)=>[p,digest(i+1)]))};
  const native={status:'native_pass',source_commit:expected.staging,engine:'4.3.stable.official',suites:SUITES.map(x=>[x,'PASS']),source_sha256:{...expected.shared},a06_raster:Object.fromEntries(RASTERS.map((x,i)=>[x,digest(i+10)]))};
  native.a06_raster.repaired=native.a06_raster.three_quarter;
  const matrix={source_commit:expected.staging,engine:native.engine,suites:SUITES.map(path=>({path,passed:true,exit_code:0,engine_error:false,exception:null})),raster_gates:{a06:{passed:true},a08:{passed:true}}};
  const art={status:'coverage_pass',source_commit:expected.art,review_only:true,artistic_approval:false,android_fps_measured:false,frame_count:38,rgba_sha256:Object.fromEntries(ART.map((x,i)=>[x,digest(i+50)])),budgets:Object.fromEntries([[6,2600],[8,3700],[13,5708]].map(([l,triangles])=>[l,{triangles,meshes:100,materials:10}]))};
  art.rgba_sha256.faction_restored=art.rgba_sha256.faction_0;
  const bundle=digest(99),manifest={source_commit:expected.staging,a06:'V1.2 EN REVISION',bundle_sha256:bundle,...Object.fromEntries(HASH_KEYS.map((k,i)=>[k,expected.shared[SHARED[i]]]))};
  const entry=lod=>({role:'transport_heli',candidate:true,same_selector:true,lod,stage:0,factions:8,damage_states:5,faction:0,meshes:109,triangles:{6:2500,8:3600,13:5500}[lod],transparent:0,actions:[...REQUIRED],livery_size:lod===6?[]:[128,48],near:.5,far:24,depth_ok:true,inside_frame:true,model_holder:[.2,0,1,1]});
  const web={manifest,direct:{sha256:bundle,bytes:1200},reports:[['a06',1280,720,false],['helicoptero_transporte',844,390,true]].map(([alias,width,height,touch])=>({alias,width,height,touch,initial:entry(13),transfer:{sha256:bundle,bytes:1200},initial_png:digest(100),restored_png:digest(101),native:{input:touch?'touch':'mouse',trace:TRACE.map((key,i)=>({key,before:i,after:i+1})),lods:[6,8,13].map(entry),load:{peak_ramp:2.1},move:{peak_rotor:1},wreck:{stage:4,actor:1,main_blade:false,tail_blade:false,smoke:true,fire:true},repaired:{stage:0,actor:1,main_blade:true,tail_blade:true,smoke:false,fire:false}}}))};
  return {native,matrix,art,web,expected};
}
function run(f){return audit(f.native,f.matrix,f.art,f.web,f.expected,verifyEntry);}
test('consistent fixture never certifies artistic or Android approval',()=>{
  const r=run(fixture());assert.equal(r.status,'receipts_consistent_for_visual_review');assert.equal(r.native_suites,13);assert.equal(r.art_frames,38);assert.equal(r.artistic_approval,false);assert.equal(r.android_runtime_tested,false);assert.equal(r.publication_verified,false);
});
const cases=[
  ['foreign art tree',f=>f.expected.treeDiff.push('scripts/ui/UnitModels3D.gd')],
  ['stale native receipt',f=>f.native.source_commit=f.expected.art],
  ['missing native suite',f=>f.matrix.suites.pop()],
  ['failed native suite',f=>f.matrix.suites[0].passed=false],
  ['native engine errors',f=>f.matrix.suites[0].engine_error=true],
  ['failed A08 raster gate',f=>f.matrix.raster_gates.a08.passed=false],
  ['broken exact repair',f=>f.native.a06_raster.repaired='c'.repeat(64)],
  ['old art source',f=>f.art.source_commit=f.expected.staging],
  ['missing art frame',f=>delete f.art.rgba_sha256.macro_rotor],
  ['duplicate faction',f=>f.art.rgba_sha256.faction_1=f.art.rgba_sha256.faction_0],
  ['overbudget art',f=>f.art.budgets['13'].triangles=5801],
  ['old web source',f=>f.web.manifest.source_commit=f.expected.art],
  ['different model source',f=>f.web.manifest.a06_source_sha256='c'.repeat(64)],
  ['wrong independent source',f=>f.expected.shared[SHARED[0]]='c'.repeat(64)],
  ['wrong direct package',f=>f.web.direct.sha256='c'.repeat(64)],
  ['different transfer',f=>f.web.reports[1].transfer.bytes++],
  ['missing touch variant',f=>f.web.reports.pop()],
  ['fake action sequence',f=>f.web.reports[0].native.trace[1].after++],
  ['failed LOD',f=>f.web.reports[0].native.lods[1].triangles=3801],
  ['wrong actor repaired',f=>f.web.reports[1].native.repaired.actor=2],
  ['smoke after repair',f=>f.web.reports[1].native.repaired.smoke=true],
  ['premature art approval',f=>f.art.artistic_approval=true]
];
for(const [name,mutate] of cases)test('rejects '+name,()=>{const f=fixture();mutate(f);assert.throws(()=>run(f));});
