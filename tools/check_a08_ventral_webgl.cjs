// Dedicated seventh-mode proof against the SAME compiled Godot Web Studio.
const assert=require('node:assert/strict');
const fs=require('node:fs');
const {chromium}=require(process.cwd()+'/node_modules/playwright-core');
const {PNG}=require(process.cwd()+'/node_modules/pngjs');
const {observeA08Canvas,awaitA08Render,watchA08Packages,requireA08Package,verifyPackage,
  compareA08WingRaster,verifyWingFittings,auditA08NativeControls}=require(fs.existsSync(__dirname+'/check-a08.cjs')?'./check-a08.cjs':'./check_a08_shared_webgl.cjs');

function verifyVentral(info,prior){
  assert.equal(info.review,'ventral');
  assert.equal(info.review_active,true);
  assert.equal(info.focus,'bottom');
  assert.equal(info.visible_meshes,120);
  assert.equal(info.triangles,5116);
  assert.equal(info.review_extra_triangles,1460);
  for(const k of ['role','revision','same_selector','lod','stage','factions','damage_states','transparent','actions'])
    assert.deepEqual(info[k],prior[k],k);
  assert.equal(info.visible_meshes,prior.visible_meshes+4);
  assert.equal(info.triangles,prior.triangles+128);
  verifyWingFittings(info);
  const proof=info.ventral_fittings;
  assert(proof&&proof.triangles===128&&proof.materials===1&&proof.new_materials===0&&proof.new_textures===0);
  assert.equal(proof.parts.length,4);
  const paths=new Set(['ReviewVentralForwardL','ReviewVentralForwardR','ReviewVentralAftL','ReviewVentralAftR'].map(n=>'Airframe/Fuselage/'+n));
  for(const p of proof.parts){
    assert(paths.delete(p.path),'unexpected or duplicate plate '+p.path);
    assert(p.visible===true&&p.triangles===32&&p.uv_count===96);
  }
  assert.equal(paths.size,0);
}

function compareReturn(a,b,region){
  assert.equal(a.width,b.width);assert.equal(a.height,b.height);
  let changed=0,max=0;
  for(let y=region[1];y<region[3];y++)for(let x=region[0];x<region[2];x++){
    const i=(y*a.width+x)*4;
    assert.equal(a.data[i+3],255);assert.equal(b.data[i+3],255);
    const d=Math.max(...[0,1,2].map(k=>Math.abs(a.data[i+k]-b.data[i+k])));
    if(d>6)changed++;
    max=Math.max(max,d);
  }
  assert.equal(changed,0,'restored underside pixels differ');
  return {changed,max};
}

