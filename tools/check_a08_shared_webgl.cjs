const {chromium}=require(process.cwd()+'/node_modules/playwright-core');
const fs=require('node:fs');
const crypto=require('node:crypto');
(async()=>{
  const base=process.env.A08_STUDIO_BASE||'http://127.0.0.1:8129/';
  const out=process.env.A08_EVIDENCE_DIR||'build/qa/a08-browser';
  fs.mkdirSync(out,{recursive:true});
  const manifest=JSON.parse(fs.readFileSync(process.env.A08_MANIFEST||'build/web/studio-version.json','utf8'));
  if(!/^V[0-9.]+ EN REVISION$/.test(manifest.a08||''))throw Error('Missing A08 manifest');
  if(!/^[0-9a-f]{64}$/.test(manifest.a08_source_sha256||''))throw Error('Missing model digest');
  if(process.env.EXPECTED_A08&&manifest.a08!==process.env.EXPECTED_A08)throw Error('Wrong A08 revision');
  if(process.env.EXPECTED_A08_SOURCE&&manifest.a08_source_sha256!==process.env.EXPECTED_A08_SOURCE)throw Error('Wrong A08 model digest');
  const finish=manifest.a08_finish_source_sha256;
  if(finish!==undefined&&!/^[0-9a-f]{64}$/.test(finish))throw Error('Invalid A08 finish digest');
  if(process.env.EXPECTED_A08_FINISH&&finish!==process.env.EXPECTED_A08_FINISH)throw Error('Wrong A08 finish digest');
  const exhaust=manifest.a08_exhaust_source_sha256;
  if(exhaust!==undefined&&(!/^[0-9a-f]{64}$/.test(exhaust)||finish===undefined))throw Error('Invalid A08 exhaust dependency digest');
  if(process.env.EXPECTED_A08_EXHAUST!==undefined&&(exhaust||'')!==process.env.EXPECTED_A08_EXHAUST)throw Error('Wrong A08 exhaust dependency digest');
  const neutralSource=manifest.a08_neutral_source_sha256;
  if(neutralSource!==undefined&&(!/^[0-9a-f]{64}$/.test(neutralSource)||!exhaust))throw Error('Invalid A08 neutral dependency digest');
  if(process.env.EXPECTED_A08_NEUTRAL!==undefined&&(neutralSource||'')!==process.env.EXPECTED_A08_NEUTRAL)throw Error('Wrong A08 neutral dependency digest');
  const revision=manifest.a08.split(' ')[0].slice(1);
  const manifestUrl=new URL('studio-version.json',base);
  manifestUrl.searchParams.set('rev',manifest.source_commit);
  const res=await fetch(manifestUrl,{headers:{'Cache-Control':'no-cache'}});
  if(!res.ok)throw Error('Manifest HTTP '+res.status);
  const served=await res.json();
  for(const key of ['source_commit','bundle_sha256','a08','a08_source_sha256','a08_finish_source_sha256','a08_exhaust_source_sha256'])
    if(served[key]!==manifest[key])throw Error('Wrong served '+key);
  const optional=manifest.a08_optional_review;
  if(optional!==undefined&&optional!=='structural-v1')throw Error('Unknown optional A08 review');
  if(served.a08_optional_review!==optional)throw Error('Wrong served optional A08 review');
  const cockpit=manifest.a08_cockpit_review;
  if(cockpit!==undefined&&(cockpit!=='conformal-v1'||optional!=='structural-v1'))throw Error('Unknown or unsupported A08 cockpit review');
  if(served.a08_cockpit_review!==cockpit)throw Error('Wrong served A08 cockpit review');
  const exhaustReview=manifest.a08_exhaust_review;
  if(process.env.EXPECTED_A08_EXHAUST_REVIEW!==undefined&&(exhaustReview||'')!==process.env.EXPECTED_A08_EXHAUST_REVIEW)throw Error('Missing or unexpected required A08 exhaust capability');
  if(exhaustReview!==undefined&&(exhaustReview!=='conformal-v1'||cockpit!=='conformal-v1'||!exhaust))throw Error('Unknown or unsupported A08 exhaust review');
  if(served.a08_exhaust_review!==exhaustReview)throw Error('Wrong served exhaust review');
  const macroCap=manifest.a08_engine_macro;
  if(process.env.EXPECTED_A08_ENGINE_MACRO!==undefined&&(macroCap||'')!==process.env.EXPECTED_A08_ENGINE_MACRO)throw Error('Missing or unexpected required A08 engine macro capability');
  if(macroCap!==undefined&&(macroCap!=='rear-pair-v1'||exhaustReview!=='conformal-v1'))throw Error('Unknown A08 macro capability');
  if(served.a08_engine_macro!==macroCap)throw Error('Wrong served A08 macro capability');
  if(served.a08_neutral_source_sha256!==neutralSource)throw Error('Wrong served A08 neutral dependency digest');
  const neutralCap=manifest.a08_neutral_review;
  if(process.env.EXPECTED_A08_NEUTRAL_REVIEW!==undefined&&(neutralCap||'')!==process.env.EXPECTED_A08_NEUTRAL_REVIEW)throw Error('Missing or unexpected required A08 neutral capability');
  if(neutralCap!==undefined&&(neutralCap!=='neutral-v1'||exhaustReview!=='conformal-v1'||!neutralSource))throw Error('Unknown A08 neutral capability');
  if(served.a08_neutral_review!==neutralCap)throw Error('Wrong served A08 neutral capability');
  const browser=await chromium.launch({headless:true,executablePath:'/usr/bin/google-chrome',args:['--no-sandbox','--disable-dev-shm-usage','--enable-webgl','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  const reports=[],optionalReports=[],cockpitReports=[],exhaustReports=[],neutralReports=[];
  try{
    for(const [alias,width,height] of [['a08',1280,720],['bombardero',844,390]]){
      const page=await browser.newPage({viewport:{width,height},deviceScaleFactor:1});
      const errors=[],packageRequests=[];
      if(process.env.A08_VERIFY_LOADED_PCK==='1'){
        if(!/^[0-9a-f]{64}$/.test(manifest.bundle_sha256||''))throw Error('Invalid PCK digest');
        await page.route('**/index.pck*',async route=>{
          try{
            const u=new URL(route.request().url());
            if(u.origin!==new URL(base).origin||u.pathname!==new URL('index.pck',base).pathname)throw Error('Unexpected PCK URL');
            const response=await route.fetch();
            const body=await response.body();
            const sha256=crypto.createHash('sha256').update(body).digest('hex');
            if(response.status()!==200||sha256!==manifest.bundle_sha256)throw Error('Loaded native package digest mismatch');
            packageRequests.push({url:u.href,status:response.status(),bytes:body.length,sha256});
            await route.fulfill({response,body});
          }catch(error){
            errors.push(String(error));
            await route.abort();
          }
        });
      }
      page.on('pageerror',e=>errors.push(String(e)));
      page.on('console',m=>{if(/SCRIPT ERROR:|Parse Error:|Could not create render/.test(m.text()))errors.push(m.text());});
      const url=new URL(base);
      url.searchParams.set('unidad',alias);
      url.searchParams.set('rev',manifest.source_commit);
      await page.goto(url.href,{waitUntil:'domcontentloaded',timeout:60000});
      await page.waitForFunction(()=>window.__tarvokaA08Entry?.role==='bomber',null,{timeout:180000});
      const info=await page.evaluate(()=>window.__tarvokaA08Entry);
      if(info.revision!==revision||!info.same_selector||info.lod!==13||info.stage!==0||info.factions!==8||info.damage_states!==5||info.visible_meshes<20||info.triangles<500||info.transparent!==0||info.width_ratio>0.84||info.height_ratio>0.80)throw Error(JSON.stringify(info));
      if(optional&&(info.review!==undefined||info.visible_meshes!==83||info.triangles!==3656))throw Error('Standard A08 entry changed: '+JSON.stringify(info));
      for(const a of ['a08_move','a08_attack','a08_impact','a08_lod6','a08_lod8','a08_lod13','damage_4','stop'])if(!info.actions.includes(a))throw Error('Missing '+a);
      const menu=page.locator('#tarvoka-a02-compact-nav');
      await menu.locator('summary').click();
      // Catalog navigation and the optional standard-finish link may share an href.
      // Check the original shared catalog specifically, not all descendant anchors.
      const catalogA08=menu.locator('nav[aria-label="Navegacion TARVOKA Estudio 3D"] a[href="?unidad=a08"]');
      if(await catalogA08.count()!==1||!(await catalogA08.isVisible()))throw Error('Missing or duplicate shared A08 catalog link');
      const reviewMenu=menu.locator('#tarvoka-a08-review-menu');
      if(await reviewMenu.count()){
        if(!(await reviewMenu.isVisible()))throw Error('Hidden A08 finish navigation');
        const standardLink=reviewMenu.locator('a[data-a08-mode=""]');
        if(await standardLink.count()!==1||!(await standardLink.isVisible()))throw Error('Missing or duplicate standard finish link');
        const target=new URL(await standardLink.getAttribute('href'),page.url());
        if(target.searchParams.get('unidad')!==alias||target.searchParams.has('arte'))throw Error('Standard finish link lost alias or retains an experimental mode');
        if(await standardLink.getAttribute('aria-current')!=='page')throw Error('Wrong initial A08 finish selection');
      }
      if(await reviewMenu.locator('a[data-a08-view="motores"]').count()!==(macroCap?1:0))throw Error('A08 macro link differs from manifest capability');
      if(await reviewMenu.locator('a[data-a08-mode="revision-paneles"]').count()!==(neutralCap?1:0))throw Error('A08 panel link differs from manifest capability');
      await menu.locator('summary').click();
      await page.waitForTimeout(1000);
      const canvas=page.locator('canvas').first();
      if(!(await canvas.isVisible()))throw Error('Missing actual Godot canvas');
      const shot=await page.screenshot({path:out+'/a08-'+alias+'.png'});
      const {PNG}=require(process.cwd()+'/node_modules/pngjs');
      const png=PNG.sync.read(shot);
      if(png.width!==width||png.height!==height)throw Error('Wrong screenshot dimensions');
      if(errors.length)throw Error(errors.join('\n'));
      reports.push({alias,width,height,url:page.url(),info,errors});
      if(optional){
        // Navigate within the same real Studio, not a parallel viewer.
        url.searchParams.set('arte','revision-estructural');
        await page.goto(url.href,{waitUntil:'domcontentloaded',timeout:60000});
        await page.waitForFunction(()=>window.__tarvokaA08Entry?.review_active===true,null,{timeout:180000});
        const review=await page.evaluate(()=>window.__tarvokaA08Entry);
        if(review.role!=='bomber'||review.revision!==revision||review.review!=='structural'||!review.review_active||review.review_extra_triangles!==476||!review.same_selector||review.lod!==13||review.stage!==0||review.factions!==8||review.damage_states!==5||review.visible_meshes!==100||review.triangles!==4132||review.transparent!==0||!(review.width_ratio>0&&review.width_ratio<=0.84)||!(review.height_ratio>0&&review.height_ratio<=0.80))throw Error('Wrong optional A08 runtime '+JSON.stringify(review));
        if(JSON.stringify(review.actions)!==JSON.stringify(info.actions))throw Error('Optional mode changed native controls');
        await page.waitForTimeout(1000);
        if(!(await page.locator('canvas').first().isVisible()))throw Error('Missing optional native canvas');
        const reviewShot=await page.screenshot({path:out+'/a08-review-'+alias+'.png'});
        const reviewPng=PNG.sync.read(reviewShot);
        if(reviewPng.width!==width||reviewPng.height!==height)throw Error('Wrong optional screenshot dimensions');
        let changed=0;
        for(let i=0;i<png.data.length;i+=4){
          if(reviewPng.data[i+3]!==255||png.data[i+3]!==255)throw Error('Nonopaque browser framebuffer');
          if(Math.max(...[0,1,2].map(c=>Math.abs(reviewPng.data[i+c]-png.data[i+c])))>18)changed++;
        }
        if(changed<100)throw Error('Optional review not visibly different');
        optionalReports.push({alias,width,height,url:page.url(),info:review,changed,errors:[...errors]});
        if(cockpit){
          url.searchParams.set('arte','revision-cabina');
          await page.goto(url.href,{waitUntil:'domcontentloaded',timeout:60000});
          await page.waitForFunction(()=>window.__tarvokaA08Entry?.review==='cockpit'&&window.__tarvokaA08Entry.review_active===true,null,{timeout:180000});
          const third=await page.evaluate(()=>window.__tarvokaA08Entry);
          if(third.role!=='bomber'||third.revision!==revision||third.review!=='cockpit'||!third.review_active||third.review_extra_triangles!==916||!third.same_selector||third.lod!==13||third.stage!==0||third.factions!==8||third.damage_states!==5||third.visible_meshes!==106||third.triangles!==4572||third.transparent!==0||!(third.width_ratio>0&&third.width_ratio<=0.84)||!(third.height_ratio>0&&third.height_ratio<=0.80))throw Error('Wrong cockpit A08 runtime '+JSON.stringify(third));
          if(JSON.stringify(third.actions)!==JSON.stringify(info.actions))throw Error('Cockpit mode changed native controls');
          await page.waitForTimeout(1000);
          if(!(await page.locator('canvas').first().isVisible()))throw Error('Missing cockpit native canvas');
          const cockpitShot=await page.screenshot({path:out+'/a08-cockpit-'+alias+'.png'});
          const cockpitPng=PNG.sync.read(cockpitShot);
          if(cockpitPng.width!==width||cockpitPng.height!==height)throw Error('Wrong cockpit screenshot dimensions');
          let difference=0;
          for(let i=0;i<reviewPng.data.length;i+=4){
            if(cockpitPng.data[i+3]!==255)throw Error('Nonopaque cockpit framebuffer');
            if(Math.max(...[0,1,2].map(c=>Math.abs(cockpitPng.data[i+c]-reviewPng.data[i+c])))>18)difference++;
          }
          if(difference<100)throw Error('Cockpit mode not visibly different from structural review');
          cockpitReports.push({alias,width,height,url:page.url(),info:third,changed:difference,errors:[...errors]});
          if(exhaustReview){
            url.searchParams.set('arte','revision-motores');
            await page.goto(url.href,{waitUntil:'domcontentloaded',timeout:60000});
            await page.waitForFunction(()=>window.__tarvokaA08Entry?.review==='exhaust'&&window.__tarvokaA08Entry.review_active===true,null,{timeout:180000});
            const fourth=await page.evaluate(()=>window.__tarvokaA08Entry);
            if(fourth.role!=='bomber'||fourth.revision!==revision||fourth.review!=='exhaust'||!fourth.review_active||fourth.review_extra_triangles!==1164||!fourth.same_selector||fourth.lod!==13||fourth.stage!==0||fourth.factions!==8||fourth.damage_states!==5||fourth.visible_meshes!==110||fourth.triangles!==4820||fourth.transparent!==0||!(fourth.width_ratio>0&&fourth.width_ratio<=0.84)||!(fourth.height_ratio>0&&fourth.height_ratio<=0.80))throw Error('Wrong exhaust A08 runtime '+JSON.stringify(fourth));
            if(JSON.stringify(fourth.actions)!==JSON.stringify(info.actions))throw Error('Exhaust mode changed native controls');
            await page.waitForTimeout(1000);
            if(!(await page.locator('canvas').first().isVisible()))throw Error('Missing exhaust native canvas');
            const fourthShot=await page.screenshot({path:out+'/a08-exhaust-'+alias+'.png'});
            const fourthPng=PNG.sync.read(fourthShot);
            if(fourthPng.width!==width||fourthPng.height!==height)throw Error('Wrong exhaust screenshot dimensions');
            for(let i=0;i<fourthPng.data.length;i+=4)if(fourthPng.data[i+3]!==255)throw Error('Nonopaque exhaust framebuffer');
            exhaustReports.push({alias,width,height,url:page.url(),info:fourth,errors:[...errors]});
            if(macroCap){
              await menu.locator('summary').click();
              const macroLink=reviewMenu.locator('a[data-a08-view="motores"]');
              const macroTarget=new URL(await macroLink.getAttribute('href'),page.url());
              if(macroTarget.searchParams.get('unidad')!==alias||macroTarget.searchParams.get('arte')!=='revision-motores'||macroTarget.searchParams.get('vista')!=='motores')throw Error('Wrong macro menu destination');
              await Promise.all([page.waitForURL(u=>u.searchParams.get('vista')==='motores'),macroLink.click()]);
              await page.waitForFunction(()=>window.__tarvokaA08Entry?.focus==='engines',null,{timeout:180000});
              const macro=await page.evaluate(()=>window.__tarvokaA08Entry);
              for(const field of ['role','revision','review','review_active','review_extra_triangles','same_selector','lod','stage','factions','damage_states','visible_meshes','triangles','transparent'])
                if(macro[field]!==fourth[field])throw Error('Macro altered exhaust geometry/state: '+field);
              if(!Number.isFinite(macro.center_x_ratio)||!Number.isFinite(macro.center_y_ratio)||Math.abs(macro.center_x_ratio)>=.01||Math.abs(macro.center_y_ratio)>=.01||!(macro.width_ratio>0&&macro.width_ratio<=.84)||!(macro.height_ratio>0&&macro.height_ratio<=.80))throw Error('Macro framing incorrect');
              await page.waitForTimeout(700);
              const macroPng=PNG.sync.read(await page.screenshot({path:out+'/a08-macro-'+alias+'.png'}));
              if(macroPng.width!==width||macroPng.height!==height)throw Error('Wrong macro screenshot dimensions');
              let macroChanged=0;
              for(let i=0;i<macroPng.data.length;i+=4){
                if(macroPng.data[i+3]!==255)throw Error('Nonopaque macro framebuffer');
                if(Math.max(...[0,1,2].map(k=>Math.abs(macroPng.data[i+k]-fourthPng.data[i+k])))>18)macroChanged++;
              }
              if(macroChanged<500)throw Error('Macro view not visibly different');
              await menu.locator('summary').click();
              const active=reviewMenu.locator('[aria-current="page"]');
              if(await active.count()!==1||await active.getAttribute('data-a08-view')!=='motores')throw Error('Wrong active macro menu link');
              await Promise.all([page.waitForURL(u=>!u.searchParams.has('vista')&&u.searchParams.get('arte')==='revision-motores'),reviewMenu.locator('a[data-a08-mode="revision-motores"]').click()]);
              await page.waitForFunction(()=>window.__tarvokaA08Entry?.review==='exhaust'&&window.__tarvokaA08Entry.review_active===true,null,{timeout:180000});
              const general=await page.evaluate(()=>window.__tarvokaA08Entry);
              if(general.focus!==undefined||general.triangles!==fourth.triangles||Math.abs(general.width_ratio-fourth.width_ratio)>.001||Math.abs(general.height_ratio-fourth.height_ratio)>.001)throw Error('Macro menu failed general-view restoration');
              fs.writeFileSync(out+'/macro-'+alias+'.json',JSON.stringify({alias,macro,general,macroChanged},null,2));
            }
            if(neutralCap){
              await menu.locator('summary').click();
              const neutralLink=reviewMenu.locator('a[data-a08-mode="revision-paneles"]');
              const target=new URL(await neutralLink.getAttribute('href'),page.url());
              if(target.searchParams.get('unidad')!==alias||target.searchParams.get('arte')!=='revision-paneles'||target.searchParams.has('vista'))throw Error('Invalid neutral menu destination');
              await Promise.all([page.waitForURL(u=>u.searchParams.get('arte')==='revision-paneles'),neutralLink.click()]);
              await page.waitForFunction(()=>window.__tarvokaA08Entry?.review==='neutral'&&window.__tarvokaA08Entry.review_active===true,null,{timeout:180000});
              const neutral=await page.evaluate(()=>window.__tarvokaA08Entry);
              for(const key of ['role','revision','review_active','review_extra_triangles','same_selector','lod','stage','factions','damage_states','visible_meshes','triangles','transparent'])
                if(neutral[key]!==fourth[key])throw Error('Neutral material mode changed geometry/state: '+key);
              if(neutral.focus!==undefined||JSON.stringify(neutral.actions)!==JSON.stringify(fourth.actions)||!(neutral.width_ratio>0&&neutral.width_ratio<=.84)||!(neutral.height_ratio>0&&neutral.height_ratio<=.80))throw Error('Wrong neutral native state or frame');
              await page.waitForTimeout(1000);
              const neutralPng=PNG.sync.read(await page.screenshot({path:out+'/a08-neutral-'+alias+'.png'}));
              if(neutralPng.width!==width||neutralPng.height!==height)throw Error('Wrong neutral screenshot dimensions');
              let changed=0;
              for(let i=0;i<neutralPng.data.length;i+=4){
                if(neutralPng.data[i+3]!==255)throw Error('Nonopaque neutral framebuffer');
                if(Math.max(...[0,1,2].map(k=>Math.abs(neutralPng.data[i+k]-fourthPng.data[i+k])))>6)changed++;
              }
              if(changed<100)throw Error('Neutral material mode not visibly different');
              await menu.locator('summary').click();
              const active=reviewMenu.locator('[aria-current="page"]');
              if(await active.count()!==1||await active.getAttribute('data-a08-mode')!=='revision-paneles')throw Error('Wrong active neutral mode');
              await Promise.all([page.waitForURL(u=>u.searchParams.get('arte')==='revision-motores'),reviewMenu.locator('a[data-a08-mode="revision-motores"]').click()]);
              await page.waitForFunction(()=>window.__tarvokaA08Entry?.review==='exhaust'&&window.__tarvokaA08Entry.review_active===true,null,{timeout:180000});
              const restored=await page.evaluate(()=>window.__tarvokaA08Entry);
              if(restored.focus!==undefined||restored.triangles!==fourth.triangles||restored.visible_meshes!==fourth.visible_meshes||Math.abs(restored.width_ratio-fourth.width_ratio)>.001||Math.abs(restored.height_ratio-fourth.height_ratio)>.001)throw Error('Neutral mode failed to restore prior finish');
              neutralReports.push({alias,width,height,info:neutral,changed,errors:[...errors]});
            }
            url.searchParams.set('arte','revision-cabina');
            await page.goto(url.href,{waitUntil:'domcontentloaded',timeout:60000});
            await page.waitForFunction(()=>window.__tarvokaA08Entry?.review==='cockpit'&&window.__tarvokaA08Entry.review_active===true,null,{timeout:180000});
            const priorCockpit=await page.evaluate(()=>window.__tarvokaA08Entry);
            for(const field of ['role','revision','review','review_active','review_extra_triangles','same_selector','lod','stage','factions','damage_states','visible_meshes','triangles','transparent'])
              if(priorCockpit[field]!==third[field])throw Error('Cockpit mode failed restoration: '+field);
          }
          // Explicitly return to the previous optional mode before standard.
          url.searchParams.set('arte','revision-estructural');
          await page.goto(url.href,{waitUntil:'domcontentloaded',timeout:60000});
          await page.waitForFunction(()=>window.__tarvokaA08Entry?.review==='structural'&&window.__tarvokaA08Entry.review_active===true,null,{timeout:180000});
          const prior=await page.evaluate(()=>window.__tarvokaA08Entry);
          for(const field of ['role','revision','review','review_active','review_extra_triangles','same_selector','lod','stage','factions','damage_states','visible_meshes','triangles','transparent'])
            if(prior[field]!==review[field])throw Error('Structural mode failed restoration: '+field);
        }
        url.searchParams.delete('arte');
        await page.goto(url.href,{waitUntil:'domcontentloaded',timeout:60000});
        await page.waitForFunction(()=>window.__tarvokaA08Entry?.role==='bomber',null,{timeout:180000});
        const restored=await page.evaluate(()=>window.__tarvokaA08Entry);
        if(restored.review!==undefined||restored.visible_meshes!==83||restored.triangles!==3656||restored.stage!==0||restored.lod!==13||restored.revision!==revision)throw Error('Standard entry failed restoration');
        if(errors.length)throw Error(errors.join('\n'));
      }
      if(process.env.A08_VERIFY_LOADED_PCK==='1'){
        if(!packageRequests.length||errors.length)throw Error('No verified loaded native PCK or runtime errors: '+errors.join('\n'));
        fs.writeFileSync(out+'/loaded-pck-'+alias+'.json',JSON.stringify({alias,source_commit:manifest.source_commit,requests:packageRequests},null,2));
      }
      await page.close();
    }
    if(optional){
      fs.writeFileSync(out+'/optional-review.json',JSON.stringify({manifest,served,base,reports:optionalReports},null,2));
      console.log('PASS A08 OPTIONAL REAL WEBGL',optional);
    }
    if(cockpit){
      fs.writeFileSync(out+'/cockpit-review.json',JSON.stringify({manifest,served,base,reports:cockpitReports},null,2));
      console.log('PASS A08 COCKPIT REAL WEBGL',cockpit);
    }
    if(exhaustReview){
      fs.writeFileSync(out+'/exhaust-review.json',JSON.stringify({manifest,served,base,reports:exhaustReports},null,2));
      console.log('PASS A08 EXHAUST REAL WEBGL',exhaustReview);
    }
    if(neutralCap){
      fs.writeFileSync(out+'/neutral-review.json',JSON.stringify({manifest,served,base,reports:neutralReports},null,2));
      console.log('PASS A08 NEUTRAL REAL WEBGL',neutralCap);
    }
    fs.writeFileSync(out+'/report.json',JSON.stringify({manifest,served,base,reports},null,2));
    console.log('PASS A08 REAL UNIFIED WEBGL',revision);
  }finally{await browser.close();}
})().catch(e=>{console.error(e);process.exitCode=1;});
