'use strict';
const REQUIRED=Object.freeze(['a06_move','a06_hover','a06_land','a06_load','a06_unload','a06_impact','a06_lod6','a06_lod8','a06_lod13','damage_0','damage_1','damage_2','damage_3','damage_4','stop']);
function validRect(r){return Array.isArray(r)&&r.length===4&&r.every(Number.isFinite)&&r[2]>r[0]&&r[3]>r[1];}
function inside(r){return validRect(r)&&r.every(v=>v>=-0.001&&v<=1.001);}
function verifyEntry(info,lod=13,stage=0){
  if(!info||info.role!=='transport_heli'||info.candidate!==true||info.same_selector!==true||info.lod!==lod||info.stage!==stage)throw Error('A06 identity or state');
  if(info.factions!==8||info.damage_states!==5||!Number.isInteger(info.faction)||info.faction<0||info.faction>7)throw Error('A06 faction controls');
  if(!Number.isInteger(info.meshes)||info.meshes<=0||!Number.isInteger(info.triangles)||info.triangles<=0||info.triangles>{6:2700,8:3800,13:5000}[lod]||info.transparent!==0)throw Error('A06 visible inventory');
  if(!Array.isArray(info.actions)||info.actions.length!==REQUIRED.length||new Set(info.actions).size!==REQUIRED.length||REQUIRED.some(k=>!info.actions.includes(k)))throw Error('A06 action catalog');
  if(JSON.stringify(info.livery_size)!==JSON.stringify(lod===6?[]:[128,48]))throw Error('A06 livery texture');
  if(info.near!==0.5||info.far!==24||info.depth_ok!==true||info.inside_frame!==true||!inside(info.model_holder))throw Error('A06 framing');
  return info;
}
module.exports={REQUIRED,validRect,inside,verifyEntry};
