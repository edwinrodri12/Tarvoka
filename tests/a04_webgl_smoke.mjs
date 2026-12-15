// Opt-in WebGL QA against an explicitly supplied candidate Studio export.
// Uses real browser clicks/wheel, never a JS bridge to mutate Godot.
// Usage: A04_STUDIO_URL=http://127.0.0.1:8080/index.html node tests/a04_webgl_smoke.mjs
import assert from 'node:assert/strict';
import {mkdir, writeFile} from 'node:fs/promises';
import {chromium} from 'playwright-core';

const base=process.env.A04_STUDIO_URL;
assert(base,'A04_STUDIO_URL must point to the actual candidate Studio export');
const url=new URL(base);
assert(['http:','https:'].includes(url.protocol),'HTTP(S) candidate export required');
url.searchParams.set('unidad','a04');
const revision=process.env.A04_EXPECTED_REVISION || '1.4.0';
const out=process.env.A04_WEB_QA_OUT || 'build/qa/a04-webgl';
await mkdir(out,{recursive:true});
const browser=await chromium.launch({headless:true,executablePath:process.env.A04_CHROME || '/usr/bin/google-chrome',args:['--enable-webgl','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
const results=[];
try {
  for(const [width,height] of [[1280,720],[390,844]]) {
    const page=await browser.newPage({viewport:{width,height},deviceScaleFactor:1});
    const errors=[];
    page.on('pageerror',e=>errors.push(String(e)));
    const receipt=()=>page.evaluate(()=>window.__tarvokaA04Entry || null);
    async function wait(predicate,label,timeout=8000) {
      const handle=await page.waitForFunction(predicate,undefined,{timeout});
      await handle.dispose();
      const data=await receipt();
      assert(data,label);
      return data;
    }
    async function point(rect) {
      assert(Array.isArray(rect)&&rect.length===4,'real control rectangle');
      const canvas=await page.locator('canvas').first().boundingBox();
      assert(canvas&&canvas.width>0&&canvas.height>0,'rendered canvas');
      return {x:canvas.x+canvas.width*(rect[0]+rect[2])/2,y:canvas.y+canvas.height*(rect[1]+rect[3])/2};
    }
    async function click(action) {
      for(let i=0;i<24;i++) {
        const r=await receipt();
        const button=r?.buttons?.[action];
        assert(button,'missing real control '+action);
        const visible=button.visible;
        if(visible?.length===4&&visible[2]-visible[0]>0.005&&visible[3]-visible[1]>0.012) {
          const p=await point(visible);
          await page.mouse.click(p.x,p.y);
          return;
        }
        const scroll=r.scroll;
        assert(scroll?.length===4&&button.full?.length===4,'unreachable control '+action);
        const p=await point(scroll);
        await page.mouse.move(p.x,p.y);
        await page.mouse.wheel(0,button.full[1]<scroll[1]?-280:280);
        await page.waitForTimeout(150);
      }
      throw new Error('could not reach '+action);
    }
    try {
      const packLoaded=page.waitForResponse(r=>new URL(r.url()).pathname.endsWith('/index.pck')&&r.ok(),{timeout:60000});
      await page.goto(url.href,{waitUntil:'domcontentloaded'});
      await packLoaded;
      if(process.env.A04_EXPECTED_SOURCE) {
        const manifest=await page.request.get(new URL('a04-qa-identity.json',url).href);
        assert(manifest.ok(),'candidate manifest');
        const identity=await manifest.json();
        assert.equal(identity.source_commit,process.env.A04_EXPECTED_SOURCE);
        assert.equal(identity.bundle_sha256,process.env.A04_EXPECTED_BUNDLE);
      }
      const initial=await wait(()=>window.__tarvokaA04Entry?.native_viewport===true,'native Studio',60000);
      assert.equal(initial.revision,revision);
      assert.equal(initial.role,'ucav');
      assert.equal(initial.same_selector,true);
      assert.equal(initial.lod,13);
      assert.equal(initial.yaw,200);
      assert.equal(initial.playback.damage,0);
      await page.screenshot({path:out+'/'+width+'x'+height+'-initial.png'});
      await click('a04_move');
      await wait(()=>window.__tarvokaA04Entry?.playback?.playing===true&&window.__tarvokaA04Entry.playback.progress>0.08,'actual move');
      await click('a04_move');
      const paused=await wait(()=>window.__tarvokaA04Entry?.playback?.paused===true,'actual pause');
      await page.waitForTimeout(350);
      const held=await receipt();
      assert.equal(held.playback.progress,paused.playback.progress);
      assert.deepEqual(held.pose,paused.pose);
      await click('a04_lod6');
      const reduced=await wait(()=>window.__tarvokaA04Entry?.lod===6,'real LOD switch');
      assert.notEqual(reduced.actor,paused.actor);
      assert.equal(reduced.playback.playback_id,paused.playback.playback_id);
      assert.equal(reduced.playback.progress,paused.playback.progress);
      assert.equal(reduced.playback.paused,true);
      assert.deepEqual(reduced.pose,paused.pose);
      await click('a04_move');
      await wait(()=>window.__tarvokaA04Entry?.playback?.playing===true,'resume');
      await wait(()=>{const p=window.__tarvokaA04Entry?.playback;return p&&!p.playing&&!p.paused&&p.completed_id===p.playback_id;},'completion');
      await click('a04_lod13');
      await wait(()=>window.__tarvokaA04Entry?.lod===13,'restore inspection LOD');
      await click('damage_3');
      const damaged=await wait(()=>{const r=window.__tarvokaA04Entry;return r?.playback?.damage===3&&r.smoke===5&&r.flame;},'native damage');
      await page.screenshot({path:out+'/'+width+'x'+height+'-damage.png'});
      await click('damage_4');
      await wait(()=>window.__tarvokaA04Entry?.playback?.damage===4,'wreck');
      await click('a04_attack');
      await page.waitForTimeout(250);
      assert.equal((await receipt()).playback.playing,false,'wreck cannot attack');
      await click('a04_wreck');
      await wait(()=>{const p=window.__tarvokaA04Entry?.playback;return p?.action==='wreck'&&p.playing&&p.progress>0.05;},'destruction replay');
      await click('a04_wreck');
      const fall=await wait(()=>window.__tarvokaA04Entry?.playback?.paused===true,'destruction pause');
      await click('a04_lod8');
      const fallLOD=await wait(()=>window.__tarvokaA04Entry?.lod===8,'destruction LOD');
      assert.equal(fallLOD.playback.playback_id,fall.playback.playback_id);
      assert.deepEqual(fallLOD.pose,fall.pose);
      await page.screenshot({path:out+'/'+width+'x'+height+'-fall.png'});
      await click('a04_wreck');
      await wait(()=>{const p=window.__tarvokaA04Entry?.playback;return p?.damage===4&&!p.playing&&!p.paused&&p.completed_id===p.playback_id;},'destruction settled');
      await click('a04_lod13');
      await wait(()=>window.__tarvokaA04Entry?.lod===13,'restore hero LOD');
      await click('damage_0');
      const restored=await wait(()=>{const r=window.__tarvokaA04Entry;return r?.playback?.damage===0&&!r.flame&&r.smoke===0;},'repair');
      await page.screenshot({path:out+'/'+width+'x'+height+'-restored.png'});
      assert.deepEqual(errors,[],'browser errors');
      results.push({width,height,revision,initial,paused,reduced,damaged,restored,errors});
    } catch(e) {
      await page.screenshot({path:out+'/'+width+'x'+height+'-failure.png'}).catch(()=>{});
      await writeFile(out+'/'+width+'x'+height+'-failure.json',JSON.stringify({error:String(e),errors,receipt:await receipt().catch(()=>null)},null,2));
      throw e;
    } finally { await page.close(); }
  }
  await writeFile(out+'/receipt.json',JSON.stringify({url:url.href,results},null,2));
  console.log('PASS A04 actual WebGL Studio desktop and portrait controls');
} finally { await browser.close(); }
