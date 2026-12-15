'use strict';
// Append M04 to the verified M07/M08 Studio. Never modify input files.
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const sha=b=>crypto.createHash('sha256').update(b).digest('hex');
const {SOURCES:M08,M07_SOURCES:M07,HOST,compose}=require('./stage_m08_studio_candidate.cjs');
const M04=['M04FrigateV1','M04StudioControlsV1','M04StudioFrameV1','M07StudioFrameV16','CampUnifiedStudioAdapterV1'].map(x=>'scripts/ui/'+x+'.gd');
const exact=(object,keys)=>object&&Object.keys(object).length===keys.length&&keys.every(k=>Object.hasOwn(object,k)&&/^[a-f0-9]{64}$/.test(object[k]));
function receipt(prior,commit,read,newHost){
  if(!/^[a-f0-9]{40}$/.test(commit)||prior.source_commit!==commit||prior.m08_revision!=='V1.7'||prior.m08_tactical_revision!=='V1.3'||prior.m08_entry!=='?unidad=m08'||prior.m04_revision)throw Error('invalid prior M08 identity');
  if(!exact(prior.m07_inspection_sources_sha256,M07)||!exact(prior.m08_sources_sha256,M08))throw Error('invalid prior source inventory');
  for(const group of [prior.m07_inspection_sources_sha256,prior.m08_sources_sha256]){
    for(const [p,digest] of Object.entries(group))if(sha(read(p))!==digest)throw Error('prior source differs: '+p);
  }
  const final=sha(newHost),old=sha(read(HOST));
  if(final===old)throw Error('unchanged M04 host');
  return {...prior,pre_m04_host_sha256:old,m07_inspection_sources_sha256:{...prior.m07_inspection_sources_sha256,[HOST]:final},m08_sources_sha256:{...prior.m08_sources_sha256,[HOST]:final},m04_sources_sha256:Object.fromEntries(M04.map(p=>[p,p===HOST?final:sha(read(p))])),m04_revision:'V1.3',m04_tactical_revision:'V1.2',m04_entry:'?unidad=m04'};
}
function main(args){
  if(args.length!==5)throw Error('usage: node stage_m04_studio_candidate.cjs SOURCE_ROOT STAGED_ROOT PRIOR_RECEIPT NEW_OUTPUT SOURCE_COMMIT');
  const [src,stage,priorPath,out]=args.slice(0,4).map(p=>path.resolve(p)),commit=args[4];
  if(fs.existsSync(out))throw Error('output exists');
  const git=require('node:child_process').execFileSync;
  if(git('git',['-C',src,'rev-parse','HEAD'],{encoding:'utf8'}).trim()!==commit)throw Error('checkout mismatch');
  const tracked=[...new Set([...M04,...M07,...M08].filter(p=>p!==HOST).concat(['scripts/publishing/CampUnifiedStudioAdapterV1.gd.txt','scripts/publishing/M04InspectionV13.enabled','tools/prepare_m07_v16_studio_overlay.cjs','tools/prepare_m08_studio_overlay.cjs','tools/prepare_m04_studio_overlay.cjs','tools/stage_m08_studio_candidate.cjs','tools/stage_m04_studio_candidate.cjs']))];
  if(git('git',['-C',src,'status','--porcelain','--',...tracked],{encoding:'utf8'}).trim())throw Error('dirty source inputs');
  const read=(root,p)=>fs.readFileSync(path.join(root,p));
  if(read(src,'scripts/publishing/M04InspectionV13.enabled').toString().trim()!=='1.3')throw Error('M04 activation mismatch');
  const m07=require(path.join(src,'tools/prepare_m07_v16_studio_overlay.cjs'));
  const m08=require(path.join(src,'tools/prepare_m08_studio_overlay.cjs'));
  const m04=require(path.join(src,'tools/prepare_m04_studio_overlay.cjs'));
  const base=read(src,'scripts/publishing/CampUnifiedStudioAdapterV1.gd.txt').toString('utf8');
  const oldHost=read(stage,HOST).toString('utf8');
  if(compose(base,m07.applyOverlay(base,m07.CHANGES),m07,m08)!==oldHost)throw Error('staged M08 host differs from exact composition');
  const final=m04.applyOverlay(oldHost);
  if(m04.applyOverlay(final,true)!==oldHost)throw Error('M04 reverse check failed');
  const data=new Map();
  for(const p of [...new Set([...M07,...M08,...M04])]){
    if(p===HOST){data.set(p,Buffer.from(oldHost));continue;}
    const bytes=read(src,p);
    if(!M04.slice(0,3).includes(p)&&!bytes.equals(read(stage,p)))throw Error('staged source differs: '+p);
    data.set(p,bytes);
  }
  const prior=JSON.parse(fs.readFileSync(priorPath,'utf8'));
  const result=receipt(prior,commit,p=>data.get(p),Buffer.from(final));
  fs.mkdirSync(out);
  for(const p of M04){
    const dest=path.join(out,p);
    fs.mkdirSync(path.dirname(dest),{recursive:true});
    fs.writeFileSync(dest,p===HOST?final:data.get(p),{flag:'wx'});
  }
  fs.writeFileSync(path.join(out,'m04-assembly-receipt.json'),JSON.stringify(result,null,2)+'\n',{flag:'wx'});
  fs.writeFileSync(path.join(out,'pre-m04-assembly-receipt.json'),JSON.stringify(prior,null,2)+'\n',{flag:'wx'});
  console.log('PASS M04 exact staged composition: original M07/M08 bytes preserved and shared host identity reconciled');
}
module.exports={M04,receipt};
if(require.main===module)main(process.argv.slice(2));
