#!/usr/bin/env python3
"""Portable original SFX reference renderer; no third-party dependencies.
Read the actual Godot bank specifications, not a duplicated cue list.
Optional --godot-wavs checks engine PCM against this independent renderer.
"""
import argparse
import array
import csv
import json
import math
import re
import sys
import wave
from pathlib import Path

RATE = 22050
ROOT = Path(__file__).resolve().parents[1]
BANK = ROOT / "scripts/audio/SfxBankV1.gd"

def specs():
    source = BANK.read_text(encoding="utf-8")
    match = re.search(r"const SPECS := \{(.*?)\n\}", source, re.S)
    if not match:
        raise ValueError("Bank SPECS not found")
    result = json.loads("{" + match.group(1) + "}")
    if not result or any(len(v) != 9 for v in result.values()):
        raise ValueError("Invalid bank schema")
    return result

def weapon_layers():
    source = BANK.read_text(encoding="utf-8")
    match = re.search(r"const WEAPON_LAYERS := \{(.*?)\n\}", source, re.S)
    if not match:
        raise ValueError("Bank WEAPON_LAYERS not found")
    result = json.loads("{" + match.group(1) + "}")
    if any(len(v) != 6 for v in result.values()):
        raise ValueError("Invalid weapon layer schema")
    return result

WEAPON_LAYERS = weapon_layers()

def material_layers():
    source = BANK.read_text(encoding="utf-8")
    match = re.search(r"const MATERIAL_LAYERS := \{(.*?)\n\}", source, re.S)
    if not match:
        raise ValueError("Bank MATERIAL_LAYERS not found")
    result = json.loads("{" + match.group(1) + "}")
    if any(len(v) != 8 for v in result.values()):
        raise ValueError("Invalid material layer schema")
    return result

MATERIAL_LAYERS = material_layers()

