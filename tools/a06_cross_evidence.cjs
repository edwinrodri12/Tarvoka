'use strict';
// Offline cross-check of independently audited A06 evidence. No publishing.
// This validates receipts, not artistic quality, actual PNGs or device FPS.
const ANGLES=['front','rear','left','right','top','bottom','three_quarter'];
const RASTERS=[...ANGLES,'repaired','load_d0','move_d0','impact_d1','idle_d2','idle_d3','destroy_d4'];
const ART=[...Array.from({length:8},(_,i)=>'faction_'+i),'faction_restored',
  ...Array.from({length:8},(_,i)=>'orbit_'+String(i*45).padStart(3,'0')),
  ...['rotor','gear','nose','ramp'].map(x=>'macro_'+x),...['6','8','13'].map(x=>'lod_'+x),
  ...['a06','bastion'].flatMap(role=>ANGLES.map(x=>role+'_'+x))];
const SUITES=['test_a06_transport','test_a06_a08_shared_staging','test_a06_tactical_representation',
  'test_a06_tactical_batch','test_a06_battle_receipts','test_a06_live_map','test_a08_production',
  'test_m08_tactical_model_v1','test_m08_confirmed_motion_v1','test_m08_live_map_v1',
  'test_a06_m08_mixed_board','test_a04_shared_studio_tactical','test_a04_confirmed_actions'].map(x=>'tests/'+x+'.gd');
