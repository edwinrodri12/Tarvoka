#!/usr/bin/env python3
"""Offline seam-risk audit of the exact V32 archive and centered V33 PCM.
Candidate is experimental; no engine or perceptual certification is implied.
"""
import argparse
import json
import math
import struct
import zipfile
from pathlib import Path
from audit_sfx_loop_center import audit, identity, metrics, require, sha, unpack_wav, wav_bytes, MECHANICAL

WIDTH = 64  # 2.90 ms at each end; no duration change
RANK = .995
MIN_JUMP = .25


def seam_stats(samples):
    require(len(samples) >= 2*WIDTH+2, 'short loop')
    jumps = [abs(b-a) for a,b in zip(samples, samples[1:])]
    seam = abs(samples[0]-samples[-1])
    return {'jump_s16':seam, 'jump_fs':seam/32768,
            'interior_rank':sum(d<=seam for d in jumps)/len(jumps),
            'interior_max_s16':max(jumps), 'slope_change_s16':abs((samples[1]-samples[0])-(samples[-1]-samples[-2]))}


def flagged(stats):
    return stats['interior_rank']>=RANK and stats['jump_fs']>=MIN_JUMP


def taper(samples):
    require(len(samples)>=2*WIDTH+2, 'short loop')
    result=list(samples)
    delta=samples[0]-samples[-1]
    half=abs(delta)//2
    sign=-1 if delta<0 else 1
    # Exact integer smoothstep, opposite paired corrections; preserves DC.
    den=(WIDTH-1)**3
    for i in range(WIDTH):
        t=WIDTH-1-i
        numerator=half*t*t*(3*(WIDTH-1)-2*t)
        shift=sign*((2*numerator+den)//(2*den))
        result[i]-=shift
        result[-1-i]+=shift
    require(min(result)>=-32768 and max(result)<=32767, 'seam correction would clip')
    return result


def analyze(source):
    centered, wavs=audit(source)
    require(centered['candidate_pcm_identity_sha256']=='6344011b783f73b41476f7f46f64b3635de8afbb6c4924585816ede61588241b','V33 input identity differs')
    rows={}; inventory={}; changed=[]; output=dict(wavs)
    for name,wav in sorted(wavs.items()):
        cue=name[:-4]
        pcm,samples=unpack_wav(wav)
        if cue in MECHANICAL:
            before=seam_stats(samples); adjusted=taper(samples) if flagged(before) else samples
            after=seam_stats(adjusted); modified=adjusted!=samples
            altered=sum(a!=b for a,b in zip(samples,adjusted))
            rms_error=math.sqrt(math.fsum((a-b)**2 for a,b in zip(samples,adjusted))/len(samples))/32768
            m0,m1=metrics(samples),metrics(adjusted)
            require(len(adjusted)==len(samples) and sum(adjusted)==sum(samples), 'length/DC changed: '+cue)
            require(adjusted[WIDTH:-WIDTH]==samples[WIDTH:-WIDTH], 'interior changed: '+cue)
            require(m1['peak']<.8 and m1['fullscale_samples']==0, 'peak/clipping: '+cue)
            require(abs(m1['rms']/m0['rms']-1)<.005, 'RMS regression: '+cue)
            if modified:
                require(after['jump_s16']<=1 and altered<=2*WIDTH, 'seam correction incomplete: '+cue)
                require(after['interior_max_s16']<=before['interior_max_s16']+4, 'interior transient regression: '+cue)
                changed.append(cue)
                pcm=struct.pack('<'+'h'*len(adjusted),*adjusted)
                output[name]=wav_bytes(pcm)
            rows[cue]={'before':before,'after':after,'changed_samples':altered,'frames':len(samples),'rms_error_fs':rms_error,'rms_ratio':m1['rms']/m0['rms'],'peak_before':m0['peak'],'peak_after':m1['peak'],'pcm_sha256':sha(pcm)}
        inventory[cue]={'bytes':len(pcm),'pcm_sha256':sha(pcm)}
    require(len(inventory)==67 and sum(x['bytes'] for x in inventory.values())==3352912, 'inventory changed')
    require(changed==['rotor_light'], 'review required for unexpected seam risk inventory: '+str(changed))
    return {'schema':1,'status':'OFFLINE_SEAM_EXPERIMENT_ONLY','source_artifact':centered['source_artifact'],'source_zip_sha256':centered['source_zip_sha256'],'centered_pcm_identity_sha256':centered['candidate_pcm_identity_sha256'],'experimental_pcm_identity_sha256':identity(inventory),'cues':67,'loops':18,'pcm_bytes':3352912,'mechanical_reviewed':10,'rank_threshold':RANK,'minimum_jump_fs':MIN_JUMP,'edge_width_samples':WIDTH,'changed_cues_vs_v33':changed,'unchanged_cues_vs_v33':66,'native_tested':False,'listening_approved':False,'release_approved':False,'rows':rows},output


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('source',type=Path);p.add_argument('report',type=Path);p.add_argument('--candidate-wavs',type=Path)
    args=p.parse_args();receipt,wavs=analyze(args.source)
    with args.report.open('x') as f: json.dump(receipt,f,indent=2,sort_keys=True,allow_nan=False);f.write('\n')
    if args.candidate_wavs:
        with zipfile.ZipFile(args.candidate_wavs,'x',compression=zipfile.ZIP_DEFLATED) as z:
            for name,data in sorted(wavs.items()):
                info=zipfile.ZipInfo(name,date_time=(1980,1,1,0,0,0));info.compress_type=zipfile.ZIP_DEFLATED
                z.writestr(info,data)
    print('PASS exact offline PCM seam audit: 10 mechanical loops, 1 experimental correction, 66 unchanged vs V33')


if __name__=='__main__':
    main()
