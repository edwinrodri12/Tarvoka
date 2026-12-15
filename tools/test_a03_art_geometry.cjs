'use strict';
// Independently reconstruct the exact art-space stations; no engine or gameplay.
function audit(source){
 const check=(v,m)=>{if(!v)throw Error(m)};
 const stations=name=>{
   const block=source.match(new RegExp('const '+name+':Array\\[Vector4\\]=\\[([\\s\\S]*?)\\]'));
   check(block,name+' stations absent');
   const rows=[...block[1].matchAll(/Vector4\(([^)]+)\)/g)].map(m=>m[1].split(',').map(Number));
   check(rows.length>=3&&rows.every((q,i)=>q.length===4&&q.every(Number.isFinite)&&q[2]>0&&q[3]>0&&(i===0||q[0]>rows[i-1][0])),name+' station ordering or radius');
   return rows;
 };
 const add=(a,b)=>a.map((x,i)=>x+b[i]),sub=(a,b)=>a.map((x,i)=>x-b[i]),mul=(a,k)=>a.map(x=>x*k),dot=(a,b)=>a.reduce((s,x,i)=>s+x*b[i],0),cross=(a,b)=>[a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0]],avg=arr=>mul(arr.reduce(add),1/arr.length);
 const S=Object.fromEntries(['SHELL','WING','TRIM','TAIL','TIP'].map(n=>[n,stations(n)]));
 const pieces=[['SHELL',2,1,0],['TRIM',2,1,0],...[-1,1].flatMap(side=>[['WING',0,side,.43],['TAIL',0,side,.51],['TIP',0,side,.455]])];
 for(const [name,axis,side,y] of pieces){
   const arg=axis===2?'n,2,1,0.0,lod==13':'n,0,side,'+y+',lod==13';
   check(source.includes('_loft('+name+','+arg+')'),'Source dispatch mismatch '+name);
 }
 let minNormalDot=1,normalSamples=0;
 function loft(Q,n,axis,side,y,returnFaces=false){
   const C=Q.map(q=>axis===2?[0,q[1],q[0]]:[side*q[0],y,q[1]]);
   const R=Q.map(q=>Array.from({length:n},(_,j)=>{const a=2*Math.PI*j/n;return axis===2?[Math.cos(a)*q[2],q[1]+Math.sin(a)*q[3],q[0]]:[side*q[0],y+Math.sin(a)*q[3],q[1]+Math.cos(a)*q[2]]}));
   const tris=[];
   function smooth(i,j){
     const tangent=sub(R[i][(j+1)%n],R[i][(j+n-1)%n]),longitudinal=sub(R[Math.min(i+1,R.length-1)][j],R[Math.max(i-1,0)][j]);
     let normal=cross(tangent,longitudinal);normal=mul(normal,1/Math.sqrt(dot(normal,normal)));
     if(dot(normal,sub(R[i][j],C[i]))<0)normal=mul(normal,-1);
     check(normal.every(Number.isFinite)&&Math.abs(dot(normal,normal)-1)<1e-10,'Invalid smooth normal');
     return normal;
   }
   function tri(a,b,c,o){if(dot(cross(sub(b,a),sub(c,a)),o)>0) [b,c]=[c,b];const v=cross(sub(b,a),sub(c,a));check(dot(v,v)>1e-13,'Degenerate face');check(dot(v,o)<0,'Outward winding');tris.push([a,b,c]);}
   for(let i=0;i<R.length-1;i++)for(let j=0;j<n;j++){const k=(j+1)%n,a=R[i][j],b=R[i][k],c=R[i+1][k],d=R[i+1][j],o=sub(avg([a,b,c,d]),avg([C[i],C[i+1]]));tri(a,b,c,o);tri(a,c,d,o);
     if(n===24&&!returnFaces){
       for(const [face,normals] of [[[a,b,c],[smooth(i,j),smooth(i,k),smooth(i+1,k)]],[[a,c,d],[smooth(i,j),smooth(i+1,k),smooth(i+1,j)]]]){
         let normal=cross(sub(face[1],face[0]),sub(face[2],face[0]));if(dot(normal,o)<0)normal=mul(normal,-1);normal=mul(normal,1/Math.sqrt(dot(normal,normal)));
         for(const v of normals){minNormalDot=Math.min(minNormalDot,dot(normal,v));normalSamples++;}
       }
     }
   }
   for(const end of [0,R.length-1])for(let j=0;j<n;j++)tri(C[end],R[end][j],R[end][(j+1)%n],sub(C[end],C[end===0?1:end-1]));
   const edges=new Map(),verts=new Set(),key=p=>p.map(x=>Math.round(x*1e7)).join(',');
   for(const t of tris)for(let j=0;j<3;j++){let a=key(t[j]),b=key(t[(j+1)%3]);verts.add(a);let k=a<b?a+'|'+b:b+'|'+a,r=edges.get(k)||[0,0];r[0]++;r[1]+=a<b?1:-1;edges.set(k,r);}
   check([...edges.values()].every(([count,winding])=>count===2&&winding===0),'Open or inconsistently oriented edge');
   check(verts.size-edges.size+tris.length===2,'Invalid closed shell Euler characteristic');
   return returnFaces?tris:tris.length;
 }
 // Exact independent reconstruction of closed decorative reliefs.
 for(const snippet of [
   'var center:=Vector2(float(side)*1.015,0.42)',
   'var outline:Array[Vector2]=[Vector2(-0.10,-0.055),Vector2(-0.065,-0.09),Vector2(0.065,-0.09),Vector2(0.10,-0.055),Vector2(0.10,0.055),Vector2(0.065,0.09),Vector2(-0.065,0.09),Vector2(-0.10,0.055)]',
   'var scale:float=[1.0,1.0,0.72][layer]',
   'var relief:float=[-0.025,0.012,0.026][layer]',
   'ring.append(Vector3(p.x,top+relief,p.y))',
   'var cap:=Vector3(center.x,height+(-0.025 if end==0 else 0.026),center.y)',
   '_ornament(side,_mesh("wing",13,side))',
   '_part(body,"Ornament"+suffix,relief,ornament)'
 ])check(source.includes(snippet),'Ornament source contract: '+snippet);
 let reliefSamples=0,minEmbed=Infinity,minRaisedCap=Infinity,ornamentTriangles=0;
 for(const side of [-1,1]){
   const surface=loft(S.WING,24,0,side,.43,true),center=[side*1.015,.42],outline=[[-.10,-.055],[-.065,-.09],[.065,-.09],[.10,-.055],[.10,.055],[.065,.09],[-.065,.09],[-.10,.055]];
   const cross2=(a,b)=>a[0]*b[1]-a[1]*b[0],xz=v=>[v[0],v[2]];
   const top=p=>{
     let y=-Infinity;
     for(const [a,b,c] of surface){
       const e=sub(xz(b),xz(a)),f=sub(xz(c),xz(a)),q=sub(p,xz(a)),det=cross2(e,f);
       if(Math.abs(det)<1e-7)continue;
       const u=cross2(q,f)/det,v=cross2(e,q)/det;
       if(u>=-1e-6&&v>=-1e-6&&u+v<=1.000001)y=Math.max(y,a[1]+(b[1]-a[1])*u+(c[1]-a[1])*v);
     }
     check(Number.isFinite(y),'Relief outside surface');
     return y;
   };
   const rings=[1,1,.72].map((scale,l)=>outline.map(o=>{const p=add(center,mul([o[0]*side,o[1]],scale));return [p[0],top(p)+[-.025,.012,.026][l],p[1]]}));
   const tris=[];
   const tri=(a,b,c,o)=>{let n=cross(sub(b,a),sub(c,a));if(dot(n,o)>0){[b,c]=[c,b];n=mul(n,-1)}check(dot(n,n)>1e-13&&dot(n,o)<0,'Invalid ornamental face');tris.push([a,b,c]);};
   for(let l=0;l<2;l++)for(let j=0;j<8;j++){
     const k=(j+1)%8,a=rings[l][j],b=rings[l][k],c=rings[l+1][k],d=rings[l+1][j],m=avg([a,b,c,d]),o=[m[0]-center[0],0,m[2]-center[1]];
     tri(a,b,c,o);tri(a,c,d,o);
   }
   for(const end of [0,2]){
     const cap=[center[0],top(center)+(end===0?-.025:.026),center[1]];
     for(let j=0;j<8;j++){
       const a=rings[end][j],b=rings[end][(j+1)%8];tri(cap,a,b,[0,end===0?-1:1,0]);
       for(let i=0;i<=12;i++)for(let k=0;k<=12-i;k++){
         const p=add(mul(cap,1-(i+k)/12),add(mul(a,i/12),mul(b,k/12))),surfaceY=top(xz(p));
         if(end===0)minEmbed=Math.min(minEmbed,surfaceY-p[1]);else minRaisedCap=Math.min(minRaisedCap,p[1]-surfaceY);
         reliefSamples++;
       }
     }
   }
   const edges=new Map(),verts=new Set(),key=p=>p.map(x=>Math.round(x*1e7)).join(',');
   for(const t of tris)for(let j=0;j<3;j++){const a=key(t[j]),b=key(t[(j+1)%3]);verts.add(a);const k=a<b?a+'|'+b:b+'|'+a,r=edges.get(k)||[0,0];r[0]++;r[1]+=a<b?1:-1;edges.set(k,r);}
   check(tris.length===48&&[...edges.values()].every(([n,w])=>n===2&&w===0)&&verts.size-edges.size+tris.length===2,'Closed ornament topology');
   ornamentTriangles+=tris.length;
 }
 check(minEmbed>.004&&minRaisedCap>.004,'Ornamental relief embedded or floating');
 const budgets=[];
 for(const [lod,n] of [[6,8],[8,10],[13,24]]){
   const parts=pieces.filter(p=>lod===13||p[0]!=='TIP'),triangles=parts.reduce((sum,[kind,axis,side,y])=>sum+loft(S[kind],n,axis,side,y),0)+(lod===13?ornamentTriangles:0);
   check(triangles<=[512,640,2016][[6,8,13].indexOf(lod)],'Art budget '+lod);
   budgets.push({lod,parts:parts.length+(lod===13?2:0),triangles});
 }
 // Cross-section test for physical visual seating, in the model's art units.
 // Use exact polygon intersections in the section plane, including LOD6.
 function section(Q,x){check(x>=Q[0][0]-1e-9&&x<=Q.at(-1)[0]+1e-9,'outside section');x=Math.max(Q[0][0],Math.min(Q.at(-1)[0],x));let i=Q.findIndex(q=>q[0]>=x);if(i===0)return Q[0];if(i<0)throw Error('outside section');const a=Q[i-1],b=Q[i],t=(x-a[0])/(b[0]-a[0]);return a.map((v,j)=>v+(b[j]-v)*t);}
 function ySpan(q,z,base,n){
   const ring=Array.from({length:n},(_,i)=>{const a=2*Math.PI*i/n;return [q[1]+Math.cos(a)*q[2],base+Math.sin(a)*q[3]]}),hits=[];
   for(let j=0;j<n;j++){const a=ring[j],b=ring[(j+1)%n];if(z>=Math.min(a[0],b[0])-1e-10&&z<=Math.max(a[0],b[0])+1e-10&&Math.abs(b[0]-a[0])>1e-10)hits.push(a[1]+(b[1]-a[1])*(z-a[0])/(b[0]-a[0]));}
   check(hits.length>=2,'Missing cross section');return [Math.min(...hits),Math.max(...hits)];
 }
 let minSeat=Infinity,minRaised=Infinity;
 for(let i=0;i<=200;i++){const x=S.TIP[0][0]+(S.TIP.at(-1)[0]-S.TIP[0][0])*i/200,t=section(S.TIP,x),w=section(S.WING,x),a=ySpan(t,t[1],.455,24),b=ySpan(w,t[1],.43,24);minSeat=Math.min(minSeat,Math.min(a[1],b[1])-Math.max(a[0],b[0]));minRaised=Math.min(minRaised,a[1]-b[1]);}
 check(minSeat>0&&minRaised>0,'Hero tip trim detached or hidden');
 let dorsalSeat=Infinity,dorsalRelief=Infinity;
 for(let i=0;i<=200;i++){const z=S.TRIM[0][0]+(S.TRIM.at(-1)[0]-S.TRIM[0][0])*i/200,t=section(S.TRIM,z),h=section(S.SHELL,z),top=t[1]+t[3],shellTop=h[1]+h[3];dorsalSeat=Math.min(dorsalSeat,Math.min(top,shellTop)-Math.max(t[1]-t[3],h[1]-h[3]));dorsalRelief=Math.min(dorsalRelief,top-shellTop);}
 check(dorsalSeat>0&&dorsalRelief>0,'Dorsal finish detached or buried');
 check(minNormalDot>0.25&&normalSamples>0&&source.includes('tangent.cross(longitudinal).normalized()'),'Hero smooth normals must face the exterior');
 // Wing and tail roots must be seated in the central shell.
 for(const name of ['WING','TAIL']){
   const q=S[name][0],h=section(S.SHELL,q[1]),base=name==='WING'?.43:.51;
   check((q[0]/h[2])**2+((base-h[1])/h[3])**2<.85,'Detached '+name+' root');
 }
 check(source.includes('static var _effect_meshes:Dictionary={}')&&source.includes('if lod==13:')&&source.includes('root.set_meta("a03_faction",faction)'),'Cache or faction contract absent');
 // Independent finish checks from exact art constants and atlas declaration.
 const damage=source.match(/const DAMAGE_BLEND:Array\[float\]=\[([^\]]+)\]/);
 check(damage,'Damage blend constants missing');
 const blend=damage[1].split(',').map(Number);
 check(blend.length===5&&blend[0]===0&&blend.every((x,i)=>Number.isFinite(x)&&x>=0&&x<1&&(i===0||x>blend[i-1])),'Five progressive damage blends');
 const atlas=source.match(/Image\.create\((\d+),(\d+),false,Image\.FORMAT_RGB8\)/);
 check(atlas&&Number(atlas[1])===256&&Number(atlas[2])===256,'Bounded opaque atlas');
 check(source.includes('image.generate_mipmaps(kind=="normal")')&&source.includes('shell.albedo_texture=_finish_atlas("shell")')&&source.includes('faction_paint.albedo_texture=_finish_atlas("wing")')&&source.includes('shell.roughness_texture=_finish_atlas("roughness")')&&source.includes('trim.albedo_texture=_finish_atlas("trim")')&&source.includes('trim.roughness_texture=shell.roughness_texture'),'Shared finish map dispatch');
 for(const snippet of ['finish.roughness_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_RED','finish.metallic_texture=shell.roughness_texture','finish.metallic_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_GREEN','shell.metallic=lerpf(0.52,0.08,blend)','wing.metallic=lerpf(0.32,0.06,blend)','trim.metallic=lerpf(0.66,0.10,blend)','ornament.albedo_color=Color.WHITE.lerp(DAMAGE_TONE,blend)'])check(source.includes(snippet),'Missing premium finish '+snippet);
 for(const snippet of [
   'const HERO_PAINT_NEUTRAL:Color=Color("#687681")',
   'const ORNAMENT_COLOR:Color=Color("#697781")',
   'paint_base=paint_base.lerp(HERO_PAINT_NEUTRAL,0.28)',
   'wing.albedo_color=paint_base.lerp(DAMAGE_TONE,blend)',
   'Vector2(16.5,62),Vector2(7.5,10),3),_panel_distance(u,Vector2(38,83),Vector2(5.5,5.5),2.5)',
   'Vector2(64,53),Vector2(4.8,17),2)',
   'Vector2(4.4,24),Vector2(3.2,8),2),minf(_panel_distance(u,Vector2(6.5,59),Vector2(3.2,17),2),_panel_distance(u,Vector2(4.4,94),Vector2(3.0,10),2)))',
   'return maxf(maxf(q.x,q.y),(q.x+q.y+chamfer)*0.70710678)',
   'var groove:float=1.0-smoothstep(0.18,0.72,absf(panel))',
   'v+=0.09*inset-0.29*groove+0.19*rim-0.24*weather',
   'return Color(clampf(0.84-0.30*inset+0.15*groove+grain,0.0,1.0),clampf(0.42+0.44*rim+0.19*inset-weather,0.0,1.0),1.0,1.0)',
   'image.set_pixel(x,y,_finish_pixel(p,kind,grain))', 'if kind=="normal":\n            _fill_normal_atlas(image)'
 ])check(source.includes(snippet),'Decorative finish source contract: '+snippet);
 const clamp=x=>Math.min(1,Math.max(0,x)),smooth=(a,b,x)=>{let t=clamp((x-a)/(b-a));return t*t*(3-2*t)};
 const pd=(x,y,cx,cy,hx,hy,ch)=>{let qx=Math.abs(x-cx)-hx,qy=Math.abs(y-cy)-hy;return Math.max(qx,qy,(qx+qy+ch)*.70710678)};
 const mask=(x,y,k)=>{let u=Math.abs(x-64);return k==='wing'?Math.min(pd(u,y,16.5,62,7.5,10,3),pd(u,y,38,83,5.5,5.5,2.5)):k==='trim'?pd(x,y,64,53,4.8,17,2):Math.min(pd(u,y,4.4,24,3.2,8,2),pd(u,y,6.5,59,3.2,17,2),pd(u,y,4.4,94,3,10,2))};
 const ranges={};let texels=0,distinctChannels=0;
 for(const kind of ['shell','wing','trim','roughness']){
   let lo=1,hi=0,colors=new Set(),seams=0;
   for(let y=0;y<256;y++)for(let x=0;x<256;x++){
     const p=(x+.5)*.5,q=(y+.5)*.5,grain=((x*11+y*17+x*y*3)%13)/255,band=Math.abs(p-64);
     const d=kind==='roughness'?Math.min(mask(p,q,'shell'),mask(p,q,'wing'),mask(p,q,'trim')):mask(p,q,kind);
     const inset=1-smooth(-.65,.15,d),groove=1-smooth(.18,.72,Math.abs(d)),rim=1-smooth(.1,.8,Math.abs(d+1.3)),weather=grain*rim*3;
     let channels;
     if(kind==='roughness'){
       channels=[clamp(.84-.30*inset+.15*groove+grain),clamp(.42+.44*rim+.19*inset-weather),1];
       if(Math.abs(channels[0]-channels[1])>.08)distinctChannels++;
     }else{
       let v=(kind==='wing'?(band>=28&&band<=31.5?.31:band>31.5&&band<=33.5?.99:band>33.5?.62:.80):kind==='trim'?(band>5?.62:.92):.93)-grain;
       v=clamp(v+.09*inset-.29*groove+.19*rim-.24*weather);
       channels=[v,clamp(v-.025*rim),clamp(v-.06*rim)];
     }
     check(channels.every(v=>Number.isFinite(v)&&v>=0&&v<=1),'Invalid opaque finish channel');
     lo=Math.min(lo,channels[0]);hi=Math.max(hi,channels[0]);colors.add(channels.map(v=>Math.round(v*255)).join(','));if(groove>.5)seams++;texels++;
   }
   check(hi-lo>.20&&colors.size>30&&seams>80,'Flat or empty decorative finish '+kind);
   ranges[kind]={min:lo,max:hi,distinct_rgb:colors.size,panel_outline_texels:seams};
 }
 check(distinctChannels>20000,'Packed material channels not independent');
 for(const snippet of [
   'var tangent:Vector3=Vector3.RIGHT-chosen*chosen.x',
   'if tangent.length_squared()<0.000001:',
   'tangent=Vector3.FORWARD-chosen*chosen.dot(Vector3.FORWARD)',
   'var handedness:float=1.0 if chosen.cross(tangent).dot(Vector3.BACK)>=0.0 else -1.0',
   'st.set_tangent(Plane(tangent,handedness))',
   '_tri(st,a,b,c,outward,na,nb,nc,true)',
   '_tri(st,a,c,d,outward,na,nc,nd,true)',
   '_tri(st,center,ring[j],ring[(j+1)%segments],outward,Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,smooth)',
   'return 0.13*inset-0.16*groove+0.09*rim+0.008*sin(p.x*1.7)*sin(p.y*1.3)',
   'const STRIDE:int=258','var heights:=PackedFloat64Array()','heights.resize(STRIDE*STRIDE)',
   'heights[y*STRIDE+x]=_finish_height(Vector2((float(x)-0.5)*0.5,(float(y)-0.5)*0.5))',
   'var center:int=(y+1)*STRIDE+x+1',
   'var dx:float=heights[center+1]-heights[center-1]',
   'var dy:float=heights[center+STRIDE]-heights[center-STRIDE]',
   'image.set_pixel(x,y,_normal_pixel(dx,dy))',
   'var normal:=Vector3(-dx,-dy,1.0).normalized()',
   'return Color(normal.x*0.5+0.5,normal.y*0.5+0.5,normal.z*0.5+0.5,1.0)',
   'finish.normal_enabled=true','finish.normal_texture=_finish_atlas("normal")','finish.normal_scale=0.55'
 ])check(source.includes(snippet),'Surface normal detail contract: '+snippet);
 const ht=(x,y)=>{let d=Math.min(mask(x,y,'shell'),mask(x,y,'wing'),mask(x,y,'trim'));return .13*(1-smooth(-.65,.15,d))-.16*(1-smooth(.18,.72,Math.abs(d)))+.09*(1-smooth(.1,.8,Math.abs(d+1.3)))+.008*Math.sin(x*1.7)*Math.sin(y*1.3)};
 const stride=258,heights=new Float64Array(stride*stride);
 let cachedHeightCalls=0,referenceHeightCalls=0,normalExact=0;
 for(let y=0;y<stride;y++)for(let x=0;x<stride;x++){heights[y*stride+x]=ht((x-.5)*.5,(y-.5)*.5);cachedHeightCalls++;}
 let normalTexels=0,tiltedTexels=0,minNormalZ=1,maxEncodedLengthError=0;
 for(let y=0;y<256;y++)for(let x=0;x<256;x++){
   let p=(x+.5)*.5,q=(y+.5)*.5,dx=ht(p+.5,q)-ht(p-.5,q),dy=ht(p,q+.5)-ht(p,q-.5),n=[-dx,-dy,1],len=Math.hypot(...n);n=mul(n,1/len);
   referenceHeightCalls+=4;
   const i=(y+1)*stride+x+1,cdx=heights[i+1]-heights[i-1],cdy=heights[i+stride]-heights[i-stride];
   check(cdx===dx&&cdy===dy,'Cached normal gradient differs at '+x+','+y);
   normalExact++;
   const decoded=n.map(v=>Math.round((v*.5+.5)*255)/255*2-1);
   minNormalZ=Math.min(minNormalZ,n[2]);maxEncodedLengthError=Math.max(maxEncodedLengthError,Math.abs(Math.hypot(...decoded)-1));
   if(n[2]<.995)tiltedTexels++;
   normalTexels++;
 }
 check(minNormalZ>.85&&tiltedTexels>500&&maxEncodedLengthError<.012,'Normal map quality bounds');
 let tangentSamples=0,maxTangentDot=0,minTangentLength=Infinity;
 for(let lat=0;lat<=90;lat++)for(let lon=0;lon<180;lon++){
   const theta=Math.PI*lat/90,phi=2*Math.PI*lon/180,n=[Math.sin(theta)*Math.cos(phi),Math.cos(theta),Math.sin(theta)*Math.sin(phi)];
   let t=sub([1,0,0],mul(n,n[0]));if(dot(t,t)<1e-6)t=sub([0,0,-1],mul(n,-n[2]));
   const length=Math.hypot(...t);minTangentLength=Math.min(minTangentLength,length);t=mul(t,1/length);
   const b=cross(n,t),sign=dot(b,[0,0,1])>=0?1:-1;
   check(t.every(Number.isFinite)&&Math.abs(Math.hypot(...t)-1)<1e-10&&Math.abs(Math.hypot(...b)-1)<1e-10&&[1,-1].includes(sign),'Invalid tangent basis');
   maxTangentDot=Math.max(maxTangentDot,Math.abs(dot(n,t)));tangentSamples++;
 }
 check(minTangentLength>0&&maxTangentDot<1e-10,'Tangent perpendicularity');
 for(const snippet of [
  'static var _emblem_maps:Dictionary={}',
  'var texture:Texture2D=Style.emblem_texture(faction)',
  'crest=sheet.get_region(Rect2i(atlas.region))',
  'sheet.is_compressed() and sheet.decompress()!=OK',
  'crest.is_compressed() and crest.decompress()!=OK',
  'return _emblem_map(-1)',
  'crest.resize(36,36,Image.INTERPOLATE_LANCZOS)',
  'Image.create(64,64,false,Image.FORMAT_RGB8)',
  'base=base.lerp(muted,0.88*ink.a)',
  'image.set_pixel(x,y,Color(base.r,base.g,base.b,1.0))',
  '_emblem_maps[faction]=result',
  'ornament.albedo_texture=_emblem_map(faction)',
  'ornament.albedo_texture=_emblem_map(int(root.get_meta("a03_faction")))',
  'ornament=_material(Color.WHITE,0.28,0.62)',
  'uv.append(Vector2(clampf(0.5+(vertex.x-center.x)/0.20,0.0,1.0),clampf(0.5+(vertex.z-center.y)/0.18,0.0,1.0)))'
 ])check(source.includes(snippet),'Approved crest contract: '+snippet);
 const glyphBlock=source.match(/var glyphs:Array=\[([\s\S]*?)\n\s*\]/);
 check(glyphBlock,'Identity glyphs absent');
 const glyphs=[...glyphBlock[1].matchAll(/\[(.*?)\]/g)].map(g=>[...g[1].matchAll(/"([01]{5})"/g)].map(m=>m[1]));
 check(glyphs.length===3&&glyphs.every(g=>g.length===7),'Three valid pixel glyphs');
 check(source.includes('image.set_pixel(23+letter*6+column,47+row,Color("#d0d7dc"))'),'Identity plaque layout mismatch');
 const atlasBlock=source.slice(source.indexOf('static func _finish_atlas('),source.indexOf('static func _emblem_map('));
 check(!atlasBlock.includes('glyphs')&&!atlasBlock.includes('23+letter*6+column'),'Projected wing atlas must not mirror identity');
 const plaqueOutline=[[-.10,-.055],[-.065,-.09],[.065,-.09],[.10,-.055],[.10,.055],[.065,.09],[-.065,.09],[-.10,.055]].map(p=>mul(p,.72));
 let glyphPixels=0,minGlyphMargin=Infinity;
 for(let letter=0;letter<3;letter++)for(let row=0;row<7;row++)for(let col=0;col<5;col++)if(glyphs[letter][row][col]==='1'){
   const x=23+letter*6+col,y=47+row,p=[((x+.5)/64-.5)*.20,((y+.5)/64-.5)*.18];
   for(let j=0;j<8;j++){
     const a=plaqueOutline[j],b=plaqueOutline[(j+1)%8],e=sub(b,a),q=sub(p,a);
     const margin=(e[0]*q[1]-e[1]*q[0])/Math.hypot(...e);
     check(margin>.001,'Identity outside raised plaque cap');
     minGlyphMargin=Math.min(minGlyphMargin,margin);
   }
   glyphPixels++;
 }
 const materialColors=['56616a','202a33','45515d','ffffff','2375F3','E52932','34C742','F3BE26','A34BEC','ED851D','19BDD3','AEB5C2','8199a8'];
 const rgb=h=>[0,2,4].map(i=>parseInt(h.slice(i,i+2),16)/255);
 const damageTone=rgb('171719');
 const factionColors=materialColors.slice(4).map(hex=>rgb(hex).map((v,i)=>v*.72+rgb('687681')[i]*.28));
 let minHeroFactionDistance=Infinity;
 for(let i=0;i<factionColors.length;i++)for(let j=0;j<i;j++)minHeroFactionDistance=Math.min(minHeroFactionDistance,Math.hypot(...sub(factionColors[i],factionColors[j])));
 check(minHeroFactionDistance>.10,'Muted hero colors became too similar');
 let damageSamples=0,minColorDistance=Infinity;
 check(source.includes('const DAMAGE_TONE:Color=Color("#171719")')&&source.includes('const SHELL_COLOR:Color=Color("#56616a")')&&source.includes('const TRIM_COLOR:Color=Color("#202a33")'),'Actual damage tones');
 for(const hex of materialColors){
   const base=rgb(hex),states=blend.map(t=>base.map((v,i)=>v*(1-t)+damageTone[i]*t));
   check(states[0].every((v,i)=>v===base[i]),'Exact base restoration');
   for(let i=1;i<states.length;i++){
     const distance=Math.hypot(...sub(states[i],states[i-1]));
     check(distance>0.01,'Indistinguishable adjacent damage colors');
     minColorDistance=Math.min(minColorDistance,distance);damageSamples++;
   }
 }
 check(source.includes('_damage_finish(root,int(root.get_meta("a03_stage",0)))')&&source.includes('_damage_finish(root,stage)'),'Damage-aware repaint and pose');
 // Numerical surface audit of the decorative hero smoke. The sphere
 // parameterization itself is supplied by Godot, not measured here.
 for(const snippet of [
   'static var _effect_materials:Dictionary={}',
   'static var _hero_smoke_cache:ArrayMesh',
   'source.radial_segments=12',
   'source.rings=6',
   'var wave:float=unit.x*unit.x-unit.z*unit.z',
   'var lobe:float=unit.x*unit.y*unit.z',
   'var radial:float=1.0+0.09*wave+0.18*lobe',
   'vertices[i]=p*radial',
   'var gradient:=Vector3(0.18*unit.x+0.18*unit.y*unit.z,0.18*unit.x*unit.z,-0.18*unit.z+0.18*unit.x*unit.y)',
   'var tangent:Vector3=gradient-unit*gradient.dot(unit)',
   'normals[i]=(unit-tangent/radial).normalized()',
   'var tone:float=clampf(0.78+0.14*unit.y+0.08*wave+0.07*lobe,0.55,1.0)',
   'colors.append(Color(tone,tone,tone,1.0))',
   'arrays[Mesh.ARRAY_TANGENT]=null',
   'mat.vertex_color_use_as_albedo=true',
   '_effect_materials[kind]=mat',
   'created.radial_segments=8 if lod==13 else 6',
   'created.rings=4 if lod==13 else 3',
   'var smoke_mesh:Mesh=sphere',
   'smoke_mesh=_hero_smoke_cache',
   'puff.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF',
   'flash.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF'
 ])check(source.includes(snippet),'Missing smoke contract '+snippet);
 const norm=a=>Math.sqrt(dot(a,a)),unit=a=>mul(a,1/norm(a));
 const smoke=u=>{
   const [x,y,z]=u,w=x*x-z*z,l=x*y*z;
   const r=1+.09*w+.18*l,g=[.18*x+.18*y*z,.18*x*z,-.18*z+.18*x*y],t=sub(g,mul(u,dot(g,u)));
   return {p:mul(u,.5*r),n:unit(sub(u,mul(t,1/r))),tone:Math.max(.55,Math.min(1,.78+.14*y+.08*w+.07*l))};
 };
 let sampleCount=0,minRadius=Infinity,maxRadius=0,minOutward=1,maxOrthogonalityError=0,minTone=1,maxTone=0;
 for(let lat=0;lat<=90;lat++){
   const theta=Math.PI*lat/90;
   for(let lon=0;lon<180;lon++){
     const phi=2*Math.PI*lon/180;
     const u=[Math.sin(theta)*Math.cos(phi),Math.cos(theta),Math.sin(theta)*Math.sin(phi)];
     const f=smoke(u),t1=unit(cross(u,Math.abs(u[1])>.9?[1,0,0]:[0,1,0])),t2=unit(cross(u,t1));
     for(const t of [t1,t2]){
       const delta=.00001;
       const derivative=unit(sub(smoke(unit(add(u,mul(t,delta)))).p,smoke(unit(sub(u,mul(t,delta)))).p));
       maxOrthogonalityError=Math.max(maxOrthogonalityError,Math.abs(dot(derivative,f.n)));
     }
     minRadius=Math.min(minRadius,norm(f.p));maxRadius=Math.max(maxRadius,norm(f.p));
     minOutward=Math.min(minOutward,dot(u,f.n));minTone=Math.min(minTone,f.tone);maxTone=Math.max(maxTone,f.tone);sampleCount++;
   }
 }
 check(minRadius>=.43&&maxRadius<=.57&&maxRadius-minRadius>.07,'Smoke shape bounds');
 check(minOutward>.95&&maxOrthogonalityError<1e-6,'Smoke normals');
 check(minTone>=.55&&maxTone<=1,'Smoke vertex tone');
 for(let lat=0;lat<=90;lat++){
   const a=Math.PI*lat/90;
   const f=smoke([Math.sin(a),Math.cos(a),0]),g=smoke([Math.sin(a)*Math.cos(2*Math.PI),Math.cos(a),Math.sin(a)*Math.sin(2*Math.PI)]);
   check(norm(sub(f.p,g.p))<1e-10&&norm(sub(f.n,g.n))<1e-10&&Math.abs(f.tone-g.tone)<1e-10,'Smoke UV seam continuity');
 }
 return {smoke:{direction_samples:sampleCount,seam_samples:91,min_radius:minRadius,max_radius:maxRadius,min_outward_dot:minOutward,max_normal_tangent_error:maxOrthogonalityError,min_tone:minTone,max_tone:maxTone,shared_materials:4,fx_nodes_per_actor:4},ornaments:{count:2,triangles:ornamentTriangles,cap_samples:reliefSamples,min_embed:minEmbed,min_cap_relief:minRaisedCap},finish:{atlas_dimensions:[256,256],maps:5,approved_crest_cache:{max_maps:9,size:[64,64],source:'VisualStyle.emblem_texture',native_pixels_verified:false},texels:texels+normalTexels,normal_detail:{texels:normalTexels,exact_cached_gradients:normalExact,reference_height_calls:referenceHeightCalls,cached_height_calls:cachedHeightCalls,temporary_grid_bytes:heights.byteLength,tilted_texels:tiltedTexels,min_z:minNormalZ,max_encoded_length_error:maxEncodedLengthError,tangent_samples:tangentSamples,max_tangent_dot:maxTangentDot},distinct_material_channel_texels:distinctChannels,panel_ranges:ranges,min_hero_faction_rgb_distance:minHeroFactionDistance,glyph_pixels:glyphPixels,min_glyph_plaque_margin:minGlyphMargin,damage_transitions:damageSamples,min_damage_rgb_distance:minColorDistance,blends:blend},budgets,checked_closed_parts:budgets.reduce((s,b)=>s+b.parts,0),tip_samples:201,min_trim_overlap:minSeat,min_trim_relief:minRaised,dorsal_samples:201,min_dorsal_overlap:dorsalSeat,min_dorsal_relief:dorsalRelief,smooth_normal_samples:normalSamples,min_smooth_normal_dot:minNormalDot,scope:'source reconstruction only'};
}
function smokeSelfTest(source){
 const cases=[
   ['radial bound','var radial:float=1.0+0.09*wave+0.18*lobe','var radial:float=1.0+0.90*wave+0.18*lobe'],
   ['surface normals','normals[i]=(unit-tangent/radial).normalized()','normals[i]=unit'],
   ['material cache','_effect_materials[kind]=mat','_effect_materials["other"]=mat'],
   ['tactical geometry','created.rings=4 if lod==13 else 3','created.rings=4 if lod==13 else 8'],
   ['shadow budget','puff.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF','puff.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON']
 ];
 const rejected=[];
 for(const [name,from,to] of cases){
   if(!source.includes(from))throw Error('Missing fixture '+name);
   let denied=false;
   try{audit(source.replace(from,to));}catch(e){denied=true;}
   if(!denied)throw Error('Accepted faulty source '+name);
   rejected.push(name);
 }
 return rejected;
}
function finishSelfTest(source){
 const cases=[
  ['floating ornament','var relief:float=[-0.025,0.012,0.026][layer]','var relief:float=[0.025,0.04,0.05][layer]'],
  ['missing decorative mesh','_part(body,"Ornament"+suffix,relief,ornament)','pass'],
  ['packed channels swapped','finish.metallic_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_GREEN','finish.metallic_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_RED'],
  ['unbounded texture size','Image.create(256,256,false,Image.FORMAT_RGB8)','Image.create(1024,1024,false,Image.FORMAT_RGB8)'],
  ['removed hero paint tone','paint_base=paint_base.lerp(HERO_PAINT_NEUTRAL,0.28)','paint_base=HERO_PAINT_NEUTRAL'],
  ['normal map disabled','finish.normal_enabled=true','finish.normal_enabled=false'],
  ['invalid tangent','st.set_tangent(Plane(tangent,handedness))','st.set_tangent(Plane(chosen,handedness))'],
  ['normal mipmaps disabled','image.generate_mipmaps(kind=="normal")','image.generate_mipmaps(false)'],
  ['official crest omitted','var texture:Texture2D=Style.emblem_texture(faction)','var texture:Texture2D=null'],
  ['crest not repainted','ornament.albedo_texture=_emblem_map(int(root.get_meta("a03_faction")))','ornament.albedo_texture=_emblem_map(-1)'],
  ['crest transparency','image.set_pixel(x,y,Color(base.r,base.g,base.b,1.0))','image.set_pixel(x,y,Color(base.r,base.g,base.b,0.0))'],
  ['misplaced plaque identity','image.set_pixel(23+letter*6+column,47+row,Color("#d0d7dc"))','image.set_pixel(0,0,Color("#d0d7dc"))']
 ];
 for(const [name,a,b] of cases){if(!source.includes(a))throw Error('Missing fixture '+name);let denied=false;try{audit(source.replace(a,b))}catch(e){denied=true}if(!denied)throw Error('Accepted faulty finish '+name)}
 return cases.map(c=>c[0]);
}
if(require.main===module){const fs=require('node:fs'),path=require('node:path');const source=fs.readFileSync(path.resolve(__dirname,'../scripts/ui/A03LoiteringArtV1.gd'),'utf8');console.log(JSON.stringify({...audit(source),rejected_smoke_mutations:smokeSelfTest(source),rejected_finish_mutations:finishSelfTest(source)},null,2));}
module.exports={audit,smokeSelfTest,finishSelfTest};
