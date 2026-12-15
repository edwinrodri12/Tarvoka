"""Validate generated V3 audio against the approved composition's technical profile."""
import json, hashlib, subprocess, wave
from pathlib import Path
import numpy as np

root=Path("assets/audio/music")
out=Path("build/qa/music-v3")
receipt={}
for name, seconds, target_peak, target_rms in [
    ("estandarte_de_acero_v3",198,.87460637,.13282591),
    ("estandarte_de_acero_v3_battle",60,.94723737,.15673593),
]:
    path=root/(name+".ogg")
    wav=out/(name+".wav")
    with wave.open(str(wav),"rb") as w:
        assert (w.getnchannels(),w.getsampwidth(),w.getframerate(),w.getnframes())==(2,2,44100,seconds*44100)
        pcm=np.frombuffer(w.readframes(w.getnframes()),dtype="<i2")
        assert np.max(np.abs(pcm.astype(np.int32)))<=28510
    probe=json.loads(subprocess.check_output(["ffprobe","-v","error","-show_entries","stream=codec_name,sample_rate,channels,duration","-of","json",str(path)]))["streams"][0]
    assert probe["codec_name"]=="vorbis" and probe["sample_rate"]=="44100" and probe["channels"]==2
    assert abs(float(probe["duration"])-seconds)<.01
    raw=subprocess.check_output(["ffmpeg","-v","error","-i",str(path),"-f","f32le","-"])
    decoded=np.frombuffer(raw,dtype="<f4").reshape(-1,2)
    assert len(decoded)==seconds*44100 and np.isfinite(decoded).all()
    peak=float(np.max(np.abs(decoded)))
    rms=float(np.sqrt(np.mean(decoded*decoded)))
    seam=float(np.max(np.abs(decoded[0]-decoded[-1])))
    assert peak<1 and abs(peak-target_peak)<.08 and abs(rms-target_rms)<.015
    if seconds==60:
        assert seam<.02
    receipt[name]={"seconds":seconds,"channels":2,"rate":44100,"peak":peak,"rms":rms,"seam":seam,
        "ogg_sha256":hashlib.sha256(path.read_bytes()).hexdigest(),"pcm_sha256":hashlib.sha256(pcm.tobytes()).hexdigest()}
# Ensure the original bounded legacy pool plus new music has conservative digital headroom.
peaks=[]
for path in Path("assets/audio/v1").glob("*.wav"):
    if path.stem.endswith("_loop"):
        continue
    with wave.open(str(path),"rb") as w:
        a=np.frombuffer(w.readframes(w.getnframes()),dtype="<i2").astype(np.int32)
        peaks.append(float(np.max(np.abs(a)))/32767)
assert len(peaks)==9
bound=max(x["peak"] for x in receipt.values())*10**(-9/20)+4*max(peaks)*10**(-6/20)
assert bound<1, bound
receipt["legacy_mix_peak_bound"]=bound
(out/"receipt.json").write_text(json.dumps(receipt,indent=2)+"\n")
print("PASS MUSIC V3: stereo Vorbis, exact duration, finite samples, no clipping, loop seam, legacy mix headroom")
