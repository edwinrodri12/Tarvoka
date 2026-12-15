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
  link.href='?unidad=m08';link.textContent='M08 Dron naval V1.7';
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
  const aliases=['a02','fpv','destroyer','patrol','a07','fighter','caza','a08','bomber','bombardero','medico','infantry_medic','logistico','infantry_logistic','m01','m07','landing_ship','m08','usv','m02','missile_boat','lancha_misilera','m06','submarine','submarino','m03','corvette','corbeta','francotirador','sniper','infantry_sniper','g05','ingeniero','infantry_engineer',' M08 ','USV'];
  for(const alias of aliases){
    const {body,badge,navs,link,menu}=exercise(script,alias);
    assert.ok(menu,'compact menu for '+alias);
    assert.equal(menu.tag,'details');assert.equal(menu.open,false);
    assert.equal(menu.children[0].tag,'summary');
    const panel=menu.children[1];
    assert.deepEqual(panel.children,[...navs,badge]);
    assert.equal(badge.parent,panel);assert.equal(link.parent,badge);
    assert.equal(link.href,'?unidad=m08');assert.equal(link.textContent,'M08 Dron naval V1.7');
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
  const match=workflow.match(/const aliases=\['francotirador','sniper','a08','medico','logistico','g05','m07','g01','guardia'\];\s*if\(manifest\.m08_revision\)aliases\.push\('m08','usv'\);\s*if\(manifest\.m04_revision\)aliases\.push\('m04','frigate','fragata'\);\s*if\(manifest\.a06\)aliases\.push\('a06','transport_heli','helicoptero_transporte'\);\s*for\(const alias of aliases\)\{/g);
  assert.equal(match?.length,1,'exact manifest-driven browser scope matrix');
  const scope=match[0].replace(/for\(const alias of aliases\)\{$/,'');
  const base=['francotirador','sniper','a08','medico','logistico','g05','m07','g01','guardia'];
  const navalCases=[[{},base],[{m08_revision:'V1.7'},[...base,'m08','usv']],[{m04_revision:'V1.3'},[...base,'m04','frigate','fragata']],[{m08_revision:'V1.7',m04_revision:'V1.3'},[...base,'m08','usv','m04','frigate','fragata']]];
  const airAliases=['a06','transport_heli','helicoptero_transporte'];
  const scopeCases=[...navalCases,...navalCases.map(([manifest,expected])=>[{...manifest,a06:'V1.2 EN REVISION'},[...expected,...airAliases]])];
  for(const [manifest,expected] of scopeCases){
    const actual=Array.from(vm.runInNewContext(scope+'\naliases',{manifest},{timeout:1000}));
    assert.deepEqual(actual,expected,'exact browser alias scope');
    assert.equal(new Set(actual).size,actual.length,'no duplicate aliases');
  }
  const a06Marker=workflow.split('\n').filter(l=>l.includes('A06 Transporte ')&&l.includes('href="?unidad=a06"'));
  assert.equal(a06Marker.length,1,'unique A06 publication link');
  assert.ok(a06Marker[0].includes("html.escape(info['a06'])")&&a06Marker[0].includes("if 'a06' in info else ''"),'A06 manifest-bound link');
  for(const alias of [...airAliases,' A06 ','TRANSPORT_HELI']){
    const {menu,badge}=exercise(script,alias);
    assert.ok(menu,'A06 compact menu for '+alias);
    assert.equal(badge.parent,menu.children[1]);
  }
  for(const alias of ['a06x','transport_heli_other','helicoptero-transporte'])assert.equal(exercise(script,alias).menu,undefined,'invalid A06 alias '+alias);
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
  assert.ok(workflow.includes('Confirm actual public M08 desktop and mobile WebGL'),'public gate intact');
  return {aliases:aliases.length+5+(m04Marker.length?5:0),negativeCases:10+(m04Marker.length?0:3),manifestScopes:scopeCases.length,source:'actual publisher compact menu JS',scope:'structural DOM fixture, not browser'};
}
if(require.main===module){
  const workflowPath=process.argv[2]||path.join(__dirname,'../.github/workflows/tarvoka-3d-pages.yml');
  let workflow=fs.readFileSync(workflowPath,'utf8');
  if(!workflow.includes('a02_menu = """<script>')){
    assert.ok(workflow.includes('tarvoka-studio-identity.sh'),'declared extracted identity source');
    const identityPath=process.argv[3]||path.resolve(path.dirname(workflowPath),'../scripts/tarvoka-studio-identity.sh');
    workflow+='\n'+fs.readFileSync(identityPath,'utf8');
  }
  console.log(JSON.stringify(check(workflow)));
}
module.exports={check};
