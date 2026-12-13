const assert=require('node:assert/strict');
const {test}=require('node:test');
const {validate,ENTRY,packageReceipt}=require('./check_guard_preset_entry_webgl.cjs');
const crypto=require('node:crypto');
function fixture(){
  const names=[['FaccionCinturon',1],['V2_CorazaPectoralHermetica',16],['V2_MochilaOrganica',32],['ReceptorFusil',8],['CulataFusil',8],['OpticaFusil',8],['V2_GuardamanosFusil',8]];
  for(const side of [-1,1])for(const [stem,mask] of [['Hombrera',2],['V2_Suela',4],['Rodillera',65],['BolsilloPierna',65],['V2_MusloTaper',128],['V2_PantorrillaTaper',128],['V3_IdentidadRodillaMapa',256],['V2_BotaMoldeada',512],['V2_PunteraProtegida',1024],['V2_MangaCerrada',2048],['V2_AntebrazoCerrado',2048]])names.push([stem+'_'+side,mask]);
  const parts=names.map(([name,owner_mask],i)=>({name,opaque:true,owner_mask,id:String(i+1),mesh:String(1000+i),material:String(2000+i),triangles:24,normal_enabled:true,maps:[0,1,2].map(j=>String(100+(i%13)*3+j))}));
  const entry={role:'line',physical:true,lod:8,damage_stage:0,visible_meshes:68,visible_triangles:5720,transparent_surfaces:0,face_finish:{parts:[1,2,3,4]},contacts:[1,2].map(()=>({inside_grip:true,visible:true,wrist_error:0,elbow_error:0})),body_preset_resources:{mask:4095,actor:'42',unique_textures:39,parts}};
  const controls={role:'line',body_preset:{available:true,active:true,mask:4095,full_mask:4095,actor:'42'},last_body_preset_selection:{},face_camera:{actor:'42',active:false}};
  return {entry,controls};
}
test('full entry and canonical URL',()=>{const {entry,controls}=fixture();assert.equal(ENTRY,'?unidad=g01&arte=cuerpo-completo');assert.equal(validate(entry,controls).textures,39);});
for(const [name,mutate] of [
  ['old geometry',e=>e.visible_triangles=5508],['wrong role',e=>e.role='bomber'],['damaged',e=>e.damage_stage=4],['transparent',e=>e.transparent_surfaces=1],['invalid grip',e=>e.contacts[0].wrist_error=.01],['missing layer',e=>e.body_preset_resources.parts.forEach(p=>p.owner_mask&=2047)],['duplicate part',e=>e.body_preset_resources.parts[1].name=e.body_preset_resources.parts[0].name],['texture count',e=>e.body_preset_resources.unique_textures=38],['texture alias',e=>e.body_preset_resources.parts.forEach(p=>p.maps=['1','2','3'])],['partial mask',(e,c)=>c.body_preset.mask=2048],['stale actor',(e,c)=>c.body_preset.actor='43'],['fake click',(e,c)=>c.last_body_preset_selection={serial:1}],['wrong camera',(e,c)=>c.face_camera.actor='43']
])test('reject '+name,()=>{const {entry,controls}=fixture();mutate(entry,controls);assert.throws(()=>validate(entry,controls));});

for(const [name,mutate] of [
  ['unknown part',e=>e.body_preset_resources.parts[0].name='Unexpected'],
  ['wrong individual owner despite complete union',e=>e.body_preset_resources.parts[1].owner_mask=17],
  ['duplicate mesh instance',e=>e.body_preset_resources.parts[1].id=e.body_preset_resources.parts[0].id],
  ['invalid signed ID',e=>e.body_preset_resources.parts[1].mesh='9223372036854775808'],
  ['numeric material ID',e=>e.body_preset_resources.parts[1].material=22],
  ['missing one map while other layers retain count',e=>e.body_preset_resources.parts[1].maps[0]=''],
  ['aliased maps',e=>e.body_preset_resources.parts[1].maps[0]=e.body_preset_resources.parts[1].maps[1]],
  ['normal mapping disabled',e=>e.body_preset_resources.parts[1].normal_enabled=false],
  ['zero triangles',e=>e.body_preset_resources.parts[1].triangles=0],
  ['overflow actor',(e,c)=>{e.body_preset_resources.actor=c.body_preset.actor=c.face_camera.actor='-9223372036854775809';}]
])test('reject '+name,()=>{const {entry,controls}=fixture();mutate(entry,controls);assert.throws(()=>validate(entry,controls));});
test('accept signed 64-bit native resource identity',()=>{const {entry,controls}=fixture();entry.body_preset_resources.parts[1].mesh='-9223372036854775808';assert.equal(validate(entry,controls).parts,29);});

function packageFixture(){
  const bytes=Buffer.from('GDPC exact binary package');
  const expected={url:'https://edwinrodri12.github.io/Tarvoka/index.pck',bytes:bytes.length,sha256:crypto.createHash('sha256').update(bytes).digest('hex')};
  const response={url:expected.url+'?v=current',status:200};
  return {response,bytes,expected,cached:false};
}
test('bind full binary browser package with versioned URL',()=>{
  const f=packageFixture();
  assert.deepEqual(packageReceipt(f.response,f.bytes,f.expected),{url:f.response.url,sha256:f.expected.sha256,bytes:f.bytes.length,status:200,cached:false});
});
for(const [name,change] of [
  ['old PCK same byte count',f=>f.bytes=Buffer.alloc(f.bytes.length,65)],
  ['partial response',f=>f.response.status=206],
  ['wrong origin',f=>f.response.url='https://invalid.example/Tarvoka/index.pck'],
  ['wrong path',f=>f.response.url='https://edwinrodri12.github.io/Tarvoka/old.pck'],
  ['disk cache',f=>f.response.fromDiskCache=true],
  ['prefetch cache',f=>f.response.fromPrefetchCache=true],
  ['service worker',f=>f.response.fromServiceWorker=true],
  ['memory cache event',f=>f.cached=true],
  ['truncated bytes',f=>f.bytes=f.bytes.subarray(0,5)],
  ['wrong binary representation',f=>f.bytes=f.bytes.toString('hex')]
])test('reject browser package '+name,()=>{
  const f=packageFixture();change(f);
  assert.throws(()=>packageReceipt(f.response,f.bytes,f.expected,f.cached));
});
