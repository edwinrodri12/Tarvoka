'use strict';
// Pure browser receipt checks. The browser test must collect these via native input.
const REQUIRED=Object.freeze(['a03_move','a03_impact','a03_destroy','a03_lod6','a03_lod8','a03_lod13','damage_0','damage_1','damage_2','damage_3','damage_4','stop']);
const BUDGET={6:[6,512],8:[6,640],13:[10,2016]};
function need(ok,label){if(!ok)throw Error(label);}
function rect(r){return Array.isArray(r)&&r.length===4&&r.every(Number.isFinite)&&r[2]>r[0]&&r[3]>r[1];}
function inside(r){return rect(r)&&r.every(v=>v>=-.001&&v<=1.001);}
function center(r,b){need(inside(r)&&b&&b.width>0&&b.height>0,'Invalid click rectangle');return {x:b.x+b.width*(r[0]+r[2])/2,y:b.y+b.height*(r[1]+r[3])/2};}
function verify(s,lod,stage){
  need(s&&s.role==='loitering'&&s.revision==='1.6.0'&&s.native_viewport===true&&s.same_selector===true&&s.selector===28,'A03 identity');
  need(s.lod===lod&&s.stage===stage&&BUDGET[lod]&&Number.isInteger(stage)&&stage>=0&&stage<=4,'A03 LOD or stage');
  need(s.parts===BUDGET[lod][0]&&s.triangles===BUDGET[lod][1],'A03 mesh inventory');
  need(typeof s.actor==='string'&&/^[1-9]\d*$/.test(s.actor)&&s.playback?.actor_id===s.actor&&s.playback.damage===stage,'A03 actor binding');
  need(Number.isInteger(s.faction)&&s.faction>=-1&&s.faction<=7,'A03 faction');
  need(s.pose?.length===6&&s.pose.every(Number.isFinite)&&Number.isFinite(s.camera_size)&&s.camera_size>0&&inside(s.holder),'A03 pose or holder');
  const p=s.playback;
  need(Number.isInteger(p.serial)&&p.serial>=0&&Number.isInteger(p.playback_id)&&p.playback_id>=0&&Number.isInteger(p.completed_id)&&p.completed_id>=0&&p.completed_id<=p.playback_id,'A03 playback identifiers');
  need(typeof p.playing==='boolean'&&typeof p.paused==='boolean'&&!(p.playing&&p.paused)&&Number.isFinite(p.progress)&&p.progress>=0&&p.progress<=1,'A03 playback state');
  need(typeof s.body_visible==='boolean'&&typeof s.flash==='boolean'&&Number.isInteger(s.smoke)&&s.smoke>=0&&s.smoke<=3,'A03 effects state');
  if(!p.playing&&!p.paused)need(s.body_visible===(stage<4),'A03 settled body visibility');
  if(s.tab===0){need(Object.keys(s.buttons||{}).sort().join(',')===REQUIRED.slice().sort().join(','),'A03 action catalog');}
  return s;
}
function pausedReplacement(before,after,lod){
  verify(before,before.lod,before.stage);verify(after,lod,before.stage);
  need(before.playback.paused&&after.playback.paused&&before.actor!==after.actor,'A03 paused LOD replacement');
  need(before.playback.playback_id===after.playback.playback_id&&before.playback.progress===after.playback.progress&&before.faction===after.faction,'A03 lost paused state');
  need(before.pose.every((v,i)=>Math.abs(v-after.pose[i])<=1e-5),'A03 lost paused pose');
}
module.exports={REQUIRED,rect,inside,center,verify,pausedReplacement};
