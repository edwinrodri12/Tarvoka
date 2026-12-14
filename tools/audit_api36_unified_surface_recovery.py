"""Exact successful unified versus historical failed Surface resume evidence.

Textual brief-log order is not a monotonic or cross-thread happens-before proof.
Different builds and SDKs prevent attribution of a cause to this comparison.
"""
import hashlib,io,json,re,sys,zipfile
from pathlib import Path
from PIL import Image

P="android/"
COMPONENT="com.edwinrodri12.tarvoka.playableqa/com.godot.game.GodotApp"
UNIFIED="dcd49834c2f9d08790fe3734bb8c5452e7f119ecac915f2b6e1fa9945e406c76"
PINS=[
 ("old-fail","7f1bcda76f4a68ae82e14ce5ae789bfaac5dcb47e869dc726ac4abd780efe4a9",98,"5040","98c2eda6a10878fda2df3f4404858158df8fdc73",False,"after_resume"),
 ("combined-fail","828cf978887b4822a3dde65fe0525067e087860346fc7d5af692a2e5289f3185",138,"5126","316bf5bba4decab83ae7ad96eca7dca09daade0e",False,"after_resume"),
 ("unified-normal","c52e388d0538f452ddf61353b38d7c2367abf5f36acb32a3f995ce33197eb1da",207,"3858","d1424add7fed7a0fb797458dbc6b39fd85157a3f",True,"pause_to_stop"),
 ("unified-offline","30a502c6b74891bab5a0e0cff81998f2a41b6ba5bf27b927e2a237fc5c7b35f3",258,"3756","d1424add7fed7a0fb797458dbc6b39fd85157a3f",True,"stop_to_resume")]


def need(ok,msg):
    if not ok:raise ValueError(msg)


def sha(raw):return hashlib.sha256(raw).hexdigest()


def timeline(log,pid):
    pat=re.compile(r"^[VDIWEAF]/([^\(]+)\(\s*"+pid+r"\):\s*(.*)$")
    lifecycle=[];errors=[];fragments=[];not_ready=[]
    for index,line in enumerate(log.splitlines(),1):
        m=pat.fullmatch(line)
        if not m:continue
        tag,msg=m.group(1).strip(),m.group(2)
        q=re.fullmatch(r"On(Start|Resume|Pause|Stop): (GodotFragment\{[0-9a-f]+\} \([^\n]+\))",msg) if tag=="Godot" else None
        if q:lifecycle.append((q.group(1).lower(),index));fragments.append(q.group(2))
        elif tag=="BufferQueueProducer" and COMPONENT in msg and "BufferQueue has been abandoned" in msg:errors.append(("queue",index))
        elif tag=="EGL_emulation" and "EGL_BAD_SURFACE" in msg:errors.append(("egl",index))
        elif tag=="GLThread" and "eglSwapBuffers failed: EGL_BAD_SURFACE" in msg:errors.append(("glthread",index))
        elif tag=="GLSurfaceView" and "!readyToDraw()" in msg:not_ready.append(index)
    need([n for n,_ in lifecycle]==["start","resume","pause","stop","start","resume"] and len(set(fragments))==1,"Unexpected lifecycle")
    need([n for n,_ in errors]==["queue","egl","glthread"],"Unexpected surface errors")
    pause,stop,resume=lifecycle[2][1],lifecycle[3][1],lifecycle[5][1]
    phases={"after_resume" if i>resume else "stop_to_resume" if i>stop else "pause_to_stop" if i>pause else "before_pause" for _,i in errors}
    need(len(phases)==1,"Surface errors straddle lifecycle")
    return dict(lifecycle=lifecycle,surface_errors=errors,phase=next(iter(phases)),
                not_ready_after_resume=[i for i in not_ready if i>resume],same_fragment=True)


def inspect(path,pin):
    name,digest,count,pid,source,passed,phase=pin
    raw=Path(path).read_bytes();need(sha(raw)==digest,"Archive SHA mismatch")
    with zipfile.ZipFile(io.BytesIO(raw)) as z:
        need(len(z.namelist())==len(set(z.namelist()))==count and z.testzip() is None,"Inventory/CRC mismatch")
        need(z.read("source_commit.txt").decode().strip()==source,"Source mismatch")
        order=timeline(z.read(P+"final-logcat.txt").decode(),pid)
        need(order["phase"]==phase,"Unexpected log chronology")
        trace=json.loads(z.read(P+"battle-resumed-trace.json"))
        need(all(r["pid"]==pid for r in trace),"Resume PID mismatch")
        frames=[]
        for r in trace:
            raw=z.read(P+r["file"])
            with Image.open(io.BytesIO(raw)) as im:
                need(im.format=="PNG" and im.size==(2280,1080),"Unexpected raster")
                black=im.convert("RGB").getextrema()==((0,0),(0,0),(0,0))
            if "capture_sha256" in r:need(sha(raw)==r["capture_sha256"],"Capture digest mismatch")
            frames.append(dict(status=r["status"],black=black,sha256=sha(raw)))
        if passed:
            receipt=json.loads(z.read(P+"active-battle-receipt.json"))
            need(receipt["apk_sha256"]==UNIFIED and receipt["status"]=="PASS" and receipt["original_pid"]==pid,"Unified receipt mismatch")
            need(len(trace)>=2 and all(r["status"]=="READY" for r in trace[-2:]) and not frames[-1]["black"],"Missing recovered surface")
            saved=z.read(P+"battle-saved.png");resumed=z.read(P+"battle-resumed.png")
            need(saved==resumed and sha(resumed)==frames[-1]["sha256"],"Recovered surface differs")
            need(len(receipt["checkpoints"])==6 and len(receipt["saves"])==4,"Unexpected save inventory")
            for k,h in receipt["checkpoints"].items():need(sha(z.read(P+k+".json"))==h,"Save digest mismatch")
            for n,h in receipt["focus"].items():need(sha(z.read(P+n))==h,"Focus digest mismatch")
            need(not order["not_ready_after_resume"],"Post-resume not-ready warning")
            return dict(trial=name,source=source,pid=pid,recovered=True,hot_frame_identical=True,save_receipts=receipt["saves"],checkpoints=receipt["checkpoints"],trace=frames,**order)
        need(len(frames)==25 and all(r["status"]=="REJECT" and r["black"] for r in frames),"Historical black frame evidence changed")
        need(len({r["sha256"] for r in frames})==1,"Historical black raster changed")
        need(P+"battle-resumed.png" not in z.namelist(),"Historical accepted frame present")
        return dict(trial=name,source=source,pid=pid,recovered=False,black_frames=25,trace=frames,**order)


def audit(paths):
    need(len(paths)==4,"Four pinned trials required")
    rows=[inspect(p,pin) for p,pin in zip(paths,PINS)]
    need(rows[2]["save_receipts"]==rows[3]["save_receipts"] and rows[2]["checkpoints"]==rows[3]["checkpoints"],"Unified save delta")
    return dict(scope="four exact archived trials; textual log order, not causal proof",trials=rows,
                recovered_trials=2,historical_black_trials=2,unified_save_hashes_identical=True,
                causal_inference=False,continuous_surface_certified=False,hardware_certified=False,production_approved=False)


if __name__=="__main__":
    print(json.dumps(audit(sys.argv[1:]),indent=2))
