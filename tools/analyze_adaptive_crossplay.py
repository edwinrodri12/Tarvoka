#!/usr/bin/env python3
"""Strictly assess actual adaptive crossplay logs; do not promote policies."""
import argparse
from collections import Counter
import json
from pathlib import Path
import re
import zipfile

SIZES = {"compact":"10x8","medium":"24x18","large":"40x30"}
ARMS = ("baseline","starter","responder","both")
WEATHER = ("clear","rain","snow","clear")
RECEIPT = "PASS adaptive crossplay: paired modern games, legal replay, per-order save parity and activation telemetry"

def require(condition, message):
    if not condition:
        raise ValueError(message)

def vector(value):
    return isinstance(value,list) and len(value)==2 and all(type(v) is int and v>=0 for v in value)

def counts(value):
    return isinstance(value,dict) and all(type(v) is int and v>=0 for v in value.values())

def digest(value):
    return isinstance(value,str) and re.fullmatch("[0-9a-f]{64}",value) is not None

def read_logs(path):
    if path.suffix==".zip":
        with zipfile.ZipFile(path) as z:
            names=[n for n in z.namelist() if n.endswith(".log")]
            require(bool(names),"ZIP has no logs")
            for name in sorted(names):
                yield z.read(name).decode("utf-8")
    elif path.is_dir():
        for name in sorted(path.rglob("*.log")):
            yield name.read_text(encoding="utf-8")
    elif path.suffix==".log":
        yield path.read_text(encoding="utf-8")
    else:
        raise ValueError("Expected ZIP, log or directory")

def key(row):
    return (row["fixture"],row["template"],row["fog"],row["first"],row["arm"])

def check_row(r,source):
    require(r["source"]==source,"Source commit mismatch")
    size,t,fog,first,arm=key(r)
    require(size in SIZES and type(t) is int and t in range(4) and type(fog) is bool
            and type(first) is int and first in (0,1) and arm in ARMS,"Invalid fixture")
    require(r["dims"]==SIZES[size] and r["seed"]==28120+t and r["weather"]==WEATHER[t],"Wrong map or climate")
    require(r["policy"]=="adaptive_production" and r["urgent_relays"]==[0,0],"Wrong policy")
    sides={"baseline":[],"starter":[first],"responder":[1-first],"both":[0,1]}[arm]
    require(r["policy_sides"]==sides,"Wrong policy assignment")
    require(all(digest(r[k]) for k in ("terrain_sha256","initial_sha256","final_sha256")),"Invalid hash")
    require(type(r["winner"]) is int and r["winner"] in (-1,0,1),"Invalid winner")
    outcome="censored" if r["winner"]==-1 else ("first" if r["winner"]==first else "second")
    require(r["initiative_outcome"]==outcome,"Wrong outcome")
    require(r["stop"] in (("idle","phase_cap") if outcome=="censored" else ("victory",)),"Wrong termination")
    require(type(r["changed_from_baseline"]) is bool,"Wrong change flag")
    require(all(vector(r[k]) for k in ("counter_purchases","purchases","spend","services","cpu_us","max_step_us","decision_counts")),"Invalid telemetry")
    for k in ("reason_counts","purchased_roles"):
        require(isinstance(r[k],list) and len(r[k])==2 and all(counts(d) for d in r[k]),"Invalid counters")
    for side in (0,1):
        n=r["counter_purchases"][side]
        require(side in sides or n==0,"Disabled policy emitted counter")
        require(n==r["reason_counts"][side].get("domain_counter",0),"Counter reason mismatch")
        require(n<=r["purchases"][side]==sum(r["purchased_roles"][side].values()),"Purchase mismatch")
        require(sum(r["reason_counts"][side].values())<=r["decision_counts"][side],"Action/decision mismatch")
        require(r["max_step_us"][side]<=r["cpu_us"][side],"CPU mismatch")
    require(sum(sum(d.values()) for d in r["reason_counts"])==r["actions"],"Action count mismatch")
    require(bool(r["opening_trace"]) and r["opening_trace"][0]["side"]==first and
            0<=r["opening_trace"][0]["orders"]<=3,"Opening mismatch")

