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
   const arg=axis===2?'n,2,1,0.0':'n,0,side,'+y;
   check(source.includes('_loft('+name+','+arg+')'),'Source dispatch mismatch '+name);
 }
 function loft(Q,n,axis,side,y){
   const C=Q.map(q=>axis===2?[0,q[1],q[0]]:[side*q[0],y,q[1]]);
   const R=Q.map(q=>Array.from({length:n},(_,j)=>{const a=2*Math.PI*j/n;return axis===2?[Math.cos(a)*q[2],q[1]+Math.sin(a)*q[3],q[0]]:[side*q[0],y+Math.sin(a)*q[3],q[1]+Math.cos(a)*q[2]]}));
   const tris=[];
   function tri(a,b,c,o){if(dot(cross(sub(b,a),sub(c,a)),o)>0) [b,c]=[c,b];const v=cross(sub(b,a),sub(c,a));check(dot(v,v)>1e-13,'Degenerate face');check(dot(v,o)<0,'Outward winding');tris.push([a,b,c]);}
   for(let i=0;i<R.length-1;i++)for(let j=0;j<n;j++){const k=(j+1)%n,a=R[i][j],b=R[i][k],c=R[i+1][k],d=R[i+1][j],o=sub(avg([a,b,c,d]),avg([C[i],C[i+1]]));tri(a,b,c,o);tri(a,c,d,o);}
   for(const end of [0,R.length-1])for(let j=0;j<n;j++)tri(C[end],R[end][j],R[end][(j+1)%n],sub(C[end],C[end===0?1:end-1]));
   const edges=new Map(),verts=new Set(),key=p=>p.map(x=>Math.round(x*1e7)).join(',');
   for(const t of tris)for(let j=0;j<3;j++){let a=key(t[j]),b=key(t[(j+1)%3]);verts.add(a);let k=a<b?a+'|'+b:b+'|'+a,r=edges.get(k)||[0,0];r[0]++;r[1]+=a<b?1:-1;edges.set(k,r);}
   check([...edges.values()].every(([count,winding])=>count===2&&winding===0),'Open or inconsistently oriented edge');
   check(verts.size-edges.size+tris.length===2,'Invalid closed shell Euler characteristic');
   return tris.length;
 }
 const budgets=[];
 for(const [lod,n] of [[6,8],[8,10],[13,16]]){
   const parts=pieces.filter(p=>lod===13||p[0]!=='TIP'),triangles=parts.reduce((sum,[kind,axis,side,y])=>sum+loft(S[kind],n,axis,side,y),0);
   check(triangles<=[750,950,1600][[6,8,13].indexOf(lod)],'Art budget '+lod);
   budgets.push({lod,parts:parts.length,triangles});
 }
 // Cross-section test for physical visual seating, in the model's art units.
 // Use exact polygon intersections in the section plane, including LOD6.
 function section(Q,x){let i=Q.findIndex(q=>q[0]>=x);if(i===0)return Q[0];if(i<0)throw Error('outside section');const a=Q[i-1],b=Q[i],t=(x-a[0])/(b[0]-a[0]);return a.map((v,j)=>v+(b[j]-v)*t);}
 function ySpan(q,z,base,n){
   const ring=Array.from({length:n},(_,i)=>{const a=2*Math.PI*i/n;return [q[1]+Math.cos(a)*q[2],base+Math.sin(a)*q[3]]}),hits=[];
   for(let j=0;j<n;j++){const a=ring[j],b=ring[(j+1)%n];if(z>=Math.min(a[0],b[0])-1e-10&&z<=Math.max(a[0],b[0])+1e-10&&Math.abs(b[0]-a[0])>1e-10)hits.push(a[1]+(b[1]-a[1])*(z-a[0])/(b[0]-a[0]));}
   check(hits.length>=2,'Missing cross section');return [Math.min(...hits),Math.max(...hits)];
 }
 let minSeat=Infinity,minRaised=Infinity;
 for(let i=0;i<=200;i++){const x=S.TIP[0][0]+(S.TIP.at(-1)[0]-S.TIP[0][0])*i/200,t=section(S.TIP,x),w=section(S.WING,x),a=ySpan(t,t[1],.455,16),b=ySpan(w,t[1],.43,16);minSeat=Math.min(minSeat,Math.min(a[1],b[1])-Math.max(a[0],b[0]));minRaised=Math.min(minRaised,a[1]-b[1]);}
 check(minSeat>0&&minRaised>0,'Hero trim detached or hidden');
 // Wing and tail roots must be seated in the central shell.
 for(const name of ['WING','TAIL']){
   const q=S[name][0],h=section(S.SHELL,q[1]),base=name==='WING'?.43:.51;
   check((q[0]/h[2])**2+((base-h[1])/h[3])**2<.85,'Detached '+name+' root');
 }
 check(source.includes('static var _effect_meshes:Dictionary={}')&&source.includes('if lod==13:')&&source.includes('root.set_meta("a03_faction",faction)'),'Cache or faction contract absent');
 return {budgets,checked_closed_parts:budgets.reduce((s,b)=>s+b.parts,0),tip_samples:201,min_trim_overlap:minSeat,min_trim_relief:minRaised,scope:'source reconstruction only'};
}
if(require.main===module){const fs=require('node:fs'),path=require('node:path');const source=fs.readFileSync(path.resolve(__dirname,'../scripts/ui/A03LoiteringArtV1.gd'),'utf8');console.log(JSON.stringify(audit(source),null,2));}
module.exports={audit};
