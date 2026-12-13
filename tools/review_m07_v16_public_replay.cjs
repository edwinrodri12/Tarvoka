'use strict';
// Offline V1.6 replay auditor. Run only on extracted, digest-verified Actions artifacts.
// Native archive must first pass review_m07_v16_inspection_archives.py; no live network or PCK verification.
function audit(m, hashes, native, receipt, pre, pub, commit) {
  const need=(ok,msg)=>{if(!ok)throw Error(msg)},hex=(s,n)=>typeof s==='string'&&s.length===n&&/^[a-f0-9]+$/.test(s);
  const eq=(a,b)=>JSON.stringify(a)===JSON.stringify(b);
  const paths=['M07LandingShipV1','M07StudioControlsV1','CampUnifiedStudioAdapterV1','M07InspectionFinishV16','M07InspectionDamageV16','M07InspectionMechanismsV16','M07InspectionSurfaceV16','M07StudioFrameV16'].map(s=>'scripts/ui/'+s+'.gd');
  const art=[paths[0],...paths.slice(3,7)], profile='1.6-weather-glass', sources=m.m07_inspection_sources_sha256;
  need(hex(commit,40)&&m.source_commit===commit&&hex(m.bundle_sha256,64),'commit/bundle identity');
  need(m.m07==='V1.5'&&m.m07_entry==='?unidad=m07'&&m.m07_status==='EN REVISION'&&m.m07_inspection_revision==='V1.6'&&m.m07_inspection_status==='EN REVISION'&&m.m07_inspection_profile===profile,'manifest revision/profile');
  need(sources&&Object.keys(sources).length===8&&Object.keys(hashes).length===8&&paths.every(p=>hex(sources[p],64)&&sources[p]===hashes[p]),'eight source hashes');
  need(m.m07_source_sha256===sources[paths[0]]&&m.m07_controls_sha256===sources[paths[1]]&&art.every(p=>native[p]===sources[p]),'native/browser source identity');
  need(receipt.candidate==='1.6-inspection'&&receipt.failures===0&&Array.isArray(receipt.states)&&receipt.states.length===27,'native receipt');
  const budgets=new Map();
  for(const s of receipt.states){
    const k=s.faction+':'+s.lod;
    need(Number.isInteger(s.faction)&&s.faction>=-1&&s.faction<=7&&[6,8,13].includes(s.lod)&&!budgets.has(k)&&Number.isInteger(s.original_triangles)&&s.original_triangles>0&&Number.isInteger(s.candidate_triangles)&&s.candidate_triangles<6500&&(s.lod===13?s.candidate_triangles>s.original_triangles:s.candidate_triangles===s.original_triangles),'native state budget');
    budgets.set(k,s.candidate_triangles);
  }
  const budget=budgets.get('0:13');
  need(Array.from({length:9},(_,i)=>i-1).every(f=>[6,8,13].every(l=>budgets.get(f+':'+l)===budgets.get('0:'+l))),'native faction parity');
  const stable=['role','revision','inspection_finish','material_polish','stage','lod','polished_glass','polished_scars','polished_ladder','intentional_visible_smoke_quads','triangles','visible_meshes','unexpected_alpha'];
  function model(i,d,w,h){
    need(i&&i.role==='m07_landing'&&i.revision==='1.5'&&i.inspection_finish==='1.6'&&i.material_polish===profile&&i.stage===d&&i.lod===13&&i.polished_glass===7&&i.polished_scars===2&&i.polished_ladder===6&&i.intentional_visible_smoke_quads===(d===3?4:0)&&i.unexpected_alpha===0,'inspection model inventory');
    need(['same_selector','same_viewport','controls_visible','controls_in_quick_panel','generic_animation_hidden','generic_faction_hidden','water_visible'].every(k=>i[k]===true)&&i.factions===9&&i.damage_states===5&&i.lod_states===3&&i.visible_smoke===(d===3)&&i.visible_fire===(d===3),'controls/FX');
    need(Number.isInteger(i.triangles)&&i.triangles>0&&i.triangles<=budget&&Number.isInteger(i.visible_meshes)&&i.visible_meshes>0&&i.visible_meshes<=i.triangles,'visible geometry budget');
    const p=i.compact_panel,e=i.inspection_envelope,[x,y,a,b]=[i.center_x,i.center_y,i.width_ratio,i.height_ratio];
    need(p&&p.state_row===true&&p.quick_actions===2&&Number.isFinite(p.min_touch_height)&&p.min_touch_height>=44&&Number.isFinite(p.min_visible_ratio)&&p.min_visible_ratio>=.97&&p.min_visible_ratio<=1,'compact panel');
    need(Number.isInteger(i.viewport_width)&&i.viewport_width>0&&i.viewport_width<=w&&Number.isInteger(i.viewport_height)&&i.viewport_height>0&&i.viewport_height<=h,'viewport dimensions');
    need([x,y,a,b].every(Number.isFinite)&&a>0&&b>0&&a<=.98&&b<=.98&&Math.max(a,b)>=.4&&x-a/2>=0&&x+a/2<=1&&y-b/2>=0&&y+b/2<=1,'visible frame clipped');
    need(e&&e.valid===true&&Number.isInteger(e.points)&&e.points>0&&e.points===i.frame_points&&[e.left,e.top,e.right,e.bottom,e.min_depth,e.max_depth,e.near,e.far].every(Number.isFinite)&&e.left>=0&&e.top>=0&&e.right<=1&&e.bottom<=1&&e.left<e.right&&e.top<e.bottom&&e.near>0&&e.far>e.near&&e.min_depth>e.near&&e.max_depth<e.far&&e.max_depth>=e.min_depth,'animated envelope clipped');
  }
  function manual(s,d){
    if(d===3){need(s===null,'damaged selector receipt');return}
    need(s&&s.passed===true&&eq(s.route,['m07_landing','apc','m07_landing'])&&s.input==='canvas mouse click, arrow keys, Enter','selector route');
    const ids=['viewport_id','initial_model','bastion_model','returned_model'].map(k=>s[k]);
    need(ids.every(v=>typeof v==='string'&&/^[1-9][0-9]*$/.test(v))&&new Set(ids).size===4,'selector identities');
    const f=[s.bastion_focus,s.m07_focus];
    need(f.every(a=>Array.isArray(a)&&a.length>0&&a.every((v,j)=>Number.isInteger(v)&&v>=(j===0?-1:0)&&(j===0||v!==a[j-1]))&&a.at(-1)>=0)&&f[0].at(-1)!==f[1].at(-1),'selector focus');
  }
  function rows(list,publicSite){
    need(Array.isArray(list)&&list.length===4,'four browser cases');
    const map=new Map();
    for(const {row:r,frame:f} of list){
      const {width:w,height:h,stage:d}=r,k=w+':'+d,i=r.inspection;
      need(((w===1280&&h===720)||(w===844&&h===390))&&[0,3].includes(d)&&!map.has(k),'case inventory');
      need(r.source_commit===commit&&r.bundle_sha256===m.bundle_sha256&&r.art_sha256===m.m07_source_sha256&&r.controls_sha256===m.m07_controls_sha256&&eq(r.errors,[]),'case identity/errors');
      need(i&&i.m07_inspection_revision==='V1.6'&&i.m07_inspection_status==='EN REVISION'&&i.m07_inspection_profile===profile&&i.m07_inspection_sources_sha256&&Object.keys(i.m07_inspection_sources_sha256).length===8&&paths.every(p=>i.m07_inspection_sources_sha256[p]===sources[p]),'case inspection identity');
      const expected=(publicSite?'https://edwinrodri12.github.io/Tarvoka/':'http://127.0.0.1:8127/')+'?unidad='+(w===1280?'m07':'landing_ship')+'&rev='+commit+'&dano='+d;
      need(r.url===expected,'exact browser URL');
      model(r.info,d,w,h);model(r.direct_info,d,w,h);manual(r.manual_selection,d);
      need(stable.every(p=>r.info[p]===r.direct_info[p]),'direct/selector model mismatch');
      need(f.width===w&&f.height===h&&hex(f.png,64)&&hex(f.rgb,64)&&f.png===r.png_sha256&&f.rgb===r.rgb_sha256,'decoded screenshot receipt');
      map.set(k,{r,f});
    }
    for(const w of [1280,844])need(map.get(w+':0').f.png!==map.get(w+':3').f.png&&map.get(w+':0').f.rgb!==map.get(w+':3').f.rgb,'D0/D3 raster reused');
    for(const d of [0,3])need(stable.every(p=>map.get('1280:'+d).r.info[p]===map.get('844:'+d).r.info[p]),'desktop/mobile model mismatch');
    return map;
  }
  const a=rows(pre,false),b=pub===null?null:rows(pub,true);
  if(b)for(const [k,v] of a)need(stable.every(p=>v.r.info[p]===b.get(k).r.info[p]),'predeploy/public model mismatch');
  return {source_commit:commit,bundle_sha256:m.bundle_sha256,profile,native_budget:budget,matched_native_art:5,verified_sources:8,predeploy_cases:4,public_cases:b?4:0,manual_selector_cases:b?4:2,mode:b?'predeploy-public-cross-check':'predeploy-only-public-not-verified',scope:'Offline extracted evidence consistency only; independently verify artifact digests, native audit, PCK and successful CI. Not live or artistic approval.'};
}

