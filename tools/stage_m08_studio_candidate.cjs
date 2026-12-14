'use strict';
// Offline assembly receipt only. The caller supplies a new output directory;
// neither the original template nor the M07 staged host is overwritten.
const SOURCES=['M08SurfaceDroneV1','M08StudioControlsV1','M08StudioFrameV1','M07StudioFrameV16','CampUnifiedStudioAdapterV1'].map(x=>'scripts/ui/'+x+'.gd');
const M07_SOURCES=['M07LandingShipV1','M07StudioControlsV1','M07InspectionFinishV16','M07InspectionDamageV16','M07InspectionMechanismsV16','M07InspectionSurfaceV16','M07StudioFrameV16','CampUnifiedStudioAdapterV1'].map(x=>'scripts/ui/'+x+'.gd');
const HOST=SOURCES.at(-1);
function compose(base,staged,m07,m08){
  const expected=m07.applyOverlay(base,m07.CHANGES);
  if(staged!==expected)throw Error('M07 staged host differs from exact overlay output');
  const out=m08.applyOverlay(staged,m08.CHANGES);
  const reverse=m07.applyOverlay(m08.applyOverlay(base,m08.CHANGES),m07.CHANGES);
  if(out!==reverse||m08.applyOverlay(out,m08.CHANGES,true)!==staged||
    m07.applyOverlay(out,m07.CHANGES,true)!==m08.applyOverlay(base,m08.CHANGES))throw Error('overlay composition is not reversible');
  return out;
}
function main(args){
  const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
  const sha=data=>crypto.createHash('sha256').update(data).digest('hex');
  if(args.length!==4)throw Error('usage: node tools/stage_m08_studio_candidate.cjs SOURCE_ROOT M07_STAGED_ROOT NEW_OUTPUT_DIR SOURCE_COMMIT');
  const [src,stage,out]=args.slice(0,3).map(x=>path.resolve(x)),commit=args[3];
  if(!/^[a-f0-9]{40}$/.test(commit)||fs.existsSync(out))throw Error('invalid source commit or output exists');
  const git=require('node:child_process').execFileSync;
  const actual=git('git',['-C',src,'rev-parse','HEAD'],{encoding:'utf8'}).trim();
  if(actual!==commit)throw Error('source checkout identity mismatch');
  const tracked=[...new Set([...SOURCES.slice(0,4),...M07_SOURCES.filter(p=>p!==HOST),'scripts/publishing/CampUnifiedStudioAdapterV1.gd.txt','tools/prepare_m07_v16_studio_overlay.cjs','tools/prepare_m08_studio_overlay.cjs'])];
  if(git('git',['-C',src,'status','--porcelain','--',...tracked],{encoding:'utf8'}).trim())throw Error('dirty staged source inputs');
  const read=(root,p)=>fs.readFileSync(path.join(root,p));
  const m07=require(path.join(src,'tools/prepare_m07_v16_studio_overlay.cjs'));
  const m08=require(path.join(src,'tools/prepare_m08_studio_overlay.cjs'));
  const base=read(src,'scripts/publishing/CampUnifiedStudioAdapterV1.gd.txt').toString('utf8');
  const prior=read(stage,HOST).toString('utf8');
  const host=compose(base,prior,m07,m08);
  const data=new Map();
  for(const p of M07_SOURCES){
    if(p===HOST)continue;
    const bytes=read(stage,p);
    if(!bytes.equals(read(src,p)))throw Error('M07 staged dependency differs: '+p);
    data.set(p,bytes);
  }
  for(const p of SOURCES.slice(0,3))data.set(p,read(src,p));
  data.set(HOST,Buffer.from(host));
  const identity=paths=>Object.fromEntries(paths.map(p=>[p,sha(data.get(p))]));
  const receipt={source_commit:commit,m08_revision:'V1.7',m08_tactical_revision:'V1.3',m08_entry:'?unidad=m08',
    m08_sources_sha256:identity(SOURCES),m07_inspection_sources_sha256:identity(M07_SOURCES),
    previous_m07_host_sha256:sha(Buffer.from(prior)),status:'offline-candidate-not-exported'};
  fs.mkdirSync(out);
  for(const [p,bytes] of data){
    const dest=path.join(out,p);
    fs.mkdirSync(path.dirname(dest),{recursive:true});
    fs.writeFileSync(dest,bytes,{flag:'wx'});
  }
  fs.writeFileSync(path.join(out,'m08-assembly-receipt.json'),JSON.stringify(receipt,null,2)+'\n',{flag:'wx'});
  console.log('PASS M08 exact composition; M07 and M08 share final assembled host SHA; no export or deployment');
}
module.exports={SOURCES,M07_SOURCES,HOST,compose};
if(require.main===module)main(process.argv.slice(2));