const SHARED=['A06TransportHelicopterV1','BastionStudioAdapter','UnitModels3D'].map(x=>'scripts/ui/'+x+'.gd');
const HASH_KEYS=['a06_source_sha256','a06_adapter_sha256','a06_factory_sha256'];
const TRACE=['a06_load','a06_move','damage_4','damage_0','a06_lod6','a06_lod8','a06_lod13'];
function check(ok,msg){if(!ok)throw Error(msg);}
function hex(x,len){return typeof x==='string'&&x.length===len&&/^[a-f0-9]+$/.test(x);}
function same(a,b){return JSON.stringify(a)===JSON.stringify(b);}
function keys(obj,expected){return obj&&same(Object.keys(obj).sort(),expected.slice().sort());}
function hashes(obj,expected){return keys(obj,expected)&&Object.values(obj).every(x=>hex(x,64));}
function audit(native,matrix,art,web,expected,verifyEntry){
  check(hex(expected.staging,40)&&hex(expected.art,40)&&hashes(expected.shared,SHARED),'Independent exact source identity required');
  check(Array.isArray(expected.treeDiff)&&expected.treeDiff.every(x=>x==='.github/workflows/a06-native-art-evidence.yml'),'Art and staging trees differ beyond review workflow');
  check(native.status==='native_pass'&&native.source_commit===expected.staging&&matrix.source_commit===expected.staging,'Wrong or unsuccessful native receipt');
  check(typeof native.engine==='string'&&native.engine.startsWith('4.3.stable.')&&matrix.engine===native.engine,'Godot engine identity');
  check(Array.isArray(native.suites)&&same(native.suites.map(x=>x[0]),SUITES),'Native suite declaration incomplete');
  check(Array.isArray(matrix.suites)&&same(matrix.suites.map(x=>x.path),SUITES)&&matrix.suites.every(x=>x.passed===true&&x.exit_code===0&&x.engine_error===false&&x.exception===null),'Native suite outcomes incomplete or failed');
  check(keys(matrix.raster_gates,['a06','a08'])&&Object.values(matrix.raster_gates).every(x=>x.passed===true),'Native raster gates');
  check(hashes(native.a06_raster,RASTERS)&&native.a06_raster.three_quarter===native.a06_raster.repaired&&new Set(Object.values(native.a06_raster)).size>=12,'Native raster identities');
  check(art.status==='coverage_pass'&&art.source_commit===expected.art&&art.review_only===true&&art.artistic_approval===false&&art.android_fps_measured===false&&art.frame_count===38&&hashes(art.rgba_sha256,ART),'Art coverage identity');
  check(art.rgba_sha256.faction_0===art.rgba_sha256.faction_restored&&new Set(ART.slice(0,8).map(x=>art.rgba_sha256[x])).size===8,'Art repaint evidence');
  check(keys(art.budgets,['6','8','13']),'Art LOD inventory');
  let prev=0;for(const [lod,limit] of [[6,2700],[8,3800],[13,5800]]){
    const b=art.budgets[lod];check(['triangles','meshes','materials'].every(k=>Number.isInteger(b[k])&&b[k]>0)&&b.triangles>prev&&b.triangles<=limit,'Art LOD budget '+lod);prev=b.triangles;
  }
  const manifest=web.manifest;
  check(manifest&&manifest.source_commit===expected.staging&&manifest.a06==='V1.2 EN REVISION'&&hex(manifest.bundle_sha256,64),'Web manifest identity');
  for(let i=0;i<SHARED.length;i++){
    const path=SHARED[i];check(native.source_sha256?.[path]===expected.shared[path]&&manifest[HASH_KEYS[i]]===expected.shared[path],'Cross-source mismatch: '+path);
  }
  check(web.direct?.sha256===manifest.bundle_sha256&&Number.isSafeInteger(web.direct.bytes)&&web.direct.bytes>0,'Direct web package identity');
  const variants=[['a06',1280,720,false],['helicoptero_transporte',844,390,true]];
  check(Array.isArray(web.reports)&&web.reports.length===2,'Browser variants');
  for(let i=0;i<2;i++){
    const r=web.reports[i],n=r.native;
    check(same([r.alias,r.width,r.height,r.touch],variants[i]),'Browser viewport identity');
    check(r.transfer?.sha256===manifest.bundle_sha256&&r.transfer.bytes===web.direct.bytes,'Browser package identity');
    check(hex(r.initial_png,64)&&hex(r.restored_png,64),'Browser frame hashes');
    verifyEntry(r.initial,13);
    check(n&&n.input===(r.touch?'touch':'mouse')&&same(n.trace?.map(x=>x.key),TRACE)&&n.trace.every((x,j)=>Number.isInteger(x.before)&&x.after===x.before+1&&(j===0||x.before===n.trace[j-1].after)),'Actual native input trace');
    check(Array.isArray(n.lods)&&n.lods.length===3,'Browser LOD receipt');
    n.lods.forEach((x,j)=>verifyEntry(x,[6,8,13][j]));
    check(n.load?.peak_ramp>2&&n.move?.peak_rotor>0.5&&n.wreck?.stage===4&&n.wreck.main_blade===false&&n.wreck.tail_blade===false&&n.wreck.smoke===true&&n.wreck.fire===true&&n.repaired?.stage===0&&n.repaired.main_blade===true&&n.repaired.tail_blade===true&&n.repaired.smoke===false&&n.repaired.fire===false&&n.wreck.actor===n.repaired.actor,'Browser motion and repair');
  }
  return {status:'receipts_consistent_for_visual_review',staging:expected.staging,art:expected.art,native_suites:13,art_frames:38,browser_variants:2,artistic_approval:false,android_runtime_tested:false,publication_verified:false};
}
function main(){
  const fs=require('node:fs'),{execFileSync}=require('node:child_process'),{createHash}=require('node:crypto');
  const {verifyEntry}=require('./a06_webgl_contract.cjs');
  const [staging,artSha,nativePath,matrixPath,artPath,webPath]=process.argv.slice(2);
  check(process.argv.length===8&&hex(staging,40)&&hex(artSha,40),'Usage: node tools/a06_cross_evidence.cjs STAGING ART native/receipt.json native/matrix.json art/audit.json web/receipt.json');
  const git=(args)=>execFileSync('git',args,{maxBuffer:16*1024*1024});
  // Use a direct tree comparison rather than GitHub's merge-base comparison.
  const treeDiff=git(['diff','--name-only',staging,artSha,'--']).toString().trim().split('\n').filter(Boolean);
  const shared=Object.fromEntries(SHARED.map(path=>[path,createHash('sha256').update(git(['show',staging+':'+path])).digest('hex')]));
  const read=path=>JSON.parse(fs.readFileSync(path,'utf8'));
  console.log(JSON.stringify(audit(read(nativePath),read(matrixPath),read(artPath),read(webPath),{staging,art:artSha,treeDiff,shared},verifyEntry),null,2));
}
module.exports={audit,ANGLES,RASTERS,ART,SUITES,SHARED,HASH_KEYS,TRACE};
if(require.main===module){try{main()}catch(e){console.error('A06 cross-evidence failed: '+e.message);process.exitCode=1;}}
