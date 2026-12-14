#!/usr/bin/env python3
"""Adversarial checks for fail-closed cross-ABI forensic audit."""
import json
import tempfile
import zipfile
from pathlib import Path
from audit_combined_audio_cross_abi import audit, describe

def apk(path, data, abi):
    with zipfile.ZipFile(path,"w") as z:
        z.writestr("lib/"+abi+"/libgodot_android.so",abi)
        for name,raw in data.items():
            z.writestr(name,raw)

def run():
    with tempfile.TemporaryDirectory() as d:
        root=Path(d)
        a,b=root/"x.apk",root/"a.apk"
        out=root/"cross-abi.json"
        baseline={"assets/scripts/M06SubmarineV1.gdc":b"art","assets/scripts/M06BattleActionsV1.gdc":b"action","assets/music.res":b"pcm","assets/project.binary":b"prefix-shared-suffix"}
        apk(a,baseline,"x86_64")
        apk(b,baseline,"arm64-v8a")
        assert audit([a,b],"a"*40,out)["identical_count"]==4
        def reject(other, key):
            apk(b,other,"arm64-v8a")
            try:
                audit([a,b],"a"*40,out)
            except ValueError:
                report=json.loads(out.read_text())
                assert report["status"]=="FAIL_CROSS_ABI_UNEXPLAINED_ASSETS" and report[key]
            else:
                raise AssertionError("mismatch accepted")
        reject({**baseline,"assets/music.res":b"mutated"},"changed_assets")
        reject({**baseline,"assets/project.binary":b"prefix-ARM-suffix"},"changed_assets")
        reject({**baseline,"assets/extra.res":b"x"},"only_arm64")
        reject({k:v for k,v in baseline.items() if k!="assets/music.res"},"only_x86_64")
        diff=describe(b"abXcd",b"abYcd")
        assert diff["common_prefix"]==2 and diff["common_suffix"]==2
        print("PASS cross-ABI exact parity and adversarial forensic audit: 6 cases")
if __name__=="__main__":
    run()
