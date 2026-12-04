'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const {pixels,receipt,manifestMatches}=require('./logistic_webgl_pixels.cjs');
const canvas={x:0,y:0,width:200,height:160};
const holder=[0,0,0.75,1],pack=[0.2,0.25,0.6,0.75];
function frame(fill=true){
  const image={width:200,height:160,data:Buffer.alloc(200*160*4)};
  for(let y=0;y<160;y++)for(let x=0;x<200;x++){
    const i=4*(y*200+x),inside=fill&&x>=30&&x<90&&y>=40&&y<120;
    image.data.set(inside?[48+(x%8)*16,90+(y%5)*16,80,255]:[20,35,45,255],i);
  }
  return image;
}
const manifest={source_commit:'a'.repeat(40),bundle_sha256:'b'.repeat(64),logistic_kit_sha256:'c'.repeat(64),logistic_preview_revision:'V94.5',logistic_entry:'?unidad=logistico'};
function model(){return {role:'infantry_logistic',revision:'V94.5',review_only:true,native_viewport:true,physical_pack:true,faction_paint_valid:true,pack_parts:3,pack_triangles:240,lod:13,visible_meshes:150,transparent_meshes:[],rear_alignment:0.94,viewport_width:150,viewport_height:160,holder_normalized:holder,pack_rect:pack,framing:{focus:'general',width_ratio:0.3,height_ratio:0.78,center_x_ratio:0,center_y_ratio:0}};}
test('real viewport projection uses both normalized rectangles',()=>assert.deepEqual(pixels(frame(),canvas,holder,pack).rect,[30,40,90,120]));
test('blank frame rejected',()=>assert.throws(()=>pixels(frame(false),canvas,holder,pack),/blank/));
test('uniform color cannot certify mesh',()=>{const f=frame(false);for(let i=0;i<f.data.length;i+=4)f.data.set([200,80,60,255],i);assert.throws(()=>pixels(f,canvas,holder,pack),/uniform/);});
test('clipped pack and malformed rects rejected',()=>{for(const r of [[0.2,0.25,1.1,0.75],[0.6,0.25,0.2,0.75],[0.2,NaN,0.6,0.75]])assert.throws(()=>pixels(frame(),canvas,holder,r),/rectangles/);});
test('missing canvas rejected',()=>assert.throws(()=>pixels(frame(),null,holder,pack),/canvas/));
test('small pack rejected',()=>assert.throws(()=>pixels(frame(),canvas,holder,[0.2,0.25,0.21,0.26]),/outside/));
test('overlay cannot certify pixels',()=>assert.throws(()=>pixels(frame(),canvas,holder,pack,{x:50,y:50,width:40,height:30}),/obscures/));
test('non-overlapping overlay accepted',()=>assert.ok(pixels(frame(),canvas,holder,pack,{x:0,y:0,width:20,height:20}).foreground_ratio>0.15));
test('transparent pixel rejected',()=>{const f=frame();f.data[4*(50*200+50)+3]=0;assert.throws(()=>pixels(f,canvas,holder,pack),/Transparent/);});
test('actual physical receipt accepted',()=>assert.equal(receipt(model(),manifest),true));
test('wrong role, LOD, material and stale marker rejected',()=>{for(const edit of [{role:'logistics_mobile'},{lod:8},{faction_paint_valid:false},{pack_triangles:36},{physical_pack:false},{transparent_meshes:['badge']}])assert.throws(()=>receipt({...model(),...edit},manifest),/Wrong real/);});
test('non-rear and out-of-frame receipt rejected',()=>{assert.throws(()=>receipt({...model(),rear_alignment:0.1},manifest),/rear/);assert.throws(()=>receipt({...model(),pack_rect:[0,0.1,0.6,0.7]},manifest),/framing/);});
test('exact served manifest accepted; stale hashes rejected',()=>{assert.equal(manifestMatches(manifest,manifest),true);for(const k of ['source_commit','bundle_sha256','logistic_kit_sha256'])assert.throws(()=>manifestMatches({...manifest,[k]:'d'.repeat(manifest[k].length)},manifest),/Stale/);});

test('reject too-small or off-center full body even with valid pack',()=>{for(const edit of [{height_ratio:0.55},{center_y_ratio:0.18},{height_ratio:0.95},{center_x_ratio:NaN},{focus:'helmet'}]){const m=model();m.framing={...m.framing,...edit};assert.throws(()=>receipt(m,manifest),/Full-body framing/);}const m=model();delete m.framing;assert.throws(()=>receipt(m,manifest),/Full-body framing/);});

test('native viewport must have finite positive integer pixel dimensions',()=>{for(const key of ['viewport_width','viewport_height'])for(const value of [Infinity,NaN,'1280',true,0.5,0,-1,Number.MAX_SAFE_INTEGER+1,null,undefined])assert.throws(()=>receipt({...model(),[key]:value},manifest),/Invalid native rear view/);});
