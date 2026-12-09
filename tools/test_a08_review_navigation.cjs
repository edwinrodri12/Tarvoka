// Browser tests of the generated menu HTML; not a Godot/WebGL test.
const assert=require('node:assert/strict');
const {chromium}=require(process.cwd()+'/node_modules/playwright-core');
(async()=>{
  const browser=await chromium.launch({headless:true,executablePath:'/usr/bin/google-chrome',args:['--no-sandbox','--disable-dev-shm-usage']});
  const base='http://127.0.0.1:8139/';
  const modes=['','revision-estructural','revision-cabina','revision-motores','revision-paneles','revision-alas','revision-ventral'];
  let checked=0;
  try{
    for(const viewport of [{width:1280,height:720},{width:844,height:390}]){
      const page=await browser.newPage({viewport,hasTouch:viewport.width===844});
      const activate=el=>viewport.width===844?el.tap():el.click();
      for(const [file,count] of [['legacy',0],['structural',2],['cockpit',3],['exhaust',4],['macro',4],['neutral',5],['wing',6],['ventral',7],['ventral-missing-digest',6],['ventral-bad-digest',6],['ventral-no-predecessor',5]]){
        for(const alias of ['a08','bomber','bombardero','g05']){
          await page.goto(base+file+'.html?unidad='+alias+'&arte=revision-motores');
          const menu=page.locator('#tarvoka-a02-compact-nav');
          const section=page.locator('#tarvoka-a08-review-menu');
          const bounds=await menu.boundingBox();
          assert(bounds.height<=45&&bounds.width<=220,'Collapsed menu footprint');
          assert.equal(await menu.evaluate(el=>el.open),false);
          await activate(menu.locator('summary'));
          // The actual Pages catalog is inside the build badge. The
          // optional standard link intentionally shares the canonical URL on A08.
          const catalog=menu.locator('#tarvoka-engineer-build a[href="?unidad=a08"]');
          assert.equal(await catalog.count(),1);
          assert.equal(await catalog.isVisible(),true);
          const matching=menu.locator('a[href="?unidad=a08"]');
          assert.equal(await matching.count(),count&&alias==='a08'?2:1,'catalog/finish duplicate regression');
          if(!count||alias==='g05'){
            assert.equal(await section.isVisible(),false,'No unrelated mode navigation');
          }else{
            assert.equal(await section.isVisible(),true);
            const links=section.locator('a[data-a08-mode]');
            assert.equal(await links.count(),count);
            const active=section.locator('[aria-current="page"]');
            assert.equal(await active.count(),1);
            assert.equal(await active.getAttribute('data-a08-mode'),count>=4?'revision-motores':'');
            for(let i=0;i<count;i++){
              const target=new URL(await links.nth(i).getAttribute('href'),page.url());
              assert.equal(target.searchParams.get('unidad'),alias);
              assert.equal(target.searchParams.get('arte')||'',modes[i]);
            }
            const macro=section.locator('a[data-a08-view="motores"]');
            assert.equal(await macro.count(),(count>=5||file==='macro')?1:0);
            if(count>=5||file==='macro'){
              await Promise.all([page.waitForURL(u=>u.searchParams.get('vista')==='motores'),activate(macro)]);
              assert.equal(new URL(page.url()).searchParams.get('arte'),'revision-motores');
              assert.equal(new URL(page.url()).searchParams.get('unidad'),alias);
              await activate(menu.locator('summary'));
              assert.equal(await section.locator('[aria-current="page"]').count(),1);
              assert.equal(await section.locator('[aria-current="page"]').getAttribute('data-a08-view'),'motores');
            }
            // Actual navigation through all available modes, preserving alias.
            for(let i=0;i<count;i++){
              await Promise.all([page.waitForURL(u=>u.searchParams.get('unidad')===alias&&(u.searchParams.get('arte')||'')===modes[i]),activate(links.nth(i))]);
              await activate(menu.locator('summary'));
              assert.equal(await section.locator('[aria-current="page"]').getAttribute('data-a08-mode'),modes[i]);
              assert.equal(new URL(page.url()).searchParams.has('vista'),false);
            }
          }
          if(count&&alias!=='g05'){
            await page.goto(base+file+'.html?unidad='+alias+'&arte=revision-ventral');
            await activate(menu.locator('summary'));
            const selected=section.locator('[aria-current="page"]');
            assert.equal(await selected.count(),1);
            assert.equal(await selected.getAttribute('data-a08-mode'),count===7?'revision-ventral':'');
            assert.equal(await section.locator('a[data-a08-mode="revision-ventral"]').count(),count===7?1:0);
          }
          checked++;
        }
      }
      await page.close();
    }
    assert.equal(checked,88);
    console.log('PASS A08 compact review navigation: 88 browser cases, eleven capability cases, two layouts, alias-preserving links');
  }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1});
