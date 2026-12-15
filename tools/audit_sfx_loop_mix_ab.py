#!/usr/bin/env python3
"""Replay private native Master A/B samples; never authorize release.
Also measure a deterministic offline sum of actual v32/v33 PCM at budget 1.
The offline model omits device, Godot resampling, effects and gain ramps.
"""
import argparse
from array import array
import hashlib
import json
import math
from pathlib import Path
import sys
import wave
import io
import zipfile

from audit_sfx_loop_center import SOURCE_ZIP, MECHANICAL, audit

CANDIDATE_ZIP = 'fb51a15f5f07c1d91f0681dcdebce14477eeefa5b9bf497916faa1ebea1695c4'
CUES = sorted(MECHANICAL)
RATE = 22050
FRAMES = {cue: 39690 for cue in CUES}
FRAMES['drone_rotor'] = 30869
SCOPE = 'native Master A/B, private cache substitution, not physical speaker or Web'


def require(ok, msg):
    if not ok:
        raise ValueError(msg)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def decode(raw, code):
    result = array(code)
    result.frombytes(raw)
    if sys.byteorder != 'little':
        result.byteswap()
    return result


def number(x):
    return type(x) in (int, float) and math.isfinite(x)


def rounded(x):
    return math.floor(x + .5)


def unique_json(path):
    def pairs(items):
        result = {}
        for key, value in items:
            require(key not in result, 'duplicate JSON key: '+key)
            result[key] = value
        return result
    def bad(value):
        raise ValueError('nonfinite JSON: '+value)
    return json.loads(path.read_text(), object_pairs_hook=pairs, parse_constant=bad)


def stats(data, start, count):
    require(type(start) is int and type(count) is int and start >= 0 and count > 0 and 2*(start+count) <= len(data), 'invalid sample interval')
    values = data[2*start:2*(start+count)]
    require(all(math.isfinite(v) for v in values), 'nonfinite capture')
    mean = math.fsum(values)/len(values)
    ac = math.sqrt(math.fsum((v-mean)**2 for v in values)/len(values))
    delta = max((abs(values[i]-values[i-2]) for i in range(2,len(values))), default=0.)
    return {'mean':mean,'ac_rms':ac,'peak':max(abs(v) for v in values),'max_delta':delta}


def compare_stats(expected, actual, label):
    require(type(expected) is dict and expected.keys()==actual.keys(), 'wrong metrics '+label)
    require(all(number(expected[k]) and math.isclose(expected[k],v,rel_tol=1e-6,abs_tol=1e-8) for k,v in actual.items()), 'raw capture differs '+label)


def read_window(root, row):
    mode, cue = row['mode'], row['name']
    require(mode in ('v32','v33') and cue in CUES+['mixed'], 'unknown window')
    filename = f'{mode}_{cue}.f32le'
    require(row['file']==filename, 'invalid raw filename')
    rate = row['rate']
    require(number(rate) and 22050 <= rate <= 192000, 'invalid mixer rate')
    count, start, steady, stop, tail = [row[k] for k in ('frames','steady_start','steady_count','stop_frame','tail_count')]
    require(all(type(v) is int for v in (count,start,steady,stop,tail)), 'invalid frame type')
    expect = rounded(2*rate) if cue=='mixed' else rounded(2*FRAMES[cue]*rate/RATE)
    require(steady==expect and tail==rounded(.12*rate) and start>=.2*rate and stop>=start+steady and count-stop>=.25*rate and count<=8*rate, 'invalid window timing')
    p = root/filename
    require(p.is_file() and not p.is_symlink() and p.stat().st_size==8*count, 'missing/truncated capture')
    raw = p.read_bytes()
    data = decode(raw,'f')
    intervals={'whole':(0,count),'start':(0,start),'steady':(start,steady),'stop':(stop,count-stop),'tail':(count-tail,tail)}
    actual={k:stats(data,*v) for k,v in intervals.items()}
    for k,v in actual.items():
        compare_stats(row[k],v,filename+' '+k)
    require(actual['whole']['peak']<=.90 and actual['steady']['ac_rms']>=.0003 and actual['start']['peak']>=.001, 'signal/headroom failure '+filename)
    require(actual['tail']['peak']<=.0001, 'stop is not quiet '+filename)
    return dict(row,**actual,sha256=sha(raw))


def compare_pair(before, after):
    old, new = before['steady'], after['steady']
    require(abs(old['mean'])>=.003 and abs(new['mean'])<=.001 and abs(new['mean'])<=abs(old['mean'])*.10, 'actual DC reduction not established '+before['name'])
    require(old['ac_rms']>0 and abs(new['ac_rms']-old['ac_rms'])<=old['ac_rms']*.05, 'AC level changed '+before['name'])


