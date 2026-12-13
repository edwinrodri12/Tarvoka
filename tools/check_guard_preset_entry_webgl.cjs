// Confirm that the visible shared-Studio menu opens the real full-body Guard.
const assert=require('node:assert/strict');
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const ENTRY='?unidad=g01&arte=cuerpo-completo';
const INTEGRAL_ENTRY='?unidad=g01&arte=acabado-integral';
const INTEGRAL_SOURCE='scripts/ui/InfantryGuardIntegralReview.gd';
const sha=b=>crypto.createHash('sha256').update(b).digest('hex');
function validate(entry,controls,integral=false){
  assert.equal(typeof integral,'boolean');
  assert.equal(entry.role,'line');assert.equal(entry.physical,true);
  assert.equal(entry.lod,8);assert.equal(entry.damage_stage,0);
  assert.equal(entry.visible_meshes,integral?67:68);assert.equal(entry.visible_triangles,integral?6208:5720);
  assert.equal(entry.transparent_surfaces,0);assert.equal(entry.face_finish.parts.length,4);
  assert.equal(entry.contacts.length,2);
  for(const c of entry.contacts){
    assert.equal(c.inside_grip,true);assert.equal(c.visible,true);
    for(const k of ['wrist_error','elbow_error'])assert.ok(Number.isFinite(c[k])&&c[k]>=0&&c[k]<1e-5,k);
  }
  const b=controls.body_preset,r=entry.body_preset_resources;
  assert.equal(controls.role,'line');assert.equal(b.available,true);assert.equal(b.active,true);
  assert.equal(b.full_mask,4095);assert.equal(b.mask,4095);assert.equal(r.mask,4095);
  assert.equal(typeof b.actor,'string');assert.match(b.actor,/^-?[1-9][0-9]*$/);
  assert.equal(r.actor,b.actor);assert.equal(r.unique_textures,39);
  assert.equal(r.parts.length,29);assert.equal(new Set(r.parts.map(x=>x.name)).size,29);
  assert.ok(r.parts.every(x=>x.opaque===true&&Number.isInteger(x.owner_mask)&&x.owner_mask>0));
  assert.equal(r.parts.reduce((mask,x)=>mask|x.owner_mask,0),4095);
  assert.equal(new Set(r.parts.flatMap(x=>x.maps).filter(Boolean)).size,39);
  assert.deepEqual(controls.last_body_preset_selection,{},'direct link must not fabricate a native click');
  assert.equal(controls.face_camera.actor,b.actor);assert.equal(controls.face_camera.active,false);
  const proof={role:entry.role,actor:b.actor,mask:b.mask,parts:r.parts.length,textures:r.unique_textures,triangles:entry.visible_triangles};
  if(integral){
    const h=entry.integral_review,p=controls.integral_preset;
    assert.equal(entry.edition,'V2 LOD8 · acabado integral');
    assert.equal(p.available,true);assert.equal(p.owned,true);
    assert.equal(h.actor,b.actor);assert.equal(h.body_mask,4095);
    assert.equal(h.body_textures,39);assert.equal(h.head_textures,8);
    assert.equal(h.parts.length,8);assert.equal(new Set(h.parts.map(x=>x.name)).size,8);
    assert.deepEqual(h.parts.map(x=>x.triangles),[320,176,264,112,112,160,160,12]);
    assert.deepEqual(h.parts.map(x=>x.visible),[true,true,true,true,true,true,true,false]);
    for(const part of h.parts)for(const k of ['mesh','material']){
      assert.equal(typeof part[k],'string');assert.match(part[k],/^-?[1-9][0-9]{0,18}$/);
      const id=BigInt(part[k]);assert.ok(id>=-(1n<<63n)&&id<(1n<<63n));
    }
    assert.equal(new Set(h.parts.map(x=>x.mesh)).size,8);
    proof.head_textures=h.head_textures;proof.head_parts=h.parts.length;
  }else{
    assert.deepEqual(entry.integral_review||{},{},'body entry must not activate integral head');
    if(controls.integral_preset)assert.equal(controls.integral_preset.owned,false);
  }
  return proof;
}
function integralCapability(manifest){
  const closure=manifest.guard_dependency_sha256||{};
  const source=closure[INTEGRAL_SOURCE];
  const hasSource=Object.hasOwn(closure,INTEGRAL_SOURCE);
  const hasEntry=Object.hasOwn(manifest,'guard_integral_entry');
  const hasDigest=Object.hasOwn(manifest,'guard_integral_sha256');
  if(!hasSource&&!hasEntry&&!hasDigest)return false;
  assert.ok(hasSource&&hasEntry&&hasDigest,'incomplete integral capability');
  assert.equal(manifest.guard_integral_entry,INTEGRAL_ENTRY);
  assert.match(source,/^[a-f0-9]{64}$/);assert.equal(manifest.guard_integral_sha256,source);
  return true;
}
async function main(){
  const {chromium}=require(process.cwd()+'/node_modules/playwright-core');
  const {PNG}=require(process.cwd()+'/node_modules/pngjs');
  const base=process.env.GUARD_ENTRY_BASE||'http://127.0.0.1:8139/';
  assert.ok(['http://127.0.0.1:8139/','https://edwinrodri12.github.io/Tarvoka/'].includes(base));
  const manifest=JSON.parse(fs.readFileSync(process.env.GUARD_ENTRY_MANIFEST||'build/web/studio-version.json','utf8'));
  assert.match(manifest.source_commit,/^[a-f0-9]{40}$/);
  assert.equal(manifest.guard_preset_entry,ENTRY);
  const hasIntegral=integralCapability(manifest);
  assert.equal(manifest.guard_preset_entry_sha256,sha(fs.readFileSync(__filename)));
  assert.equal(manifest.bundle_sha256,sha(fs.readFileSync(process.env.GUARD_ENTRY_PCK||'build/web/index.pck')));
  const served=await fetch(new URL('studio-version.json?guard-entry='+manifest.source_commit,base),{cache:'no-store'});
  assert.ok(served.ok);assert.deepEqual(await served.json(),manifest);
  const out=process.env.GUARD_ENTRY_EVIDENCE||'build/qa/guard-preset-entry';fs.mkdirSync(out,{recursive:true});
  const browser=await chromium.launch({headless:true,executablePath:'/usr/bin/google-chrome',args:['--no-sandbox','--disable-dev-shm-usage','--enable-webgl','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  const rows=[];
  try{
    for(const [width,height,mobile] of [[1280,720,false],[844,390,true]]){
      const page=await browser.newPage({viewport:{width,height},deviceScaleFactor:1,hasTouch:mobile});
      const errors=[];page.on('pageerror',e=>errors.push(String(e)));
      page.on('console',m=>{if(/SCRIPT ERROR:|Parse Error:|Shader compilation failed|Program linking failed/i.test(m.text()))errors.push(m.text());});
      try{
        await page.goto(new URL('?unidad=g01&arte=proteccion',base).href,{waitUntil:'domcontentloaded',timeout:60000});
        await page.waitForFunction(()=>window.__tarvokaGuardControls?.body_preset?.available===true&&window.__tarvokaGuardControls.body_preset.mask===0,null,{timeout:180000});
        const drawer=page.locator('#tarvoka-guard-navigation'),summary=drawer.locator('summary');
        await summary.waitFor({state:'visible',timeout:30000});
        if(mobile)await summary.tap();else await summary.click();
        const link=drawer.locator('a[href="'+ENTRY+'"]');
        assert.equal(await link.count(),1);await link.scrollIntoViewIfNeeded();
        const bounds=await link.boundingBox();assert.ok(bounds&&bounds.height>=44,'inaccessible menu link');
        await Promise.all([page.waitForURL(new URL(ENTRY,base).href,{waitUntil:'domcontentloaded',timeout:60000}),mobile?link.tap():link.click()]);
        await page.waitForFunction(()=>window.__tarvokaGuardControls?.body_preset?.mask===4095&&window.__tarvokaGuardEntry?.body_preset_resources?.mask===4095,null,{timeout:180000});
        const state=await page.evaluate(()=>({entry:window.__tarvokaGuardEntry,controls:window.__tarvokaGuardControls}));
        const proof=validate(state.entry,state.controls);
        await page.evaluate(()=>new Promise(r=>requestAnimationFrame(()=>requestAnimationFrame(r))));
        const file=width+'x'+height+'_direct.png',raw=await page.locator('canvas').first().screenshot({path:path.join(out,file)}),png=PNG.sync.read(raw);
        assert.deepEqual([png.width,png.height],[width,height]);
        const colors=new Set();for(let i=0;i<png.data.length;i+=68)colors.add(png.data.readUInt32BE(i));
        assert.ok(colors.size>=32,'blank direct entry framebuffer');assert.deepEqual(errors,[]);
        const row={width,height,mobile,url:page.url(),...proof,file,sha256:sha(raw),colors:colors.size};
        if(hasIntegral){
          await summary.waitFor({state:'visible',timeout:30000});
          if(mobile)await summary.tap();else await summary.click();
          const integralLink=drawer.locator('a[href="'+INTEGRAL_ENTRY+'"]');
          assert.equal(await integralLink.count(),1);await integralLink.scrollIntoViewIfNeeded();
          const integralBounds=await integralLink.boundingBox();
          assert.ok(integralBounds&&integralBounds.height>=44,'inaccessible integral link');
          await Promise.all([page.waitForURL(new URL(INTEGRAL_ENTRY,base).href,{waitUntil:'domcontentloaded',timeout:60000}),mobile?integralLink.tap():integralLink.click()]);
          await page.waitForFunction(()=>window.__tarvokaGuardControls?.integral_preset?.owned===true&&window.__tarvokaGuardEntry?.integral_review?.parts?.length===8,null,{timeout:180000});
          const selected=await page.evaluate(()=>({entry:window.__tarvokaGuardEntry,controls:window.__tarvokaGuardControls}));
          const integralProof=validate(selected.entry,selected.controls,true);
          await page.evaluate(()=>new Promise(r=>requestAnimationFrame(()=>requestAnimationFrame(r))));
          const integralFile=width+'x'+height+'_integral.png';
          const integralRaw=await page.locator('canvas').first().screenshot({path:path.join(out,integralFile)}),integralPng=PNG.sync.read(integralRaw);
          assert.deepEqual([integralPng.width,integralPng.height],[width,height]);
          const integralColors=new Set();for(let i=0;i<integralPng.data.length;i+=68)integralColors.add(integralPng.data.readUInt32BE(i));
          assert.ok(integralColors.size>=32,'blank integral entry framebuffer');
          assert.notDeepEqual(integralPng.data,png.data,'integral raster aliases body');
          assert.deepEqual(errors,[]);
          row.integral={url:page.url(),...integralProof,file:integralFile,sha256:sha(integralRaw),colors:integralColors.size};
        }
        rows.push(row);
      }finally{await page.close();}
    }
    fs.writeFileSync(path.join(out,'report.json'),JSON.stringify({source_commit:manifest.source_commit,bundle_sha256:manifest.bundle_sha256,base,rows},null,2));
    if(hasIntegral){assert.ok(rows.length===2&&rows.every(r=>r.integral));console.log('PASS GUARD INTEGRAL DIRECT MENU ENTRY');}
    console.log('PASS GUARD FULL BODY DIRECT MENU ENTRY');
  }finally{await browser.close();}
}
if(require.main===module)main().catch(e=>{console.error(e);process.exitCode=1;});
module.exports={validate,ENTRY,INTEGRAL_ENTRY,integralCapability};
