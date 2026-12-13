// Focal actual eight/nine mode WebGL proof, using the same compiled Studio.
const assert=require('node:assert/strict');
const fs=require('node:fs');
const {chromium}=require(process.cwd()+'/node_modules/playwright-core');
const {PNG}=require(process.cwd()+'/node_modules/pngjs');
const {observeA08Canvas,awaitA08Render,watchA08Packages,requireA08Package,verifyPackage,
  compareA08WingRaster,verifyWingFittings,auditA08NativeControls}=require('./check_a08_shared_webgl.cjs');
const {compareReturn}=require('./check_a08_ventral_webgl.cjs');

const GROUPS={
  relief:{level:2,triangles:128,paths:['ReviewVentralGrilleL','ReviewVentralGrilleR']},
  aft:{level:3,triangles:96,paths:['ReviewAftRailL','ReviewAftRailR']}
};
function verifyStack(info,prior,mode){
  const requested=GROUPS[mode].level;
  assert.equal(info.review,mode);
  assert.equal(info.review_active,true);
  assert.equal(info.focus,'bottom');
  assert.equal(info.visible_meshes,120+(requested-1)*2);
  assert.equal(info.triangles,requested===2?5372:5564);
  assert.equal(info.review_extra_triangles,requested===2?1716:1908);
  for(const k of ['role','revision','same_selector','lod','stage','factions','damage_states','transparent','actions'])
    assert.deepEqual(info[k],prior[k],k);
  assert.equal(info.visible_meshes,prior.visible_meshes+2);
  assert.equal(info.triangles,prior.triangles+GROUPS[mode].triangles*2);
  verifyWingFittings(info);
  assert.deepEqual(info.ventral_fittings,prior.ventral_fittings,'predecessor plate receipt');
  const proof=info.ventral_stack;
  assert.equal(proof.requested,requested);assert.equal(proof.active,requested);
  assert.deepEqual(proof.holder,info.model_holder);
  for(const [group,spec] of Object.entries(GROUPS)){
    const rows=proof[group];
    if(requested<spec.level){assert.deepEqual(rows,[]);continue;}
    const paths=new Set(spec.paths.map(n=>'Airframe/Fuselage/'+n));
    assert.equal(rows.length,2);
    for(const p of rows){
      assert(paths.delete(p.path),'unexpected or duplicate fitting '+p.path);
      assert(p.visible===true&&p.triangles===spec.triangles&&p.uv_count===spec.triangles*3);
      assert(Array.isArray(p.screen_rect)&&p.screen_rect.length===4);
    }
    assert.equal(paths.size,0);
  }
  if(mode==='aft')assert.deepEqual(proof.relief,prior.ventral_stack.relief,'forward grilles unchanged');
}
function verifyNative(native,level){
  assert.equal(native.attack.action,'a08_attack');assert(native.attack.peak_bay_angle>0.5);
  for(const state of [native.wreck,native.repaired]){
    assert.equal(state.ventral_stack_requested,level);assert.equal(state.ventral_stack_active,level);
    assert.equal(state.ventral_visible,4);
  }
  for(const state of native.lods){
    assert.equal(state.ventral_stack_requested,level);
    assert.equal(state.ventral_stack_active,state.lod===13?level:0);
    assert.equal(state.ventral_visible,state.lod===13?4:0);
  }
}
module.exports={verifyStack,verifyNative};
if(require.main===module){
(async()=>{
  const base=process.env.A08_STUDIO_BASE||'http://127.0.0.1:8129/';
  const out=process.env.A08_NINE_EVIDENCE_DIR||'build/qa/a08-browser/nine';
  fs.mkdirSync(out,{recursive:true});
  const manifest=JSON.parse(fs.readFileSync(process.env.A08_MANIFEST||'build/web/studio-version.json','utf8'));
  const expected={source_commit:process.env.EXPECTED_SOURCE,bundle_sha256:process.env.EXPECTED_BUNDLE,
    a08_ventral_source_sha256:process.env.EXPECTED_A08_VENTRAL,a08_ventral_stack_source_sha256:process.env.EXPECTED_A08_STACK,
    a08_relief_source_sha256:process.env.EXPECTED_A08_RELIEF,a08_aft_source_sha256:process.env.EXPECTED_A08_AFT,
    a08_wing_review:'wing-v1',a08_ventral_review:'ventral-v1',a08_relief_review:'relief-v1',a08_aft_review:'aft-v1'};
  for(const [key,value] of Object.entries(expected)){
    assert(value&&manifest[key]===value,'incorrect exact source '+key);
    if(key.endsWith('sha256'))assert(/^[a-f0-9]{64}$/.test(value));
  }
  assert(/^[a-f0-9]{40}$/.test(expected.source_commit));
  const served=await (await fetch(new URL('studio-version.json',base),{headers:{'Cache-Control':'no-cache'}})).json();
  assert.deepEqual(served,manifest);
  const packageUrl=new URL('index.pck',base);packageUrl.searchParams.set('rev',expected.source_commit);
  const direct=await verifyPackage(await fetch(packageUrl,{headers:{'Cache-Control':'no-cache'}}),expected.bundle_sha256);
  const browser=await chromium.launch({headless:true,executablePath:'/usr/bin/google-chrome',
    args:['--no-sandbox','--disable-dev-shm-usage','--enable-webgl','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  const reports=[];
  try{
    for(const [alias,width,height] of [['a08',1280,720],['bombardero',844,390]]){
      const mobile=alias==='bombardero';
      const page=await browser.newPage({viewport:{width,height},deviceScaleFactor:1,hasTouch:mobile});
      const errors=[];
      page.on('pageerror',e=>errors.push(String(e)));
      page.on('console',m=>{if(/SCRIPT ERROR:|Parse Error:|Could not create render/.test(m.text()))errors.push(m.text());});
      await page.addInitScript(observeA08Canvas);
      const cdp=await page.context().newCDPSession(page);
      const transfers=await watchA08Packages(cdp,expected.source_commit,expected.bundle_sha256,base);
      const original=new URL(base);
      original.searchParams.set('unidad',alias);original.searchParams.set('arte','revision-ventral');
      original.searchParams.set('rev',expected.source_commit);
      const ready=async mode=>{
        await page.waitForFunction(m=>window.__tarvokaA08Entry?.review===m&&window.__tarvokaA08Entry.review_active===true&&window.__tarvokaA08Entry.focus==='bottom',mode,{timeout:180000});
        return page.evaluate(()=>window.__tarvokaA08Entry);
      };
      const capture=async label=>{
        const render=await awaitA08Render(page);
        const png=PNG.sync.read(await page.screenshot({path:out+'/'+alias+'-'+label+'.png'}));
        assert.equal(png.width,width);assert.equal(png.height,height);
        return {png,render};
      };
      const go=async()=>{
        const response=await page.goto(original.href,{waitUntil:'domcontentloaded',timeout:60000});
        assert(response?.ok());return ready('ventral');
      };
      const baseline=await go();
      assert.equal(baseline.visible_meshes,120);assert.equal(baseline.triangles,5116);
      assert.equal(baseline.ventral_stack,undefined);verifyWingFittings(baseline);
      const proofs=[await requireA08Package(transfers,0)];
      const start=await capture('ventral');
      let prior=baseline,previous=start;
      const transitions=[];
      for(const [index,mode,query] of [[1,'relief','revision-rejillas'],[2,'aft','revision-refuerzos']]){
        const menu=page.locator('#tarvoka-a02-compact-nav');
        const activate=el=>mobile?el.tap():el.click();
        await activate(menu.locator('summary'));
        const link=menu.locator('a[data-a08-mode="'+query+'"]');
        assert.equal(await link.count(),1);
        const target=new URL(await link.getAttribute('href'),page.url());
        assert.equal(target.searchParams.get('unidad'),alias);
        assert.equal(target.searchParams.get('arte'),query);
        await Promise.all([page.waitForURL(u=>u.searchParams.get('arte')===query),activate(link)]);
        const current=await ready(mode);
        verifyStack(current,prior,mode);
        proofs.push(await requireA08Package(transfers,index));
        const frame=await capture(mode);
        const canvas=await page.locator('#canvas').boundingBox();
        const actual={...current,projected:{holder:current.ventral_stack.holder,parts:current.ventral_stack[mode]}};
        const locality=compareA08WingRaster(previous.png,frame.png,prior,actual,canvas,'projected',2);
        const native=await auditA08NativeControls(page,mobile);
        verifyNative(native,GROUPS[mode].level);
        transitions.push({mode,info:current,locality,native,render:frame.render});
        prior=current;previous=frame;
      }
      const restored=await go();
      assert.deepEqual(restored,baseline,'exact seventh receipt restored');
      proofs.push(await requireA08Package(transfers,3));
      const returned=await capture('restored');
      const restore=compareReturn(start.png,returned.png,transitions[0].locality.region);
      assert.equal(restore.max,0,'exact pixel restoration');
      assert.equal(transfers.length,4);
      for(const proof of proofs)assert.equal(proof.bytes,direct.bytes);
      assert.deepEqual(errors,[]);
      reports.push({alias,width,height,baseline,transitions,restored,restore,
        runtime:[start.render,...transitions.map(x=>x.render),returned.render],transfers:proofs});
      await cdp.detach();await page.close();
    }
    fs.writeFileSync(out+'/receipt.json',JSON.stringify({manifest,served,direct,reports},null,2));
    console.log('PASS A08 NINE REAL WEBGL: two layouts, eight exact PCK transfers, two localized transitions and native controls');
  }finally{await browser.close();}
})().catch(e=>{console.error(e);process.exitCode=1;});
}
