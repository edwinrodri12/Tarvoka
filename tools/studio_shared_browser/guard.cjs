const {chromium}=require(process.cwd()+'/node_modules/playwright-core');
const {PNG}=require(process.cwd()+'/node_modules/pngjs');
const fs=require('node:fs');
const assert=require('node:assert/strict');
const path=require('node:path');
const base=process.env.GUARD_STUDIO_BASE||'http://127.0.0.1:8139/';
const out=process.env.GUARD_EVIDENCE_DIR||'build/qa/guard-browser';
const manifest=JSON.parse(fs.readFileSync(process.env.GUARD_MANIFEST||'build/web/studio-version.json','utf8'));
fs.mkdirSync(out,{recursive:true});
if(process.env.EXPECTED_SOURCE)assert.equal(manifest.source_commit,process.env.EXPECTED_SOURCE);
if(process.env.EXPECTED_BUNDLE)assert.equal(manifest.bundle_sha256,process.env.EXPECTED_BUNDLE);
// Exercise the publisher's actual navigation markup without starting
// 18 extra Godot engines. Remove only the two generated loader scripts.
async function checkScopeMatrix(browser){
  const response=await fetch(new URL('?qa=guard-nav-scope&rev='+manifest.source_commit,base),{cache:'no-store'});
  assert.ok(response.ok,'unable to load actual exported navigation HTML');
  let html=await response.text();
  assert.ok(html.includes('data-guard-nav-version="3"'));
  const loader=/<script src="index\.js"><\/script>/g;
  const config=/<script>\s*const GODOT_CONFIG[\s\S]*?<\/script>/g;
  assert.equal([...html.matchAll(loader)].length,1);
  assert.equal([...html.matchAll(config)].length,1);
  html=html.replace(loader,'').replace(config,'');
  const proof=[];
  for(const [width,height,mobile] of [[1280,720,false],[844,390,true]]){
    for(const alias of ['francotirador','sniper','a08','medico','logistico','g05','m07','g01','guardia']){
      const page=await browser.newPage({viewport:{width,height},deviceScaleFactor:1,isMobile:mobile,hasTouch:mobile});
      try{
        await page.goto('about:blank?unidad='+alias);
        await page.setContent(html,{waitUntil:'domcontentloaded'});
        const drawer=page.locator('#tarvoka-guard-navigation');
        const compact=page.locator('#tarvoka-a02-compact-nav');
        const sniper=page.locator('a[href="?unidad=francotirador"]');
        const expected=await page.locator('nav[aria-label="Navegacion TARVOKA Estudio 3D"] a[href], #tarvoka-engineer-build a[href]').evaluateAll(a=>[...new Set(a.map(x=>x.getAttribute('href')))]);
        assert.ok(expected.length>=3&&expected.includes('?unidad=francotirador'));
        if(!['g01','guardia'].includes(alias)){
          assert.equal(await sniper.count(),1);
          assert.equal(await compact.isVisible(),true);
          assert.equal(await drawer.locator('a').count(),0);
          assert.equal(await drawer.isVisible(),false);
        }
        for(let repeat=0;repeat<2;repeat++){
          await page.evaluate(()=>{document.documentElement.dataset.tarvokaGuardNav='1';});
          await page.waitForFunction(()=>document.documentElement.dataset.tarvokaGuardNavReady==='1');
          assert.equal(await drawer.isVisible(),true);
          assert.deepEqual(await drawer.locator('a').evaluateAll(a=>a.map(x=>x.getAttribute('href'))),expected);
          const summary=drawer.locator('summary');
          if(mobile)await summary.tap();else await summary.click();
          assert.equal(await drawer.evaluate(d=>d.open),true);
          for(let i=0;i<expected.length;i++){const b=await drawer.locator('a').nth(i).boundingBox();assert.ok(b&&b.height>=44);}
          await summary.press('Escape');
          assert.equal(await drawer.evaluate(d=>d.open),false);
          await page.evaluate(()=>delete document.documentElement.dataset.tarvokaGuardNav);
          await page.waitForFunction(()=>!document.documentElement.dataset.tarvokaGuardNavReady&&document.querySelectorAll('#tarvoka-guard-navigation a').length===0);
          assert.equal(await sniper.count(),1);
          assert.equal(await drawer.isVisible(),false);
          if(await compact.count())assert.equal(await compact.isVisible(),true);
          else assert.equal(await page.locator('#tarvoka-engineer-build').isVisible(),true);
        }
        proof.push({alias,width,height,destinations:expected.length,roundtrips:2,sniper_links:1});
      }finally{await page.close();}
    }
  }
  return proof;
}
(async()=>{
  const browser=await chromium.launch({headless:true,executablePath:'/usr/bin/google-chrome',
    args:['--no-sandbox','--disable-dev-shm-usage','--enable-webgl','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  const rows=[];
  const framed=typeof manifest.guard_navigation_sha256==='string';
  const extended=[2,3].includes(manifest.guard_navigation_version);
  const scoped=manifest.guard_navigation_version===3;
  const boot=typeof manifest.guard_boot_sha256==='string';
  const trimEnabled=typeof manifest.guard_trim_sha256==='string';
  const armorEnabled=typeof manifest.guard_armor_sha256==='string';
  if(armorEnabled)assert.ok(trimEnabled,'armor requires trim provenance');
  const packEnabled=typeof manifest.guard_pack_sha256==='string';
  if(packEnabled)assert.ok(armorEnabled,'pack requires armor provenance');
  const faceEnabled=typeof manifest.guard_face_sha256==='string';
  if(faceEnabled)assert.ok(packEnabled,'face requires pack provenance');
  if(trimEnabled)assert.ok(boot,'trim requires boot provenance');
  try {
    const scopeMatrix=scoped?await checkScopeMatrix(browser):undefined;
    for(const [name,width,height,query,physical] of [
      ['hero',1280,720,'?unidad=g01',false],
      ['invalid',1280,720,'?unidad=g01&arte=unknown',false],
      ['desktop',1280,720,'?unidad=g01&arte=agarre',true],
      ['mobile',844,390,'?unidad=guardia&arte=agarre',true],
      ['finish',1280,720,'?unidad=g01&arte=acabado',true],
      ...(framed?[['mobile-finish',844,390,'?unidad=guardia&arte=acabado',true]]:[]),
      ...(boot?[['detail',1280,720,'?unidad=g01&arte=detalle',true],['mobile-detail',844,390,'?unidad=guardia&arte=detalle',true]]:[]),
      ...(trimEnabled?[['trim',1280,720,'?unidad=g01&arte=insignia',true],['mobile-trim',844,390,'?unidad=guardia&arte=insignia',true]]:[]),
      ...(armorEnabled?[['armor',1280,720,'?unidad=g01&arte=armadura',true],['mobile-armor',844,390,'?unidad=guardia&arte=armadura',true]]:[]),
      ...(faceEnabled?[['face',1280,720,'?unidad=g01&arte=proteccion',true],['mobile-face',844,390,'?unidad=guardia&arte=proteccion',true]]:[])
    ]){
      const page=await browser.newPage({viewport:{width,height},deviceScaleFactor:1,hasTouch:name.startsWith('mobile')});
      const errors=[];
      page.on('pageerror',e=>errors.push(String(e)));
      page.on('console',m=>{if(/SCRIPT ERROR:|Parse Error:|Could not create render|Program linking failed|Shader compilation failed/i.test(m.text()))errors.push(m.text());});
      try{
        await page.goto(new URL(query,base).href,{waitUntil:'domcontentloaded',timeout:60000});
        const face=name.endsWith('face');
        const armor=name.endsWith('armor')||face;
        const pack=armor&&packEnabled;
        const trim=name.endsWith('trim')||armor;
        const detail=name.endsWith('detail')||trim;
        const finish=name.endsWith('finish')||detail;
        await page.waitForFunction(({physical,finish,detail,trim,armor,pack,face})=>window.__tarvokaGuardEntry?.role==='line'&&window.__tarvokaGuardEntry.physical===physical&&window.__tarvokaGuardEntry.curved_shoulders===finish&&Boolean(window.__tarvokaGuardEntry.boot_finish?.soles?.length)===detail&&Boolean(window.__tarvokaGuardEntry.helmet_trim?.triangles)===trim&&Boolean(window.__tarvokaGuardEntry.armor_finish?.parts?.length)===armor&&Boolean(window.__tarvokaGuardEntry.pack_finish?.panel_triangles)===pack&&Boolean(window.__tarvokaGuardEntry.face_finish?.parts?.length)===face,{physical,finish,detail,trim,armor,pack,face},{timeout:180000});
        const info=await page.evaluate(()=>window.__tarvokaGuardEntry);
        assert.equal(info.role,'line');
        assert.equal(info.physical,physical);
        assert.equal(info.lod,physical?8:13);
        assert.equal(info.damage_stage,0);
        assert.ok(info.visible_meshes>20&&info.visible_triangles>1000);
        if(physical){
          assert.equal(info.curved_shoulders,finish);
          assert.equal(info.visible_meshes,pack?68:trim?69:finish?70:72);
          assert.equal(info.visible_triangles,face?5508:pack?5700:armor?5576:trim?5448:detail?5332:finish?5228:5180);
          if(face){const parts=info.face_finish.parts;assert.equal(parts.length,4);assert.deepEqual(parts.map(x=>x.name).sort(),['V2_BordeFrontalCasco','V2_OrejeraMoldeada_-1','V2_OrejeraMoldeada_1','V2_VisorOpacoPBR']);assert.ok(parts.every(x=>x.visible&&x.opaque&&x.triangles===(x.name.startsWith('V2_OrejeraMoldeada_')?160:44)));}
          if(pack){const p=info.pack_finish;assert.equal(p.panel_triangles,176);assert.equal(p.clasp_triangles,56);assert.ok(p.panel_visible&&p.clasp_visible&&p.legacy_hidden&&p.same_material&&p.opaque);}
          if(armor){const parts=info.armor_finish.parts;assert.equal(parts.length,4);assert.deepEqual(parts.map(x=>x.name).sort(),['Hombrera_-1','Hombrera_1','V3_IdentidadRodillaMapa_-1','V3_IdentidadRodillaMapa_1']);assert.ok(parts.every(x=>x.triangles===44&&x.visible&&x.opaque));}
          if(trim){const t=info.helmet_trim;assert.equal(t.triangles,176);assert.ok(t.visible&&t.legacy_hidden&&t.same_material&&t.opaque);}
          if(detail){
            const b=info.boot_finish;
            assert.ok(Math.abs(b.helmet_roughness-.7)<1e-5&&Math.abs(b.helmet_metallic-.06)<1e-5&&Math.abs(b.helmet_specular-.3)<1e-5);
            assert.deepEqual(b.soles.map(x=>x.side).sort((a,b)=>a-b),[-1,1]);
            assert.ok(b.soles.every(x=>x.visible&&x.triangles===64&&Math.abs(x.bottom+.0375)<1e-5));
          }
          assert.equal(info.transparent_surfaces,0);
          assert.equal(info.seated_damage,true);
          assert.equal(info.contacts.length,2);
          assert.deepEqual(info.contacts.map(c=>c.side).sort((a,b)=>a-b),[-1,1]);
          for(const c of info.contacts){
            assert.equal(c.inside_grip,true);
            assert.equal(c.visible,true);
            for(const key of ['palm_error','wrist_error','elbow_error'])
              assert.ok(Number.isFinite(c[key])&&c[key]>=0&&c[key]<1e-5,key);
          }
        }else{
          assert.equal(info.contacts.length,0);
          assert.equal(info.seated_damage,false);
        }
        let navProof=null;
        if(framed){
          const drawer=page.locator('#tarvoka-guard-navigation');
          const summary=drawer.locator('summary');
          await summary.waitFor({state:'visible',timeout:30000});
          const original=page.locator('body > nav[aria-label="Navegacion TARVOKA Estudio 3D"]');
          let hrefs=await original.locator('a').evaluateAll(a=>a.map(x=>x.getAttribute('href')));
          let badgeProof=null;
          let scopeProof=null;
          if(extended){
            await page.waitForFunction(()=>document.documentElement.dataset.tarvokaGuardNavReady==='1');
            const badge=page.locator('#tarvoka-engineer-build');
            assert.equal(await badge.count(),1);
            const more=await badge.locator('a[href]').evaluateAll(a=>a.map(x=>x.getAttribute('href')));
            assert.ok(more.length>=2&&more.includes('studio-version.json'));
            hrefs=[...new Set([...hrefs,...more])];
            const label=await drawer.locator('#tarvoka-guard-build-label').textContent();
            assert.ok(label.includes(manifest.source_commit.slice(0,12)));
            assert.equal(await badge.isVisible(),false);
            const compact=page.locator('#tarvoka-a02-compact-nav');
            assert.equal(await compact.isVisible(),false);
            badgeProof={hidden:true,compact_hidden:true,links:more,label};
          }
          assert.ok(hrefs.length>=3);
          for(let i=0;i<await original.count();i++)assert.equal(await original.nth(i).isVisible(),false);
          assert.equal(await drawer.evaluate(d=>d.open),false);
          const box=await summary.boundingBox();
          assert.ok(box&&box.height>=44&&box.x>=0&&box.y>=0);
          if(physical){
            const f=info.framing;
            assert.ok(f&&f.inspection===true&&f.zoom===1,'Guard inspection must start at full review zoom');
            assert.ok(f.height_ratio>=0.45&&f.height_ratio<=0.86&&f.width_ratio>0.12&&f.width_ratio<=0.90,'actual model is too small or clipped');
            assert.ok(Math.abs(f.center_x_ratio)+f.width_ratio/2<=0.47&&Math.abs(f.center_y_ratio)+f.height_ratio/2<=0.47,'projected bounds outside safe frame');
            const [x0,y0,x1,y1]=f.holder_normalized;
            assert.ok([x0,y0,x1,y1].every(Number.isFinite)&&x0>=0&&y0>=0&&x1<=1.001&&y1<=1.001&&x1>x0&&y1>y0);
            const left=width*(x0+(0.5+f.center_x_ratio-f.width_ratio/2)*(x1-x0));
            const right=width*(x0+(0.5+f.center_x_ratio+f.width_ratio/2)*(x1-x0));
            const top=height*(y0+(0.5-f.center_y_ratio-f.height_ratio/2)*(y1-y0));
            const bottom=height*(y0+(0.5-f.center_y_ratio+f.height_ratio/2)*(y1-y0));
            assert.ok(box.x+box.width<=left||box.x>=right||box.y+box.height<=top||box.y>=bottom,'closed navigation covers actual model');
            if(name.startsWith('mobile'))await summary.tap();else await summary.click();
            assert.equal(await drawer.evaluate(d=>d.open),true);
            assert.deepEqual(await drawer.locator('a').evaluateAll(a=>a.map(x=>x.getAttribute('href'))),hrefs);
            for(let i=0;i<hrefs.length;i++){const b=await drawer.locator('a').nth(i).boundingBox();assert.ok(b&&b.height>=44);}
            await summary.press('Escape');
            assert.equal(await drawer.evaluate(d=>d.open),false);
            if(scoped){
              // Exercise the exact signal used by Godot when leaving the Guard.
              // This does not replace the separate actual sniper WebGL test.
              await page.evaluate(()=>delete document.documentElement.dataset.tarvokaGuardNav);
              await page.waitForFunction(()=>!document.documentElement.dataset.tarvokaGuardNavReady&&document.querySelectorAll('#tarvoka-guard-navigation a').length===0);
              const sniperLinks=await page.locator('a[href="?unidad=francotirador"]').count();
              assert.equal(sniperLinks,1,'specialist direct link must remain unique');
              assert.equal(await drawer.isVisible(),false);
              const compact=page.locator('#tarvoka-a02-compact-nav');
              if(await compact.count())assert.equal(await compact.isVisible(),true);
              else{
                assert.equal(await page.locator('#tarvoka-engineer-build').isVisible(),true);
                for(let i=0;i<await original.count();i++)assert.equal(await original.nth(i).isVisible(),true);
              }
              await page.evaluate(()=>{document.documentElement.dataset.tarvokaGuardNav='1';});
              await page.waitForFunction(()=>document.documentElement.dataset.tarvokaGuardNavReady==='1');
              assert.equal(await drawer.evaluate(d=>d.open),false);
              assert.deepEqual(await drawer.locator('a').evaluateAll(a=>a.map(x=>x.getAttribute('href'))),hrefs);
              assert.equal(await page.locator('#tarvoka-a02-compact-nav').isVisible(),false);
              scopeProof={cleared:true,sniper_links:sniperLinks,restored:true};
            }
          }
          navProof={closed:true,links:hrefs,summary:box,old_visible:0,...(extended?{badge:badgeProof}:{}),...(scopeProof?{scope:scopeProof}:{})};
        }
        await page.evaluate(()=>new Promise(r=>requestAnimationFrame(()=>requestAnimationFrame(r))));
        const canvas=page.locator('canvas').first();
        await canvas.waitFor({state:'visible',timeout:30000});
        const png=PNG.sync.read(await canvas.screenshot({path:path.join(out,name+'.png')}));
        assert.ok(png.width>=640&&png.height>=300);
        const colors=new Set();
        for(let y=0;y<png.height;y+=5)for(let x=0;x<png.width;x+=5){
          const i=(y*png.width+x)*4;
          colors.add((png.data[i]>>3)*1024+(png.data[i+1]>>3)*32+(png.data[i+2]>>3));
        }
        assert.ok(colors.size>=32,'blank or trivial canvas');
        assert.equal(errors.length,0,errors.join('\n'));
        rows.push({name,query,info,errors,nav:navProof,canvas:{width:png.width,height:png.height,colors:colors.size}});
      }finally{await page.close();}
    }
    fs.writeFileSync(path.join(out,'report.json'),JSON.stringify({source_commit:manifest.source_commit,helper_sha256:manifest.guard_grip_sha256,studio_sha256:manifest.guard_studio_sha256,studio_source_sha256:manifest.guard_studio_source_sha256,shoulder_sha256:manifest.guard_shoulder_sha256,navigation_sha256:manifest.guard_navigation_sha256,boot_sha256:manifest.guard_boot_sha256,trim_sha256:manifest.guard_trim_sha256,armor_sha256:manifest.guard_armor_sha256,pack_sha256:manifest.guard_pack_sha256,face_sha256:manifest.guard_face_sha256,scope_matrix:scopeMatrix,rows},null,2));
  }finally{await browser.close();}
})().catch(e=>{console.error(e);process.exitCode=1;});
