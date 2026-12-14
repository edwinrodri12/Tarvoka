'use strict';
// Fast structural regression of the actual production menu generator.
// Does not replace the native/WebGL gate or claim a browser render.
const fs=require('node:fs'),vm=require('node:vm'),assert=require('node:assert/strict');
const path=require('node:path');
function menuSource(workflow){
  const match=workflow.match(/a02_menu = """<script>\s*([\s\S]*?)<\/script>"""/g);
  assert.equal(match?.length,1,'exact compact menu script');
  return match[0].replace(/^a02_menu = """<script>/,'').replace(/<\/script>"""$/,'');
}
class Element {
  constructor(tag,id=''){this.tag=tag;this.id=id;this.children=[];this.style={};this.parent=null;this.hidden=false;this.open=false;}
  append(child){if(child.parent){const p=child.parent;p.children=p.children.filter(x=>x!==child)}this.children.push(child);child.parent=this;}
  querySelector(selector){return selector==='a'?this.children.find(x=>x.tag==='a')||null:null;}
}
function exercise(script,alias,{badgePresent=true,navCount=2}={}){
  const body=new Element('body'),badge=new Element('div','tarvoka-engineer-build');
  const navs=Array.from({length:navCount},()=>new Element('nav'));
  const link=new Element('a');
  link.href='?unidad=m08';link.textContent='M08 Dron naval V1.5';
  badge.append(link);
  for(const n of navs){n.append(new Element('a'));body.append(n)}
  if(badgePresent)body.append(badge);
  const document={body,querySelectorAll:q=>q==='nav[aria-label="Navegacion TARVOKA Estudio 3D"]'?navs:[],
    getElementById:id=>id===badge.id&&badgePresent?badge:null,createElement:tag=>new Element(tag)};
  vm.runInNewContext(script,{document,location:{search:'?unidad='+encodeURIComponent(alias)+'&dano=3'},URLSearchParams},{timeout:1000});
  return {body,badge,navs,link,menu:body.children.find(x=>x.id==='tarvoka-a02-compact-nav')};
}
function check(workflow){
  const script=menuSource(workflow);
  const aliases=['a02','fpv','destroyer','patrol','a07','fighter','caza','a08','bomber','bombardero','medico','infantry_medic','logistico','infantry_logistic','m01','m07','landing_ship','m08','usv','m03','corvette','corbeta','francotirador','sniper','infantry_sniper','g05','ingeniero','infantry_engineer',' M08 ','USV'];
  for(const alias of aliases){
    const {body,badge,navs,link,menu}=exercise(script,alias);
    assert.ok(menu,'compact menu for '+alias);
    assert.equal(menu.tag,'details');assert.equal(menu.open,false);
    assert.equal(menu.children[0].tag,'summary');
    const panel=menu.children[1];
    assert.deepEqual(panel.children,[...navs,badge]);
    assert.equal(badge.parent,panel);assert.equal(link.parent,badge);
    assert.equal(link.href,'?unidad=m08');assert.equal(link.textContent,'M08 Dron naval V1.5');
    assert.equal(body.children.filter(x=>x.id===menu.id).length,1);
  }
  for(const alias of ['', 'guardia', 'm09','usv-other','m08x'])assert.equal(exercise(script,alias).menu,undefined,'out of scope '+alias);
  assert.equal(exercise(script,'m08',{badgePresent:false}).menu,undefined);
  assert.equal(exercise(script,'usv',{navCount:0}).menu,undefined);
  const marker=workflow.split('\n').filter(l=>l.includes('M08 Dron naval ')&&l.includes('html.escape(info'));
  assert.equal(marker.length,1);
  assert.ok(marker[0].includes('href="?unidad=m08"')&&marker[0].includes("html.escape(info['m08_revision'])")&&marker[0].includes("if 'm08_revision' in info else ''"),'manifest-bound link');
  // Execute the exact alias selection from the real browser probe, not a
  // copied list or substring that would reject manifest-driven coverage.
  const match=workflow.match(/const aliases=\['francotirador','sniper','a08','medico','logistico','g05','m07','g01','guardia'\];\s*if\(manifest\.m08_revision\)aliases\.push\('m08','usv'\);\s*if\(manifest\.m04_revision\)aliases\.push\('m04','frigate','fragata'\);\s*(?:if\(manifest\.m06_revision\)aliases\.push\('m06','submarine','submarino'\);\s*)?(?:if\(manifest\.m02_revision\)aliases\.push\('m02','missile_boat','lancha_misilera'\);\s*)?for\(const alias of aliases\)\{/g);
  assert.equal(match?.length,1,'exact manifest-driven browser scope matrix');
  const scope=match[0].replace(/for\(const alias of aliases\)\{$/,'');
  const base=['francotirador','sniper','a08','medico','logistico','g05','m07','g01','guardia'];
  const scopes=[['m08_revision','V1.5',['m08','usv']],['m04_revision','V1.3',['m04','frigate','fragata']]];
  const hasM06=scope.includes('manifest.m06_revision');
  if(hasM06)scopes.push(['m06_revision','1.5.3',['m06','submarine','submarino']]);
  const hasM02=scope.includes('manifest.m02_revision');
  if(hasM02)scopes.push(['m02_revision','1.4.6',['m02','missile_boat','lancha_misilera']]);
  for(let mask=0;mask<2**scopes.length;mask++){
    const manifest={},expected=[...base];
    scopes.forEach(([key,revision,values],i)=>{if(mask&(1<<i)){manifest[key]=revision;expected.push(...values);}});
    const actual=Array.from(vm.runInNewContext(scope+'\naliases',{manifest},{timeout:1000}));
    assert.deepEqual(actual,expected,'exact browser alias scope');
    assert.equal(new Set(actual).size,actual.length,'no duplicate aliases');
  }
  const m04Marker=workflow.split('\n').filter(l=>l.includes('M04 Fragata V1.3')&&l.includes('href="?unidad=m04"'));
  assert.ok(m04Marker.length<=1,'unique M04 publication link');
  if(m04Marker.length){
    assert.ok(m04Marker[0].includes("if 'm04_revision' in info else ''"),'M04 manifest-bound link');
    for(const alias of ['m04','frigate','fragata',' M04 ','FRIGATE']){
      const {menu,badge}=exercise(script,alias);
      assert.ok(menu,'M04 compact menu for '+alias);
      assert.equal(badge.parent,menu.children[1]);
    }
  }else{
    for(const alias of ['m04','frigate','fragata'])assert.equal(exercise(script,alias).menu,undefined,'unpublished M04 not advertised');
  }
  const m06Marker=workflow.split('\n').filter(l=>l.includes('M06 Submarino V')&&l.includes('href="?unidad=m06"'));
  assert.equal(m06Marker.length,hasM06?1:0,'M06 manifest scope and link paired');
  if(hasM06){
    assert.ok(m06Marker[0].includes("if 'm06_revision' in info else ''"),'M06 manifest-bound link');
    for(const alias of ['m06','submarine','submarino',' M06 ','SUBMARINE']){
      const {menu,badge}=exercise(script,alias);
      assert.ok(menu,'M06 compact menu for '+alias);
      assert.equal(badge.parent,menu.children[1]);
    }
  }else for(const alias of ['m06','submarine','submarino'])assert.equal(exercise(script,alias).menu,undefined,'unpublished M06 not advertised');
  if(hasM02){
    const m02Marker=workflow.split('\n').filter(l=>l.includes('M02 Lancha V')&&l.includes('href="?unidad=m02"'));
    assert.equal(m02Marker.length,1,'M02 manifest scope and link paired');
    assert.ok(m02Marker[0].includes("if 'm02_revision' in info else ''"),'M02 manifest-bound link');
    for(const alias of ['m02','missile_boat','lancha_misilera',' M02 ','MISSILE_BOAT']){
      const {menu,badge}=exercise(script,alias);
      assert.ok(menu,'M02 compact menu for '+alias);
      assert.equal(badge.parent,menu.children[1]);
    }
  }
  assert.ok(workflow.includes('Confirm actual public M08 desktop and mobile WebGL'),'public gate intact');
  return {aliases:aliases.length+(m04Marker.length?5:0)+(hasM06?5:0)+(hasM02?5:0),negativeCases:7+(m04Marker.length?0:3)+(hasM06?0:3),manifestScopes:2**scopes.length,source:'actual publisher compact menu JS',scope:'structural DOM fixture, not browser'};
}
if(require.main===module)console.log(JSON.stringify(check(fs.readFileSync(process.argv[2]||path.join(__dirname,'../.github/workflows/tarvoka-3d-pages.yml'),'utf8'))));
module.exports={check};