module.exports={verifyVentral,compareReturn};
if(require.main===module){
(async()=>{
  const base=process.env.A08_STUDIO_BASE||'http://127.0.0.1:8129/';
  const out=process.env.A08_VENTRAL_EVIDENCE_DIR||'build/qa/a08-browser/ventral';
  fs.mkdirSync(out,{recursive:true});
  const manifest=JSON.parse(fs.readFileSync(process.env.A08_MANIFEST||'build/web/studio-version.json','utf8'));
  const expected={source_commit:process.env.EXPECTED_SOURCE,bundle_sha256:process.env.EXPECTED_BUNDLE,
    a08_ventral_source_sha256:process.env.EXPECTED_A08_VENTRAL,a08_ventral_review:'ventral-v1',a08_wing_review:'wing-v1'};
  for(const [key,value] of Object.entries(expected)){
    assert(value&&manifest[key]===value,'wrong exact candidate '+key);
  }
  assert(/^[a-f0-9]{40}$/.test(expected.source_commit));
  assert(/^[a-f0-9]{64}$/.test(expected.bundle_sha256));
  assert(/^[a-f0-9]{64}$/.test(expected.a08_ventral_source_sha256));
  const served=await (await fetch(new URL('studio-version.json',base),{headers:{'Cache-Control':'no-cache'}})).json();
  assert.deepEqual(served,manifest,'served manifest differs');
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
      original.searchParams.set('unidad',alias);
      original.searchParams.set('arte','revision-alas');
      original.searchParams.set('vista','inferior');
      original.searchParams.set('rev',expected.source_commit);
      const capture=async label=>{
        const render=await awaitA08Render(page);
        const png=PNG.sync.read(await page.screenshot({path:out+'/'+alias+'-'+label+'.png'}));
        assert.equal(png.width,width);assert.equal(png.height,height);
        return {png,render};
      };
      const navigate=async(url,mode)=>{
        const response=await page.goto(url.href,{waitUntil:'domcontentloaded',timeout:60000});
        assert(response?.ok(),'candidate HTTP navigation failed');
        await page.waitForFunction(m=>window.__tarvokaA08Entry?.review===m&&window.__tarvokaA08Entry.review_active===true&&window.__tarvokaA08Entry.focus==='bottom',mode,{timeout:180000});
        return page.evaluate(()=>window.__tarvokaA08Entry);
      };
      const prior=await navigate(original,'wing');
      assert.equal(prior.visible_meshes,116);assert.equal(prior.triangles,4988);
      assert.equal(prior.ventral_fittings,undefined);verifyWingFittings(prior);
      const first=await requireA08Package(transfers,0);
      const baseline=await capture('wing');
      const menu=page.locator('#tarvoka-a02-compact-nav');
      const activate=el=>mobile?el.tap():el.click();
      await activate(menu.locator('summary'));
      const link=menu.locator('a[data-a08-mode="revision-ventral"]');
      assert.equal(await link.count(),1);
      const target=new URL(await link.getAttribute('href'),page.url());
      assert.equal(target.searchParams.get('unidad'),alias);
      assert.equal(target.searchParams.get('arte'),'revision-ventral');
      await Promise.all([page.waitForURL(u=>u.searchParams.get('arte')==='revision-ventral'),activate(link)]);
      await page.waitForFunction(()=>window.__tarvokaA08Entry?.review==='ventral'&&window.__tarvokaA08Entry.review_active===true&&window.__tarvokaA08Entry.focus==='bottom',null,{timeout:180000});
      const info=await page.evaluate(()=>window.__tarvokaA08Entry);
      verifyVentral(info,prior);
      const second=await requireA08Package(transfers,1);
      const candidate=await capture('ventral');
      const canvas=await page.locator('#canvas').boundingBox();
      const locality=compareA08WingRaster(baseline.png,candidate.png,prior,info,canvas,'ventral_fittings',4);
      const native=await auditA08NativeControls(page,mobile);
      for(const state of [native.wreck,native.repaired]){
        assert.equal(state.ventral_requested,true);assert.equal(state.ventral_active,true);assert.equal(state.ventral_visible,4);
      }
      for(const state of native.lods){
        assert.equal(state.ventral_requested,true);
        assert.equal(state.ventral_active,state.lod===13);
        assert.equal(state.ventral_visible,state.lod===13?4:0);
      }
      const restored=await navigate(original,'wing');
      assert.equal(restored.ventral_fittings,undefined);
      for(const k of ['review','review_active','triangles','visible_meshes','stage','lod','focus'])
        assert.equal(restored[k],prior[k],k);
      const third=await requireA08Package(transfers,2);
      const returned=await capture('restored');
      const restoration=compareReturn(baseline.png,returned.png,locality.region);
      assert.equal(transfers.length,3);
      for(const proof of [first,second,third])assert.equal(proof.bytes,direct.bytes);
      assert.deepEqual(errors,[]);
      reports.push({alias,width,height,prior,info,restored,locality,restoration,native,
        runtime:[baseline.render,candidate.render,returned.render],transfers:[first,second,third]});
      await cdp.detach();await page.close();
    }
    fs.writeFileSync(out+'/receipt.json',JSON.stringify({manifest,served,direct,reports},null,2));
    console.log('PASS A08 VENTRAL REAL WEBGL: two layouts, six exact PCK transfers, native controls and localized restoration');
  }finally{await browser.close();}
})().catch(e=>{console.error(e);process.exitCode=1;});
}
