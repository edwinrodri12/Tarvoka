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
 // Premium prototype: parse actual hero construction and enforce seating.
 const readCyl=(label)=>{
  const lines=source.split('\n').filter(l=>l.includes('"'+label+'"')&&l.includes('_cyl(')&&/,[a-z]+,8(?:,Vector3\(0,0,90\))?\)$/.test(l.trim()));
  assert(lines.length===1,"unique hero cylinder "+label);
  const line=lines[0].trim(), args=line.slice(line.indexOf(',',line.indexOf('"'+label+'"'))+1);
  const found=args.match(/^([0-9.]+),([0-9.]+),Vector3\((.*?)\),([a-z]+),8(?:,Vector3\(0,0,90\))?\)$/);
  assert(found,"actual hero cylinder "+label);
  const [,rad,len,raw,mat]=found,pos=raw.replaceAll("float(side)*","").replaceAll("s*","").split(",").map(Number);
  assert(pos.length===3&&pos.every(Number.isFinite)&&Number(rad)>0&&Number(len)>0,"finite cylinder "+label);
  return {r:Number(rad),len:Number(len),p:pos,mat};
 };
 const gear=readCyl("MainGearStrut_%d"), sleeve=readCyl("MainGearSleeve_%d");
 const nose=readCyl("NoseStrut"), noseSleeve=readCyl("NoseGearSleeve"), axle=readCyl("NoseAxle"), noseHub=readCyl("NoseHub_%d");
 const cap=readCyl("HubRetainer");
 const span=(p,axis)=>[p.p[axis]-p.len/2,p.p[axis]+p.len/2];
 const overlap=(a,b)=>Math.min(a[1],b[1])-Math.max(a[0],b[0]);
 const coaxial=(a,b)=>Math.abs(a.p[0]-b.p[0])<1e-8&&Math.abs(a.p[2]-b.p[2])<1e-8;
 const mainOverlap=overlap(span(gear,1),span(sleeve,1)),noseOverlap=overlap(span(nose,1),span(noseSleeve,1));
 assert(coaxial(gear,sleeve)&&coaxial(nose,noseSleeve)&&mainOverlap>.03&&noseOverlap>.03,"connected telescopic gear stages");
 assert(sleeve.r>gear.r&&noseSleeve.r>nose.r&&sleeve.mat!==gear.mat&&noseSleeve.mat!==nose.mat,"distinct sleeve and piston");
 const mount=source.match(/_part\(body,"WheelSponson_%d"%side,_loft\(\[([\s\S]*?)\],sides\),skin,Vector3\(s\*([0-9.]+),0,0\)\)/);
 assert(mount,"actual sponson mount");
 const mountHull=loft(stations(mount[1]),16,.75,0);
 const mainSeat=hullX(span(sleeve,1)[1],sleeve.p[2],mountHull)-Math.abs(sleeve.p[0]-Number(mount[2]));
 const noseSeat=hullX(span(noseSleeve,1)[1],noseSleeve.p[2],heroHull)-noseSleeve.r;
 assert(mainSeat>0&&noseSeat>0,"gear seated in original aircraft shell");
 const noseWheel=source.match(/_wheel\(body,"NoseWheel_%d"%side,([0-9.]+),([0-9.]+),Vector3\(float\(side\)\*([0-9.]+),([0-9.]+),(-?[0-9.]+)\),tire,lod,sides\)/);
 assert(noseWheel,"original nose wheel");
 const [wr,ww,wx,wy,wz]=noseWheel.slice(1).map(Number),wheelSpan=[wx-ww/2,wx+ww/2];
 const hubOverlap=overlap(span(noseHub,0),wheelSpan),axleOverlap=overlap(span(axle,0),span(noseHub,0));
 assert(hubOverlap>0&&axleOverlap>0&&overlap(span(axle,0),wheelSpan)>0&&noseHub.r<wr*.83,"seated axle and wheel hubs");
 assert(axle.p[1]===wy&&axle.p[2]===wz&&noseHub.p[1]===wy&&noseHub.p[2]===wz&&nose.p[2]===wz&&Math.abs(nose.p[0]-axle.p[0])<1e-8&&overlap(span(nose,1),[wy-axle.r,wy+axle.r])>0,"original wheel axes preserved");
 const hubMatch=source.match(/_part\(rotor,"Hub",_loft\(\[([\s\S]*?)\],8,1\.0\),trim,Vector3.ZERO,Vector3\(-90,0,0\)\)/);
 assert(hubMatch,"closed bevelled hub");
 const hubStations=stations(hubMatch[1]),hubTriangles=loft(hubStations,8,1,0);
 watertight(hubTriangles);
 const hubY=hubStations.map(x=>x[0]),hubMax=Math.max(...hubY),hubMin=Math.min(...hubY),hubRadius=Math.max(...hubStations.map(x=>Math.max(x[2],x[3])));
 const capSpan=span(cap,1),capOverlap=overlap([hubMin,hubMax],capSpan);
 assert(capOverlap>0&&cap.r<hubStations.at(-1)[2]&&cap.mat==="steel"&&cap.p[0]===0&&cap.p[2]===0,"inset metal hub cap");
 assert(hubRadius<=.25&&hubMin>=-.06&&capSpan[1]<=.060000001,"original rotor hub swept envelope");
 const readBox=name=>{
  const match=source.match(new RegExp('_box\\(arm,"'+name+'",Vector3\\(([^)]+)\\),Vector3\\(([^)]+)\\),([a-z]+)\\)'));
  assert(match,"blade root "+name);return {dim:vector(match[1]),pos:vector(match[2]),mat:match[3]};
 };
 const grip=readBox("Grip"),rootRetainer=readBox("GripRetainer");
 const boxAxis=(b,i)=>[b.pos[i]-b.dim[i]/2,b.pos[i]+b.dim[i]/2];
 assert([0,1,2].every(i=>overlap(boxAxis(grip,i),boxAxis(rootRetainer,i))>0)&&grip.mat!==rootRetainer.mat,"four seated root retainers");
 assert(boxAxis(rootRetainer,1)[1]<=.06&&Math.abs(rootRetainer.pos[2])+rootRetainer.dim[2]/2<.52,"root hardware inside original swept envelope");
 // Estimated, not a measured Godot inventory. Formula: 4n cylinder,
 // 12 box, 2*n*rings closed loft. Previous measured hero: 4992.
 const priorEstimate=4992+96+4*60+9*12+2*48;
 const added=2*(2*4*8-4*16)+(2*4*8-4*16)+3*4*8+(hubTriangles.length-4*16)+4*8+4*12;
 assert(added===176&&priorEstimate+added<=5800,"bounded premium estimated inventory");
 const premium={main_stage_overlap:mainOverlap,nose_stage_overlap:noseOverlap,main_mount_seating:mainSeat,nose_mount_seating:noseSeat,hub_overlap:hubOverlap,axle_overlap:axleOverlap,rotor_cap_overlap:capOverlap,added_triangles_estimate:added,hero_triangles_estimate:priorEstimate+added};
 // Independently reconstruct the hero tire mapping from the source's exact
 // profile and UV parameters. Native tests still check the real Mesh arrays.
 const tireFunction=source.slice(source.indexOf("static func _hero_tire_mesh("),source.indexOf("static func _enamel("));
 const wheelFunction=source.slice(source.indexOf("static func _wheel("),source.indexOf("static func build("));
 assert(tireFunction.includes("arrays[Mesh.ARRAY_TEX_UV]=uv")&&tireFunction.includes("result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)")&&!/arrays\[Mesh\.ARRAY_(VERTEX|NORMAL)\]\s*=/.test(tireFunction),"UV-only mesh copy");
 assert(tireFunction.includes("if hi-lo>0.5 and angle[j]<0.5:angle[j]+=1.0")&&tireFunction.includes("total/float(maxi(1,count))"),"periodic seam unwrap and cap center");
 assert(wheelFunction.includes("if lod==13:profile=_hero_tire_mesh(profile,radius,width)")&&source.includes("var tire:=rubber\n    if lod==13:")&&source.includes("tire.texture_repeat=true"),"hero-only repeat mapping");
 const vMatch=tireFunction.match(/var v:float=0\.5\+([\d.]+)\*p\.z\/half/);
 const capMatch=tireFunction.match(/v=0\.5\+signf\(p\.z\)\*\(([\d.]+)\+([\d.]+)\*\(1\.0-clampf\(radial\[j\]\/\(radius\*([\d.]+)\),0\.0,1\.0\)\)\)/);
 const profileMatch=wheelFunction.match(/Vector4\(-half,0\.0,radius\*([\d.]+),radius\*[\d.]+\)[\s\S]*?Vector4\(-half\*([\d.]+),0\.0,radius,radius\)/);
 assert(vMatch&&capMatch&&profileMatch,"source UV and bevel coefficients");
 const sideScale=Number(vMatch[1]),[capScale,wallScale,capRad]=capMatch.slice(1).map(Number),[bevel,shoulder]=profileMatch.slice(1).map(Number);
 assert(capScale===sideScale&&capRad===bevel&&wallScale>0&&capScale+wallScale<0.5,"continuous tread to cap mapping");
 const tireStats=[];
 for(const [radius,width] of [[.19,.16],[wr,ww]]){
  const h=width*.5,tri=loft([[-h,0,radius*bevel,radius*bevel],[-h*shoulder,0,radius,radius],[h*shoulder,0,radius,radius],[h,0,radius*bevel,radius*bevel]],12,1,0);
  watertight(tri);
  let largest=0,minV=1,maxV=0,wrapped=0,wall=0;
  for(const points of tri){
   const rad=points.map(p=>Math.hypot(p[0],p[1]));
   let angle=points.map((p,i)=>rad[i]>1e-6?((Math.atan2(p[1],p[0])/(2*Math.PI)%1)+1)%1:0);
   const noncenter=angle.filter((v,i)=>rad[i]>1e-6);
   if(Math.max(...noncenter)-Math.min(...noncenter)>.5)angle=angle.map((v,i)=>rad[i]>1e-6&&v<.5?v+1:v);
   const valid=angle.filter((v,i)=>rad[i]>1e-6),average=valid.reduce((x,y)=>x+y,0)/valid.length;
   angle=angle.map((v,i)=>rad[i]>1e-6?v:average);
   const cap=points.every(p=>Math.abs(p[2]-points[0][2])<1e-8);
   const coords=points.map((p,i)=>[angle[i],cap?.5+Math.sign(p[2])*(capScale+wallScale*(1-Math.max(0,Math.min(1,rad[i]/(radius*capRad))))):.5+sideScale*p[2]/h]);
   const stretch=Math.max(...angle)-Math.min(...angle);
   assert(stretch<.084,"no seam crossing interpolation");
   largest=Math.max(largest,stretch);
   for(let i=0;i<3;i++){
    const [u,v]=coords[i];assert(Number.isFinite(u)&&Number.isFinite(v)&&v>=.019&&v<=.981,"bounded tire coordinates");
    if(u>=1)wrapped++;
    if(rad[i]<=1e-6){wall++;assert(Math.abs(v-(points[i][2]<0?.02:.98))<1e-8,"sidewall center coverage");}
    minV=Math.min(minV,v);maxV=Math.max(maxV,v);
   }
  }
  assert(wrapped>0&&wall===24&&tri.length===96,"complete original wheel stream");
  tireStats.push({radius,width,triangles:tri.length,uv_vertices:tri.length*3,wrapped_vertices:wrapped,max_u_span:largest,v_range:[minV,maxV]});
 }
 const finish=source.slice(source.indexOf("static func _prepare_tire_finish"),source.indexOf("static func _hero_tire_mesh"));
 assert((finish.match(/Image.create\(128,64,false,Image.FORMAT_RGB8\)/g)||[]).length===2&&finish.includes("posmod(x+floori(float(distance)*0.5),16)")&&finish.includes("albedo.generate_mipmaps()")&&finish.includes("roughness.generate_mipmaps()"),"opaque periodic finish with mipmaps");
 assert(finish.includes("tone=0.105")&&finish.includes("rough=0.98")&&finish.includes("tone=0.22")&&finish.includes("rough=0.91"),"separate groove and tread roughness");
 // The hero wreck rolls about Z while the actual wheel vertices determine
 // the vertical offset. Verify every new mechanical cylinder stays above
 // the ground throughout that exact fall, not just its final pose.
 assert(source.includes("body.rotation.z=0.34*fall")&&source.includes("maxf(0.24*(1.0-fall),_hero_wheel_ground_offset(body))"),"actual hero wreck trajectory");
 const mainWheel=source.match(/_wheel\(body,"MainWheel_%d"%side,([0-9.]+),([0-9.]+),Vector3\(s\*([0-9.]+),([0-9.]+),([0-9.]+)\),tire,lod,sides\)/);
 assert(mainWheel,"actual main wheel location");
 const mw=mainWheel.slice(1).map(Number),nw=[wr,ww,wx,wy,wz];
 const wheelPoints=[];
 for(const [r,w,x,y,z] of [mw,nw]){
  const h=w*.5,tri=loft([[-h,0,r*bevel,r*bevel],[-h*shoulder,0,r,r],[h*shoulder,0,r,r],[h,0,r*bevel,r*bevel]],12,1,0);
  for(const sign of [-1,1])for(const p of tri.flat())wheelPoints.push([sign*x+p[2],y+p[1],z-p[0]]);
 }
 const gearPoints=[];
 function cylinderPoints(c,side,axis){
  for(const end of [-1,1])for(let k=0;k<8;k++){
   const a=2*Math.PI*k/8,u=c.r*Math.cos(a),v=c.r*Math.sin(a),h=end*c.len/2;
   const p=axis==="x"?[h,u,v]:[u,h,v];
   gearPoints.push([side*c.p[0]+p[0],c.p[1]+p[1],c.p[2]+p[2]]);
  }
 }
 for(const side of [-1,1]){
  cylinderPoints(gear,side,"y");cylinderPoints(sleeve,side,"y");cylinderPoints(noseHub,side,"x");
 }
 cylinderPoints(nose,1,"y");cylinderPoints(noseSleeve,1,"y");cylinderPoints(axle,1,"x");
 let minGear=Infinity,maxGround=0;
 for(let i=0;i<=1000;i++){
  const fall=i/1000,a=.34*fall;
  const y=p=>Math.sin(a)*p[0]+Math.cos(a)*p[1];
  const support=Math.min(...wheelPoints.map(y));
  const height=Math.max(.24*(1-fall),Math.max(0,-support));
  const lowest=Math.min(...gearPoints.map(y))+height;
  minGear=Math.min(minGear,lowest);
  maxGround=Math.max(maxGround,Math.max(0,-(support+height)));
  assert(lowest>=-1e-8,"hero gear penetrates ground during fall");
 }
 assert(maxGround<1e-8,"wheel contact never below ground");
 const wreckGear={samples:1001,minimum_mechanical_ground_clearance:minGear,max_wheel_penetration:maxGround};
 const tireFinish={profiles:tireStats,added_triangles:0,atlas_dimensions:[128,64],maps:2,source_reconstruction_only:true};
 return {premium,tireFinish,wreckGear,topology,hero_hatch_panels:4,radome_triangles:radome.length,radome_aft_seating:aftSeat,hero_hardware:heroHardware.length,ramp_samples:10001,min_clearance:min,peak_clearance:peak,engine_lip_depth:L[2][0]-L[4][0],rotor_clearance:rotorClearance};
}
function selfTest(source){
 const cases=[
 ["sleeve gap","0.443,0.43),trim,8","0.70,0.43),trim,8"],
 ["floating cap","Vector3(0,0.049,0),steel,8","Vector3(0,0.20,0),steel,8"],
 ["short axle","0.046,0.264","0.046,0.12"],
 ["loose retainer","Vector3(0,0.040,-0.30),trim","Vector3(0,0.20,-0.30),trim"],
 ["missing retainer",'"GripRetainer"','"MissingRetainer"'],
 ["wrong sleeve material","0.443,0.43),trim,8","0.443,0.43),steel,8"],
 ["detached coaxial gear","s*0.76,0.443,0.43),trim,8","s*1.20,0.443,0.43),trim,8"],
 ["broken seam","if hi-lo>0.5 and angle[j]<0.5:angle[j]+=1.0","if hi-lo>0.5 and angle[j]<0.5:angle[j]+=0.0"],
 ["UV cap discontinuity","0.31+0.17*(1.0-clampf","0.21+0.17*(1.0-clampf"],
 ["tire leaks into tactical tier","if lod==13:profile=_hero_tire_mesh","if lod>=8:profile=_hero_tire_mesh"],
 ["wrong atlas dimensions","Image.create(128,64,false,Image.FORMAT_RGB8)\n    var roughness","Image.create(256,64,false,Image.FORMAT_RGB8)\n    var roughness"],
 ["oversized nose axle","0.046,0.264","0.40,0.264"]
 ];
 const results=[];
 for(const [label,before,after] of cases){
  let modified=source.replace(before,after);
  if(label==="detached coaxial gear")modified=modified.replace("s*0.76,0.30,0.43),steel,8","s*1.20,0.30,0.43),steel,8");
  if(modified===source)throw Error("Stale mutation: "+label);
  let rejected="";
  try{audit(modified)}catch(error){rejected=String(error.message);}
  if(!rejected)throw Error("Invalid prototype accepted: "+label);
  results.push({label,rejected});
 }
 return results;
}
if(require.main===module){
 const fs=require('node:fs'),path=require('node:path');
 const source=fs.readFileSync(path.resolve(__dirname,'../scripts/ui/A06TransportHelicopterV1.gd'),'utf8');
 const proof=audit(source);
 if(process.argv.includes('--self-test'))proof.rejected_mutations=selfTest(source);
 console.log(JSON.stringify(proof,null,2));
}
module.exports={audit,selfTest};
