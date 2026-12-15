#!/usr/bin/env python3
"""Independent PCM v32 audit and optional DC-centered mechanical-loop audition.

Read-only for the source. This does not bless a new production identity.
No resampling, filtering, peak normalization, or changes to sample differences.
"""
import argparse
import hashlib
import io
import json
import math
import re
import struct
import wave
import zipfile
from pathlib import Path

RATE = 22050
SOURCE_ZIP = '57ebd16449c2e353fff4e03f46192db443fe47b756a46d2d35665e5108a771f9'
SOURCE_IDENTITY = 'd134a4239abe4e5b492a7aff60477e6e217922d1cef777346f23a24083ad8661'
MECHANICAL = frozenset('boat_light drone_rotor engine_tracked engine_wheeled jet_heavy jet_light rotor_heavy rotor_light ship_heavy submarine'.split())
ENVIRONMENTAL = frozenset('fire_loop desert_air forest_air rain snow_wind urban_air waves wind'.split())


def require(ok, message):
    if not ok:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def identity(rows):
    return sha(json.dumps(rows, sort_keys=True, separators=(',', ':')).encode())


def center_samples(samples):
    require(bool(samples), 'empty PCM')
    # Exact integer half-away-from-zero rounding, independent of Python's
    # ties-to-even; matches Godot roundi for these small sample inventories.
    total = sum(samples)
    offset = (2 * abs(total) + len(samples)) // (2 * len(samples))
    if total < 0:
        offset = -offset
    shifted = [s - offset for s in samples]
    require(min(shifted) >= -32768 and max(shifted) <= 32767, 'DC correction would clip; do not silently normalize')
    return offset, shifted


def metrics(samples):
    peak = max(abs(s) for s in samples) / 32768
    return {'mean': sum(samples) / (32768 * len(samples)),
            'peak': peak,
            'rms': math.sqrt(math.fsum(s*s for s in samples) / len(samples)) / 32768,
            'seam_delta': abs(samples[-1] - samples[0]) / 32768,
            'fullscale_samples': sum(s in (-32768,32767) for s in samples)}


def unpack_wav(data):
    with wave.open(io.BytesIO(data), 'rb') as w:
        require((w.getnchannels(), w.getsampwidth(), w.getframerate(), w.getcomptype()) == (1, 2, RATE, 'NONE'), 'unexpected WAV format')
        count = w.getnframes()
        pcm = w.readframes(count)
        require(0 < count <= RATE*10 and len(pcm) == 2*count, 'invalid frame count')
    return pcm, [s[0] for s in struct.iter_unpack('<h', pcm)]


def wav_bytes(pcm):
    buffer = io.BytesIO()
    with wave.open(buffer, 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(pcm)
    return buffer.getvalue()


def audit(source):
    archive = source.read_bytes()
    require(sha(archive) == SOURCE_ZIP, 'source ZIP identity mismatch')
    original, candidate, details, output = {}, {}, {}, {}
    with zipfile.ZipFile(io.BytesIO(archive)) as z:
        infos = z.infolist()
        require(len(infos) == 67 and z.testzip() is None, 'invalid reference archive')
        require(len({i.filename for i in infos}) == 67, 'duplicate names')
        for info in sorted(infos, key=lambda i: i.filename):
            require(re.fullmatch(r'[a-z0-9_]+\.wav', info.filename) is not None and info.file_size <= 512*1024, 'unexpected archive member')
            cue = info.filename[:-4]
            wav = z.read(info)
            pcm, samples = unpack_wav(wav)
            original[cue] = {'bytes':len(pcm),'pcm_sha256':sha(pcm)}
            offset, adjusted = center_samples(samples) if cue in MECHANICAL else (0,samples)
            new_pcm = struct.pack('<' + 'h'*len(adjusted), *adjusted) if cue in MECHANICAL else pcm
            candidate[cue] = {'bytes':len(new_pcm),'pcm_sha256':sha(new_pcm)}
            before, after = metrics(samples),metrics(adjusted)
            require(before['fullscale_samples'] == after['fullscale_samples'] == 0, 'fullscale sample: '+cue)
            require(before['peak'] < .80 and after['peak'] < .80, 'headroom changed: '+cue)
            if cue in MECHANICAL:
                require(abs(after['mean']) <= .5/32768 and after['peak'] < before['peak'], 'DC or peak regression: '+cue)
                require(all(b-a == -offset for a,b in zip(samples,adjusted)), 'AC waveform changed: '+cue)
            require(before['seam_delta'] == after['seam_delta'], 'seam changed: '+cue)
            details[cue] = {'loop':cue in MECHANICAL|ENVIRONMENTAL,'frames':len(samples),'offset_s16':offset,'before':before,'after':after,'before_pcm_sha256':original[cue]['pcm_sha256'],'candidate_pcm_sha256':candidate[cue]['pcm_sha256']}
            output[info.filename] = wav_bytes(new_pcm) if cue in MECHANICAL else wav
    require(MECHANICAL|ENVIRONMENTAL <= original.keys(), 'missing known loop')
    require(sum(r['bytes'] for r in original.values()) == 3352912 and identity(original) == SOURCE_IDENTITY, 'reference PCM identity mismatch')
    changed = sorted(k for k in original if original[k] != candidate[k])
    require(changed == sorted(MECHANICAL), 'unexpected PCM changes')
    return {'schema':1,'status':'PASS_OFFLINE_DC_CENTERING_CANDIDATE_ONLY','source_run':49129823980,'source_artifact':16683990314,'source_zip_sha256':SOURCE_ZIP,'source_pcm_identity_sha256':SOURCE_IDENTITY,'candidate_pcm_identity_sha256':identity(candidate),'sample_rate':RATE,'cues':67,'loops':18,'pcm_bytes':3352912,'changed_cues':changed,'unchanged_cues':57,'native_candidate_tested':False,'release_approved':False,'rows':details}, output


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('source',type=Path)
    p.add_argument('report',type=Path)
    p.add_argument('--candidate-wavs',type=Path)
    args=p.parse_args()
    report, output=audit(args.source)
    with args.report.open('x') as f:
        json.dump(report,f,indent=2,sort_keys=True,allow_nan=False);f.write('\n')
    if args.candidate_wavs:
        with zipfile.ZipFile(args.candidate_wavs,'x',compression=zipfile.ZIP_DEFLATED,compresslevel=6) as z:
            for name,data in sorted(output.items()):
                info=zipfile.ZipInfo(name,date_time=(1980,1,1,0,0,0));info.compress_type=zipfile.ZIP_DEFLATED
                z.writestr(info,data)
    print('PASS reference identity; 67 cues, 18 loops, 10 centered mechanical loops; 57 unchanged; offline only')

if __name__=='__main__':
    main()