def native(root, *, require_channel_proof=False, reference=None):
    report=unique_json(root/'ab.json')
    require(type(report.get('schema')) is int and report['schema'] in (1,2) and type(report.get('failures')) is int and report['failures']==0 and report.get('scope')==SCOPE, 'native report not successful')
    if require_channel_proof:
        require(report['schema']==2, 'new actual PCM input and stereo proof required')
    rows=report['windows']
    expected=[(mode,cue) for cue in CUES+['mixed'] for mode in ('v32','v33')]
    require([(r['mode'],r['name']) for r in rows]==expected, 'incomplete or reordered A/B inventory')
    require({p.name for p in root.glob('*.f32le')}=={f'{m}_{c}.f32le' for m,c in expected}, 'raw inventory differs')
    actual=[read_window(root,r) for r in rows]
    require(len({r['rate'] for r in actual})==1, 'mixer rate changed between windows')
    for i in range(0,20,2):
        compare_pair(actual[i],actual[i+1])
    result = {'schema':report['schema'],'status':'PASS_NATIVE_CAPTURE_INTEGRITY_ONLY','source_provenance_verified':False,'release_approved':False,'windows':actual}
    if report['schema']==2:
        from audit_sfx_loop_channels import reference_rows, verify
        path = reference if reference is not None else Path(__file__).resolve().parents[1]/'qa/sfx-mechanical-loop-centering.json'
        result['channel_proof'] = verify(root, actual, reference_rows(path.read_bytes()))
    return result


def samples(z, cue):
    with wave.open(io.BytesIO(z.read(cue+'.wav'))) as w:
        require((w.getnchannels(),w.getsampwidth(),w.getframerate(),w.getnframes())==(1,2,RATE,FRAMES[cue]), 'WAV metadata differs '+cue)
        return decode(w.readframes(w.getnframes()),'h')


def offline(reference, candidate):
    original_report, expected_wavs = audit(reference)
    require(sha(candidate.read_bytes())==CANDIDATE_ZIP,'candidate ZIP identity mismatch')
    # Compare actual candidate bytes to regenerated verified originals, not a
    # guessed offset or a second unpinned source.
    with zipfile.ZipFile(reference) as old, zipfile.ZipFile(candidate) as new:
        require(len(new.infolist())==67 and new.testzip() is None and set(new.namelist())==set(expected_wavs), 'candidate archive inventory')
        require(all(new.read(name)==data for name,data in expected_wavs.items()),'candidate differs from offline regeneration')
        originals=[samples(old,cue) for cue in CUES]
        centered=[samples(new,cue) for cue in CUES]
    phases=[]
    count=RATE*8
    # Ten equal gains at budget 1.0. Deterministic asynchronous offsets;
    # accumulate exact signed integer samples before applying common gain.
    # All 32 phases are actual sample-domain sums, not native playback.
    for trial in range(32):
        offsets=[(19731+trial*7919+i*104729+trial*i*1543)%len(v) for i,v in enumerate(originals)]
        before=[0]*count
        after=[0]*count
        for v,w,offset in zip(originals,centered,offsets):
            n=len(v)
            for i in range(count):
                j=(i+offset)%n
                before[i]+=v[j]
                after[i]+=w[j]
        difference=before[0]-after[0]
        require(all(x-y==difference for x,y in zip(before,after)), 'mixed AC samples changed')
        def summary(values):
            mean=math.fsum(values)/count
            return {'mean':mean/(32768*10),'peak':max(abs(v) for v in values)/(32768*10),'ac_rms':math.sqrt(math.fsum((v-mean)**2 for v in values)/count)/(32768*10)}
        a,b=summary(before),summary(after)
        require(math.isclose(a['ac_rms'],b['ac_rms'],rel_tol=1e-12),'mixed AC RMS differs')
        phases.append({'trial':trial,'offsets':dict(zip(CUES,offsets)),'v32':a,'v33':b})
    return {'schema':1,'status':'PASS_OFFLINE_SAMPLE_SUM_ONLY','source_pcm_identity_sha256':original_report['source_pcm_identity_sha256'],'candidate_pcm_identity_sha256':original_report['candidate_pcm_identity_sha256'],'source_zip_sha256':SOURCE_ZIP,'candidate_zip_sha256':CANDIDATE_ZIP,'rate':RATE,'samples_per_phase':count,'voice_gain':.1,'phases':phases,'native_tested':False,'release_approved':False}


def main():
    p=argparse.ArgumentParser(description=__doc__)
    sub=p.add_subparsers(dest='mode',required=True)
    n=sub.add_parser('native');n.add_argument('root',type=Path);n.add_argument('output',type=Path)
    n.add_argument('--require-channel-proof',action='store_true')
    n.add_argument('--reference',type=Path)
    o=sub.add_parser('offline');o.add_argument('reference',type=Path);o.add_argument('candidate',type=Path);o.add_argument('output',type=Path)
    args=p.parse_args()
    result=native(args.root,require_channel_proof=args.require_channel_proof,reference=args.reference) if args.mode=='native' else offline(args.reference,args.candidate)
    with args.output.open('x') as f:
        json.dump(result,f,indent=2,sort_keys=True,allow_nan=False);f.write('\n')
    print(result['status'])
    if 'channel_proof' in result:
        print(result['channel_proof']['status'])

if __name__=='__main__':
    main()
