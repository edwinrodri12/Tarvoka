'use strict';
const assert=require('node:assert/strict');
const fs=require('node:fs');
const crypto=require('node:crypto');
const sha=b=>crypto.createHash('sha256').update(b).digest('hex');
const hex=(s,n)=>typeof s==='string'&&s.length===n&&/^[a-f0-9]+$/.test(s);
function manifestContract(m,source){
  assert(hex(source,40)&&m.source_commit===source,'wrong exact source');
  for(const key of ['bundle_sha256','a08_source_sha256','a08_finish_source_sha256','a08_exhaust_source_sha256'])assert(hex(m[key],64),'invalid '+key);
  assert.equal(m.a08,'V1.10.3 EN REVISION');
  assert.equal(m.a08_optional_review,'structural-v1');
  assert.equal(m.a08_cockpit_review,'conformal-v1');
  assert.equal(m.a08_exhaust_review,'conformal-v1');
}
function receipt(r,mode,focus){
  assert.equal(r.role,'bomber'); assert.equal(r.revision,'1.10.3');
  assert.equal(r.same_selector,true); assert.equal(r.lod,13);
  assert.equal(r.stage,0); assert.equal(r.factions,8); assert.equal(r.damage_states,5);
  assert.equal(r.transparent,0);
  assert.equal(r.visible_meshes,mode==='exhaust'?110:83);
  assert.equal(r.triangles,mode==='exhaust'?4820:3656);
  if(mode==='exhaust'){
    assert.equal(r.review,'exhaust'); assert.equal(r.review_active,true);
    assert.equal(r.review_extra_triangles,1164);
  }else assert.equal(r.review,undefined);
  assert.equal(r.focus,focus==='engines'?'engines':undefined);
  assert(r.width_ratio>0&&r.width_ratio<=0.84&&r.height_ratio>0&&r.height_ratio<=0.80,'bounds');
  if(focus==='engines'){
    for(const k of ['center_x_ratio','center_y_ratio'])assert(Number.isFinite(r[k])&&Math.abs(r[k])<0.01,'off-center '+k);
  }
  for(const a of ['a08_move','a08_attack','a08_impact','a08_lod6','a08_lod8','a08_lod13','damage_4','stop'])assert(r.actions.includes(a),'missing '+a);
}
function makeUrl(base,source,alias,mode,focus){
  const u=new URL(base);u.searchParams.set('unidad',alias);u.searchParams.set('rev',source);
  if(mode==='exhaust')u.searchParams.set('arte','revision-motores');
  if(focus)u.searchParams.set('vista',focus);
  return u.href;
}
function difference(a,b){
  assert.equal(a.width,b.width);assert.equal(a.height,b.height);
  let changed=0;
  for(let i=0;i<a.data.length;i+=4){
    assert.equal(a.data[i+3],255);assert.equal(b.data[i+3],255);
    if(Math.max(...[0,1,2].map(k=>Math.abs(a.data[i+k]-b.data[i+k])))>18)changed++;
  }
  return changed;
}
function selfTest(){
  const source='a'.repeat(40),d='b'.repeat(64);
  const m={source_commit:source,bundle_sha256:d,a08_source_sha256:d,a08_finish_source_sha256:d,a08_exhaust_source_sha256:d,a08:'V1.10.3 EN REVISION',a08_optional_review:'structural-v1',a08_cockpit_review:'conformal-v1',a08_exhaust_review:'conformal-v1'};
  manifestContract(m,source);
  for(const key of Object.keys(m))assert.throws(()=>manifestContract({...m,[key]:'wrong'},source));
  const r={role:'bomber',revision:'1.10.3',same_selector:true,lod:13,stage:0,factions:8,damage_states:5,transparent:0,visible_meshes:110,triangles:4820,review:'exhaust',review_active:true,review_extra_triangles:1164,focus:'engines',center_x_ratio:0,center_y_ratio:0,width_ratio:.8,height_ratio:.5,actions:['a08_move','a08_attack','a08_impact','a08_lod6','a08_lod8','a08_lod13','damage_4','stop']};
  receipt(r,'exhaust','engines');
  for(const patch of [{focus:undefined},{center_x_ratio:.02},{center_y_ratio:NaN},{triangles:4819},{visible_meshes:109},{review_active:false},{stage:1},{lod:8},{transparent:1},{width_ratio:1},{actions:[]}])assert.throws(()=>receipt({...r,...patch},'exhaust','engines'));
  const std={...r,visible_meshes:83,triangles:3656,review:undefined,focus:undefined};receipt(std,'standard','general');assert.throws(()=>receipt({...std,focus:'engines'},'standard','general'));
  const u=new URL(makeUrl('http://127.0.0.1:8129/',source,'bombardero','exhaust','motores'));
  assert.equal(u.searchParams.get('vista'),'motores');assert.equal(u.searchParams.get('arte'),'revision-motores');assert.equal(u.searchParams.get('rev'),source);
  assert.equal(new URL(makeUrl(u.origin,source,'a08','standard','motores')).searchParams.has('arte'),false);
  const a={width:1,height:1,data:Buffer.from([0,0,0,255])},b={...a,data:Buffer.from([20,0,0,255])};assert.equal(difference(a,b),1);assert.equal(difference(a,a),0);assert.throws(()=>difference(a,{...b,data:Buffer.from([20,0,0,0])}));
  console.log('PASS A08 engine macro browser contract fixtures');
}
async function main(){
  const {chromium}=require(process.cwd()+'/node_modules/playwright-core');
  const {PNG}=require(process.cwd()+'/node_modules/pngjs');
  const base=process.env.A08_STUDIO_BASE||'http://127.0.0.1:8129/';
  const source=process.env.A08_MACRO_SOURCE;
  const manifest=JSON.parse(fs.readFileSync(process.env.A08_MANIFEST,'utf8'));
  manifestContract(manifest,source);
  const manifestUrl=new URL('studio-version.json',base);
  const served=await fetch(manifestUrl,{redirect:'error',cache:'no-store'});assert(served.ok);assert.deepEqual(await served.json(),manifest);
  const out=process.env.A08_EVIDENCE_DIR||'build/qa/a08-engine-macro-webgl';fs.mkdirSync(out,{recursive:true});
  const browser=await chromium.launch({headless:true,executablePath:'/usr/bin/google-chrome',args:['--no-sandbox','--disable-dev-shm-usage','--enable-webgl','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  const reports=[];
  try{
    for(const [alias,width,height] of [['a08',1280,720],['bombardero',844,390]]){
      const entries=[];
      for(const [tag,mode,query,focus] of [['full','exhaust','','general'],['macro','exhaust','motores','engines'],['restored','exhaust','','general'],['standard','standard','motores','general']]){
        const ctx=await browser.newContext({viewport:{width,height},deviceScaleFactor:1,serviceWorkers:'block'});
        try{
          const page=await ctx.newPage(),errors=[],loaded=[];
          page.on('pageerror',e=>errors.push(String(e)));page.on('console',m=>{if(/SCRIPT ERROR:|Parse Error:|Could not create render/.test(m.text()))errors.push(m.text())});
          await page.route('**/index.pck*',async route=>{
            try{
              const url=new URL(route.request().url());const expected=new URL('index.pck',base);
              assert.equal(url.origin,expected.origin);assert.equal(url.pathname,expected.pathname);
              assert(url.search===''||url.search==='?rev='+source,'unexpected pack query');
              const response=await route.fetch({maxRedirects:0,timeout:90000});
              assert.equal(response.status(),200);assert.equal(response.url(),url.href);
              const body=await response.body();assert(body.length>0&&body.length<=128*1024*1024);
              assert.equal(sha(body),manifest.bundle_sha256,'browser pack mismatch');
              loaded.push({url:url.href,bytes:body.length,sha256:sha(body)});
              await route.fulfill({response,body});
            }catch(e){errors.push(String(e));await route.abort();}
          });
          const url=makeUrl(base,source,alias,mode,query);
          await page.goto(url,{waitUntil:'domcontentloaded',timeout:60000});
          await page.waitForFunction(()=>window.__tarvokaA08Entry?.role==='bomber',null,{timeout:180000});
          if(focus==='engines')await page.waitForFunction(()=>window.__tarvokaA08Entry?.focus==='engines',null,{timeout:15000});
          const info=await page.evaluate(()=>window.__tarvokaA08Entry);receipt(info,mode,focus);
          assert.equal(loaded.length,1,'missing or duplicate browser pack');
          await page.waitForTimeout(700);
          const canvas=page.locator('canvas').first();assert(await canvas.isVisible());
          const filename=alias+'-'+tag+'.png';const png=PNG.sync.read(await canvas.screenshot({path:out+'/'+filename}));
          assert(png.width>=320&&png.height>=200,'small canvas');
          assert.deepEqual(errors,[]);
          entries.push({tag,info,loaded:loaded[0],filename,png});
        }finally{await ctx.close()}
      }
      const [full,macro,restored,std]=entries;
      for(const e of entries)assert.deepEqual(e.info.actions,full.info.actions);
      for(const k of ['width_ratio','height_ratio','triangles','visible_meshes','review_extra_triangles'])assert.equal(restored.info[k],full.info[k],'full entry restoration '+k);
      const changed=difference(full.png,macro.png);assert(changed>=Math.max(100,Math.round(full.png.width*full.png.height*.005)),'macro not visibly different');
      const restoreChanged=difference(full.png,restored.png);
      assert(restoreChanged<changed*.15,'restored general view differs too much');
      reports.push({alias,width,height,changed,restoreChanged,entries:entries.map(({png,...e})=>e)});
    }
    fs.writeFileSync(out+'/receipt.json',JSON.stringify({source,manifest,reports},null,2));
    console.log('PASS A08 REAL WEBGL ENGINE MACRO: two aliases, eight canvas frames, exact browser package, explicit-only focus');
  }finally{await browser.close()}
}
if(process.argv.includes('--self-test'))selfTest();else main().catch(e=>{console.error(e);process.exitCode=1});
