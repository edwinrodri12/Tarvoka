'use strict';
// Real tracked source composition, no Godot installation or network required.
const assert=require('node:assert/strict'),fs=require('node:fs'),os=require('node:os'),path=require('node:path'),crypto=require('node:crypto');
const {execFileSync,spawnSync}=require('node:child_process');
const {M07_SOURCES,M08_SOURCES,SOURCES,HOST}=require('./stage_m08_studio_candidate.cjs');
const {M04}=require('./stage_m04_studio_candidate.cjs');
const m07=require('./prepare_m07_v16_studio_overlay.cjs'),m08=require('./prepare_m08_studio_overlay.cjs'),m04=require('./prepare_m04_studio_overlay.cjs');
const src=path.resolve(__dirname,'..');
const commit=execFileSync('git',['-C',src,'rev-parse','HEAD'],{encoding:'utf8'}).trim();
const tmp=fs.mkdtempSync(path.join(os.tmpdir(),'m04-stage-test-'));
const stage=path.join(tmp,'stage'),prior=path.join(tmp,'m08'),out=path.join(tmp,'m04');
const sha=b=>crypto.createHash('sha256').update(b).digest('hex');
const read=(root,p)=>fs.readFileSync(path.join(root,p));
function write(root,p,b){const dest=path.join(root,p);fs.mkdirSync(path.dirname(dest),{recursive:true});fs.writeFileSync(dest,b);}
function run(script,args,ok,pattern){
  const result=spawnSync(process.execPath,[path.join(src,'tools',script),...args],{encoding:'utf8'});
  assert.equal(result.status===0,ok,result.stdout+result.stderr);
  if(pattern)assert.match(result.stdout+result.stderr,pattern);
}
try{
  for(const p of M07_SOURCES.filter(p=>p!==HOST))write(stage,p,read(src,p));
  const base=read(src,'scripts/publishing/CampUnifiedStudioAdapterV1.gd.txt').toString();
  write(stage,HOST,m07.applyOverlay(base,m07.CHANGES));
  run('stage_m08_studio_candidate.cjs',[src,stage,prior,commit],true,/PASS M08 exact composition/);
  for(const p of SOURCES)write(stage,p,read(prior,p));
  const priorPath=path.join(prior,'m08-assembly-receipt.json');
  const priorBytes=fs.readFileSync(priorPath);
  const hostBefore=read(stage,HOST);
  run('stage_m04_studio_candidate.cjs',[src,stage,priorPath,out,commit],true,/PASS M04 exact staged composition/);
  const info=JSON.parse(read(out,'m04-assembly-receipt.json'));
  const old=JSON.parse(priorBytes);
  const final=read(out,HOST);
  assert.deepEqual(JSON.parse(read(out,'pre-m04-assembly-receipt.json')),old);
  assert.equal(info.pre_m04_host_sha256,sha(hostBefore));
  assert.equal(info.m04_sources_sha256[HOST],sha(final));
  assert.equal(info.m08_sources_sha256[HOST],sha(final));
  assert.equal(info.m07_inspection_sources_sha256[HOST],sha(final));
  assert.equal(m04.applyOverlay(final.toString(),true),hostBefore.toString());
  assert.deepEqual(read(stage,HOST),hostBefore);
  assert.deepEqual(fs.readFileSync(priorPath),priorBytes);
  for(const p of M04.filter(p=>p!==HOST))assert.deepEqual(read(out,p),read(src,p));
  for(const group of ['m07_inspection_sources_sha256','m08_sources_sha256']){
    for(const p of Object.keys(old[group]).filter(p=>p!==HOST))assert.equal(info[group][p],old[group][p]);
  }
  const manifestTest=spawnSync('python3',[path.join(src,'tools/test_m04_pages_manifest.py'),stage,out],{encoding:'utf8'});
  assert.equal(manifestTest.status,0,manifestTest.stdout+manifestTest.stderr);
  console.log(manifestTest.stdout.trim());
  let rejected=0;
  function reject(label,mutate,restore,pattern){
    mutate();
    const target=path.join(tmp,'reject-'+label);
    try{run('stage_m04_studio_candidate.cjs',[src,stage,priorPath,target,commit],false,pattern);assert.equal(fs.existsSync(target),false);rejected++;}
    finally{restore();}
  }
  reject('host',()=>write(stage,HOST,Buffer.concat([hostBefore,Buffer.from('\n# altered')])),()=>write(stage,HOST,hostBefore),/staged M08 host differs/);
  const m08Model=SOURCES[0],original=read(stage,m08Model);
  reject('model',()=>write(stage,m08Model,Buffer.concat([original,Buffer.from('\n# altered')])),()=>write(stage,m08Model,original),/staged source differs/);
  const badReceipts=[
    {...old,source_commit:'0'.repeat(40)},
    {...old,m08_revision:'V1.4'},
    {...old,m04_revision:'V1.3'},
    {...old,m08_sources_sha256:{}},
    {...old,m08_sources_sha256:{...old.m08_sources_sha256,[HOST]:'0'.repeat(64)}},
    {...old,m07_inspection_sources_sha256:{...old.m07_inspection_sources_sha256,unexpected:'0'.repeat(64)}}
  ];
  for(const [i,bad] of badReceipts.entries())reject('receipt-'+i,()=>fs.writeFileSync(priorPath,JSON.stringify(bad)),()=>fs.writeFileSync(priorPath,priorBytes),/invalid prior|prior source differs/);
  run('stage_m04_studio_candidate.cjs',[src,stage,priorPath,out,commit],false,/output exists/);rejected++;
  run('stage_m04_studio_candidate.cjs',[src,stage,priorPath,path.join(tmp,'wrong-commit'),'0'.repeat(40)],false,/checkout mismatch/);rejected++;
  assert.equal(rejected,10);
  console.log('PASS M04 production staging: exact tracked source, immutable input, reconciled receipts, 10 negative fixtures');
}finally{fs.rmSync(tmp,{recursive:true,force:true});}
