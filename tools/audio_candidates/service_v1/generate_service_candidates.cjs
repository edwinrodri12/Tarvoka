'use strict';
// Original procedural candidates: no external recordings or samples.
// Diagnostic only. Never write into assets/audio or the certified V32 bank.
const RATE = 22050;
function synth(kind) {
    const duration = kind === 'construction' ? .94 : kind === 'production' ? 1.08 : 0;
    if (!duration) throw Error('Unknown cue');
    const n = Math.round(RATE * duration), pcm = new Float64Array(n);
    let seed = kind === 'construction' ? 0xa32e16b1 : 0x7bf21c65;
    let lp = 0;
    const noise = () => { seed ^= seed << 13; seed ^= seed >>> 17; seed ^= seed << 5; return (seed >>> 0) / 2147483648 - 1; };
    const tau = 2 * Math.PI;
    const env = (t, rise, decay) => t < 0 ? 0 : (1 - Math.exp(-t / rise)) * Math.exp(-t / decay);
    const hit = (u, white, strength, pitch) => {
        if (u < 0 || u > .27) return 0;
        const ring = Math.sin(tau * pitch * u) + .36 * Math.sin(tau * pitch * 1.47 * u) + .19 * Math.sin(tau * pitch * 2.11 * u);
        return strength * (.58 * env(u, .0009, .026) * white + .38 * env(u, .0016, .047) * ring + .32 * env(u, .0015, .035) * Math.sin(tau * 145 * u));
    };
    for (let i = 0; i < n; i++) {
        const t = i / RATE, white = noise();
        lp += .085 * (white - lp);
        const high = white - lp;
        let x = 0;
        if (kind === 'construction') {
            // Three separate strikes, brief ratchet and final fitted latch.
            x += hit(t - .035, high, .8, 1050) + hit(t - .195, high, .67, 890) + hit(t - .355, high, .72, 1180);
            for (let k = 0; k < 5; k++) x += hit(t - .49 - k * .041, high, .20 + .02 * k, 1580 - 80 * k);
            x += hit(t - .765, high, .92, 710);
        } else {
            // Short machine run-up, subdued pneumatic release and final latch.
            const u = t - .055;
            if (u > 0 && u < .76) {
                const gate = Math.min(1, u / .09, (.76 - u) / .13);
                const phase = tau * (72 * u + 67 * u * u);
                x += gate * (.18 * Math.sin(phase) + .075 * Math.sin(2 * phase) + .040 * Math.sin(3 * phase) + .10 * lp * (1 + .35 * Math.sin(tau * 21 * u)));
            }
            x += hit(t - .025, high, .56, 610) + hit(t - .38, high, .27, 1250);
            x += .24 * env(t - .78, .004, .035) * high;
            x += hit(t - .88, high, .90, 515);
        }
        // Gentle endpoint envelope and DC removal below. No per-event hard clipping.
        const edge = Math.min(1, t / .008, (duration - t) / .035);
        pcm[i] = x * Math.max(0, edge);
    }
    let mean = 0;
    for (const x of pcm) mean += x / n;
    // Remove DC using a tapered correction so both endpoints remain silent.
    let windowSum = 0;
    for (let i = 0; i < n; i++) windowSum += Math.max(0, Math.min(1, i / (RATE * .008), (n - 1 - i) / (RATE * .035)));
    const dc = mean * n / windowSum;
    let peak = 0;
    for (let i = 0; i < n; i++) {
        pcm[i] -= dc * Math.max(0, Math.min(1, i / (RATE * .008), (n - 1 - i) / (RATE * .035)));
        peak = Math.max(peak, Math.abs(pcm[i]));
    }
    const gain = .52 / peak; // conservative one-shot peak; same target, different timbre.
    const out = new Uint8Array(44 + 2 * n), view = new DataView(out.buffer);
    function tag(p, s) { for (let i = 0; i < s.length; i++) out[p+i] = s.charCodeAt(i); }
    tag(0,'RIFF'); view.setUint32(4,out.length-8,true); tag(8,'WAVE'); tag(12,'fmt ');
    view.setUint32(16,16,true); view.setUint16(20,1,true); view.setUint16(22,1,true);
    view.setUint32(24,RATE,true); view.setUint32(28,RATE*2,true); view.setUint16(32,2,true); view.setUint16(34,16,true);
    tag(36,'data'); view.setUint32(40,n*2,true);
    let sum = 0, squares = 0, max = 0;
    for (let i = 0; i < n; i++) {
        const sample = (i === 0 || i === n-1) ? 0 : Math.round(pcm[i] * gain * 32767);
        view.setInt16(44+2*i,sample,true); sum += sample; squares += sample * sample; max = Math.max(max,Math.abs(sample));
    }
    return {out, frames:n, rate:RATE, peak:max/32768, rms:Math.sqrt(squares/n)/32768, dc:sum/n/32768};
}
if (typeof module !== 'undefined') module.exports = {synth};
if (typeof require !== 'undefined' && require.main === module) {
    const fs = require('node:fs'), path = require('node:path'), crypto = require('node:crypto');
    const out = process.argv[2]; if (!out) throw Error('Supply an empty output directory');
    fs.mkdirSync(out, {recursive:true});
    const rows = [];
    for (const kind of ['construction','production']) {
        const {out:raw,...stats} = synth(kind);
        fs.writeFileSync(path.join(out,kind+'.wav'),raw,{flag:'wx'});
        rows.push({kind,...stats,sha256:crypto.createHash('sha256').update(raw).digest('hex')});
    }
    fs.writeFileSync(path.join(out,'receipt.json'),JSON.stringify({scope:'Original procedural audition candidates only',release_approved:false,rows},null,2)+'\n',{flag:'wx'});
    console.log(JSON.stringify(rows));
}
