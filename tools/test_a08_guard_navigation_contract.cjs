// Actual publication HTML shell and real Guard drawer; no simulated model.
const assert=require('node:assert/strict');
const fs=require('node:fs');
const crypto=require('node:crypto');
const {chromium}=require(process.cwd()+'/node_modules/playwright-core');

(async()=>{
  const root='build/qa/a08-navigation-fixtures/';
  const receipt=JSON.parse(fs.readFileSync(root+'source-shell-receipt.json','utf8'));
  const digest=path=>crypto.createHash('sha256').update(fs.readFileSync(path)).digest('hex');
  assert.equal(receipt.workflow_sha256,digest('.github/workflows/tarvoka-3d-pages.yml'));
  assert.equal(receipt.guard_navigation_sha256,digest('tools/guard_studio_navigation.py'));
  const base='http://127.0.0.1:8139/';
  const browser=await chromium.launch({headless:true,executablePath:'/usr/bin/google-chrome',args:['--no-sandbox','--disable-dev-shm-usage']});
  let checked=0;
  const rows=[];
  try{
    for(const viewport of [{width:1280,height:720},{width:844,height:390}]){
      const page=await browser.newPage({viewport,hasTouch:viewport.width===844});
      for(const [name,fixture] of Object.entries(receipt.fixtures)){
        assert.equal(fixture.sha256,digest(root+name+'.html'));
        for(const alias of ['g01','guardia','line','infanteria','infantería']){
          const entry=new URL(name+'.html',base);
          entry.searchParams.set('unidad',alias);
          entry.searchParams.set('arte','proteccion');
          await page.goto(entry.href);
          await page.waitForFunction(()=>document.documentElement.dataset.tarvokaGuardNavReady==='1');
          const drawer=page.locator('#tarvoka-guard-navigation');
          const compact=page.locator('#tarvoka-a02-compact-nav');
          const badge=page.locator('#tarvoka-engineer-build');
          assert.equal(await drawer.isVisible(),true);
          assert.equal(await compact.isVisible(),false);
          assert.equal(await badge.isVisible(),false);
          assert.equal(await drawer.evaluate(el=>el.open),false);
          await drawer.locator('summary').click();
          const originals=await page.locator('nav[aria-label="Navegacion TARVOKA Estudio 3D"] a[href]').evaluateAll(links=>links.map(a=>a.getAttribute('href')));
          assert.equal(originals.length,fixture.map_links);
          const badgeLinks=await badge.locator('a[href]').evaluateAll(links=>links.map(a=>a.getAttribute('href')));
          const destinations=await drawer.locator('a[href]').evaluateAll(links=>links.map(a=>a.getAttribute('href')));
          assert.deepEqual(destinations,[...new Set([...originals,...badgeLinks])],'No lost or duplicated catalog destinations');
          assert.equal(await drawer.locator('[data-a08-mode],[data-a08-view]').count(),0,'No experimental A08 links on Guard');
          const link=drawer.locator('a[href="?unidad=a08"]');
          assert.equal(await link.count(),1);
          await link.scrollIntoViewIfNeeded();
          const box=await link.boundingBox();
          assert(box&&box.y>=0&&box.y+box.height<=viewport.height+1,'A08 link reachable in scrollable mobile drawer');
          await Promise.all([page.waitForURL(url=>url.searchParams.get('unidad')==='a08'),link.click()]);
          const target=new URL(page.url());
          assert.equal(target.searchParams.has('arte'),false);
          assert.equal(target.searchParams.has('vista'),false);
          await compact.waitFor({state:'visible'});
          assert.equal(await drawer.isVisible(),false);
          assert.equal(await drawer.locator('a[href]').count(),0,'Guard drawer released on A08');
          await compact.locator('summary').click();
          assert.equal(await compact.locator('#tarvoka-engineer-build a[href="?unidad=a08"]').count(),1);
          const standard=compact.locator('[data-a08-mode=""]');
          if(name==='legacy')assert.equal(await standard.count(),0);
          else{
            assert.equal(await standard.count(),1);
            assert.equal(await standard.getAttribute('aria-current'),'page');
          }
          await page.goBack({waitUntil:'domcontentloaded'});
          await page.waitForFunction(()=>document.documentElement.dataset.tarvokaGuardNavReady==='1');
          assert.equal(await drawer.isVisible(),true);
          assert.equal(await compact.isVisible(),false);
          assert.equal(new URL(page.url()).searchParams.get('arte'),'proteccion');
          rows.push({alias,viewport,capability:name,links:destinations.length,roundtrip:true});
          checked++;
        }
      }
      await page.close();
    }
    assert.equal(checked,50);
    fs.writeFileSync(root+'guard-roundtrip-receipt.json',JSON.stringify({checked,rows,source:receipt},null,2));
    console.log('PASS A08/GUARD ACTUAL SHELL: 50 role-navigation roundtrips, real catalog, five aliases, two layouts');
  }finally{await browser.close();}
})().catch(e=>{console.error(e);process.exitCode=1});
