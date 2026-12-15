"use strict";
// Independent source-driven geometry audit. No Godot, dependencies or network.
function audit(source){
 const assert=(ok,message)=>{if(!ok)throw Error(message)};
 const number=(key)=>{const m=source.match(new RegExp("const "+key+":float=([0-9.]+)"));assert(m,key);return Number(m[1])};
 const vector=(text)=>text.split(",").map(Number);
 const stations=(block)=>Array.from(block.matchAll(/Vector4\(([^)]+)\)/g),m=>vector(m[1]));
 const hullMatch=source.match(/const HULL:Array\[Vector4\]=\[([\s\S]*?)\]/);
 const lipMatch=source.match(/_part\(port,"Lip",_loft\(\[([\s\S]*?)\],ring_sides,1\.0,2\)/);
 assert(hullMatch&&lipMatch,"actual source hull and lip");
 const H=stations(hullMatch[1]),L=stations(lipMatch[1]);
 assert(H.length===10&&L.length===5&&source.includes("_loft(HULL,sides,0.60,4)"),"actual cavity ring counts");
 const add=(a,b)=>a.map((v,i)=>v+b[i]),sub=(a,b)=>a.map((v,i)=>v-b[i]),scale=(a,k)=>a.map(v=>v*k),dot=(a,b)=>a.reduce((s,v,i)=>s+v*b[i],0),cross=(a,b)=>[a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0]],mean=(a)=>scale(a.reduce(add),1/a.length);
 const ring=([z,y,w,h],n,p)=>Array.from({length:n},(_,i)=>{const a=2*Math.PI*i/n,c=Math.cos(a),s=Math.sin(a);return [Math.sign(c)*Math.pow(Math.abs(c),p)*w,y+Math.sign(s)*Math.pow(Math.abs(s),p)*h,z]});
 const face=(a,b,c,o)=>dot(cross(sub(b,a),sub(c,a)),o)>0?[a,c,b]:[a,b,c];
 function loft(S,n,p,cavity){
  const R=S.map(s=>ring(s,n,p)),out=[];
  for(let i=0;i<R.length-1;i++)for(let j=0;j<n;j++){
   const k=(j+1)%n,a=R[i][j],b=R[i][k],c=R[i+1][k],d=R[i+1][j];
   let o=sub(mean([a,b,c,d]),mean([mean(R[i]),mean(R[i+1])]));
   if(cavity&&i===R.length-cavity-1)o=[0,0,1];else if(cavity&&i>=R.length-cavity)o=scale(o,-1);
   out.push(face(a,b,c,o),face(a,c,d,o));
  }
  for(const end of [0,R.length-1]){
   const r=R[end],center=mean(r);let o=sub(center,mean(R[end===0?1:end-1]));if(cavity&&end>0)o=[0,0,1];
   for(let j=0;j<n;j++)out.push(face(center,r[j],r[(j+1)%n],o));
  }return out;
 }
 function watertight(triangles){
  const edges=new Map(),key=v=>v.map(x=>Math.round(x*100000)).join(",");
  for(const tri of triangles){const normal=cross(sub(tri[1],tri[0]),sub(tri[2],tri[0]));assert(dot(normal,normal)>1e-12,"nondegenerate face");
   for(let j=0;j<3;j++){const a=key(tri[j]),b=key(tri[(j+1)%3]);const k=a<b?a+"|"+b:b+"|"+a;const v=edges.get(k)||[0,0];v[0]++;v[1]+=a<b?1:-1;edges.set(k,v);}
  }
  assert(Array.from(edges.values()).every(([n,dir])=>n===2&&dir===0),"closed oriented manifold");
 }
 function hullX(y,z,triangles){
  let best=0;for(const [a,b,c] of triangles){const v0=sub(b,a),v1=sub(c,a),v2=[0,y-a[1],z-a[2]],det=v0[1]*v1[2]-v0[2]*v1[1];if(Math.abs(det)<1e-8)continue;
   const u=(v2[1]*v1[2]-v2[2]*v1[1])/det,v=(v0[1]*v2[2]-v0[2]*v2[1])/det;if(u>=-1e-5&&v>=-1e-5&&u+v<=1.00001)best=Math.max(best,a[0]+u*v0[0]+v*v1[0]);}return best;
 }
 const canopyMatch=source.match(/const CANOPY:Array\[Vector4\]=\[([\s\S]*?)\]/);
 const dividerMatch=source.match(/const CANOPY_DIVIDER:Array\[Vector4\]=\[([\s\S]*?)\]/);
 assert(canopyMatch&&dividerMatch&&source.includes("_loft(CANOPY_DIVIDER,4,0.60)"),"actual canopy and trim source");
 const canopy=stations(canopyMatch[1]),divider=stations(dividerMatch[1]),dividerTris=loft(divider,4,.60,0);
 watertight(dividerTris);
 function intersectionsY(x,z,triangles){
   const hits=[];
   for(const [a,b,c] of triangles){const v0=sub(b,a),v1=sub(c,a),v2=[x-a[0],0,z-a[2]],det=v0[0]*v1[2]-v0[2]*v1[0];
    if(Math.abs(det)<1e-10)continue;
    const u=(v2[0]*v1[2]-v2[2]*v1[0])/det,v=(v0[0]*v2[2]-v0[2]*v2[0])/det;
    if(u>=-1e-7&&v>=-1e-7&&u+v<=1.0000001)hits.push(a[1]+u*v0[1]+v*v1[1]);}
   return hits.sort((a,b)=>a-b);
 }
 const topology=[];
 for(const n of [8,12,16]){
  const canopyTris=loft(canopy,n,.78,0);watertight(canopyTris);
  let trimEmbed=Infinity,trimVisible=Infinity;
  for(let i=1;i<=200;i++)for(const x of [-.012,.005,.012]){
   const z=-1.55+(.83*i/201),g=intersectionsY(x,z,canopyTris),t=intersectionsY(x,z,dividerTris);
   assert(g.length>=2&&t.length>=2,"closed glass and trim ray intersections");
   trimEmbed=Math.min(trimEmbed,g.at(-1)-t[0]);trimVisible=Math.min(trimVisible,t.at(-1)-g.at(-1));
  }
  assert(trimEmbed>0&&trimVisible>0,"windshield frame embedded and visible");
  const hull=loft(H,n,.60,4);watertight(hull);
  let minOuter=Infinity,maxInner=-Infinity;
  const panels=[[1,-.08,.26,.69],[1.3,-.34,.19,.26],[1.3,.05,.19,.26],[.79,-.06,.038,.59],[.77,.44,.16,.22]];
  if(n===16)for(const label of ['AftServiceHatch_%d','ForwardServiceHatch_%d']){
   const m=source.match(new RegExp('_part\\(body,"'+label+'"[^,]*,_panel\\(side,([^)]*)\\),service\\)'));
   assert(m,"actual hero hatch "+label);const p=m[1].split(",");assert(p.pop()==="sides","hatch detail");panels.push(p.map(Number));
  }
  for(const [y,z,h,w] of panels){
   const outer=[],inner=[];for(let r=0;r<4;r++)for(let c=0;c<4;c++){const py=y+h*(r/3-.5),pz=z+w*(c/3-.5),x=hullX(py,pz,hull);assert(x>.1,"seated hull sample");outer.push([x+.022,py,pz]);inner.push([x-.05,py,pz]);}
   const tris=[];
   for(let r=0;r<3;r++)for(let c=0;c<3;c++){const i=r*4+c;for(const ids of [[i,i+1,i+5],[i,i+5,i+4]]){
    const a=ids.map(j=>outer[j]),b=ids.map(j=>inner[j]);tris.push(face(...a,[1,0,0]),face(...b,[-1,0,0]));
    for(let u=0;u<=10;u++)for(let v=0;v<=10-u;v++){const f=u/10,g=v/10;const mix=q=>add(add(scale(q[0],1-f-g),scale(q[1],f)),scale(q[2],g));const p=mix(a),q=mix(b);minOuter=Math.min(minOuter,p[0]-hullX(p[1],p[2],hull));maxInner=Math.max(maxInner,q[0]-hullX(q[1],q[2],hull));}
   }}
   const border=[0,1,2,3,7,11,15,14,13,12,8,4];for(let i=0;i<border.length;i++){const a=border[i],b=border[(i+1)%border.length],m=mean([outer[a],outer[b]]),o=[0,m[1]-y,m[2]-z];tris.push(face(outer[a],outer[b],inner[b],o),face(outer[a],inner[b],inner[a],o));}
   watertight(tris);
  }
  assert(minOuter>0&&maxInner<0,"surface-fitted panels");
  topology.push({sides:n,hull_triangles:hull.length,min_outer:minOuter,max_inner:maxInner,trim_embed:trimEmbed,trim_visible:trimVisible});
 }
 for(const n of [8,12]){watertight(loft(L,n,1,2));assert(L[2][0]-L[4][0]===.055,"recessed engine geometry");}
 const radomeMatch=source.match(/_part\(body,"NoseRadome",_loft\(\[([\s\S]*?)\],12,0\.78\),trim\)/);
 assert(radomeMatch,"actual hero radome");
 const radomeStations=stations(radomeMatch[1]),radome=loft(radomeStations,12,.78,0);
 watertight(radome);
 const heroHull=loft(H,16,.60,4);
 const aft=ring(radomeStations.at(-1),12,.78);
 let aftSeat=Infinity;
 for(const [x,y,z] of aft)aftSeat=Math.min(aftSeat,hullX(y,z,heroHull)-Math.abs(x));
 assert(radomeStations[0][0]<H[0][0]&&aftSeat>0,"radome front extension and aft seating");
 const angle=number("RAMP_ANGLE"),first=number("RAMP_FIRST_TRAVEL"),second=number("RAMP_SECOND_TRAVEL");
 const pivotMatch=source.match(/_group\(body,"CargoRamp",Vector3\(([^)]+)\)\)/);assert(pivotMatch,"actual ramp pivot");const pivot=vector(pivotMatch[1])[1];
 const boxes=["RampShell","ExtensionFirst","ExtensionSecond","Guide_%d"].map(label=>{const escaped=label.replace("%","%");const m=source.match(new RegExp('_box\\(ramp,"'+escaped+'"[^,]*,Vector3\\(([^)]+)\\),Vector3\\(([^\\n]+?)\\),[^\\n]+\\)'));if(label==="Guide_%d"){assert(source.includes('Vector3(0.045,0.60,0.065),Vector3(float(side)*0.35,0.31,-0.045)'),'guide geometry');return {label,dim:[.045,.60,.065],pos:[.35,.31,-.045]};}assert(m,"ramp box "+label);return {label,dim:vector(m[1]),pos:vector(m[2])};});
 // Independently check every new exterior and interior ramp component.
 // Material expressions are deliberately irrelevant to geometric parsing.
 const heroHardware=["RampTread","OuterRib_%d","LiveryStrip_%d","LatchHousing","LatchHandle"].map(label=>{
  const m=source.match(new RegExp('_box\\(ramp,"'+label+'"[^,]*,Vector3\\(([^)]+)\\),Vector3\\(([^)]+)\\),[^\\n]+\\)'));
  assert(m,"actual hero ramp hardware "+label);
  const dim=vector(m[1]),p=m[2].split(","),y=Number(p[1]),z=Number(p[2]);
  assert(dim.length===3&&dim.every(x=>Number.isFinite(x)&&x>0)&&p.length===3&&Number.isFinite(y)&&Number.isFinite(z),"finite actual hardware geometry "+label);
  return {label,dim,pos:[0,y,z]};
 });
 const stop=source.match(/_box\(ramp,"GuideStop_%d"%i,Vector3\(([^)]+)\),Vector3\(0\.35,([\d.]+)\+float\(i\)\*([\d.]+),(-?[\d.]+)\),trim\)/);
 assert(stop&&source.includes("for i in range(3):"),"actual guide stop geometry");
 for(let i=0;i<3;i++)heroHardware.push({label:"GuideStop_"+i,dim:vector(stop[1]),pos:[.35,Number(stop[2])+i*Number(stop[3]),Number(stop[4])]});
 boxes.push(...heroHardware);
 assert(source.includes("smoothstep(0.55,1.0,f)")&&source.includes("first.position.y=0.36+RAMP_FIRST_TRAVEL*travel")&&source.includes("second.position.y=0.36+RAMP_SECOND_TRAVEL*travel"),"actual ramp motion");
 let min=Infinity,peak=Infinity;
 for(let i=0;i<=10000;i++){const f=Math.sin(Math.PI*i/10000),u=Math.max(0,Math.min(1,(f-.55)/.45)),s=u*u*(3-2*u),theta=angle*f;let lo=Infinity;
  for(const b of boxes){const y=b.pos[1]+(b.label==="ExtensionFirst"?first*s:b.label==="ExtensionSecond"?second*s:0),z=b.pos[2];for(const a of [-1,1])for(const c of [-1,1])lo=Math.min(lo,pivot+(y+a*b.dim[1]/2)*Math.cos(theta)-(z+c*b.dim[2]/2)*Math.sin(theta));}
  assert(lo>=0&&.10+first*s<=.62&&.10+second*s<=.62+first*s,"ramp ground and overlap");min=Math.min(min,lo);if(i===5000)peak=lo;
 }
 assert(peak<.015,"ground reach");
 const readPivot=name=>{const m=source.match(new RegExp('_group\\(body,"'+name+'",Vector3\\(([^)]+)\\)\\)'));assert(m,name+" pivot");return vector(m[1])};
 const main=readPivot("MainRotor"),tail=readPivot("TailRotor");
 assert(source.includes('Vector4(-2.12,0.0,0.095,0.018)')&&source.includes('Vector3(0.04,0.11,0.48),Vector3(0,0,-0.25)')&&source.includes('0.25,0.12,Vector3.ZERO'),"actual rotor envelope source");
 const mainRadius=Math.hypot(2.12,.15),mainHalfHeight=.06,tailRadius=Math.hypot(.49,.055);
 const dy=Math.max(0,Math.abs(main[1]-tail[1])-mainHalfHeight);
 const dx=Math.max(0,Math.abs(tail[0]-main[0])-.0375);
 const dz=Math.max(0,Math.abs(tail[2]-main[2])-Math.sqrt(Math.max(0,tailRadius**2-dy**2)));
 const rotorClearance=Math.hypot(dx,dz)-mainRadius;
 assert(rotorClearance>.04,"conservative rotor swept-volume clearance");
 return {topology,hero_hatch_panels:4,radome_triangles:radome.length,radome_aft_seating:aftSeat,hero_hardware:heroHardware.length,ramp_samples:10001,min_clearance:min,peak_clearance:peak,engine_lip_depth:L[2][0]-L[4][0],rotor_clearance:rotorClearance};
}
if(require.main===module){const fs=require('node:fs');const path=require('node:path');console.log(JSON.stringify(audit(fs.readFileSync(path.resolve(__dirname,'../scripts/ui/A06TransportHelicopterV1.gd'),'utf8')),null,2));}
module.exports={audit};
