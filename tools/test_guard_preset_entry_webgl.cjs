const assert=require('node:assert/strict');
const {test}=require('node:test');
const {validate,ENTRY}=require('./check_guard_preset_entry_webgl.cjs');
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
