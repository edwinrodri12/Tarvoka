'use strict';
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const {synth} = require('./generate_service_candidates.cjs');
const dir = process.argv[2] || __dirname;
const receipt = JSON.parse(fs.readFileSync(path.join(dir,'receipt.json'),'utf8'));
const pins = {
    construction: ['cf021d13353294eff66efc1d07f67e283a7690d2f0404b8a8b081cd9fd4cff46',20727],
    production: ['738e6fed4aa6f45b34365f3b32f33db9b73e7aaa2d743d24a3a3e2c4b0947550',23814]
};
const digest = raw => crypto.createHash('sha256').update(raw).digest('hex');
assert.equal(receipt.release_approved,false);
assert.deepEqual(receipt.rows.map(r=>r.kind),Object.keys(pins));
assert.throws(()=>synth('unknown'),/Unknown cue/);
for (const [kind,[hash,frames]] of Object.entries(pins)) {
    const raw = fs.readFileSync(path.join(dir,kind+'.wav'));
    const made = synth(kind);
    assert.equal(digest(raw),hash);
    assert.deepEqual(Buffer.from(made.out),raw);
    assert.deepEqual(Buffer.from(synth(kind).out),raw);
    assert.equal(raw.length,44+2*frames);
    assert.equal(raw.toString('ascii',0,4),'RIFF');
    assert.equal(raw.toString('ascii',8,16),'WAVEfmt ');
    assert.equal(raw.readUInt32LE(4),raw.length-8);
    assert.equal(raw.readUInt16LE(20),1);
    assert.equal(raw.readUInt16LE(22),1);
    assert.equal(raw.readUInt32LE(24),22050);
    assert.equal(raw.readUInt16LE(34),16);
    assert.equal(raw.toString('ascii',36,40),'data');
    assert.equal(raw.readUInt32LE(40),frames*2);
    assert.equal(raw.readInt16LE(44),0);
    assert.equal(raw.readInt16LE(raw.length-2),0);
    let sum=0, sq=0, peak=0, clipped=0, delta=0, previous=0;
    for(let i=44;i<raw.length;i+=2){
        const x=raw.readInt16LE(i);sum+=x;sq+=x*x;peak=Math.max(peak,Math.abs(x));
        clipped+=Number(x===-32768||x===32767);delta=Math.max(delta,Math.abs(x-previous));previous=x;
    }
    assert.equal(clipped,0);
    assert.ok(peak>=16000 && peak<=18000);
    assert.ok(Math.abs(sum/frames)<1);
    assert.ok(Math.sqrt(sq/frames)>1000);
    assert.ok(delta<32768);
    const row=receipt.rows.find(r=>r.kind===kind);
    assert.equal(row.sha256,hash);assert.equal(row.frames,frames);assert.equal(row.rate,22050);
    assert.equal(row.peak,peak/32768);assert.equal(row.rms,Math.sqrt(sq/frames)/32768);assert.equal(row.dc,sum/frames/32768);
    console.log(`PASS ${kind}: ${frames} samples, exact source and WAV, peak=${peak}, no clipping`);
}
assert.notEqual(pins.construction[0],pins.production[0]);
console.log('PASS service audition candidates: deterministic synthesis, original WAV identity, PCM bounds; no artistic approval');