def render(cue, p):
    frames = int(float(p[0]) * RATE)
    pcm = array.array("h", [0]) * frames
    seed = 19731
    for char in cue:
        seed = (seed * 31 + ord(char)) & 0xffffffff
    low = slow = prev = transient = mid = 0.0
    layers = WEAPON_LAYERS.get(cue)
    material = MATERIAL_LAYERS.get(cue)
    rocket_layer = cue in ("rocket","rocket_pulse","rocket_salvo","missile")
    looped = bool(p[8])
    environment = cue in ("rain", "snow_wind", "wind", "waves", "fire_loop", "forest_air", "urban_air", "desert_air")
    seam = int(0.055 * RATE) if looped else 0
    lead = [0.0] * seam
    low_freq = math.floor(p[1]*p[0]+0.5)/p[0] if looped else p[1]
    high_freq = math.floor(p[4]*p[0]+0.5)/p[0] if looped else p[4]
    for i in range(frames+seam):
        t = i / RATE
        seed = (seed * 1664525 + 1013904223) & 0xffffffff
        raw = seed / 2147483647.5 - 1.0
        low += (raw - low) * 0.045
        slow += (raw - slow) * 0.002
        mid += (raw-mid)*0.24
        bright = raw - prev
        prev = raw
        body = math.sin(math.tau * low_freq * t)
        harmonic = math.sin(math.tau * high_freq * t) if high_freq > 0 else 0.0
        noise = 0.53 * raw + 0.31 * low + 0.16 * bright
        value = 0.0
        if looped:
            if environment:
                cycle = math.tau*t/p[0]
                swell = 0.65+0.35*math.sin(cycle)
                if cue == "rain":
                    transient *= 0.86
                    if abs(raw)>0.997:
                        transient += 0.7*raw
                    value = 0.26*raw+0.10*bright+0.42*low+0.24*transient
                elif cue == "fire_loop":
                    transient *= 0.89
                    if abs(raw)>0.994:
                        transient += 0.9*raw
                    value = 0.10*raw+0.32*low+0.65*transient
                elif cue == "snow_wind":
                    value = (0.025*raw+0.65*low+0.55*slow)*(0.78+0.22*math.sin(cycle))
                elif cue == "waves":
                    breaker = math.pow(0.5+0.5*math.sin(cycle-math.pi*0.5),1.7)
                    value = (0.08*raw+0.75*low+0.8*slow)*(0.18+0.82*breaker)+0.11*bright*breaker
                elif cue == "forest_air":
                    flutter = 0.58+0.22*math.sin(cycle*3.0)+0.16*math.sin(cycle*7.0+0.9)
                    value = (0.08*raw+0.55*mid+0.42*low)*flutter+0.26*slow
                elif cue == "urban_air":
                    hum = 0.09*math.sin(math.tau*50.0*t)+0.035*math.sin(math.tau*100.0*t)
                    value = (0.04*raw+0.40*low+0.80*slow)*(0.82+0.18*math.sin(cycle))+hum
                elif cue == "desert_air":
                    gust = 0.35+0.65*math.pow(0.5+0.5*math.sin(cycle*2.0+0.3),1.5)
                    value = (0.06*raw+0.44*mid+0.54*low+0.34*slow)*gust
                else:
                    value = (0.07*raw+0.72*low+0.72*slow)*swell
            else:
                value = (noise*p[2]+body*p[3]+0.12*harmonic)*(0.67+0.33*body)
        elif material:
            for shot in range(int(p[6])):
                age=t-shot*p[7]
                if age<0:
                    continue
                onset=min(1.0,age/0.0025)
                snap=(0.55*(raw-mid)+0.45*bright)*material[0]*math.exp(-age*material[1])
                thump=(0.58*math.sin(math.tau*p[1]*(0.72*age+0.007*(1.0-math.exp(-age*55.0))))+0.42*low)*material[2]*math.exp(-age*material[3])
                ring=0.0
                if p[4]>0:
                    phase=math.tau*p[4]*age
                    if cue=="sinking_hull":
                        phase=math.tau*p[4]*(0.38*age+0.14*(1.0-math.exp(-age*3.0)))
                    ring=(0.66*math.sin(phase)+0.23*math.sin(phase*1.47)+0.11*math.sin(phase*2.13))*material[4]*math.exp(-age*material[5])
                scatter=(0.18*raw+0.42*mid+0.62*low)*material[6]*(1.0-math.exp(-age*35.0))*math.exp(-age*material[7])
                if cue in ("impact_water","sinking_hull"):
                    scatter=(0.35*raw+0.33*mid+0.75*low+0.55*slow)*material[6]*(1.0-math.exp(-age*18.0))*math.exp(-age*material[7])*(0.72+0.28*math.sin(math.tau*(11.0*age+2.0*age*age)))
                value+=onset*(snap+thump+ring+scatter)
            value*=max(0.0,min(1.0,(frames-1-i)/(0.035*RATE)))
        elif layers:
            for shot in range(int(p[6])):
                age = t-shot*p[7]
                if age < 0:
                    continue
                onset = min(1.0,age/0.0012)
                crack = (0.48*bright+0.52*(raw-mid))*layers[0]*math.exp(-age*layers[1])
                phase = math.tau*p[1]*(0.65*age+0.014*(1.0-math.exp(-age*42.0)))
                pressure = (0.54*math.sin(phase)+0.46*low)*layers[2]*math.exp(-age*layers[3])
                tail = (0.20*raw+0.65*low+0.85*slow)*layers[4]*math.exp(-age*layers[5])
                ring = 0.12*math.sin(math.tau*p[4]*age)*math.exp(-age*35.0)
                if rocket_layer:
                    tail += 0.32*(mid-low)*math.exp(-age*layers[5])*(0.5+0.5*math.sin(math.tau*(58.0*age+15.0*age*age)))
                value += onset*(crack+pressure+tail+ring)
                echo=age-0.041
                if echo>0:
                    value+=0.12*min(1.0,echo/0.006)*(mid+0.35*low)*math.exp(-echo*16.0)
            value*=max(0.0,min(1.0,(frames-1-i)/(0.035*RATE)))
        else:
            for shot in range(int(p[6])):
                age = t - shot * p[7]
                if age < 0:
                    continue
                env = min(1.0, age / 0.003) * math.exp(-age * p[5])
                bass = math.sin(math.tau * p[1] * (age + 0.018 * (1.0 - math.exp(-age * 30.0))))
                metal = (math.sin(math.tau * p[4] * age) * math.exp(-age * 24.0)) if p[4] > 0 else 0.0
                texture = noise
                if cue in ("thunder", "explosion_heavy", "artillery", "naval_cannon", "sinking_hull", "airframe_crash"):
                    texture = 0.35 * raw + 1.1 * low
                value += env * (texture * p[2] + bass * p[3] + 0.22 * metal)
            value *= max(0.0, min(1.0, (frames - 1 - i) / (0.035 * RATE)))
        index = i
        if looped and i < seam:
            lead[i] = value
        if i >= frames:
            index = i-frames
            weight = index/max(1,seam-1)
            weight = weight*weight*(3.0-2.0*weight)
            value += (lead[index]-value)*weight
        pcm[index] = int(math.tanh(value*1.25)*26000.0)
    return pcm