function selfTest(){
  const H=n=>n.toString(16).padStart(64,'0'),commit='a'.repeat(40),paths=['M07LandingShipV1','M07StudioControlsV1','CampUnifiedStudioAdapterV1','M07InspectionFinishV16','M07InspectionDamageV16','M07InspectionMechanismsV16','M07InspectionSurfaceV16','M07StudioFrameV16'].map(s=>'scripts/ui/'+s+'.gd');
  const hashes=Object.fromEntries(paths.map((p,i)=>[p,H(i+1)])),inspection={m07_inspection_revision:'V1.6',m07_inspection_status:'EN REVISION',m07_inspection_profile:'1.6-weather-glass',m07_inspection_sources_sha256:hashes};
  const m={...inspection,source_commit:commit,bundle_sha256:H(11),m07:'V1.5',m07_entry:'?unidad=m07',m07_status:'EN REVISION',m07_source_sha256:H(1),m07_controls_sha256:H(2)};
  const receipt={candidate:'1.6-inspection',failures:0,states:Array.from({length:9},(_,i)=>[6,8,13].map(l=>({faction:i-1,lod:l,original_triangles:1200,candidate_triangles:l===13?6476:1200}))).flat()};
  function cases(pub){return [[1280,720],[844,390]].flatMap(([width,height],i)=>[0,3].map((stage,j)=>{
    const info={role:'m07_landing',revision:'1.5',inspection_finish:'1.6',material_polish:'1.6-weather-glass',stage,lod:13,polished_glass:7,polished_scars:2,polished_ladder:6,intentional_visible_smoke_quads:j?4:0,unexpected_alpha:0,same_selector:true,same_viewport:true,controls_visible:true,controls_in_quick_panel:true,generic_animation_hidden:true,generic_faction_hidden:true,water_visible:true,factions:9,damage_states:5,lod_states:3,visible_smoke:!!j,visible_fire:!!j,triangles:5500+j*200,visible_meshes:240,compact_panel:{state_row:true,quick_actions:2,min_touch_height:44,min_visible_ratio:1},viewport_width:width-300,viewport_height:height,center_x:.5,center_y:.5,width_ratio:.8,height_ratio:.6,frame_points:200,inspection_envelope:{valid:true,points:200,left:.05,top:.05,right:.95,bottom:.95,min_depth:2,max_depth:8,near:.1,far:20}};
    const frame={width,height,png:H(30+i*2+j),rgb:H(40+i*2+j)};
    return {frame,row:{width,height,stage,info,direct_info:JSON.parse(JSON.stringify(info)),inspection,source_commit:commit,bundle_sha256:H(11),art_sha256:H(1),controls_sha256:H(2),errors:[],manual_selection:j?null:{passed:true,route:['m07_landing','apc','m07_landing'],input:'canvas mouse click, arrow keys, Enter',viewport_id:'1',initial_model:'2',bastion_model:'3',returned_model:'4',bastion_focus:[-1,0,1],m07_focus:[1,2,3]},url:(pub?'https://edwinrodri12.github.io/Tarvoka/':'http://127.0.0.1:8127/')+'?unidad='+(i?'landing_ship':'m07')+'&rev='+commit+'&dano='+stage,png_sha256:frame.png,rgb_sha256:frame.rgb}};
  }))}
  const args=()=>JSON.parse(JSON.stringify([m,hashes,hashes,receipt,cases(false),cases(true),commit]));
  if(audit(...args()).public_cases!==4)throw Error('positive fixture');
  const pending=args();pending[5]=null;const preOnly=audit(...pending);
  if(preOnly.public_cases!==0||preOnly.manual_selector_cases!==2||preOnly.mode!=='predeploy-only-public-not-verified')throw Error('predeploy-only claimed public evidence');
  const changes=[a=>delete a[0].m07_inspection_profile,a=>a[1][paths[2]]=H(99),a=>a[2][paths[4]]=H(99),a=>a[3].states[2].candidate_triangles=6500,a=>a[3].states[3]=a[3].states[0],a=>a[4].pop(),a=>a[4][0].row.inspection.m07_inspection_profile='legacy',a=>a[5][0].row.url=a[4][0].row.url,a=>a[5][0].row.url+='&dano=0',a=>a[4][0].row.direct_info.polished_glass=6,a=>a[5][1].row.info.intentional_visible_smoke_quads=3,a=>a[5][0].row.info.inspection_envelope.max_depth=20,a=>a[5][0].row.info.compact_panel.min_touch_height=43,a=>a[5][0].row.manual_selection.returned_model='2',a=>a[5][1].row.manual_selection={},a=>a[4][0].frame.rgb=H(99),a=>{a[5][1].frame.rgb=a[5][0].frame.rgb;a[5][1].row.rgb_sha256=a[5][0].frame.rgb},a=>{a[5][0].row.info.triangles++;a[5][0].row.direct_info.triangles++},a=>{for(const i of [0,2]){a[5][i].row.info.triangles++;a[5][i].row.direct_info.triangles++}},a=>a[5][0].row.errors=['Parse Error'],a=>a[5][0].row.bundle_sha256=H(90),a=>a[4][0].row.info.same_viewport=false];
  for(const [i,change] of changes.entries()){const a=args();change(a);let rejected=false;try{audit(...a)}catch{rejected=true}if(!rejected)throw Error('accepted invalid fixture '+i)}
  return {positive:2,negative:changes.length};
}

