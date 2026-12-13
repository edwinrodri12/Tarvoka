const assert=require('node:assert/strict');
const {test}=require('node:test');
const {validate,ENTRY,INTEGRAL_ENTRY,integralCapability}=require('./check_guard_preset_entry_webgl.cjs');
function fixture(){
  const parts=Array.from({length:29},(_,i)=>({name:'part'+i,opaque:true,owner_mask:1<<(i%12),maps:[0,1,2].map(j=>String(100+(i%13)*3+j))}));
  const entry={role:'line',physical:true,lod:8,damage_stage:0,visible_meshes:68,visible_triangles:5720,transparent_surfaces:0,face_finish:{parts:[1,2,3,4]},contacts:[1,2].map(()=>({inside_grip:true,visible:true,wrist_error:0,elbow_error:0})),body_preset_resources:{mask:4095,actor:'42',unique_textures:39,parts}};
  const controls={role:'line',body_preset:{available:true,active:true,mask:4095,full_mask:4095,actor:'42'},last_body_preset_selection:{},face_camera:{actor:'42',active:false}};
  return {entry,controls};
}
test('full entry and canonical URL',()=>{const {entry,controls}=fixture();assert.equal(ENTRY,'?unidad=g01&arte=cuerpo-completo');assert.equal(validate(entry,controls).textures,39);});
for(const [name,mutate] of [
  ['old geometry',e=>e.visible_triangles=5508],['wrong role',e=>e.role='bomber'],['damaged',e=>e.damage_stage=4],['transparent',e=>e.transparent_surfaces=1],['invalid grip',e=>e.contacts[0].wrist_error=.01],['missing layer',e=>e.body_preset_resources.parts.forEach(p=>p.owner_mask&=2047)],['duplicate part',e=>e.body_preset_resources.parts[1].name='part0'],['texture count',e=>e.body_preset_resources.unique_textures=38],['texture alias',e=>e.body_preset_resources.parts.forEach(p=>p.maps=['1','2','3'])],['partial mask',(e,c)=>c.body_preset.mask=2048],['stale actor',(e,c)=>c.body_preset.actor='43'],['fake click',(e,c)=>c.last_body_preset_selection={serial:1}],['wrong camera',(e,c)=>c.face_camera.actor='43']
])test('reject '+name,()=>{const {entry,controls}=fixture();mutate(entry,controls);assert.throws(()=>validate(entry,controls));});

function integralFixture(){
  const {entry,controls}=fixture();
  Object.assign(entry,{visible_meshes:67,visible_triangles:6208,edition:'V2 LOD8 · acabado integral',integral_review:{actor:'42',body_mask:4095,body_textures:39,head_textures:8,parts:[320,176,264,112,112,160,160,12].map((triangles,i)=>({name:'head'+i,triangles,visible:i!==7,mesh:String(200+i),material:String(300+i)}))}});
  controls.integral_preset={available:true,owned:true};
  return {entry,controls};
}
test('integral direct entry with exact live resources',()=>{
  const {entry,controls}=integralFixture();
  assert.equal(validate(entry,controls,true).head_textures,8);
  assert.equal(INTEGRAL_ENTRY,'?unidad=g01&arte=acabado-integral');
});
for(const [name,mutate] of [
  ['old head budget',e=>e.visible_triangles=5720],
  ['wrong revision',e=>e.edition='V2 LOD8 · cuerpo 12/12'],
  ['missing owner',(e,c)=>c.integral_preset.owned=false],
  ['stale head actor',e=>e.integral_review.actor='43'],
  ['partial body',e=>e.integral_review.body_mask=2048],
  ['wrong head textures',e=>e.integral_review.head_textures=11],
  ['wrong head mesh',e=>e.integral_review.parts[0].triangles=100],
  ['visible reflection',e=>e.integral_review.parts[7].visible=true],
  ['duplicate head name',e=>e.integral_review.parts[1].name='head0'],
  ['duplicate head mesh',e=>e.integral_review.parts[1].mesh='200'],
  ['rounded resource id',e=>e.integral_review.parts[0].mesh=200],
  ['overflow resource id',e=>e.integral_review.parts[0].material='9223372036854775808']
])test('reject integral '+name,()=>{const {entry,controls}=integralFixture();mutate(entry,controls);assert.throws(()=>validate(entry,controls,true));});
test('body entry remains independent',()=>{const {entry,controls}=fixture();controls.integral_preset={available:true,owned:true};assert.throws(()=>validate(entry,controls));controls.integral_preset.owned=false;entry.integral_review={actor:'42'};assert.throws(()=>validate(entry,controls));});
const source='scripts/ui/InfantryGuardIntegralReview.gd',digest='a'.repeat(64);
function manifestFixture(){return {guard_dependency_sha256:{[source]:digest},guard_integral_entry:INTEGRAL_ENTRY,guard_integral_sha256:digest};}
test('legacy and complete integral capability',()=>{assert.equal(integralCapability({guard_dependency_sha256:{}}),false);assert.equal(integralCapability(manifestFixture()),true);});
for(const [name,mutate] of [
  ['missing route',m=>delete m.guard_integral_entry],
  ['missing closure',m=>delete m.guard_dependency_sha256[source]],
  ['missing digest',m=>delete m.guard_integral_sha256],
  ['different digest',m=>m.guard_integral_sha256='b'.repeat(64)],
  ['wrong route',m=>m.guard_integral_entry=ENTRY],
  ['invalid source digest',m=>{m.guard_dependency_sha256[source]='bad';m.guard_integral_sha256='bad';}]
])test('reject capability '+name,()=>{const m=manifestFixture();mutate(m);assert.throws(()=>integralCapability(m));});