def write_wav(path, pcm):
    data = array.array("h", pcm)
    if sys.byteorder != "little":
        data.byteswap()
    with wave.open(str(path), "wb") as stream:
        stream.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        stream.writeframes(data.tobytes())

def read_wav(path):
    with wave.open(str(path), "rb") as stream:
        if (stream.getnchannels(), stream.getsampwidth(), stream.getframerate()) != (1, 2, RATE):
            raise ValueError(f"{path}: unexpected WAV format")
        pcm = array.array("h")
        pcm.frombytes(stream.readframes(stream.getnframes()))
    if sys.byteorder != "little":
        pcm.byteswap()
    return pcm

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--godot-wavs", type=Path)
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    total = 0
    rows = []
    for cue, p in specs().items():
        pcm = render(cue, p)
        peak = max(map(abs, pcm))
        if not (150 < peak <= 26000):
            raise ValueError(f"{cue}: invalid waveform peak")
        if p[8]:
            edge = int(0.055*RATE)
            rms = math.sqrt(sum(s*s for s in pcm)/len(pcm))
            edge_rms = math.sqrt(sum(s*s for s in pcm[:edge]+pcm[-edge:])/(2*edge))
            max_jump = max(abs(a-b) for a,b in zip(pcm,pcm[1:]))
            if edge_rms <= 0.15*rms or abs(pcm[0]-pcm[-1])>max_jump:
                raise ValueError(f"{cue}: discontinuous or silent loop seam")
        elif pcm[0] != 0 or pcm[-1] != 0:
            raise ValueError(f"{cue}: one-shot edges not silent")
        write_wav(args.output / (cue + ".wav"), pcm)
        max_delta = rms_delta = ""
        if args.godot_wavs:
            other = read_wav(args.godot_wavs / (cue + ".wav"))
            if len(other) != len(pcm):
                raise ValueError(f"{cue}: different sample count")
            differences = [int(a) - int(b) for a, b in zip(pcm, other)]
            max_delta = max(map(abs, differences))
            rms_delta = math.sqrt(sum(d*d for d in differences) / len(differences))
            # Allow tiny floating-point implementation differences, not a
            # different waveform, RNG sequence, clipping or sample timing.
            if max_delta > 16 or rms_delta > 2.0:
                raise ValueError(f"{cue}: PCM differs from Godot (peak={max_delta}, rms={rms_delta})")
        total += len(pcm) * 2
        rows.append([cue, len(pcm), peak, bool(p[8]), max_delta, rms_delta])
    if total >= 4 * 1024 * 1024:
        raise ValueError("PCM cache budget exceeded")
    with (args.output / "validation.csv").open("w", newline="") as stream:
        writer = csv.writer(stream)
        writer.writerow(["cue", "frames", "peak_pcm", "loop", "max_engine_delta", "rms_engine_delta"])
        writer.writerows(rows)
    print(f"PASS portable SFX reference: {len(rows)} cues; {total} PCM bytes; engine comparison={bool(args.godot_wavs)}")

if __name__ == "__main__":
    main()