function main(){
  const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
  const sha=data=>crypto.createHash('sha256').update(data).digest('hex');
  const [nativeDir,preDir,publicDir,commit]=process.argv.slice(2);
  if(!commit||process.argv.length!==6)throw Error('usage: node tools/review_m07_v16_public_replay.cjs NATIVE_DIR PREDEPLOY_DIR PUBLIC_DIR|--predeploy-only SOURCE_COMMIT');
  const {PNG}=require('pngjs');
  const read=(dir,name)=>{const p=path.join(dir,name),s=fs.lstatSync(p);if(!s.isFile()||s.size>16000000)throw Error('invalid evidence file '+p);return fs.readFileSync(p)};
  const json=(dir,name)=>JSON.parse(read(dir,name).toString('utf8'));
  const manifest=json(preDir,'studio-version.json');
  const stems=['M07LandingShipV1','M07StudioControlsV1','CampUnifiedStudioAdapterV1','M07InspectionFinishV16','M07InspectionDamageV16','M07InspectionMechanismsV16','M07InspectionSurfaceV16','M07StudioFrameV16'];
  const hashes=Object.fromEntries(stems.map(stem=>{const p='scripts/ui/'+stem+'.gd';return [p,sha(read(preDir,p))]}));
  for(const stem of stems.slice(0,2)){if(sha(read(preDir,stem+'.gd'))!==hashes['scripts/ui/'+stem+'.gd'])throw Error('duplicate base source disagrees')}
  const native={};
  for(const line of read(nativeDir,'source-sha256.txt').toString('utf8').trim().split(/\r?\n/)){
    const m=/^([a-f0-9]{64})  ((?:scripts\/ui|tests)\/[A-Za-z0-9_]+\.gd)$/.exec(line);
    if(!m||Object.hasOwn(native,m[2]))throw Error('invalid native source receipt');native[m[2]]=m[1];
  }
  function records(dir){
    const rows=json(dir,'report.json');if(!Array.isArray(rows)||rows.length!==4)throw Error('four report rows required');
    return rows.map(row=>{
      if(![[1280,720],[844,390]].some(([w,h])=>row.width===w&&row.height===h)||![0,3].includes(row.stage))throw Error('invalid screenshot name');
      const data=read(dir,'m07-'+row.width+'-D'+row.stage+'.png');
      if(data.length<33||data.readUInt32BE(16)!==row.width||data.readUInt32BE(20)!==row.height)throw Error('invalid PNG dimensions');
      const png=PNG.sync.read(data,{checkCRC:true}),rgb=Buffer.alloc(png.width*png.height*3);let varied=false;
      for(let i=0,j=0;i<png.data.length;i+=4,j+=3){
        if(png.data[i+3]!==255)throw Error('transparent browser raster');
        for(let c=0;c<3;c++){rgb[j+c]=png.data[i+c];if(png.data[i+c]!==png.data[c])varied=true}
      }
      if(!varied)throw Error('uniform browser raster');
      return {row,frame:{width:png.width,height:png.height,png:sha(data),rgb:sha(rgb)}};
    });
  }
  console.log(JSON.stringify(audit(manifest,hashes,native,json(nativeDir,'receipt.json'),records(preDir),publicDir==='--predeploy-only'?null:records(publicDir),commit),null,2));
}
module.exports={audit,selfTest};
if(require.main===module){try{if(process.argv.includes('--self-test'))console.log(JSON.stringify(selfTest()));else main()}catch(e){console.error(e.message);process.exitCode=1}}
