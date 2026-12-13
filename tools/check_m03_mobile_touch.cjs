'use strict';
// Black-box landscape mobile touch replay of an independently identified
// Godot export. The JS bridge is read-only; all input is actual touch.
// Run against a local HTTP server serving M03_ARCHIVE_ROOT. The caller
// must supply expected source and PCK hashes from trusted build receipts.
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const {chromium}=require(process.cwd()+'/node_modules/playwright-core');
const {PNG}=require(process.cwd()+'/node_modules/pngjs');
const sha=b=>crypto.createHash('sha256').update(b).digest('hex');
const need=(ok,msg)=>{if(!ok)throw Error('M03 touch: '+msg);};
const source=process.env.M03_EXPECTED_SOURCE||'';
const pck=process.env.M03_EXPECTED_BUNDLE||'';
const out=process.env.M03_TOUCH_OUT||'build/qa/m03-mobile-touch';
const root=process.env.M03_ARCHIVE_ROOT;
const base=new URL(process.env.M03_TOUCH_BASE||'http://127.0.0.1:8137/');
const versions=Object.freeze({'V1.29':5876,'V1.30':5876,'V1.31':5876,'V1.32':5876,'V1.33':5900,'V1.34':5900,'V1.35':5900,'V1.36':5900,'V1.37':5900,'V1.38':5900,'V1.39':5900});
const labels=['NAVEGAR','DETENER','ATACAR','HUNDIMIENTO','IMPACTO','EXPLOSIÓN','REPARAR','REINICIAR'];
const report={schema:1,source_commit:source,bundle_sha256:pck,viewport:[844,390],frames:{},events:[],errors:[]};
async function main(){
  need(root&&/^[a-f0-9]{40}$/.test(source)&&/^[a-f0-9]{64}$/.test(pck),'explicit expected package identity required');
  need(base.protocol==='http:'&&base.hostname==='127.0.0.1'&&!base.username&&!base.password&&!base.search&&!base.hash,'local replay server required');
  fs.mkdirSync(out,{recursive:true});
  need(fs.readdirSync(out).length===0,'output directory must be empty');
  const manifest=JSON.parse(fs.readFileSync(path.join(root,'studio-version.json')));
  need(manifest.source_commit===source&&Object.hasOwn(versions,manifest.m03)&&manifest.bundle_sha256===pck&&sha(fs.readFileSync(path.join(root,'index.pck')))===pck,'archive identity mismatch');
  need(manifest.m03_entry==='?unidad=m03'&&manifest.m03_status==='EN REVISION','invalid native model identity');
  const served=await fetch(new URL('studio-version.json',base));
  need(served.ok&&JSON.stringify(await served.json())===JSON.stringify(manifest),'served manifest does not match local package');
  const servedPck=await fetch(new URL('index.pck',base));
  need(servedPck.ok,'served PCK unavailable');
  const hash=crypto.createHash('sha256');
  for await(const chunk of servedPck.body)hash.update(chunk);
  need(hash.digest('hex')===pck,'served PCK does not match verified local package');
  report.revision=manifest.m03;
  const browser=await chromium.launch({headless:true,executablePath:'/usr/bin/google-chrome',args:['--no-sandbox','--disable-dev-shm-usage','--enable-webgl','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  let page;
  try{
    page=await browser.newPage({viewport:{width:844,height:390},deviceScaleFactor:1,hasTouch:true});
    await page.addInitScript(()=>{
      window.__m03TrustedTouch=[];
      for(const type of ['touchstart','touchmove','touchend','touchcancel'])
        window.addEventListener(type,e=>{
          const t=e.changedTouches[0];
          if(t)window.__m03TrustedTouch.push({type,trusted:e.isTrusted,x:t.clientX,y:t.clientY,target:e.target.tagName});
        },true);
    });
    page.on('pageerror',e=>report.errors.push(String(e)));
    page.on('console',m=>{if(/SCRIPT ERROR:|Parse Error:|Shader compilation failed|Shader error|Could not create render/.test(m.text()))report.errors.push(m.text());});
    const url=new URL(base);
    url.search=new URLSearchParams({unidad:'corvette',rev:source,dano:'0',m03_actions:'1'}).toString();
    await page.goto(url.href,{waitUntil:'domcontentloaded',timeout:60000});
    await page.waitForFunction(revision=>window.__tarvokaM03Actions?.stage===0&&window.__tarvokaM03Entry?.revision===revision,manifest.m03.slice(1),{timeout:180000});
    need(page.url()===url.href,'unexpected navigation');
    const info=await page.evaluate(()=>window.__tarvokaM03Entry);
    const state=()=>page.evaluate(()=>window.__tarvokaM03Actions);
    const initial=await state();
    need(info.viewport_width===530&&info.viewport_height===390&&info.triangles===versions[manifest.m03]&&info.same_viewport&&initial.ship_visible,'wrong actual mobile host');
    need(labels.every(k=>initial.buttons[k]?.height>=44)&&initial.buttons.NAVEGAR.visible&&!initial.buttons.REPARAR.visible,'initial mobile scroll contract');
    report.model_id=initial.model_id;report.viewport_id=initial.viewport_id;
    const rect={x:0,y:48,width:530,height:342};report.rect=rect;
    function crop(data){
      const src=PNG.sync.read(data);
      need(src.width===844&&src.height===390,'capture dimensions differ');
      const dst=new PNG({width:rect.width,height:rect.height});
      PNG.bitblt(src,dst,rect.x,rect.y,rect.width,rect.height,0,0);
      return dst;
    }
    function rgb(image){
      const b=Buffer.alloc(image.width*image.height*3);
      for(let i=0,j=0;i<image.data.length;i+=4,j+=3){
        need(image.data[i+3]===255,'nonopaque raster');
        b[j]=image.data[i];b[j+1]=image.data[i+1];b[j+2]=image.data[i+2];
      }
      return b;
    }
    function delta(a,b){
      let n=0;
      for(let i=0;i<a.data.length;i+=4)
        if(Math.max(Math.abs(a.data[i]-b.data[i]),Math.abs(a.data[i+1]-b.data[i+1]),Math.abs(a.data[i+2]-b.data[i+2]))>3)n++;
      return n;
    }
    await page.waitForTimeout(1000);
    const baseline=crop(await page.screenshot()),baseHash=sha(rgb(baseline));
    function store(name,image){
      const data=PNG.sync.write(image),file=name+'.png';
      fs.writeFileSync(path.join(out,file),data);
      report.frames[name]={file,png_sha256:sha(data),rgb_sha256:sha(rgb(image)),changed_pixels:delta(baseline,image)};
    }
    store('healthy',baseline);
    async function tap(label){
      const before=await state(),b=before.buttons[label];
      need(b?.visible&&b.height>=44&&b.x>0&&b.x<1&&b.y>0&&b.y<1,'button not visible '+label+' '+JSON.stringify(b));
      const box=await page.locator('canvas').first().boundingBox();
      const x=box.x+b.x*box.width,y=box.y+b.y*box.height;
      need(x>=530&&x<844&&y>=0&&y<390,'tap outside sidebar');
      const eventStart=await page.evaluate(()=>window.__m03TrustedTouch.length);
      await page.touchscreen.tap(x,y);
      await page.waitForFunction(({serial,label})=>window.__tarvokaM03Actions?.serial===serial+1&&window.__tarvokaM03Actions.button===label,{serial:before.serial,label},{timeout:10000});
      const after=await state(),events=await page.evaluate(i=>window.__m03TrustedTouch.slice(i),eventStart);
      need(after.model_id===initial.model_id&&after.viewport_id===initial.viewport_id,'touch replaced model/viewport');
      need(events.some(e=>e.type==='touchstart'&&e.trusted&&e.target==='CANVAS')&&events.some(e=>e.type==='touchend'&&e.trusted&&e.target==='CANVAS'),'trusted canvas touch absent');
      report.events.push({button:label,serial:after.serial,x,y,touch:events});
      return after.serial;
    }
    async function witness(label,key,name,min,hold){
      const client=await page.context().newCDPSession(page),packets=[];
      let active=false;
      const receive=e=>{
        client.send('Page.screencastFrameAck',{sessionId:e.sessionId}).catch(()=>{});
        if(active&&packets.length<80)packets.push(Buffer.from(e.data,'base64'));
      };
      client.on('Page.screencastFrame',receive);
      try{
        await client.send('Page.startScreencast',{format:'png',maxWidth:844,maxHeight:390,everyNthFrame:1});
        await page.waitForTimeout(350);
        active=true;
        const serial=await tap(label);
        await page.waitForFunction(({serial,key})=>window.__tarvokaM03Actions?.serial===serial&&window.__tarvokaM03Actions.seen[key]===true,{serial,key},{timeout:12000});
        await page.waitForTimeout(hold);
        active=false;
        report.events.at(-1).seen=key;
        let best=null,n=-1;
        for(const data of packets){
          const image=crop(data),d=delta(baseline,image);
          if(key==='sinking'&&d>=min){best=image;n=d;break;}
          if(d>n){best=image;n=d;}
        }
        need(best&&n>=min,'no rendered action pixels '+label+' '+n);
        store(name,best);
      }finally{
        active=false;
        await client.send('Page.stopScreencast').catch(()=>{});
        client.off('Page.screencastFrame',receive);
        await client.detach();
      }
    }
    async function restore(label,name){
      await tap(label);
      await page.waitForFunction(()=>window.__tarvokaM03Actions?.stage===0&&window.__tarvokaM03Actions.action==='idle'&&!window.__tarvokaM03Actions.playing&&!window.__tarvokaM03Actions.hit_visible&&window.__tarvokaM03Actions.ship_visible,null,{timeout:12000});
      await page.waitForTimeout(650);
      const image=crop(await page.screenshot());
      need(sha(rgb(image))===baseHash,'healthy world pixels not restored '+label);
      store(name,image);
    }
    // The first row is accessible before scrolling.
    await witness('NAVEGAR','wake','navigate',100,450);
    await restore('DETENER','stopped');
    // Use the actual scrollbar thumb from the pinned mobile layout.
    // The drag starts at its center, then moves toward its lower limit.
    const before=await state();
    const start=await page.evaluate(()=>window.__m03TrustedTouch.length);
    const client=await page.context().newCDPSession(page);
    try{
      const touch=(type,x,y)=>client.send('Input.dispatchTouchEvent',{type,touchPoints:type==='touchEnd'?[]:[{x,y,radiusX:3,radiusY:3,force:1,id:0}]});
      await touch('touchStart',840,135);
      for(let i=1;i<=16;i++){await touch('touchMove',840,135+i*7);await page.waitForTimeout(20);}
      await touch('touchEnd',840,247);
    }finally{await client.detach();}
    await page.waitForTimeout(650);
    const after=await state(),scrollEvents=await page.evaluate(i=>window.__m03TrustedTouch.slice(i),start);
    need(after.buttons.REPARAR.visible&&after.buttons.REPARAR.y<before.buttons.REPARAR.y-.10,'actual sidebar did not scroll');
    need(labels.every(k=>after.buttons[k]?.visible),'scrolled action inventory clipped');
    need(scrollEvents.some(e=>e.type==='touchmove'&&e.trusted&&e.target==='CANVAS'),'no trusted drag');
    report.scroll={before:before.buttons,after:after.buttons,touch:scrollEvents};
    const scrolled=crop(await page.screenshot());
    need(sha(rgb(scrolled))===baseHash,'sidebar scroll moved world');
    store('scrolled',scrolled);
    await witness('ATACAR','flash','attack',30,1000);
    await restore('DETENER','attack-restored');
    await witness('IMPACTO','bullet','bullet',20,800);
    await restore('DETENER','bullet-restored');
    await witness('EXPLOSIÓN','wave','explosive',50,1000);
    need(report.frames.bullet.rgb_sha256!==report.frames.explosive.rgb_sha256,'impact modes identical');
    await restore('DETENER','explosive-restored');
    await witness('HUNDIMIENTO','sinking','sinking',100,250);
    await page.waitForFunction(()=>window.__tarvokaM03Actions?.seen.sunk===true&&!window.__tarvokaM03Actions.ship_visible,null,{timeout:15000});
    await page.waitForTimeout(400);
    store('sunk',crop(await page.screenshot()));
    need(report.frames.sunk.changed_pixels>10000&&report.frames.sunk.rgb_sha256!==report.frames.sinking.rgb_sha256,'no distinct final sinking');
    await restore('REPARAR','repaired');
    await restore('REINICIAR','reset');
    need(!report.errors.length,report.errors.join('\n'));
    const final=await fetch(new URL('studio-version.json',base));
    need(final.ok&&JSON.stringify(await final.json())===JSON.stringify(manifest),'manifest changed during replay');
    report.passed=true;
    console.log('PASS M03 actual mobile touch: eight buttons, trusted sidebar drag, distinct impacts and six exact restorations');
  }finally{
    if(page)try{report.all_touch=await page.evaluate(()=>window.__m03TrustedTouch);}catch(_){}
    fs.writeFileSync(path.join(out,'report.json'),JSON.stringify(report,null,2));
    await browser.close();
  }
}
main().catch(e=>{console.error(e);process.exitCode=1;});
