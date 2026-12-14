'use strict';
// Offline verification of a production M08 replay plus its original WebGL frames.
// Does not run the browser, certify the current live deployment or modify assets.
const fs=require('node:fs'), path=require('node:path'), crypto=require('node:crypto'), assert=require('node:assert/strict');
const {identity,checkModel}=require('./check_m08_studio.cjs');
const {opaqueRgbSha}=require('./check_m07_studio.cjs');
const sha=b=>crypto.createHash('sha256').update(b).digest('hex');
const hex=(v,n)=>typeof v==='string'&&v.length===n&&/^[0-9a-f]+$/.test(v);
const readJSON=p=>JSON.parse(fs.readFileSync(p,'utf8'));
function verifyReport(m,rows,readFrame,decodePNG){
  assert.equal(m.m08_status,'EN REVISION','exact archived production status');
  assert.ok(Array.isArray(rows)&&rows.length===4,'four browser cases required');
  const seen=new Set(), hashes={};
  for(const row of rows){
    const {width,height,stage,direct,manual}=row;
    assert.ok((width===1280&&height===720||width===844&&height===390)&&[0,3].includes(stage),'unexpected browser case');
    const key=width+'-D'+stage;
    assert.ok(!seen.has(key),'duplicate browser case');seen.add(key);
    assert.equal(row.source_commit,m.source_commit,'browser source checkout');
    assert.equal(row.bundle_sha256,m.bundle_sha256,'browser bundle digest');
    assert.deepEqual(row.errors,[],'browser errors');
    checkModel(direct,stage);
    const url=new URL(row.url);
    assert.equal(url.searchParams.get('unidad'),width===1280?'m08':'usv','native alias');
    assert.equal(url.searchParams.get('rev'),m.source_commit,'browser revision URL');
    assert.equal(url.searchParams.get('dano'),String(stage),'browser damage URL');
    assert.equal(url.searchParams.get('m08_qa'),'1','browser QA scope');
    if(stage===0){
      assert.ok(manual&&manual.passed===true,'native manual route receipt missing');
      assert.deepEqual(manual.route,['m08_usv','apc','m08_usv'],'native manual roundtrip');
      for(const field of ['viewport_id','initial','returned'])assert.ok(typeof manual[field]==='string'&&manual[field].length>0,'missing model/viewport identity');
      assert.notEqual(manual.initial,manual.returned,'actor not rebuilt');
      assert.ok(Array.isArray(manual.focus)&&manual.focus.length===2&&manual.focus.every(a=>Array.isArray(a)&&a.length>0&&a.every(Number.isInteger)),'native focus path');
    }else assert.equal(manual,null,'unexpected manual receipt on D3');
    const png=readFrame('m08-'+key+'.png');
    assert.ok(hex(row.png_sha256,64)&&sha(png)===row.png_sha256,'PNG digest '+key);
    const image=decodePNG(png);
    assert.equal(image.width,width,'PNG width '+key);assert.equal(image.height,height,'PNG height '+key);
    assert.ok(hex(row.rgb_sha256,64)&&opaqueRgbSha(image)===row.rgb_sha256,'RGB digest '+key);
    hashes[key]=row.rgb_sha256;
  }
  for(const w of [1280,844])assert.notEqual(hashes[w+'-D0'],hashes[w+'-D3'],'identical D0/D3 framebuffer');
  return {cases:seen.size,frames:hashes,scope:'archived production candidate WebGL evidence, not live deployment or new browser execution'};
}
function review(replay,evidence){
  const {PNG}=require('pngjs');
  const m=readJSON(path.join(replay,'studio-version.json'));
  identity(m,p=>fs.readFileSync(path.join(replay,p)));
  const receipt=readJSON(path.join(replay,'m08-assembly-receipt.json'));
  // The assembler receipt is captured before final publication fields are set.
  for(const k of ['source_commit','m08_revision','m08_tactical_revision','m08_entry','m08_sources_sha256','m07_inspection_sources_sha256'])assert.deepEqual(receipt[k],m[k],'assembly receipt '+k);
  const root=path.join(evidence,'m08-browser');
  const rows=readJSON(path.join(root,'report.json'));
  const readFrame=n=>fs.readFileSync(path.join(root,n));
  const decode=b=>PNG.sync.read(b);
  const proof=verifyReport(m,rows,readFrame,decode);
  const copied=()=>JSON.parse(JSON.stringify(rows));
  const negatives=[];
  function reject(label,change){
    const bad=copied();change(bad);
    assert.throws(()=>verifyReport(m,bad,readFrame,decode),label);negatives.push(label);
  }
  reject('duplicate case',x=>{x[3]=x[0]});
  reject('wrong bundle',x=>{x[0].bundle_sha256='0'.repeat(64)});
  reject('wrong checkout',x=>{x[0].source_commit='0'.repeat(40)});
  reject('browser error',x=>{x[0].errors=['SCRIPT ERROR']});
  reject('wrong PNG hash',x=>{x[0].png_sha256='0'.repeat(64)});
  reject('wrong RGB hash',x=>{x[0].rgb_sha256='0'.repeat(64)});
  reject('wrong stage',x=>{x[0].direct.stage=4});
  reject('truthy false geometry evidence',x=>{x[0].direct.same_viewport='true'});
  reject('missing manual route',x=>{x.find(r=>r.stage===0).manual=null});
  reject('reused actor identity',x=>{const r=x.find(r=>r.stage===0).manual;r.returned=r.initial});
  reject('wrong revision URL',x=>{const u=new URL(x[0].url);u.searchParams.set('rev','0'.repeat(40));x[0].url=u.href});
  assert.throws(()=>identity({...m,m08_sources_sha256:{...m.m08_sources_sha256,'scripts/ui/M08SurfaceDroneV1.gd':'0'.repeat(64)}}),'unapproved art');
  return {...proof,source_commit:m.source_commit,bundle_sha256:m.bundle_sha256,approved_art_sha256:m.m08_sources_sha256['scripts/ui/M08SurfaceDroneV1.gd'],negative_cases:negatives.length+1};
}
module.exports={verifyReport,review};
if(require.main===module){
  if(process.argv.length!==4)throw Error('usage: node review_m08_production_replay.cjs REPLAY_DIR EVIDENCE_DIR');
  console.log(JSON.stringify(review(process.argv[2],process.argv[3]),null,2));
}
