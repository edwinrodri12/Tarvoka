'use strict';
// Immutable evidence replay for the reference overlay, not a production/UI gate.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const {requireSignal, requireQuiet} = require('./studio_sfx_web_probe.cjs');
const SOURCE = 'b9b546bcf1221b4580e8741451c9d66583112ac3';
const hash = data => crypto.createHash('sha256').update(data).digest('hex');
const expected = [
  ['music_zero',0,100,0,100], ['fx',1,100,0,100,true],
  ['master_zero',0,0,0,100], ['fx',0,0,0,100,false],
  ['master_full',0,100,0,100], ['fx',1,100,0,100,true],
  ['effects_zero',0,100,0,0], ['music_full',1,100,100,0],
  ['music_zero',0,100,0,0], ['fx',0,100,0,0,false],
  ['env',1,100,0,0], ['master_zero',0,0,0,0],
  ['master_full',0,100,0,0], ['env',1,100,0,0],
  ['stop',0,100,0,0], ['prior',1,100,0,0],
  ['master_zero',1,0,0,0], // unrelated QA bus intentionally remains audible
  ['stop',0,0,0,0], ['master_full',0,100,0,0],
  ['effects_full',0,100,0,100], ['fx',1,100,0,100,true],
  ['stop',0,100,0,100]
];
const owned=['TarvokaAmbience','TarvokaEffects','TarvokaMaster','TarvokaMusic','TarvokaSFX'];
function audit(root, receipt) {
  const ev=path.join(root,'evidence');
  const read=name=>fs.readFileSync(path.join(ev,name));
  assert.equal(receipt.status,'PASS_REFERENCE_ONLY');
  assert.equal(receipt.source_commit,SOURCE);
  assert.equal(read('source-commit.txt').toString().trim(),SOURCE);
  assert.equal(receipt.bundle_sha256,hash(fs.readFileSync(path.join(root,'site/index.pck'))));
  assert.equal(receipt.reports.length,2);
  let quiet=0, signal=0, peak=0;
  const files=new Set();
  for(const [j,name,width,height,touch] of [[0,'desktop',640,480,false],[1,'touch',800,600,true]]) {
    const group=receipt.reports[j];
    assert.deepEqual([group.name,group.width,group.height,group.touch],[name,width,height,touch]);
    assert.equal(group.rows.length,expected.length);
    const unlock=JSON.parse(read(name+'-unlock.json'));
    assert.equal(unlock.mode,'worklet'); requireSignal(unlock);
    for(const [i,row] of group.rows.entries()) {
      const [action,audible,master,music,effects,accepted]=expected[i];
      const filename=name+'-'+String(i).padStart(2,'0')+'-'+action+'.json';
      assert.equal(row.filename,filename); assert(!files.has(filename)); files.add(filename);
      assert.equal(row.action,action); assert.equal(row.audible,Boolean(audible));
      const state=row.state, p={master,music,effects};
      assert.equal(state.serial,i+2); assert.equal(state.action,action);
      assert.deepEqual(state.preferences,p);
      assert.equal(state.ok,true); assert.equal(state.master_unchanged,true); assert.equal(state.prior_unchanged,true);
      assert.equal(state.standalone_fx,73); assert.equal(state.effective_fx,effects);
      if(accepted!==undefined) assert.equal(state.accepted,accepted);
      const routes=state.routes;
      assert.deepEqual(Object.keys(routes).sort(),owned);
      assert.equal(new Set(owned.map(k=>routes[k].index)).size,owned.length);
      for(const k of owned) {
        assert(Number.isInteger(routes[k].index)&&routes[k].index>0);
        assert.equal(routes[k].send,k==='TarvokaMaster'?'Master':'TarvokaMaster');
      }
      assert.equal(routes.TarvokaSFX.muted,master===0||effects===0);
      assert.equal(routes.TarvokaAmbience.muted,master===0);
      const data=read(filename); assert.equal(hash(data),row.sha256);
      const raw=JSON.parse(data); assert.equal(raw.mode,'worklet');
      const calculated=audible?requireSignal(raw):requireQuiet(raw,{requireActive:true});
      assert.deepEqual(calculated,row.summary);
      assert(calculated.peak<=1);
      if(audible) signal++; else {assert.equal(calculated.peak,0); quiet++;}
      peak=Math.max(peak,calculated.peak);
    }
  }
  const actual=fs.readdirSync(ev).filter(n=>/^(desktop|touch)-\d{2}-.*\.json$/.test(n)).sort();
  assert.deepEqual(actual,[...files].sort());
  return {status:'PASS_REFERENCE_ARCHIVE_ONLY',source:SOURCE,bundle_sha256:receipt.bundle_sha256,windows:files.size,quiet,signal,peak};
}
if(require.main===module) {
  const root=process.argv[2]; assert(root,'archive directory required');
  const receipt=JSON.parse(fs.readFileSync(path.join(root,'evidence/receipt.json')));
  const result=audit(root,receipt);
  for(const mutate of [
    x=>x.source_commit='wrong',x=>x.bundle_sha256='wrong',
    x=>x.reports.pop(),x=>x.reports[0].rows.pop(),
    x=>x.reports[0].rows[1].sha256='wrong',
    x=>x.reports[0].rows[2].state.preferences.master=100,
    x=>x.reports[1].rows[16].audible=false,
    x=>x.reports[1].rows[0].summary.peak=1,
    x=>x.reports[0].rows[4].state.routes.TarvokaSFX.send='Master'
  ]) {
    const altered=structuredClone(receipt); mutate(altered);
    assert.throws(()=>audit(root,altered),'negative mutation accepted');
  }
  result.rejected_mutations=9;
  console.log(JSON.stringify(result,null,2));
}
module.exports={audit};
