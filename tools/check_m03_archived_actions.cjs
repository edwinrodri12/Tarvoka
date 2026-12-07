'use strict';
// Archive-only desktop replay. Fixed button coordinates measured from the
// exact V1.23 public capture, never used as a contract for other releases.
const fs=require('node:fs');
const path=require('node:path');
const crypto=require('node:crypto');
const {chromium}=require(process.cwd()+'/node_modules/playwright-core');
const {PNG}=require(process.cwd()+'/node_modules/pngjs');
const sha=x=>crypto.createHash('sha256').update(x).digest('hex');
const need=(condition,message)=>{if(!condition)throw Error(message);};
const rev='58efe42aa48efbb61318724477428ea470311f73';
const pack='f577d6ab34daaae081db48bcb1fb77985ed033510d9375a82fc5741dcab9c3c2';
const button={navigate:[1049,346],stop:[1204,346],attack:[1049,396],sink:[1204,396],
  bullet:[1049,446],explosive:[1204,446],repair:[1049,496],reset:[1204,496]};
const out=process.env.M03_ACTION_OUT||'build/qa/m03-web-actions';
function cropWorld(png){
  need(png.width===1280&&png.height===720,'unexpected archive replay size');
  const dst=Buffer.alloc(966*(720-48)*3);
  for(let y=48,j=0;y<720;y++)for(let x=0;x<966;x++){
    const i=(y*1280+x)*4;
    need(png.data[i+3]===255,'world framebuffer not opaque');
    dst[j++]=png.data[i];dst[j++]=png.data[i+1];dst[j++]=png.data[i+2];
  }
  return dst;
}
function delta(a,b){
  need(a.length===b.length,'incompatible world captures');
  let count=0;
  for(let i=0;i<a.length;i+=3)
    if(Math.max(Math.abs(a[i]-b[i]),Math.abs(a[i+1]-b[i+1]),Math.abs(a[i+2]-b[i+2]))>3)count++;
  return count;
}
async function main(){
  fs.mkdirSync(out,{recursive:true});
  const root=process.env.M03_ARCHIVE_ROOT;
  need(root,'archive root missing');
  const manifest=JSON.parse(fs.readFileSync(path.join(root,'studio-version.json')));
  need(manifest.source_commit===rev&&manifest.m03==='V1.23'&&manifest.bundle_sha256===pack&&
    sha(fs.readFileSync(path.join(root,'index.pck')))===pack,'archive bundle identity mismatch');
  const browser=await chromium.launch({headless:true,executablePath:'/usr/bin/google-chrome',
    args:['--no-sandbox','--disable-dev-shm-usage','--enable-webgl','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  const errors=[],report={revision:'1.23',source_commit:rev,bundle_sha256:pack,frames:[],actions:{},errors};
  try{
    const page=await browser.newPage({viewport:{width:1280,height:720},deviceScaleFactor:1});
    page.on('pageerror',e=>errors.push(String(e)));
    page.on('console',m=>{if(/SCRIPT ERROR:|Parse Error:|Shader compilation failed|Shader error|Could not create render/.test(m.text()))errors.push(m.text());});
    await page.goto('http://127.0.0.1:8137/?unidad=m03&rev='+rev+'&dano=0',{waitUntil:'domcontentloaded',timeout:60000});
    await page.waitForFunction(()=>window.__tarvokaM03Entry?.stage===0,null,{timeout:180000});
    const info=await page.evaluate(()=>window.__tarvokaM03Entry);
    need(info.revision==='1.23'&&info.viewport_width===966&&info.viewport_height===720&&info.triangles===5852&&info.same_viewport,'exact archive model/layout mismatch');
    const selector=await page.evaluate(()=>window.__tarvokaM03Selector);
    need(selector?.model_id&&selector?.viewport_id,'model lifecycle bridge missing');
    const click=async name=>page.mouse.click(...button[name]);
    let count=0;
    function saveFrame(label,data){
      const file=String(count++).padStart(3,'0')+'-'+label+'.png';
      fs.writeFileSync(path.join(out,file),data);
      const pixels=cropWorld(PNG.sync.read(data));
      const record={label,file,png_sha256:sha(data),world_rgb_sha256:sha(pixels)};
      report.frames.push(record);
      return {pixels,record};
    }
    async function frame(label){
      return saveFrame(label,await page.screenshot({timeout:30000}));
    }
    // Screenshots are serial and can arrive after a 175ms impact has
    // expired. Stream compositor frames without requesting a fresh render
    // or interfering with the real input/animation clock.
    async function streamedImpact(name,threshold){
      const session=await page.context().newCDPSession(page);
      const packets=[];
      let accepting=false;
      const receive=event=>{
        session.send('Page.screencastFrameAck',{sessionId:event.sessionId}).catch(()=>{});
        if(accepting&&packets.length<60)packets.push(Buffer.from(event.data,'base64'));
      };
      session.on('Page.screencastFrame',receive);
      const evidence=[];
      try{
        await session.send('Page.startScreencast',{format:'png',maxWidth:1280,maxHeight:720,everyNthFrame:1});
        await page.waitForTimeout(400);
        for(let a=0;a<3;a++){
          packets.length=0;
          accepting=true;
          await click(name);
          await page.waitForTimeout(1600);
          accepting=false;
          const copies=packets.splice(0);
          let witness=null;
          for(let i=0;i<copies.length;i++){
            const f=saveFrame(name+'-stream-'+a+'-'+i,copies[i]);
            const changed=delta(f.pixels,clean.pixels);
            evidence.push({file:f.record.file,changed_pixels:changed,world_rgb_sha256:f.record.world_rgb_sha256});
            if(changed>=threshold&&witness===null)witness=f;
          }
          report.actions[name]={passed:witness!==null,evidence,method:'CDP compositor PNG stream'};
          if(witness)return witness;
          await click('stop');await settled(name+'-stream-retry-idle');
        }
        throw Error('no streamed world-frame witness for actual button '+name);
      }finally{
        accepting=false;
        await session.send('Page.stopScreencast').catch(()=>{});
        session.off('Page.screencastFrame',receive);
        await session.detach();
      }
    }
    await page.waitForTimeout(700);
    const clean=await frame('healthy');
    const settled=async(label,delay=500)=>{
      await page.waitForTimeout(delay);
      const f=await frame(label);
      need(f.record.world_rgb_sha256===clean.record.world_rgb_sha256,'healthy frame did not restore after '+label);
      return f;
    };
    await settled('healthy-repeat',300);
    async function transient(name,threshold,attempts=3){
      const evidence=[];
      for(let a=0;a<attempts;a++){
        await click(name);
        for(let i=0;i<5;i++){
          const f=await frame(name+'-'+a+'-'+i);
          const changed=delta(f.pixels,clean.pixels);
          evidence.push({file:f.record.file,changed_pixels:changed,world_rgb_sha256:f.record.world_rgb_sha256});
          if(changed>=threshold){
            report.actions[name]={passed:true,evidence};
            return f;
          }
        }
        await click('stop');await settled(name+'-retry-idle');
      }
      report.actions[name]={passed:false,evidence};
      throw Error('no world-frame witness for actual button '+name);
    }
    await transient('navigate',100);
    await click('stop');await settled('stopped');
    await transient('attack',30);
    await click('stop');await settled('attack-idle');
    const bullet=await streamedImpact('bullet',20);
    await click('stop');await settled('bullet-idle');
    const explosive=await streamedImpact('explosive',50);
    need(bullet.record.world_rgb_sha256!==explosive.record.world_rgb_sha256,'bullet and explosive evidence identical');
    await click('stop');await settled('explosive-idle');
    await click('sink');
    const sinking=[];
    for(let i=0;i<5;i++){
      await page.waitForTimeout(300);
      const f=await frame('sinking-'+i);
      sinking.push({file:f.record.file,changed_pixels:delta(f.pixels,clean.pixels),world_rgb_sha256:f.record.world_rgb_sha256});
    }
    await page.waitForTimeout(4000);
    const sunk=await frame('sunk');
    await page.waitForTimeout(400);
    const sunkAgain=await frame('sunk-repeat');
    need(delta(sunk.pixels,clean.pixels)>10000&&sunk.record.world_rgb_sha256===sunkAgain.record.world_rgb_sha256,'sinking did not reach stable distinct world frame');
    need(sinking.some(f=>f.changed_pixels>100&&f.world_rgb_sha256!==sunk.record.world_rgb_sha256),'no intermediate sinking frame');
    report.actions.sink={passed:true,evidence:sinking,final:sunk.record};
    await click('repair');const repaired=await settled('repaired',600);
    report.actions.repair={passed:true,exact_healthy_rgb:repaired.record.world_rgb_sha256};
    await click('reset');await settled('reset');
    const final=await page.evaluate(()=>window.__tarvokaM03Selector);
    need(final?.viewport_id===selector.viewport_id&&final?.model_id===selector.model_id,'animation control replaced unified model or viewport');
    need(!errors.length,errors.join('\n'));
    console.log('PASS M03 archived actual WebGL buttons: navigate, stop, attack, bullet, explosive, sink, repair and reset');
  }finally{
    fs.writeFileSync(path.join(out,'report.json'),JSON.stringify(report,null,2));
    await browser.close();
  }
}
main().catch(e=>{console.error(e);process.exitCode=1;});
