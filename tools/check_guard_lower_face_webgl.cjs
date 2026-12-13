// Actual shared native Studio input. No JS mutation of game state.
const fs=require('node:fs'), crypto=require('node:crypto'), path=require('node:path');
const assert=require('node:assert/strict');
const {chromium}=require(process.cwd()+'/node_modules/playwright-core');
const {PNG}=require(process.cwd()+'/node_modules/pngjs');
const base=process.env.GUARD_MODE_BASE||'http://127.0.0.1:8139/';
assert.ok(['http://127.0.0.1:8139/','https://edwinrodri12.github.io/Tarvoka/'].includes(base),'unsupported Guard mode origin');
if(base!=='http://127.0.0.1:8139/'){
  assert.notEqual(require.main,module,'public origin reserved for four-mode replay');
  for(const k of ['GUARD_MODE_MANIFEST','GUARD_MODE_PCK','GUARD_MODE_SOURCE','GUARD_MODE_EVIDENCE'])assert.ok(process.env[k],'missing exact public input '+k);
}
const out='build/qa/guard-lower-face-webgl';
const focusOut='build/qa/guard-face-focus-webgl';
const manifest=JSON.parse(fs.readFileSync(process.env.GUARD_MODE_MANIFEST||'build/web/studio-version.json','utf8'));
const sha=b=>crypto.createHash('sha256').update(b).digest('hex');
assert.match(manifest.source_commit,/^[a-f0-9]{40}$/);
assert.equal(sha(fs.readFileSync(process.env.GUARD_MODE_PCK||'build/web/index.pck')),manifest.bundle_sha256);
fs.mkdirSync(out,{recursive:true});
const bodyOut='build/qa/guard-lower-body-webgl';
const bodyEnabled=Object.prototype.hasOwnProperty.call(manifest,'guard_lower_body_sha256');
if(bodyEnabled){
  assert.match(manifest.guard_lower_body_sha256,/^[a-f0-9]{64}$/);
  fs.mkdirSync(bodyOut,{recursive:true});
}
const headOut='build/qa/guard-head-comparison-webgl';
const headKeys=['guard_head_comparison_sha256','guard_curved_visor_sha256','guard_ear_surface_sha256','guard_lower_body_sha256'];
const headEnabled=Object.prototype.hasOwnProperty.call(manifest,headKeys[0]);
if(headEnabled){
  assert.ok(bodyEnabled,'combined head proof requires the lower-body comparison');
  for(const key of headKeys)assert.match(manifest[key],/^[a-f0-9]{64}$/);
  fs.mkdirSync(headOut,{recursive:true});
}
const shellOut='build/qa/guard-shell-comparison-webgl';
const shellKeys=[...headKeys,'guard_shell_comparison_sha256','guard_helmet_shell_sha256','guard_neck_collar_sha256','guard_trim_sha256'];
const shellEnabled=Object.prototype.hasOwnProperty.call(manifest,'guard_shell_comparison_sha256');
if(shellEnabled){
  assert.ok(headEnabled&&bodyEnabled,'shell proof requires both existing comparison contracts');
  for(const key of shellKeys)assert.match(manifest[key],/^[a-f0-9]{64}$/);
  fs.mkdirSync(shellOut,{recursive:true});
}
const maskOut='build/qa/guard-mask-surface-webgl';
const maskKeys=[...shellKeys,'guard_mask_surface_sha256','guard_jaw_sha256','guard_lower_mask_sha256'];
const maskEnabled=Object.prototype.hasOwnProperty.call(manifest,'guard_mask_surface_sha256');
if(maskEnabled){
  assert.ok(shellEnabled,'mask finish requires all three existing comparison contracts');
  for(const key of maskKeys)assert.match(manifest[key],/^[a-f0-9]{64}$/);
  fs.mkdirSync(maskOut,{recursive:true});
}
const wait=ms=>new Promise(r=>setTimeout(r,ms));
function valid(r){return Array.isArray(r)&&r.length===4&&r.every(Number.isFinite)&&r[2]>r[0]&&r[3]>r[1]}
function center(r,b){assert.ok(valid(r));return {x:b.x+b.width*(r[0]+r[2])/2,y:b.y+b.height*(r[1]+r[3])/2}}
function inside(r){return valid(r)&&r.every(v=>v>=-0.001&&v<=1.001)}
function compare(a,b,r){
  assert.equal(a.width,b.width);assert.equal(a.height,b.height);assert.ok(inside(r));
  const x0=Math.max(0,Math.ceil(r[0]*a.width)),x1=Math.min(a.width,Math.floor(r[2]*a.width));
  const y0=Math.max(0,Math.ceil(r[1]*a.height)),y1=Math.min(a.height,Math.floor(r[3]*a.height));
  let changed=0;
  for(let y=y0;y<y1;y++)for(let x=x0;x<x1;x++){
    const i=(y*a.width+x)*4;
    if(a.data[i]!==b.data[i]||a.data[i+1]!==b.data[i+1]||a.data[i+2]!==b.data[i+2])changed++;
  }
  return changed;
}
async function snapshot(page){return page.evaluate(()=>window.__tarvokaGuardControls)}
async function press(page,canvas,mobile,r){
  assert.ok(inside(r),'control not clipped to visible viewport');
  const b=await canvas.boundingBox();assert.ok(b);
  assert.ok((r[2]-r[0])*b.width>=8&&(r[3]-r[1])*b.height>=8,'insufficient visible hit area');
  const p=center(r,b);
  if(mobile)await page.touchscreen.tap(p.x,p.y);else await page.mouse.click(p.x,p.y);
}
// Drag the actual native VScrollBar thumb, not a child button's touch area.
function scrollbarDrag(bar,b,dir,targetDelta=null){
  assert.ok(bar&&inside(bar.rect)&&[bar.value,bar.min,bar.max,bar.page].every(Number.isFinite),'missing native scrollbar evidence');
  const range=bar.max-bar.min,travel=range-bar.page;
  assert.ok(bar.page>0&&travel>0,'native sidebar has no scrollable range');
  const h=(bar.rect[3]-bar.rect[1])*b.height;
  const top=b.y+bar.rect[1]*b.height;
  const thumb=h*Math.min(1,bar.page/range);
  const position=Math.max(0,Math.min(1,(bar.value-bar.min)/travel));
  const start=top+thumb/2+(h-thumb)*position;
  const coarse=Math.max(18,(h-thumb)*0.28);
  const distance=targetDelta===null?coarse:Math.min(coarse,Math.max(3,Math.abs(targetDelta)*(h-thumb)/travel));
  const end=Math.max(top+thumb/2,Math.min(top+h-thumb/2,start+dir*distance));
  assert.ok(Math.abs(end-start)>2,'scroll target is beyond native sidebar limit');
  return {x:center(bar.rect,b).x,start,end};
}
async function dragScrollbar(client,bar,b,dir,targetDelta=null){
  const {x,start,end}=scrollbarDrag(bar,b,dir,targetDelta);
  const touch=(type,y)=>client.send('Input.dispatchTouchEvent',{type,touchPoints:type==='touchEnd'?[]:[{x,y,radiusX:3,radiusY:3,force:1,id:0}]});
  await touch('touchStart',start);
  try{
    for(let i=1;i<=16;i++){
      await touch('touchMove',start+(end-start)*i/16);
      await wait(20);
    }
  }finally{await touch('touchEnd',end);}
  return {x,start,end};
}
async function select(page,canvas,client,mobile,key,traceOut=out){
  for(let attempt=0;attempt<35;attempt++){
    const c=await snapshot(page), item=c?.buttons?.[key], b=await canvas.boundingBox();
    assert.ok(item&&valid(item.full)&&inside(c.scroll)&&b,'missing actual control or scroll evidence '+key);
    assert.equal(item.label_fits,true,'actual native label clipped: '+key);
    const v=item.visible;
    if(inside(v)&&(v[3]-v[1])*b.height>=12&&(v[2]-v[0])*b.width>=12){
      await press(page,canvas,mobile,v);
      return attempt;
    }
    const dir=(item.full[1]+item.full[3])/2>(c.scroll[1]+c.scroll[3])/2?1:-1;
    const p=center(c.scroll,b);
    if(mobile){
      const before=c.scrollbar?.value;
      const trace={key,attempt,dir,before:c.scrollbar,buttonBefore:item.full};
      try{
        const centerDelta=((item.full[1]+item.full[3])-(c.scroll[1]+c.scroll[3]))/2;
        const targetDelta=Math.abs(centerDelta)*c.scrollbar.page/(c.scroll[3]-c.scroll[1]);
        trace.targetDelta=targetDelta;
        trace.drag=await dragScrollbar(client,c.scrollbar,b,dir,targetDelta);
        await page.waitForFunction(({before,dir})=>Number.isFinite(window.__tarvokaGuardControls?.scrollbar?.value)&&dir*(window.__tarvokaGuardControls.scrollbar.value-before)>0.1,{before,dir},{timeout:5000});
        const after=await snapshot(page);
        trace.after=after.scrollbar;trace.buttonAfter=after.buttons[key].full;
        assert.ok(dir*(item.full[1]-trace.buttonAfter[1])>0,'native scrollbar changed but button did not move in expected direction');
      }finally{
        trace.last=await snapshot(page);
        fs.appendFileSync(path.join(traceOut,'mobile-scroll.jsonl'),JSON.stringify(trace)+'\n');
      }
    }else {await page.mouse.move(p.x,p.y);await page.mouse.wheel(0,dir*100);await wait(450);}

  }
  throw Error('actual control never became reachable: '+key);
}
async function selectWithReceipt(page,canvas,client,mobile,key,traceOut=out){
  const before=(await snapshot(page))?.last_face_selection?.serial||0;
  const scrolls=await select(page,canvas,client,mobile,key,traceOut);
  const variant={protection:0,jaw:1,mask:2}[key];
  await page.waitForFunction(({before})=>(window.__tarvokaGuardControls?.last_face_selection?.serial||0)>before,{before},{timeout:15000});
  const receipt=(await snapshot(page)).last_face_selection;
  assert.equal(receipt.serial,before+1,'one actual native callback per pointer input');
  assert.equal(receipt.variant,variant,'native callback selected a different button');
  assert.equal(receipt.accepted,true,'native selection rejected');
  return {scrolls,receipt};
}
async function evidence(page,key,triangles,meshes=68){
  await page.waitForFunction(({key,triangles})=>{
    const r=window.__tarvokaGuardEntry;
    return r?.role==='line'&&r.lod===8&&r.visible_triangles===triangles&&(r.lower_face_review?.variant||'protection')===key;
  },{key,triangles},{timeout:30000});
  const e=await page.evaluate(()=>window.__tarvokaGuardEntry);
  assert.equal(e.visible_meshes,meshes);assert.equal(e.transparent_surfaces,0);assert.equal(e.damage_stage,0);
  assert.equal(e.contacts.length,2);assert.ok(e.contacts.every(c=>c.inside_grip&&c.visible&&c.wrist_error<1e-5&&c.elbow_error<1e-5));
  if(key!=='protection')assert.equal(e.lower_face_review.parts.length,3);
  return e;
}
async function focusProof(page,canvas,client,mobile,width,height){
  fs.mkdirSync(focusOut,{recursive:true});
  const prefix=width+'x'+height;
  const startInput=await page.evaluate(()=>window.__guardPointerLog.length);
  const initial=(await snapshot(page)).face_camera;
  assert.ok(initial?.available&&!initial.active&&initial.lod===8,'missing actual LOD8 body camera');
  const capture=async(name)=>{
    await page.evaluate(()=>new Promise(r=>requestAnimationFrame(()=>requestAnimationFrame(r))));
    const file=prefix+'_'+name+'.png';
    const raw=await canvas.screenshot({path:path.join(focusOut,file)});
    return {file,sha256:sha(raw),png:PNG.sync.read(raw)};
  };
  const bodyEvidence=await evidence(page,'protection',5508);
  const body=await capture('body_before');
  const enterScrolls=await select(page,canvas,client,mobile,'face_closeup',focusOut);
  await page.waitForFunction(()=>window.__tarvokaGuardControls?.face_camera?.active===true&&window.__tarvokaGuardEntry?.framing?.face_focus===true,null,{timeout:15000});
  const close=(await snapshot(page)).face_camera;
  assert.equal(close.actor,initial.actor);assert.equal(close.viewport,initial.viewport);assert.equal(close.lod,8);
  assert.ok(close.size<initial.size*.65,'camera did not magnify actual LOD8 head');
  const firstEvidence=await evidence(page,'protection',5508);
  assert.ok(firstEvidence.framing.height_ratio>=.30&&Math.abs(firstEvidence.framing.center_y_ratio)+firstEvidence.framing.height_ratio/2<=.49,'actual head clipped');
  const first=await capture('face_protection');
  const holder=firstEvidence.framing.holder_normalized;
  assert.deepEqual(holder,bodyEvidence.framing.holder_normalized);
  assert.ok(compare(body.png,first.png,holder)>=64,'close-up did not change actual raster');
  const frames=[{key:'protection',file:first.file,sha256:first.sha256,changed:0}];
  let last=first;
  for(const [key,triangles] of [['jaw',4928],['mask',4848],['protection',5508]]){
    const selection=await selectWithReceipt(page,canvas,client,mobile,key,focusOut);
    assert.equal(selection.receipt.same_actor,true);assert.equal(selection.receipt.same_variant,false);
    assert.equal(selection.receipt.build_delta,0);assert.equal(selection.receipt.hit_delta,1);
    const e=await evidence(page,key,triangles);
    assert.equal(e.framing.face_focus,true);
    assert.deepEqual((await snapshot(page)).face_camera,close,'face swap changed actual focus camera');
    const now=await capture('face_'+key+'_'+frames.length);
    const changed=compare(last.png,now.png,holder);
    assert.ok(changed>=64,'close-up geometry not visibly distinct '+key);
    frames.push({key,file:now.file,sha256:now.sha256,changed,selection});last=now;
  }
  assert.equal(compare(first.png,last.png,holder),0,'close-up protection not exactly restored');
  const exitScrolls=await select(page,canvas,client,mobile,'body',focusOut);
  await page.waitForFunction(()=>window.__tarvokaGuardControls?.face_camera?.active===false&&window.__tarvokaGuardEntry?.framing?.face_focus===false,null,{timeout:15000});
  assert.deepEqual((await snapshot(page)).face_camera,initial,'body camera not exactly restored');
  const afterEvidence=await evidence(page,'protection',5508);
  assert.deepEqual(afterEvidence,bodyEvidence,'body native evidence changed');
  const after=await capture('body_after');
  assert.equal(compare(body.png,after.png,holder),0,'body raster not exactly restored');
  const input=await page.evaluate(i=>window.__guardPointerLog.slice(i),startInput);
  assert.ok(input.filter(e=>e.kind===(mobile?'touchstart':'pointerdown')&&e.trusted&&e.target==='CANVAS').length>=5,'missing real focus inputs');
  return {width,height,mobile,holder,initial,close,restored:(await snapshot(page)).face_camera,
    enterScrolls,exitScrolls,frames,body:[{file:body.file,sha256:body.sha256},{file:after.file,sha256:after.sha256}],input};
}
// Isolated optional proof; preserve the exact inventory of the certified
// lower-face artifact and its independent auditor.
function bodyResourceId(value){
  return typeof value==='string'&&/^-?[1-9][0-9]{0,18}$/.test(value)&&BigInt(value)>=-(2n**63n)&&BigInt(value)<2n**63n;
}
function bodyParts(e,active){
  const b=e.lower_body_review;
  assert.equal(b?.active,active,'unexpected live body state');
  assert.equal(b.parts.length,5);
  assert.deepEqual(b.parts.map(p=>p.name).sort(),['BolsilloPierna_-1','BolsilloPierna_1','FaccionCinturon','Rodillera_-1','Rodillera_1']);
  assert.ok(b.parts.every(p=>p.visible===true&&p.opaque===true&&p.triangles===(active?44:12)&&bodyResourceId(p.mesh_id)&&bodyResourceId(p.material_id)));
  if(active)assert.equal(new Set(b.parts.map(p=>p.mesh_id)).size,3,'candidate resources not shared');
  return b.parts;
}
function rgbaDelta(a,b,r){
  assert.equal(a.width,b.width);assert.equal(a.height,b.height);assert.ok(inside(r));
  const x0=Math.max(0,Math.ceil(r[0]*a.width)),x1=Math.min(a.width,Math.floor(r[2]*a.width));
  const y0=Math.max(0,Math.ceil(r[1]*a.height)),y1=Math.min(a.height,Math.floor(r[3]*a.height));
  let count=0;
  assert.ok(x1>x0&&y1>y0,'empty holder raster');
  for(let y=y0;y<y1;y++)for(let x=x0;x<x1;x++){
    const i=(y*a.width+x)*4;
    if(a.data[i]!==b.data[i]||a.data[i+1]!==b.data[i+1]||a.data[i+2]!==b.data[i+2]||a.data[i+3]!==b.data[i+3])count++;
  }
  return count;
}
async function bodyProof(page,canvas,client,mobile,width,height){
  const inputStart=await page.evaluate(()=>window.__guardPointerLog.length);
  const initial=await evidence(page,'protection',5508);
  const original=bodyParts(initial,false),holder=initial.framing.holder_normalized;
  const frames=[];
  let baseline=null,candidate=null,candidateParts=null;
  for(let i=0;i<5;i++){
    const active=i%2===1;
    let receipt=null,scrolls=0;
    if(i){
      const before=(await snapshot(page))?.last_lower_body_selection?.serial||0;
      scrolls=await select(page,canvas,client,mobile,'lower_body',bodyOut);
      await page.waitForFunction(({before})=>(window.__tarvokaGuardControls?.last_lower_body_selection?.serial||0)>before,{before},{timeout:15000});
      receipt=(await snapshot(page)).last_lower_body_selection;
      assert.deepEqual(receipt,{serial:before+1,requested:active,accepted:true,active,same_actor:true});
    }
    const e=await evidence(page,'protection',5508+(active?160:0)),parts=bodyParts(e,active);
    assert.deepEqual(e.framing.holder_normalized,holder,'comparison changed camera holder');
    assert.deepEqual(parts.map(p=>p.material_id),original.map(p=>p.material_id),'material identity changed');
    if(active){
      assert.ok(parts.every((p,j)=>p.mesh_id!==original[j].mesh_id),'original mesh retained in active candidate');
      if(candidateParts)assert.deepEqual(parts,candidateParts,'warm selection allocated different resources');
      else candidateParts=parts;
    }else assert.deepEqual(parts,original,'exact original resources not restored');
    await page.evaluate(()=>new Promise(r=>requestAnimationFrame(()=>requestAnimationFrame(r))));
    const file=width+'x'+height+'_'+i+'.png',raw=await canvas.screenshot({path:path.join(bodyOut,file)}),png=PNG.sync.read(raw);
    if(!baseline)baseline=png;
    const changed=rgbaDelta(baseline,png,holder);
    if(active){
      assert.ok(changed>=16,'candidate produced no visible body delta');
      if(candidate)assert.equal(rgbaDelta(candidate,png,holder),0,'warm candidate raster changed');
      else candidate=png;
    }else assert.equal(changed,0,'original holder raster did not restore');
    frames.push({active,receipt,scrolls,parts,changed,file,sha256:sha(raw),width:png.width,height:png.height});
  }
  const input=await page.evaluate(start=>window.__guardPointerLog.slice(start),inputStart);
  assert.ok(input.filter(x=>x.trusted&&x.target==='CANVAS'&&x.kind===(mobile?'touchstart':'pointerdown')).length>=4,'missing real native button input');
  return {width,height,mobile,holder,frames,input};
}
function headParts(e,active){
  const r=e.head_review;
  const expected={'V2_BordeFrontalCasco':active?112:44,'V2_VisorOpacoPBR':active?112:44,
    'V2_OrejeraMoldeada_-1':160,'V2_OrejeraMoldeada_1':160,'V2_ReflejoCristalFisico':12};
  assert.equal(r?.active,active);
  assert.equal(r.parts.length,5);
  assert.deepEqual(r.parts.map(p=>p.name).sort(),Object.keys(expected).sort());
  for(const p of r.parts){
    assert.equal(p.triangles,expected[p.name]);
    assert.equal(p.visible,!(active&&p.name==='V2_ReflejoCristalFisico'));
    assert.ok(p.opaque&&bodyResourceId(p.mesh_id)&&bodyResourceId(p.material_id));
  }
  return r.parts;
}
async function bodyToggleForHead(page,canvas,client,mobile,active){
  const before=(await snapshot(page))?.last_lower_body_selection?.serial||0;
  const scrolls=await select(page,canvas,client,mobile,'lower_body',headOut);
  await page.waitForFunction(n=>(window.__tarvokaGuardControls?.last_lower_body_selection?.serial||0)>n,before,{timeout:15000});
  const receipt=(await snapshot(page)).last_lower_body_selection;
  assert.deepEqual(receipt,{serial:before+1,requested:active,accepted:true,active,same_actor:true});
  return {receipt,scrolls};
}
async function headProof(page,canvas,client,mobile,width,height){
  const start=await page.evaluate(()=>window.__guardPointerLog.length);
  const bodyCamera=(await snapshot(page)).face_camera;
  assert.ok(bodyCamera?.available&&!bodyCamera.active);
  const bodyBefore=await evidence(page,'protection',5508);
  const originalBody=bodyParts(bodyBefore,false);
  const holder=bodyBefore.framing.holder_normalized;
  const capture=async name=>{
    await page.evaluate(()=>new Promise(r=>requestAnimationFrame(()=>requestAnimationFrame(r))));
    const file=width+'x'+height+'_'+name+'.png',raw=await canvas.screenshot({path:path.join(headOut,file)}),png=PNG.sync.read(raw);
    return {png,record:{file,sha256:sha(raw),width:png.width,height:png.height}};
  };
  const wholeBefore=await capture('body_before');
  const bodyOn=await bodyToggleForHead(page,canvas,client,mobile,true);
  const activeBody=bodyParts(await evidence(page,'protection',5668),true);
  assert.ok(activeBody.every((p,i)=>p.mesh_id!==originalBody[i].mesh_id&&p.material_id===originalBody[i].material_id));
  const enterScrolls=await select(page,canvas,client,mobile,'face_closeup',headOut);
  await page.waitForFunction(()=>window.__tarvokaGuardControls?.face_camera?.active===true&&window.__tarvokaGuardEntry?.framing?.face_focus===true,null,{timeout:15000});
  const closeCamera=(await snapshot(page)).face_camera;
  assert.equal(closeCamera.actor,bodyCamera.actor);assert.equal(closeCamera.viewport,bodyCamera.viewport);
  assert.ok(closeCamera.size<bodyCamera.size*.65);
  const originalHead=headParts(await evidence(page,'protection',5668),false);
  let baseFrame=null,warmFrame=null,candidateParts=null;
  const frames=[];
  for(let i=0;i<5;i++){
    const active=i%2===1;
    let receipt=null,scrolls=0;
    if(i){
      const before=(await snapshot(page))?.last_head_selection?.serial||0;
      scrolls=await select(page,canvas,client,mobile,'head_compare',headOut);
      await page.waitForFunction(n=>(window.__tarvokaGuardControls?.last_head_selection?.serial||0)>n,before,{timeout:15000});
      receipt=(await snapshot(page)).last_head_selection;
      assert.deepEqual(receipt,{serial:before+1,requested:active,accepted:true,active,same_actor:true,same_viewport:true,same_camera:true});
    }
    const e=await evidence(page,'protection',5668+(active?124:0),active?67:68);
    const parts=headParts(e,active),body=bodyParts(e,true),camera=(await snapshot(page)).face_camera;
    assert.deepEqual(body,activeBody,'head comparison modified active body resources');
    assert.deepEqual(camera,closeCamera,'head comparison changed actual camera');
    assert.deepEqual(e.framing.holder_normalized,holder);
    assert.equal(e.framing.face_focus,true);
    if(active){
      assert.ok(parts.every((p,j)=>p.material_id===originalHead[j].material_id&&((p.mesh_id===originalHead[j].mesh_id)===(p.name==='V2_ReflejoCristalFisico'))));
      if(candidateParts)assert.deepEqual(parts,candidateParts,'warm head allocated new geometry');else candidateParts=parts;
    }else assert.deepEqual(parts,originalHead,'original head resources not restored');
    const f=await capture(String(i));
    if(!baseFrame)baseFrame=f.png;
    const changed=rgbaDelta(baseFrame,f.png,holder);
    if(active){
      assert.ok(changed>=64,'head geometry did not visibly change');
      if(warmFrame)assert.equal(rgbaDelta(warmFrame,f.png,holder),0);else warmFrame=f.png;
    }else assert.equal(changed,0,'original head raster not restored');
    frames.push({...f.record,active,receipt,scrolls,parts,body_parts:body,camera,changed,
      triangles:e.visible_triangles,meshes:e.visible_meshes});
  }
  const exitScrolls=await select(page,canvas,client,mobile,'body',headOut);
  await page.waitForFunction(()=>window.__tarvokaGuardControls?.face_camera?.active===false&&window.__tarvokaGuardEntry?.framing?.face_focus===false,null,{timeout:15000});
  assert.deepEqual((await snapshot(page)).face_camera,bodyCamera);
  const bodyOff=await bodyToggleForHead(page,canvas,client,mobile,false);
  assert.deepEqual(await evidence(page,'protection',5508),bodyBefore,'combined restore changed native evidence');
  const wholeAfter=await capture('body_after');
  assert.equal(rgbaDelta(wholeBefore.png,wholeAfter.png,holder),0,'combined body raster not restored');
  const input=await page.evaluate(n=>window.__guardPointerLog.slice(n),start);
  assert.ok(input.filter(e=>e.trusted&&e.target==='CANVAS'&&e.kind===(mobile?'touchstart':'pointerdown')).length>=8);
  return {width,height,mobile,holder,body_camera:bodyCamera,close_camera:closeCamera,restored_camera:(await snapshot(page)).face_camera,
    original_body:originalBody,active_body:activeBody,restored_body:bodyParts(await evidence(page,'protection',5508),false),
    body_on:bodyOn,body_off:bodyOff,enter_scrolls:enterScrolls,exit_scrolls:exitScrolls,frames,
    whole_body:[wholeBefore.record,wholeAfter.record],input};
}
function shellParts(e,active){
  const r=e.shell_review;
  assert.equal(r?.active,active);
  assert.equal(r.parts.length,3);
  assert.deepEqual(r.parts.map(p=>p.name).sort(),['CuelloProtegido','V2_CascoEsferoideCerrado','V3_IdentidadFrenteCascoMapa']);
  for(const p of r.parts){
    assert.ok(p.visible===true&&p.opaque===true&&bodyResourceId(p.mesh_id)&&bodyResourceId(p.material_id));
    if(p.name==='V2_CascoEsferoideCerrado')assert.equal(p.triangles,active?896:100);
    if(p.name==='V3_IdentidadFrenteCascoMapa')assert.equal(p.triangles,176);
    if(p.name==='CuelloProtegido'){
      assert.ok(Number.isInteger(p.triangles)&&p.triangles>0);
      if(active)assert.equal(p.triangles,264);
    }
    assert.equal(p.kind,!active&&p.name==='CuelloProtegido'?'cylinder':'array');
  }
  return r.parts;
}
async function shellToggle(page,canvas,client,mobile,key,active,traceOut=shellOut){
  const names={lower_body:'last_lower_body_selection',head_compare:'last_head_selection',shell_compare:'last_shell_selection',mask_surface:'last_mask_surface_selection'};
  const slot=names[key],before=(await snapshot(page))?.[slot]?.serial||0;
  const scrolls=await select(page,canvas,client,mobile,key,traceOut);
  await page.waitForFunction(({slot,before})=>(window.__tarvokaGuardControls?.[slot]?.serial||0)>before,{slot,before},{timeout:15000});
  const receipt=(await snapshot(page))[slot];
  const camera=key==='lower_body'?{}:{same_viewport:true,same_camera:true};
  assert.deepEqual(receipt,{serial:before+1,requested:active,accepted:true,active,same_actor:true,...camera});
  return {receipt,scrolls};
}
async function shellProof(page,canvas,client,mobile,width,height){
  const start=await page.evaluate(()=>window.__guardPointerLog.length);
  const bodyCamera=(await snapshot(page)).face_camera;
  assert.ok(bodyCamera?.available&&!bodyCamera.active);
  const original=await evidence(page,'protection',5508),holder=original.framing.holder_normalized;
  const initialShell=shellParts(original,false),initialHead=headParts(original,false),initialBody=bodyParts(original,false);
  const neck=initialShell.find(p=>p.name==='CuelloProtegido').triangles;
  const triangleDelta=796+264-neck;
  const capture=async name=>{
    await page.evaluate(()=>new Promise(r=>requestAnimationFrame(()=>requestAnimationFrame(r))));
    const file=width+'x'+height+'_'+name+'.png',raw=await canvas.screenshot({path:path.join(shellOut,file)}),png=PNG.sync.read(raw);
    return {png,record:{file,sha256:sha(raw),width:png.width,height:png.height}};
  };
  const before=await capture('body_before');
  const bodyOn=await shellToggle(page,canvas,client,mobile,'lower_body',true);
  const headOn=await shellToggle(page,canvas,client,mobile,'head_compare',true);
  const both=await evidence(page,'protection',5792,67);
  const body=bodyParts(both,true),head=headParts(both,true);
  assert.deepEqual(shellParts(both,false),initialShell);
  assert.ok(body.every((p,i)=>p.mesh_id!==initialBody[i].mesh_id&&p.material_id===initialBody[i].material_id));
  assert.ok(head.every((p,i)=>p.material_id===initialHead[i].material_id&&((p.mesh_id===initialHead[i].mesh_id)===(p.name==='V2_ReflejoCristalFisico'))));
  const enterScrolls=await select(page,canvas,client,mobile,'face_closeup',shellOut);
  await page.waitForFunction(()=>window.__tarvokaGuardControls?.face_camera?.active===true&&window.__tarvokaGuardEntry?.framing?.face_focus===true,null,{timeout:15000});
  const closeCamera=(await snapshot(page)).face_camera;
  assert.equal(closeCamera.actor,bodyCamera.actor);assert.equal(closeCamera.viewport,bodyCamera.viewport);
  assert.ok(closeCamera.size<bodyCamera.size*.65);
  const frames=[];
  let baseline=null,warm=null,candidate=null;
  for(let i=0;i<5;i++){
    const active=i%2===1;
    const click=i?await shellToggle(page,canvas,client,mobile,'shell_compare',active):{receipt:null,scrolls:0};
    const e=await evidence(page,'protection',5792+(active?triangleDelta:0),67);
    const parts=shellParts(e,active),hp=headParts(e,true),bp=bodyParts(e,true),camera=(await snapshot(page)).face_camera;
    assert.deepEqual(hp,head);assert.deepEqual(bp,body);assert.deepEqual(camera,closeCamera);
    assert.deepEqual(e.framing.holder_normalized,holder);assert.equal(e.framing.face_focus,true);
    if(active){
      assert.ok(parts.every((p,j)=>p.mesh_id!==initialShell[j].mesh_id&&p.material_id===initialShell[j].material_id));
      if(candidate)assert.deepEqual(parts,candidate);else candidate=parts;
    }else assert.deepEqual(parts,initialShell);
    const f=await capture(String(i));
    if(!baseline)baseline=f.png;
    const changed=rgbaDelta(baseline,f.png,holder);
    if(active){
      assert.ok(changed>=64,'shell change not visible');
      if(warm)assert.equal(rgbaDelta(warm,f.png,holder),0);else warm=f.png;
    }else assert.equal(changed,0,'shell original not restored');
    frames.push({...f.record,...click,active,parts,head_parts:hp,body_parts:bp,camera,changed,
      triangles:e.visible_triangles,meshes:e.visible_meshes});
  }
  const exitScrolls=await select(page,canvas,client,mobile,'body',shellOut);
  await page.waitForFunction(()=>window.__tarvokaGuardControls?.face_camera?.active===false&&window.__tarvokaGuardEntry?.framing?.face_focus===false,null,{timeout:15000});
  const headOff=await shellToggle(page,canvas,client,mobile,'head_compare',false);
  const bodyOff=await shellToggle(page,canvas,client,mobile,'lower_body',false);
  const restored=await evidence(page,'protection',5508);
  assert.deepEqual(restored,original);
  assert.deepEqual((await snapshot(page)).face_camera,bodyCamera);
  const after=await capture('body_after');
  assert.equal(rgbaDelta(before.png,after.png,holder),0,'all three controls did not restore body raster');
  const input=await page.evaluate(n=>window.__guardPointerLog.slice(n),start);
  assert.ok(input.filter(e=>e.trusted&&e.target==='CANVAS'&&e.kind===(mobile?'touchstart':'pointerdown')).length>=10);
  return {width,height,mobile,holder,body_camera:bodyCamera,close_camera:closeCamera,restored_camera:(await snapshot(page)).face_camera,
    initial_shell:initialShell,initial_head:initialHead,initial_body:initialBody,active_head:head,active_body:body,
    restored_shell:shellParts(restored,false),restored_head:headParts(restored,false),restored_body:bodyParts(restored,false),
    body_on:bodyOn,head_on:headOn,head_off:headOff,body_off:bodyOff,enter_scrolls:enterScrolls,exit_scrolls:exitScrolls,
    frames,whole_body:[before.record,after.record],input};
}
function maskParts(e,active){
  const r=e.mask_surface_review,expected={'V2_ProteccionBarbilla':44,'V2_Mejilla_-1':80,'V2_Mejilla_1':80};
  assert.equal(r?.active,active);
  assert.equal(r.parts.length,3);
  assert.deepEqual(r.parts.map(p=>p.name).sort(),Object.keys(expected).sort());
  for(const p of r.parts)assert.ok(p.triangles===expected[p.name]&&p.visible===true&&p.opaque===true&&bodyResourceId(p.mesh_id)&&bodyResourceId(p.material_id));
  return r.parts;
}
async function maskProof(page,canvas,client,mobile,width,height){
  const start=await page.evaluate(()=>window.__guardPointerLog.length);
  const bodyCamera=(await snapshot(page)).face_camera;
  const original=await evidence(page,'protection',5508),holder=original.framing.holder_normalized;
  assert.ok(bodyCamera?.available&&!bodyCamera.active);
  const initialShell=shellParts(original,false),initialHead=headParts(original,false),initialBody=bodyParts(original,false);
  const delta=796+264-initialShell.find(p=>p.name==='CuelloProtegido').triangles;
  const capture=async name=>{
    await page.evaluate(()=>new Promise(r=>requestAnimationFrame(()=>requestAnimationFrame(r))));
    const file=width+'x'+height+'_'+name+'.png',raw=await canvas.screenshot({path:path.join(maskOut,file)}),png=PNG.sync.read(raw);
    return {png,record:{file,sha256:sha(raw),width:png.width,height:png.height}};
  };
  const before=await capture('body_before');
  const maskOn=await selectWithReceipt(page,canvas,client,mobile,'mask',maskOut);
  assert.equal(maskOn.receipt.same_actor,true);assert.equal(maskOn.receipt.same_variant,false);
  assert.equal(maskOn.receipt.build_delta,0);assert.equal(maskOn.receipt.hit_delta,1);
  const initialMask=maskParts(await evidence(page,'mask',4848),false);
  const toggle=(key,active)=>shellToggle(page,canvas,client,mobile,key,active,maskOut);
  const bodyOn=await toggle('lower_body',true),headOn=await toggle('head_compare',true),shellOn=await toggle('shell_compare',true);
  const total=4848+160+124+delta;
  const combined=await evidence(page,'mask',total,67);
  const body=bodyParts(combined,true),head=headParts(combined,true),shell=shellParts(combined,true);
  assert.deepEqual(maskParts(combined,false),initialMask);
  const enterScrolls=await select(page,canvas,client,mobile,'face_closeup',maskOut);
  await page.waitForFunction(()=>window.__tarvokaGuardControls?.face_camera?.active===true&&window.__tarvokaGuardEntry?.framing?.face_focus===true,null,{timeout:15000});
  const closeCamera=(await snapshot(page)).face_camera;
  assert.equal(closeCamera.actor,bodyCamera.actor);assert.equal(closeCamera.viewport,bodyCamera.viewport);
  assert.ok(closeCamera.size<bodyCamera.size*.65);
  const frames=[];let baseline=null,warm=null,candidate=null;
  for(let i=0;i<5;i++){
    const active=i%2===1,click=i?await toggle('mask_surface',active):{receipt:null,scrolls:0};
    await page.waitForFunction(active=>window.__tarvokaGuardEntry?.mask_surface_review?.active===active,active,{timeout:15000});
    const e=await evidence(page,'mask',total,67);
    const parts=maskParts(e,active),hp=headParts(e,true),bp=bodyParts(e,true),sp=shellParts(e,true),camera=(await snapshot(page)).face_camera;
    assert.deepEqual(hp,head);assert.deepEqual(bp,body);assert.deepEqual(sp,shell);assert.deepEqual(camera,closeCamera);
    assert.deepEqual(e.framing.holder_normalized,holder);assert.equal(e.framing.face_focus,true);
    if(active){
      assert.ok(parts.every((p,k)=>p.mesh_id!==initialMask[k].mesh_id&&p.material_id===initialMask[k].material_id));
      if(candidate)assert.deepEqual(parts,candidate);else candidate=parts;
    }else assert.deepEqual(parts,initialMask);
    const f=await capture(String(i));if(!baseline)baseline=f.png;
    const changed=rgbaDelta(baseline,f.png,holder);
    if(active){assert.ok(changed>=16,'mask shading not visible');if(warm)assert.equal(rgbaDelta(warm,f.png,holder),0);else warm=f.png;}
    else assert.equal(changed,0,'mask original not restored');
    frames.push({...f.record,...click,active,parts,head_parts:hp,body_parts:bp,shell_parts:sp,camera,changed,triangles:e.visible_triangles,meshes:e.visible_meshes});
  }
  const exitScrolls=await select(page,canvas,client,mobile,'body',maskOut);
  await page.waitForFunction(()=>window.__tarvokaGuardControls?.face_camera?.active===false&&window.__tarvokaGuardEntry?.framing?.face_focus===false,null,{timeout:15000});
  const shellOff=await toggle('shell_compare',false),headOff=await toggle('head_compare',false),bodyOff=await toggle('lower_body',false);
  const restoredMask=maskParts(await evidence(page,'mask',4848),false);assert.deepEqual(restoredMask,initialMask);
  const maskOff=await selectWithReceipt(page,canvas,client,mobile,'protection',maskOut);
  assert.equal(maskOff.receipt.same_actor,true);assert.equal(maskOff.receipt.same_variant,false);assert.equal(maskOff.receipt.build_delta,0);assert.equal(maskOff.receipt.hit_delta,1);
  const restored=await evidence(page,'protection',5508);assert.deepEqual(restored,original);assert.deepEqual((await snapshot(page)).face_camera,bodyCamera);
  const after=await capture('body_after');assert.equal(rgbaDelta(before.png,after.png,holder),0);
  const input=await page.evaluate(n=>window.__guardPointerLog.slice(n),start);
  assert.ok(input.filter(e=>e.trusted&&e.target==='CANVAS'&&e.kind===(mobile?'touchstart':'pointerdown')).length>=14);
  return {width,height,mobile,holder,body_camera:bodyCamera,close_camera:closeCamera,restored_camera:(await snapshot(page)).face_camera,
    initial_mask:initialMask,restored_mask:restoredMask,initial_shell:initialShell,initial_head:initialHead,initial_body:initialBody,active_shell:shell,active_head:head,active_body:body,
    restored_shell:shellParts(restored,false),restored_head:headParts(restored,false),restored_body:bodyParts(restored,false),
    mask_on:maskOn,mask_off:maskOff,body_on:bodyOn,head_on:headOn,shell_on:shellOn,shell_off:shellOff,head_off:headOff,body_off:bodyOff,enter_scrolls:enterScrolls,exit_scrolls:exitScrolls,
    frames,whole_body:[before.record,after.record],input};
}
if(require.main===module){
(async()=>{
  const browser=await chromium.launch({headless:true,executablePath:'/usr/bin/google-chrome',args:['--no-sandbox','--disable-dev-shm-usage','--enable-webgl','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  const rows=[],focusRows=[],bodyRows=[],headRows=[],shellRows=[],maskRows=[];
  try{
    for(const [width,height,mobile] of [[1280,720,false],[844,390,true]]){
      const page=await browser.newPage({viewport:{width,height},deviceScaleFactor:1,hasTouch:mobile});
      const errors=[];
      page.on('pageerror',e=>errors.push(String(e)));
      page.on('console',m=>{if(/SCRIPT ERROR:|Parse Error:|Shader compilation failed/i.test(m.text()))errors.push(m.text())});
      try{
        await page.addInitScript(()=>{window.__guardPointerLog=[];for(const kind of ['pointerdown','touchstart','touchmove','touchend','click'])document.addEventListener(kind,e=>{if(e.isTrusted)window.__guardPointerLog.push({kind,trusted:true,target:e.target.tagName})},{capture:true,passive:true})});
        await page.goto(base+'?unidad=g01&arte=proteccion',{waitUntil:'domcontentloaded',timeout:60000});
        const canvas=page.locator('canvas').first();await canvas.waitFor({state:'visible',timeout:180000});
        await page.waitForFunction(()=>window.__tarvokaGuardEntry?.face_finish?.parts?.length===4&&window.__tarvokaGuardControls?.role==='line',null,{timeout:180000});
        const client=await page.context().newCDPSession(page);
        const c=await snapshot(page);
        if(c.tab!==1){await press(page,canvas,mobile,c.camera);await page.waitForFunction(()=>window.__tarvokaGuardControls?.tab===1);}
        const frames=[],repeats=[];
        let previous=null;
        for(const [key,triangles] of [['protection',5508],['jaw',4928],['mask',4848],['protection',5508]]){
          const activation=frames.length?await selectWithReceipt(page,canvas,client,mobile,key):null;
          const scrolls=activation?.scrolls||0;
          const e=await evidence(page,key,triangles);
          await page.evaluate(()=>new Promise(r=>requestAnimationFrame(()=>requestAnimationFrame(r))));
          const file=width+'x'+height+'_'+frames.length+'_'+key+'.png';
          const raw=await canvas.screenshot({path:path.join(out,file)}),png=PNG.sync.read(raw);
          const pageSize=await page.evaluate(()=>[innerWidth,innerHeight]);
          assert.deepEqual(pageSize,[width,height]);
          const box=await canvas.boundingBox();assert.ok(box&&box.width<=width+1&&box.height<=height+1);
          const changed=previous?compare(previous,png,e.framing.holder_normalized):0;
          if(previous)assert.ok(changed>=16,'no visible geometry delta '+key);
          frames.push({key,triangles,scrolls,changed,sha256:sha(raw),width:png.width,height:png.height,file,holder:e.framing.holder_normalized,activation:activation?.receipt||null});
          previous=png;
          for(let repeat=0;repeat<2;repeat++){
            const {receipt,scrolls:repeatScrolls}=await selectWithReceipt(page,canvas,client,mobile,key);
            assert.equal(receipt.same_variant,true,'active variant not preserved');
            assert.equal(receipt.same_actor,true,'active selection rebuilt actor');
            assert.equal(receipt.build_delta,0,'active selection built donor');
            assert.equal(receipt.hit_delta,0,'active selection accessed cache');
            const after=await evidence(page,key,triangles);
            assert.deepEqual(after,e,'active selection changed reported native evidence');
            repeats.push({key,repeat,scrolls:repeatScrolls,receipt});
          }
        }
        assert.equal(repeats.length,8);
        const input=await page.evaluate(()=>window.__guardPointerLog);
        assert.ok(input.filter(x=>x.kind===(mobile?'touchstart':'pointerdown')).length>=11,'missing real trusted pointer input');
        if(mobile){
          assert.ok(input.some(x=>x.kind==='touchmove'&&x.trusted&&x.target==='CANVAS'),'missing trusted scrollbar drag');
          assert.ok(fs.existsSync(path.join(out,'mobile-scroll.jsonl')),'missing actual scroll receipts');
        }
        assert.equal(errors.length,0,errors.join('\n'));
        rows.push({width,height,mobile,frames,repeats,input,errors:[...errors]});
        if((await snapshot(page)).face_camera?.available){
          focusRows.push(await focusProof(page,canvas,client,mobile,width,height));
          assert.equal(errors.length,0,errors.join('\n'));
        }
        if(bodyEnabled){
          bodyRows.push(await bodyProof(page,canvas,client,mobile,width,height));
          assert.equal(errors.length,0,errors.join('\n'));
        }
        if(headEnabled){
          headRows.push(await headProof(page,canvas,client,mobile,width,height));
          assert.equal(errors.length,0,errors.join('\n'));
        }
        if(shellEnabled){
          shellRows.push(await shellProof(page,canvas,client,mobile,width,height));
          assert.equal(errors.length,0,errors.join('\n'));
        }
        if(maskEnabled){
          maskRows.push(await maskProof(page,canvas,client,mobile,width,height));
          assert.equal(errors.length,0,errors.join('\n'));
        }
      }catch(error){
        try{
          const last=await snapshot(page);
          const input=await page.evaluate(()=>window.__guardPointerLog);
          fs.writeFileSync(path.join(out,width+'x'+height+'_failure.json'),JSON.stringify({last,input,errors,error:String(error)},null,2));
          await page.locator('canvas').first().screenshot({path:path.join(out,width+'x'+height+'_failure.png'),timeout:5000});
        }catch(diagnostic){console.error('failure evidence:',String(diagnostic));}
        throw error;
      }finally{await page.close();}
    }
    fs.writeFileSync(path.join(out,'report.json'),JSON.stringify({source_commit:manifest.source_commit,bundle_sha256:manifest.bundle_sha256,rows},null,2));
    if(bodyEnabled){
      assert.equal(bodyRows.length,2);
      fs.writeFileSync(path.join(bodyOut,'report.json'),JSON.stringify({source_commit:manifest.source_commit,bundle_sha256:manifest.bundle_sha256,guard_lower_body_sha256:manifest.guard_lower_body_sha256,rows:bodyRows},null,2));
      console.log('PASS GUARD LOWER BODY REAL WEBGL POINTER');
    }
    if(headEnabled){
      assert.equal(headRows.length,2);
      fs.writeFileSync(path.join(headOut,'report.json'),JSON.stringify({source_commit:manifest.source_commit,bundle_sha256:manifest.bundle_sha256,...Object.fromEntries(headKeys.map(k=>[k,manifest[k]])),rows:headRows},null,2));
      console.log('PASS GUARD COMBINED HEAD BODY REAL WEBGL POINTER');
    }
    if(shellEnabled){
      assert.equal(shellRows.length,2);
      fs.writeFileSync(path.join(shellOut,'report.json'),JSON.stringify({source_commit:manifest.source_commit,bundle_sha256:manifest.bundle_sha256,...Object.fromEntries(shellKeys.map(k=>[k,manifest[k]])),rows:shellRows},null,2));
      console.log('PASS GUARD THREE INDEPENDENT COMPARISONS WEBGL POINTER');
    }
    if(maskEnabled){
      assert.equal(maskRows.length,2);
      fs.writeFileSync(path.join(maskOut,'report.json'),JSON.stringify({source_commit:manifest.source_commit,bundle_sha256:manifest.bundle_sha256,...Object.fromEntries(maskKeys.map(k=>[k,manifest[k]])),rows:maskRows},null,2));
      console.log('PASS GUARD FOUR INDEPENDENT COMPARISONS WEBGL POINTER');
    }
    console.log('PASS GUARD LOWER FACE REAL WEBGL POINTER');
    if(focusRows.length){
      assert.equal(focusRows.length,2,'missing device focus evidence');
      fs.writeFileSync(path.join(focusOut,'report.json'),JSON.stringify({source_commit:manifest.source_commit,bundle_sha256:manifest.bundle_sha256,rows:focusRows},null,2));
      console.log('PASS GUARD REAL LOD8 FACIAL FOCUS');
    }
  }finally{await browser.close();}
})().catch(e=>{console.error(e);process.exitCode=1});
}
module.exports={manifest,base,sha,snapshot,press,select,selectWithReceipt,evidence,shellToggle,rgbaDelta,bodyResourceId,dragScrollbar};
