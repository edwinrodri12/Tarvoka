#!/usr/bin/env python3
"""Adversarial identity checks; no API or device needed."""
import hashlib
import tempfile
import zipfile
from pathlib import Path
from verify_combined_audio_touch_launch import APK_NAME, verify_package_receipt, verify_reference_sources, read_hashes, extract_immutable_apk

def manifest(path, rows):
    path.write_text("".join(f"{digest}  {name}\n" for name,digest in rows.items()))

def reject(fn):
    try:
        fn()
    except ValueError:
        return
    raise AssertionError("invalid receipt accepted")

def run():
    with tempfile.TemporaryDirectory() as tmp:
        p=Path(tmp)/"apk"; r=Path(tmp)/"reference"; p.mkdir(); r.mkdir()
        (p/APK_NAME).write_bytes(b"immutable apk")
        digest=hashlib.sha256(b"immutable apk").hexdigest()
        manifest(p/"apk.sha256",{APK_NAME:digest})
        verify_package_receipt(p)
        manifest(p/"apk.sha256",{"../"+APK_NAME:digest})
        reject(lambda:verify_package_receipt(p))
        manifest(p/"apk.sha256",{"another.apk":digest})
        reject(lambda:verify_package_receipt(p))
        manifest(p/"apk.sha256",{APK_NAME:"0"*64})
        reject(lambda:verify_package_receipt(p))
        (p/"apk.sha256").write_text(f"{digest}  {APK_NAME}\n{digest}  {APK_NAME}\n")
        reject(lambda:read_hashes(p/"apk.sha256"))
        rows={name:digest for name in ("project.godot","scenes/Main.tscn","scripts/ui/Main.gd","scripts/ui/TouchBoard.gd","scripts/ui/SettingsHomeScreen.gd","scripts/ui/M06SubmarineV1.gd","scripts/ui/M06BattleActionsV1.gd","scripts/audio/AudioPreferencesV2.gd","scripts/audio/AudioDirector.gd","scripts/audio/SfxMixerV1.gd")}
        rows.update({f"assets/audio/v1/{i}.wav":digest for i in range(12)})
        manifest(p/"source.sha256",{**rows,"tools/build.py":digest})
        manifest(r/"main-source.sha256",rows)
        verify_reference_sources(p,r)
        manifest(r/"main-source.sha256",{**rows,"scripts/audio/AudioDirector.gd":"0"*64})
        reject(lambda:verify_reference_sources(p,r))
        manifest(r/"main-source.sha256",{k:v for k,v in rows.items() if k!="assets/audio/v1/0.wav"})
        reject(lambda:verify_reference_sources(p,r))
        manifest(r/"main-source.sha256",{**rows,"extra.gd":digest})
        reject(lambda:verify_reference_sources(p,r))
        archive=Path(tmp)/"package.zip"
        target=Path(tmp)/"extract"; target.mkdir()
        baseline={APK_NAME:b"immutable apk","apk.sha256":f"{digest}  {APK_NAME}\n".encode(),"source-commit.txt":b"a"*40,"source.sha256":b"receipt"}
        def write(rows):
            with zipfile.ZipFile(archive,"w") as z:
                for name,raw in rows.items():
                    z.writestr(name,raw)
        write(baseline); extract_immutable_apk(archive,target); verify_package_receipt(target)
        sidecar=APK_NAME+".idsig"
        write({**baseline,sidecar:b"\x02\0\0\0valid-sidecar"}); extract_immutable_apk(archive,target); verify_package_receipt(target)
        assert not (target/sidecar).exists()
        for additions in ({"unrelated.idsig":b"x"},{sidecar:b"bad"},{sidecar:b"\x01\0\0\0wrong-version"},{"../escape":b"x"}):
            write({**baseline,**additions}); reject(lambda:extract_immutable_apk(archive,target))
        write({k:v for k,v in baseline.items() if k!=APK_NAME}); reject(lambda:extract_immutable_apk(archive,target))
    print("PASS combined APK and native reference identity: 16 cases")

if __name__=="__main__":
    run()
