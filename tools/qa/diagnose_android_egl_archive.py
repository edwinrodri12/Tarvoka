#!/usr/bin/env python3
"""Read-only chronology of Android GL failures in archived QA evidence.

A correlation report, not a gameplay certification or proof of root cause.
It never changes the historical result or extracts arbitrary ZIP paths.
"""
import argparse
import hashlib
import io
import json
import re
import zipfile
from pathlib import Path
from PIL import Image

PKG = "com.edwinrodri12.tarvoka.playableqa"
RESUME = ("battle-resumed", "battle-resumed-pending")
LOG = re.compile(r"^[VDIWEF]/([^()]+)\(\s*(\d+)\):\s*(.*)$")


def require(ok, message):
    if not ok:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def events(raw, pid):
    result=[]
    for i,line in enumerate(raw.splitlines(),1):
        match=LOG.fullmatch(line)
        if not match or match[2]!=pid:
            continue
        tag,msg=match[1].strip(),match[3]
        if tag=="Godot" and msg.startswith("OnPause:"):
            kind="pause"
        elif tag=="Godot" and msg.startswith("OnResume:"):
            kind="resume"
        elif tag=="GLThread" and "eglSwapBuffers" in msg and "EGL_BAD_SURFACE" in msg:
            kind="egl_bad_surface"
        else:
            continue
        result.append(dict(line=i,event=kind))
    return result


def chronology(records):
    pauses=[v["line"] for v in records if v["event"]=="pause"]
    resumes=[v["line"] for v in records if v["event"]=="resume"]
    errors=[v["line"] for v in records if v["event"]=="egl_bad_surface"]
    require(len(pauses)==1 and len(resumes)==2 and resumes[0]<pauses[0]<resumes[1],
            "Expected a single unambiguous pause/resume episode")
    relevant=[i for i in errors if i>pauses[0]]
    before=[i for i in relevant if i<resumes[1]]
    after=[i for i in relevant if i>resumes[1]]
    relation="both" if before and after else ("after_resume" if after else ("before_resume" if before else "none"))
    return dict(pause_line=pauses[0],resume_line=resumes[1],egl_lines=relevant,relation=relation)


def read_frame(raw):
    with Image.open(io.BytesIO(raw)) as image:
        require(image.format=="PNG" and image.size==(2280,1080),"Invalid resume PNG")
        rgb=image.convert("RGB")
        extrema=rgb.getextrema()
        return dict(near_black=all(hi<=8 for lo,hi in extrema),
                    informative=any(hi-lo>=30 for lo,hi in extrema),sha256=sha(raw))


def audit(path, expected_sha=None):
    path=Path(path)
    raw=path.read_bytes()
    digest=sha(raw)
    require(expected_sha is None or digest==expected_sha,"Archive SHA mismatch")
    with zipfile.ZipFile(io.BytesIO(raw)) as z:
        names=z.namelist()
        require(len(names)==len(set(names)) and z.testzip() is None,"Archive inventory/CRC failure")
        matches=[(name,stage) for name in names for stage in RESUME if name.endswith("/"+stage+"-trace.json")]
        require(len(matches)==1,"Missing or ambiguous resume trace")
        trace_name,stage=matches[0]
        root=trace_name[:-len(stage+"-trace.json")]
        rows=json.loads(z.read(trace_name))
        require(isinstance(rows,list) and 2<=len(rows)<=25,"Invalid resume trace length")
        pid=rows[0]["pid"]
        require(isinstance(pid,str) and re.fullmatch(r"[1-9][0-9]*",pid),"Invalid PID")
        frames=[]
        for i,row in enumerate(rows,1):
            filename=f"{stage}-attempt-{i:02d}.png"
            require(row["file"]==filename and row["pid"]==pid and row["status"] in ("READY","REJECT"),"Trace identity mismatch")
            sample=read_frame(z.read(root+filename))
            if row["status"]=="READY":
                require(sample["informative"] and not sample["near_black"] and sample["sha256"]==row["evidence"]["sha256"],"Invalid accepted frame")
            frames.append(sample)
        log=z.read(root+"final-logcat.txt").decode("utf-8",errors="replace")
        require(re.search(r"\bStart proc "+pid+":"+re.escape(PKG)+r"(?:/|\s)",log),"Missing game PID association")
        timing=chronology(events(log,pid))
        receipt_name=root+("pending-order-receipt.json" if stage.endswith("pending") else "active-battle-receipt.json")
        receipt_status="absent"
        if receipt_name in names:
            receipt=json.loads(z.read(receipt_name))
            require(receipt["status"]=="PASS" and receipt["original_pid"]==pid,"Receipt PID/status mismatch")
            receipt_status="PASS"
        last_ready=all(row["status"]=="READY" for row in rows[-2:])
        black_count=sum(v["near_black"] for v in frames)
        if black_count==len(rows) and all(row["status"]=="REJECT" for row in rows) and timing["egl_lines"]:
            require(receipt_status=="absent","Black resume contradicted by PASS receipt")
            result="black_resume_with_egl_error"
        elif last_ready and timing["egl_lines"]:
            final=z.read(root+stage+".png")
            require(sha(final)==frames[-1]["sha256"],"Final frame mismatch")
            result="visible_resume_with_egl_error"
        elif last_ready:
            result="visible_resume_without_observed_egl_error"
        else:
            result="inconclusive_resume"
        return dict(schema=1,scope="correlation only; does not certify gameplay",archive_sha256=digest,
                    pid=pid,stage=stage,samples=len(rows),black_samples=black_count,receipt=receipt_status,
                    result=result,**timing)


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("archive",type=Path);p.add_argument("--sha256")
    a=p.parse_args()
    try:
        print(json.dumps(audit(a.archive,a.sha256),indent=2))
    except (OSError,ValueError,KeyError,TypeError,IndexError,zipfile.BadZipFile) as exc:
        p.exit(1,"EGL archive diagnosis failed: "+str(exc)+"\n")


if __name__=="__main__":
    main()
