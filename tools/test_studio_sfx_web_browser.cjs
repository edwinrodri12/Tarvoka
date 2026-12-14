'use strict';
// Real browser instrumentation regression only: the oscillator is deliberately
// synthetic and these results are NOT evidence of TARVOKA game audio.
const {test}=require('node:test');
const assert=require('node:assert/strict');
const {chromium}=require('playwright-core');
const {installStudioAudioProbe,requireSignal,requireQuiet}=require('./studio_sfx_web_probe.cjs');
test('Chromium destination observation, disconnect, suspension and overflow',async t=>{
  const browser=await chromium.launch({headless:true,executablePath:process.env.CHROME_PATH||'/usr/bin/google-chrome',args:['--no-sandbox','--autoplay-policy=no-user-gesture-required']});
  try{
    const page=await browser.newPage();
    await page.addInitScript(installStudioAudioProbe);
    await page.goto('about:blank');
    await page.evaluate(async()=>{
      window.ctx=new AudioContext();await ctx.resume();
      window.osc=ctx.createOscillator();window.gain=ctx.createGain();
      gain.gain.value=.1;osc.connect(gain);gain.connect(ctx.destination);osc.start();
    });
    async function observe(){
      await page.evaluate(()=>window.__tarvokaAudioProbe.begin());
      await page.waitForTimeout(360);
      return page.evaluate(()=>window.__tarvokaAudioProbe.report());
    }
    await t.test('connected signal',async()=>requireSignal(await observe()));
    await t.test('connected silence',async()=>{
      await page.evaluate(()=>{gain.gain.value=0;});await page.waitForTimeout(100);
      requireQuiet(await observe(),{requireActive:true});
    });
    await t.test('destination disconnect is not observed silence',async()=>{
      await page.evaluate(()=>gain.disconnect(ctx.destination));
      const r=await observe();assert.throws(()=>requireQuiet(r,{requireActive:true}),/active destination/);
    });
    await t.test('reconnection restores observed signal',async()=>{
      await page.evaluate(()=>{gain.connect(ctx.destination);gain.gain.value=.1;});requireSignal(await observe());
    });
    await t.test('suspended context is not observed silence',async()=>{
      await page.evaluate(()=>ctx.suspend());const r=await observe();
      assert.throws(()=>requireQuiet(r,{requireActive:true}),/active destination/);
    });
    await t.test('broad disconnect is not observed silence',async()=>{
      await page.evaluate(async()=>{await ctx.resume();gain.disconnect();});const r=await observe();
      assert.throws(()=>requireQuiet(r,{requireActive:true}),/active destination/);
    });
    await t.test('tap overflow is sticky across begin and disconnection',async()=>{
      await page.evaluate(()=>{
        const many=Array.from({length:65},()=>ctx.createGain());
        many.forEach(n=>n.connect(ctx.destination));many.forEach(n=>n.disconnect());
        gain.connect(ctx.destination);gain.gain.value=0;
      });
      const r=await observe();assert.throws(()=>requireQuiet(r,{requireActive:true}),/bounded budget/);
    });
  }finally{await browser.close();}
});