def parse_log(log,source):
    require(RECEIPT in log.splitlines() and not re.search(r"SCRIPT ERROR:|Assertion failed|QA failed:|ERROR:",log,re.I),"Unclean log")
    totals=[json.loads(x[18:]) for x in log.splitlines() if x.startswith("AI_ADAPTIVE_TOTAL ")]
    require(len(totals)==1,"Expected one total")
    total=totals[0]
    size=total["fixture"]
    templates=total["templates"]
    require(total["source"]==source and size in SIZES and isinstance(templates,list) and bool(templates)
            and all(type(t) is int and t in range(4) for t in templates) and len(set(templates))==len(templates),"Invalid shard")
    rows=[json.loads(x[17:]) for x in log.splitlines() if x.startswith("AI_ADAPTIVE_GAME ")]
    expected={(size,t,f,i,a) for t in templates for f in (False,True) for i in (0,1) for a in ARMS}
    require(len(rows)==len(expected)==total["games"],"Incomplete shard")
    for row in rows:
        check_row(row,source)
    require({key(r) for r in rows}==expected,"Duplicate or missing game")
    for arm in ARMS:
        group=[r for r in rows if r["arm"]==arm]
        outcomes=Counter(r["initiative_outcome"] for r in group)
        derived={k:outcomes[k] for k in ("first","second","censored")}
        derived["counter_orders"]=sum(sum(r["counter_purchases"]) for r in group)
        derived["changed_games"]=sum(r["changed_from_baseline"] for r in group)
        require(total["arms"][arm]==derived,"Shard totals disagree")
    return rows

def report_cell(pairs):
    arms={a:Counter() for a in ARMS}
    cross=Counter()
    for group in pairs:
        base=group["baseline"]
        for arm,r in group.items():
            n=sum(r["counter_purchases"])
            require(r["initial_sha256"]==base["initial_sha256"] and r["terrain_sha256"]==base["terrain_sha256"],"Unmatched initial state")
            require(r["changed_from_baseline"]==(r["final_sha256"]!=base["final_sha256"]),"Wrong change flag")
            require(n or not r["changed_from_baseline"],"Unactivated policy changed final state")
            c=arms[arm]
            c[r["initiative_outcome"]]+=1
            c["counter_orders"]+=n
            c["activated_games"]+=bool(n)
            c["changed_games"]+=r["changed_from_baseline"]
            c["changed_winner"]+=r["winner"]!=base["winner"]
            c["cpu_us"]+=sum(r["cpu_us"])
            c["decisions"]+=sum(r["decision_counts"])
            c["purchases"]+=sum(r["purchases"])
            c["services"]+=sum(r["services"])
        a,b=group["starter"],group["responder"]
        if -1 in (a["winner"],b["winner"]):
            cross["unresolved"]+=1
        else:
            aw=a["winner"]==a["first"]
            bw=b["winner"]==1-b["first"]
            cross["adaptive_sweep" if aw and bw else "original_sweep" if not aw and not bw else "split"]+=1
    return {"matched_fixtures":len(pairs),"arms":{a:dict(c) for a,c in arms.items()},"crossplay_pairs":dict(cross)}

def consolidate(logs,source,partial=False):
    require(re.fullmatch("[0-9a-f]{40}",source) is not None,"Require exact commit")
    data={}
    for log in logs:
        for row in parse_log(log,source):
            k=key(row)
            require(k not in data,"Duplicate game")
            data[k]=row
    expected={(s,t,f,i,a) for s in SIZES for t in range(4) for f in (False,True) for i in (0,1) for a in ARMS}
    require(bool(data) and set(data)<=expected and (partial or set(data)==expected),"Incomplete matrix")
    pairs={}
    hashes={}
    for k,r in data.items():
        pairs.setdefault(k[:-1],{})[k[-1]]=r
        m=k[:2]
        require(hashes.setdefault(m,r["terrain_sha256"])==r["terrain_sha256"],"Map hash drift")
    require(all(set(p)==set(ARMS) for p in pairs.values()),"Incomplete paired fixture")
    return {"source":source,"complete":set(data)==expected,"games":len(data),"overall":report_cell(list(pairs.values())),
            "by_size":{s:report_cell([v for k,v in pairs.items() if k[0]==s]) for s in SIZES if any(k[0]==s for k in pairs)},
            "warning":"Deterministic matched bot games. No independent human difficulty estimate or automatic promotion. Activation is not proof of benefit."}

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("inputs",nargs="+",type=Path)
    p.add_argument("--source",required=True)
    p.add_argument("--allow-partial",action="store_true")
    p.add_argument("--output",type=Path,required=True)
    a=p.parse_args()
    r=consolidate((log for path in a.inputs for log in read_logs(path)),a.source,a.allow_partial)
    with a.output.open("x",encoding="utf-8") as f:
        json.dump(r,f,indent=2,sort_keys=True)
        f.write("\n")
    print("Verified",r["games"],"games; complete:",r["complete"])

if __name__=="__main__":
    main()
