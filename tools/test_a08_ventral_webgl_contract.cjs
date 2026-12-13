// Test actual runtime validators with deliberate falsified receipts.
const assert=require('node:assert/strict');
const {verifyVentral,compareReturn}=require('./check_a08_ventral_webgl.cjs');
const {compareA08WingRaster}=require('./check_a08_shared_webgl.cjs');
const holder=[.1,.1,.9,.9];
const prior={role:'bomber',revision:'1.10.3',same_selector:true,lod:13,stage:0,factions:8,
  damage_states:5,transparent:0,actions:['a08_attack'],visible_meshes:116,triangles:4988,model_holder:holder};
const wingParts=[-1,1].flatMap(side=>[['LeadingEdgeArmor','ReviewLeadingJoint'],['DorsalShoulder','ReviewShoulderService'],['OuterWing','ReviewOuterService']]
  .map(([support,name])=>({path:'Airframe/Wing_'+side+'/'+support+'/'+name,triangles:28,vertices:84,uv_count:84,
    opaque:true,visible:true,support_visible:true,albedo_size:[64,64],roughness_size:[64,64]})));
const parts=['ReviewVentralForwardL','ReviewVentralForwardR','ReviewVentralAftL','ReviewVentralAftR']
  .map((n,i)=>({path:'Airframe/Fuselage/'+n,triangles:32,uv_count:96,visible:true,screen_rect:[.18+i*.17,.35,.24+i*.17,.42]}));
const valid={...prior,review:'ventral',review_active:true,focus:'bottom',visible_meshes:120,triangles:5116,review_extra_triangles:1460,
  ventral_fittings:{parts,holder,triangles:128,materials:1,new_materials:0,new_textures:0},
  wing_fittings:{parts:wingParts,holder,triangles:168,materials:2,atlases:2,visible_count:6}};
verifyVentral(valid,prior);
const mutations=[
 x=>x.focus='general',x=>x.triangles++,x=>x.visible_meshes--,x=>x.review_active=false,
 x=>x.ventral_fittings.parts.pop(),x=>x.ventral_fittings.parts[1].path=x.ventral_fittings.parts[0].path,
 x=>x.ventral_fittings.parts[0].visible=false,x=>x.ventral_fittings.parts[0].uv_count=3,
 x=>x.ventral_fittings.new_textures=1,x=>x.wing_fittings.parts.pop(),x=>x.actions.push('fake')
];
for(const mutate of mutations){const bad=structuredClone(valid);mutate(bad);assert.throws(()=>verifyVentral(bad,prior));}
const frame=()=>{const width=200,height=200,data=Buffer.alloc(width*height*4);
  for(let i=0;i<width*height;i++){data[i*4]=i%251;data[i*4+1]=(i*7)%251;data[i*4+2]=(i*13)%251;data[i*4+3]=255;}return{width,height,data};};
const a=frame(),b=frame(),canvas={x:0,y:0,width:200,height:200};
function change(im,x,y,w,h){for(let yy=y;yy<y+h;yy++)for(let xx=x;xx<x+w;xx++){const i=(yy*im.width+xx)*4;im.data[i]=255-im.data[i];im.data[i+1]=255-im.data[i+1];}}
change(b,38,72,7,7);
const locality=compareA08WingRaster(a,b,prior,valid,canvas,'ventral_fittings',4);
assert(locality.inside>=12);assert.equal(locality.outside,0);
assert.throws(()=>compareA08WingRaster(a,frame(),prior,valid,canvas,'ventral_fittings',4));
const stray=frame();change(stray,38,72,7,7);change(stray,95,110,10,10);
assert.throws(()=>compareA08WingRaster(a,stray,prior,valid,canvas,'ventral_fittings',4));
assert.equal(compareReturn(a,frame(),locality.region).changed,0);
assert.throws(()=>compareReturn(a,b,locality.region));
console.log('PASS A08 VENTRAL WEBGL CONTRACT: 11 invalid receipts, actual 4-part locality and return fixtures');
