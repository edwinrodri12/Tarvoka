"""Fail-closed visual pre-dispatch guard for the exact unified APK.

Historical command screenshots are used only for the two visible controls.
No game state, input retry, APK changes or coordinate search is performed.
"""
import hashlib
import io
import json
import zipfile
from pathlib import Path

from PIL import Image
import numpy as np
import cv2
import android_nav_visible_guard as nav
import android_safe_home_visual as home
import audit_api36_end_turn_outline as end

APK="dcd49834c2f9d08790fe3734bb8c5452e7f119ecac915f2b6e1fa9945e406c76"
REF="1f244a0e790bed5bdb35c74e99b5100269e8cba9d89425804efdf92504d290d5"
UNIFIED="343b2bdcf5d31c4c7b2200ee583f7958243a2f101e089cf68f90a55ccd0469c3"
HISTORY="c2f54229a61c11096df7b9b9d4f0d776570a87d724d2972fbfd80b59b828c689"
ORIGINAL="15528a938f149f99ebb985dde3fa003a4d70a0cc77fdbe893989e89743664c42"
POINTS={"home":[2096,76],"home_relaunch":[2096,76],"end_initial":[2106,942],
        "end_after_first":[2106,942],"end_relaunch":[2106,942],
        "menu_after_first":[2216,60],"save":[629,625],"resume":[629,363]}
# Full visible control rectangles from actual archived screenshots. Keep
# point and rectangle independently checked against the live navigation bar.
RECTS={"menu_after_first":[2180,31,2248,94],
       "save":[63,590,1196,664],"resume":[63,322,1196,406]}


def require(ok,message):
    if not ok:raise ValueError(message)


def sha(raw):return hashlib.sha256(raw).hexdigest()


def archive(path,digest):
    require(sha(Path(path).read_bytes())==digest,"Visual reference archive SHA mismatch")
    z=zipfile.ZipFile(path)
    require(len(set(z.namelist()))==len(z.namelist()) and z.testzip() is None,"Visual reference archive CRC/inventory mismatch")
    return z


def decode(raw):
    with Image.open(io.BytesIO(raw)) as im:
        require(im.format=="PNG" and im.size==(2280,1080),"Unexpected action raster")
        return np.array(im.convert("RGB"))


class Guard:
    def __init__(self,unified,history,original):
        self.home_ref=home.reference(original)
        with archive(unified,UNIFIED) as z:
            raw=z.read("pending_orders/android/battle-baseline.png")
            require(sha(raw)=="56b7c9cee1eed908e058e268fed2acce4ff3d6ed12f73856d7c75979be7443ea","Unified battle reference mismatch")
            self.battle=decode(raw)
        with archive(history,HISTORY) as z:
            raw=z.read("android/command.png")
            require(sha(raw)=="136d7f3802c608ee3be1fd7ff3412c099a6db6e284294b30e0ca452e0e8700a3","Historical command reference mismatch")
            self.command=decode(raw)

    def inspect(self,name,raw,windows,point):
        require(name in POINTS and point==POINTS[name],"Wrong measured action point")
        bars=nav.check(windows,{"physical":point})
        top=bars["navigationBars"]["rect"][1]
        require(top==1014,"Unexpected measured navigation geometry")
        if name in ("home","home_relaunch"):
            visual=home.inspect(self.home_ref,raw,top,point)
        elif name.startswith("end_"):
            with Image.open(io.BytesIO(raw)) as im:visual=end.inspect(im,top,point)
            require(visual["visible_outline_bbox"]==[1961,896,2251,988],"Unexpected End Turn outline")
        else:
            l,t,r,b=RECTS[name]
            x,y=point
            require(l+8<=x<=r-8 and t+8<=y<=b-8 and b<=top-8,"Control rectangle lacks safe margin")
            actual=decode(raw)[t:b,l:r]
            expected=(self.battle if name=="menu_after_first" else self.command)[t:b,l:r]
            diff=np.abs(actual.astype(np.int16)-expected.astype(np.int16))
            mae=float(diff.mean());bad=float(np.mean(diff.max(axis=2)>25))
            corr=float(cv2.matchTemplate(actual,expected,cv2.TM_CCOEFF_NORMED)[0,0])
            require(mae<=5 and bad<=.06 and corr>=.95,"Measured control template mismatch; no input")
            visual={"scope":"historical visible control raster only","rectangle":[l,t,r,b],
                    "mae":round(mae,8),"fraction_over_25":round(bad,8),"correlation":round(corr,8)}
        return {"scope":"sampled pre-dispatch control","action":name,"physical":point,"frame_sha256":sha(raw),
                "bars":bars,"visual":visual,"hitbox_certified":False,"full_ui_certified":False}

    def replay(self,root):
        root=Path(root);receipt=json.loads((root/"active-battle-receipt.json").read_text())
        require(receipt["status"]=="PASS" and receipt["apk_sha256"]==APK,"Original lifecycle proof missing")
        require((root/"device-sdk.txt").read_text().strip()=="36" and (root/"navigation-mode.txt").read_text().strip()=="2","Wrong device scope")
        records={}
        for name in POINTS:
            act=json.loads((root/(name+"-tap.json")).read_text())
            files=[root/f"focus-tap-{name}-{phase}.json" for phase in ("before","after")]
            extra=root.parent/"visual-dispatch"/(name+"-dispatch.json")
            saved=json.loads(extra.read_text())
            samples=[]
            for p in files:
                raw=p.read_bytes()
                require(sha(raw)==receipt["focus"][p.name],"Action focus digest mismatch")
                f=json.loads(raw);require(f["pid"]==act["pid"],"Action focus PID mismatch")
                samples.append(nav.check(f["windows"],act))
            dispatch=root.parent/"visual-dispatch"/(name+"-focus.json")
            raw=dispatch.read_bytes()
            require(sha(raw)==saved["dispatch_focus_sha256"],"Dispatch focus digest mismatch")
            f=json.loads(raw);require(f["pid"]==act["pid"],"Dispatch PID mismatch")
            raw=(root/(name+"-before-tap.png")).read_bytes()
            result=self.inspect(name,raw,f["windows"],act["physical"])
            require(result==saved["visual"] and samples[0]==samples[1]==result["bars"],"Visual or bar receipt differs")
            records[name]=saved
        require(len(records)==8,"Wrong visual dispatch count")
        return {"scope":"exact sampled three-turn visual dispatches","apk_sha256":APK,"actions":records,
                "verified_bar_phases":24,"hitbox_certified":False,"full_ui_certified":False,
                "hardware_certified":False,"production_approved":False}
