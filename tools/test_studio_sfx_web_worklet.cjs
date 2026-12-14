'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const vm=require('node:vm');
const {meterSource,installStudioWorkletProbe}=require('./studio_sfx_web_worklet.cjs');
const {requireSignal,requireQuiet}=require('./studio_sfx_web_probe.cjs');
function meter(){
  let Processor,last;const scope={currentFrame:0,AudioWorkletProcessor:class{constructor(){this.port={postMessage:m=>last=m};}},registerProcessor:(name,ctor)=>{assert.equal(name,'tarvoka-destination-meter-v1');Processor=ctor;}};
  vm.createContext(scope);vm.runInContext(meterSource(),scope);const node=new Processor();
  return {feed:(n,input)=>{for(let i=0;i<n;i++){node.process(input);scope.currentFrame+=128;}},snapshot:(start,end)=>{node.port.onmessage({data:{id:42,start,end}});return JSON.parse(JSON.stringify(last));}};
}
test('audio-thread samples preserve a short pulse even when report is delayed',()=>{
  const m=meter(),zero=[[new Float32Array(128)]],pulse=[[new Float32Array(128).fill(.25)]];
  m.feed(8,zero);m.feed(8,pulse);m.feed(80,zero);
  const r=m.snapshot(0,96*128);assert.equal(r.rows.length,12);assert.equal(r.rows[1].peak,.25);assert.equal(r.rows[1].rms,.25);assert.equal(r.rows[1].runningTaps,1);assert.equal(r.rows[2].peak,0);
});
test('stereo channel energy is preserved and only complete windows included',()=>{
  const m=meter();m.feed(16,[[new Float32Array(128),new Float32Array(128).fill(.5)]]);
  const r=m.snapshot(1,2048);assert.equal(r.rows.length,1);assert.equal(r.rows[0].peak,.5);assert(Math.abs(r.rows[0].rms-Math.sqrt(.125))<1e-10);
});
test('disconnected input is distinguishable from observed zero PCM',()=>{
  const m=meter();m.feed(8,[[]]);m.feed(8,[[new Float32Array(128)]]);
  const r=m.snapshot(0,2048);assert.equal(r.rows[0].runningTaps,0);assert.equal(r.rows[1].runningTaps,1);assert.equal(r.rows[1].peak,0);
});
test('stale sample windows cannot be certified after bounded history overflow',()=>{
  const m=meter();m.feed(6001*8,[[]]);const r=m.snapshot(0,6001*1024);assert.equal(r.overflow,true);assert.equal(r.rows.length,6000);assert.equal(m.snapshot(1024,6001*1024).overflow,false);
});
if(process.env.TARVOKA_TEST_WORKLET_BROWSER==='1')test('real secure Chromium audio worklet survives renderer-thread starvation',async()=>{
  const http=require('node:http'),{chromium}=require(process.cwd()+'/node_modules/playwright-core');
  const server=http.createServer((req,res)=>{res.writeHead(200,{'Content-Type':'text/html'});res.end('<html><body>QA fixture only</body></html>');});
  await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));let browser;
  try{
    browser=await chromium.launch({headless:true,executablePath:process.env.CHROME_PATH||'/usr/bin/google-chrome',args:['--no-sandbox','--autoplay-policy=no-user-gesture-required']});
    const p=await browser.newPage();await p.addInitScript(installStudioWorkletProbe,meterSource());await p.goto('http://127.0.0.1:'+server.address().port+'/');
    await p.evaluate(async()=>{window.ctx=new AudioContext();await ctx.resume();window.osc=ctx.createOscillator();window.gain=ctx.createGain();gain.gain.value=0;osc.connect(gain);gain.connect(ctx.destination);osc.start();await window.__tarvokaAudioProbe.begin();});
    await p.waitForTimeout(400);const quiet=await p.evaluate(()=>window.__tarvokaAudioProbe.report());assert.equal(quiet.mode,'worklet');requireQuiet(quiet,{requireActive:true});
    await p.evaluate(async()=>{await window.__tarvokaAudioProbe.begin();const now=ctx.currentTime;gain.gain.setValueAtTime(.1,now+.04);gain.gain.setValueAtTime(0,now+.22);const until=performance.now()+650;while(performance.now()<until){};});
    const signal=await p.evaluate(()=>window.__tarvokaAudioProbe.report());assert.equal(signal.mode,'worklet');requireSignal(signal);
    await p.evaluate(async()=>{await window.__tarvokaAudioProbe.begin();gain.disconnect(ctx.destination);});await p.waitForTimeout(300);
    const lost=await p.evaluate(()=>window.__tarvokaAudioProbe.report());assert.throws(()=>requireQuiet(lost,{requireActive:true}));
  }finally{if(browser)await browser.close();await new Promise(resolve=>server.close(resolve));}
});
