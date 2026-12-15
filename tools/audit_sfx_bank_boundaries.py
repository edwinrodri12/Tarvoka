#!/usr/bin/env python3
"""Audit every real PCM boundary and create equal-gain rotor listening fixtures.
No runtime assets are modified; the listening files are diagnostic only.
"""
import argparse
import io
import json
import math
import struct
import zipfile
from pathlib import Path
from audit_sfx_loop_center import (audit, identity, metrics, require, sha,
                                   unpack_wav, wav_bytes, RATE, MECHANICAL, ENVIRONMENTAL)
from audit_sfx_loop_seam import analyze, seam_stats, flagged

CENTERED = '6344011b783f73b41476f7f46f64b3635de8afbb6c4924585816ede61588241b'
EXPERIMENT = 'a1e1c42fa953d049e7c301788c8c907704284c7e43178970143d82512093ef17'
FADE = 441  # 20 ms; only the exterior of the listening fixture
REPEATS = 5
DIVISOR = 4  # identical -12.04 dB sample gain, no normalization


def shot_boundary(samples):
    require(len(samples) >= 128, 'short one-shot')
    def rms(seq):
        return math.sqrt(math.fsum(x*x for x in seq)/len(seq))/32768
    return {'first_s16':samples[0], 'last_s16':samples[-1],
            'first64_rms_fs':rms(samples[:64]), 'last64_rms_fs':rms(samples[-64:])}


def round_div(n, d):
    require(d > 0, 'invalid divisor')
    return (-1 if n < 0 else 1)*((2*abs(n)+d)//(2*d))


def audition(samples):
    require(len(samples) > 2*FADE, 'short audition loop')
    repeated = samples*REPEATS
    scaled = [round_div(x,DIVISOR) for x in repeated]
    for i in range(FADE):
        scaled[i] = round_div(scaled[i]*i,FADE-1)
        scaled[-1-i] = round_div(scaled[-1-i]*i,FADE-1)
    require(scaled[FADE:-FADE] == [round_div(x,DIVISOR) for x in repeated[FADE:-FADE]], 'interior audition changed')
    require(scaled[0] == scaled[-1] == 0, 'outer fade failed')
    return wav_bytes(struct.pack('<'+'h'*len(scaled),*scaled))


def inventory(wavs):
    out = {}
    for name,data in sorted(wavs.items()):
        pcm, _ = unpack_wav(data)
        out[name[:-4]] = {'bytes':len(pcm),'pcm_sha256':sha(pcm)}
    return out


def run(source):
    center_report, centered = audit(source)
    seam_report, experiment = analyze(source)
    with zipfile.ZipFile(source) as z:
        original = {name:z.read(name) for name in z.namelist()}
    a,b,c = [inventory(w) for w in (original,centered,experiment)]
    require(identity(a)==center_report['source_pcm_identity_sha256'] and identity(b)==CENTERED and identity(c)==EXPERIMENT, 'bank identity mismatch')
    require(set(a)==set(b)==set(c) and len(a)==67, 'bank inventory mismatch')
    require({k for k in a if a[k]!=b[k]}==MECHANICAL, 'unexpected centered delta')
    require({k for k in b if b[k]!=c[k]}=={'rotor_light'}, 'unexpected seam delta')
    rows={}; shot_count=0; env_count=0; flagged_original=[]
    for cue in sorted(a):
        name=cue+'.wav'
        _,x=unpack_wav(original[name]); _,y=unpack_wav(centered[name]); _,z=unpack_wav(experiment[name])
        require(len(x)==len(y)==len(z), 'duration changed '+cue)
        require(all(metrics(v)['fullscale_samples']==0 and metrics(v)['peak']<.8 for v in (x,y,z)), 'peak regression '+cue)
        row={'frames':len(x),'original_pcm_sha256':a[cue]['pcm_sha256'],'centered_pcm_sha256':b[cue]['pcm_sha256'],'experiment_pcm_sha256':c[cue]['pcm_sha256']}
        if cue in MECHANICAL|ENVIRONMENTAL:
            row['type']='mechanical' if cue in MECHANICAL else 'environmental'
            row['original']=seam_stats(x); row['centered']=seam_stats(y); row['experimental']=seam_stats(z)
            if flagged(row['original']): flagged_original.append(cue)
            if cue in ENVIRONMENTAL:
                env_count+=1
                require(x==y==z and not flagged(row['original']), 'environmental review required '+cue)
        else:
            shot_count+=1; row['type']='one_shot'; row['boundary']=shot_boundary(x)
            require(x==y==z and x[0]==x[-1]==0, 'one-shot boundary review required '+cue)
        rows[cue]=row
    require(shot_count==49 and env_count==8 and flagged_original==['rotor_light'], 'boundary review inventory changed')
    listening={}
    for label,wavs in [('V32_original',original),('V33_centered',centered),('V33_seam_experiment',experiment)]:
        _,s=unpack_wav(wavs['rotor_light.wav']); data=audition(s)
        listening[label+'.wav']=data
    # Verify generated listening fixtures as separate long-form WAVs.
    # They intentionally exceed the ten-second bank importer limit only if
    # the repeat count changes; the current five repeats are 9 seconds.
    listening_rows={}
    for name,data in listening.items():
        pcm,s=unpack_wav(data)
        require(len(s)==39690*REPEATS and s[0]==s[-1]==0, 'invalid listening fixture')
        joins=[abs(s[i*39690]-s[i*39690-1]) for i in range(1,REPEATS)]
        listening_rows[name]={'sha256':sha(data),'pcm_sha256':sha(pcm),'frames':len(s),'internal_join_jumps_s16':joins}
    require(all(j==0 for j in listening_rows['V33_seam_experiment.wav']['internal_join_jumps_s16']), 'experimental repeat join changed')
    report={'schema':1,'status':'OFFLINE_BOUNDARY_AND_LISTENING_FIXTURES_ONLY','source_artifact':center_report['source_artifact'],'source_zip_sha256':center_report['source_zip_sha256'],'bank_identities':{'original':identity(a),'centered':identity(b),'experimental':identity(c)},'cues':67,'mechanical_loops':10,'environmental_loops':env_count,'one_shots':shot_count,'one_shots_zero_endpoints':shot_count,'environmental_flagged':0,'heuristic_flagged_original':flagged_original,'sample_rate':RATE,'listening':{'gain_divisor':DIVISOR,'repeats':REPEATS,'outer_fade_samples':FADE,'files':listening_rows},'native_tested':False,'listening_approved':False,'release_approved':False,'rows':rows}
    return report,listening


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('source',type=Path);p.add_argument('report',type=Path);p.add_argument('--listening-zip',type=Path)
    args=p.parse_args();report,listening=run(args.source)
    payload=json.dumps(report,indent=2,sort_keys=True,allow_nan=False)+'\n'
    with args.report.open('x',encoding='utf-8') as f:f.write(payload)
    if args.listening_zip:
        with zipfile.ZipFile(args.listening_zip,'x',compression=zipfile.ZIP_DEFLATED) as z:
            for name,data in sorted({**listening,'receipt.json':payload.encode()}.items()):
                info=zipfile.ZipInfo(name,date_time=(1980,1,1,0,0,0));info.compress_type=zipfile.ZIP_DEFLATED
                z.writestr(info,data)
    print('PASS archived PCM: 49 zero-endpoint one-shots, 8 unchanged environmental loops, 10 mechanical loops, 3 rotor listening fixtures; offline only')


if __name__=='__main__':main()
