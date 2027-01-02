"""Read-only Android install stabilization and archived launch identity."""
import hashlib
import json
import re
import subprocess


def require(ok,message):
    if not ok: raise ValueError(message)


def install_sample_valid(sample,package):
    focus=[l.strip() for l in sample["windows"].splitlines() if l.strip().startswith("mCurrentFocus=")]
    return (sample["boot_completed"]=="1" and sample["bootanim"]=="stopped"
            and sample["game_pid"]=="" and len(focus)==1
            and focus[0].startswith("mCurrentFocus=Window{")
            and package not in focus[0]
            and not re.search(r"Application Not Responding:|Application Error:",focus[0]))


def validate_startup(evidence,package):
    require(evidence["broadcast_idle"].splitlines()[-1:]==["All broadcast queues are idle!"],
               "Install broadcasts did not settle")
    rows=evidence["samples"]
    require(isinstance(rows,list) and 3<=len(rows)<=12,"Invalid startup sample count")
    require(all(install_sample_valid(s,package) for s in rows[-3:]),
               "Emulator startup did not stabilize")
    last=[next(l.strip() for l in s["windows"].splitlines() if l.strip().startswith("mCurrentFocus="))
          for s in rows[-3:]]
    require(last[0]==last[1]==last[2],"Emulator startup focus changed")


def settle_install(out,package,adb,string,sleep):
    # API 33 exposes this read-only synchronization command. No app start,
    # force-stop, retry or dismissal is permitted before the first launch.
    # The earlier startup crash had a CONFIG_ASSETS_PATHS recreation shortly
    # after install. This gate isolates that background installation race.
    evidence={"broadcast_idle":"","samples":[]}
    path=out/"startup-preflight.json"
    def save(): path.write_text(json.dumps(evidence,indent=2))
    save()
    evidence["broadcast_idle"]=adb("shell","am","wait-for-broadcast-idle",timeout=180).decode("utf-8",errors="replace").strip()
    save()
    require(evidence["broadcast_idle"].splitlines()[-1:]==["All broadcast queues are idle!"],
               "Install broadcasts did not settle")
    for _ in range(12):
        try:
            pid=string("shell","pidof",package)
        except subprocess.CalledProcessError as exc:
            if exc.returncode!=1: raise
            pid=""
        evidence["samples"].append(dict(boot_completed=string("shell","getprop","sys.boot_completed"),
            bootanim=string("shell","getprop","init.svc.bootanim"),game_pid=pid,
            windows=string("shell","dumpsys","window","displays")))
        save()
        try:
            validate_startup(evidence,package)
            return hashlib.sha256(path.read_bytes()).hexdigest()
        except ValueError:
            sleep(2)
    raise ValueError("Emulator startup did not stabilize")


def validate_launches(root,original,cold):
    for stage,pid in (("initial",original),("resume",original),("cold",cold)):
        raw=(root/(stage+"-launch.txt")).read_text().strip()
        actual=(root/(stage+"-pid.txt")).read_text().strip()
        require("Status: ok" in raw.splitlines() and actual==pid,"Launch evidence mismatch: "+stage)
