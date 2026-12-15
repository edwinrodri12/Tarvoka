#!/usr/bin/env python3
"""Aggregate the eight certified role-matrix shards, without changing rules."""
import argparse
import collections
import json
import math
from pathlib import Path
import re
import zipfile

ROLES = ("line","scout","bulwark","piercer","artillery","assault","engineer","apc",
         "ifv","tank","spg","mlrs","mobile_aa","sam","ew","logistics",
         "uav_recon","fpv","loitering","ucav","attack_heli","transport_heli","fighter","bomber",
         "patrol","missile_boat","corvette","frigate","destroyer","submarine","landing_ship","usv")
DOMAINS = {r:("ground" if i<16 else "air" if i<24 else "naval") for i,r in enumerate(ROLES)}
RECEIPT = "PASS competitive matchup matrix: mirrored range/domain/cover/fog contracts and legal exchange accounting"
FAIL = re.compile(r"SCRIPT ERROR:|Assertion failed|QA failed:|ERROR:",re.I)

def read_log(path):
    if path.suffix==".zip":
        with zipfile.ZipFile(path) as z:
            names=[n for n in z.namelist() if n.endswith(".log") and not n.endswith("/")]
            if len(names)!=1:
                raise ValueError("Expected exactly one matchup log in "+str(path))
            return z.read(names[0]).decode("utf-8")
    if path.suffix!=".log":
        raise ValueError("Expected matchup .log or .zip")
    return path.read_text(encoding="utf-8")

def parse_shard(log):
    if FAIL.search(log) or RECEIPT not in log.splitlines():
        raise ValueError("Missing clean receipt")
    totals=[json.loads(x[len("MATCHUP_TOTAL "):]) for x in log.splitlines() if x.startswith("MATCHUP_TOTAL ")]
    if len(totals)!=1:
        raise ValueError("Missing unique shard total")
    total=totals[0]
    shard=total["shard"]
    if type(shard) is not int or not 0<=shard<8:
        raise ValueError("Invalid shard number")
    if total["rows"]!=128 or not 0<=total["legal"]<=total["exchanges"] or total["exchanges"]<=128:
        raise ValueError("Invalid exchange totals")
    rows=[json.loads(x[len("MATCHUP_ROW "):]) for x in log.splitlines() if x.startswith("MATCHUP_ROW ")]
    expected={(a,d) for a in ROLES[4*shard:4*shard+4] for d in ROLES}
    keys=set()
    for row in rows:
        a,d=row["attacker"],row["defender"]
        key=(a,d)
        if key not in expected or key in keys:
            raise ValueError("Unexpected or duplicate matchup: "+str(key))
        keys.add(key)
        if row["attacker_domain"]!=DOMAINS[a] or row["defender_domain"]!=DOMAINS[d]:
            raise ValueError("Domain mismatch")
        if type(row["distance"]) is not int or not 1<=row["distance"]<=8:
            raise ValueError("Invalid range")
        if any(type(row[k]) is not int or row[k]<=0 for k in ("attacker_cost","defender_cost")):
            raise ValueError("Invalid role price")
        exchange=row["exchange"]
        if any(type(exchange[k]) is not bool for k in ("legal","visible","consumed")):
            raise ValueError("Invalid exchange flags")
        if any(type(exchange[k]) is not int or exchange[k]<0 for k in ("damage","counter_damage","loss_hp")):
            raise ValueError("Invalid exchange damage")
        if type(exchange["winner"]) is not int or exchange["winner"] not in (-1,0,1):
            raise ValueError("Invalid winner")
        dealt,lost=(row[k] for k in ("hp_weighted_value_dealt","hp_weighted_value_lost"))
        if any(type(v) not in (int,float) or not math.isfinite(v) or v<0 for v in (dealt,lost)):
            raise ValueError("Invalid credit-weighted estimate")
        if dealt>row["defender_cost"]+1e-6 or lost>row["attacker_cost"]+1e-6:
            raise ValueError("Damage value exceeds platform cost")
        if not exchange["legal"] and (dealt or lost or exchange["damage"] or exchange["counter_damage"] or exchange["loss_hp"] or exchange["consumed"] or exchange["winner"]!=-1):
            raise ValueError("Illegal exchange applied damage")
    if keys!=expected or len(rows)!=128:
        raise ValueError("Incomplete matchup shard")
    return total,rows

def summarize_group(rows):
    legal=[r for r in rows if r["exchange"]["legal"]]
    return {"tested":len(rows),"legal":len(legal),"zero_damage":sum(r["exchange"]["damage"]==0 for r in legal),
            "positive_trade":sum(r["hp_weighted_value_dealt"]>r["hp_weighted_value_lost"]+1e-6 for r in legal),
            "negative_trade":sum(r["hp_weighted_value_dealt"]+1e-6<r["hp_weighted_value_lost"] for r in legal),
            "neutral_trade":sum(abs(r["hp_weighted_value_dealt"]-r["hp_weighted_value_lost"])<=1e-6 for r in legal),
            "lethal_wins":sum(r["exchange"]["winner"]==0 for r in legal),
            "consumed":sum(r["exchange"]["consumed"] for r in legal),
            "damage_value_sum":round(sum(r["hp_weighted_value_dealt"] for r in legal),6),
            "loss_value_sum":round(sum(r["hp_weighted_value_lost"] for r in legal),6)}

def consolidate(logs,allow_partial=False):
    rows=[]
    totals={}
    for log in logs:
        total,group=parse_shard(log)
        shard=total["shard"]
        if shard in totals:
            raise ValueError("Duplicate shard")
        totals[shard]=total
        rows.extend(group)
    if not totals or (not allow_partial and set(totals)!=set(range(8))):
        raise ValueError("Incomplete matrix; require all eight shards")
    prices=collections.defaultdict(set)
    for row in rows:
        prices[row["attacker"]].add(row["attacker_cost"])
        prices[row["defender"]].add(row["defender_cost"])
    if any(len(p)!=1 for p in prices.values()):
        raise ValueError("Mixed role prices or versions")
    by_role={}
    for role in ROLES:
        attacks=[r for r in rows if r["attacker"]==role]
        if attacks:
            by_role[role]={"all":summarize_group(attacks),
                           "by_target_domain":{d:summarize_group([r for r in attacks if r["defender_domain"]==d])
                                               for d in ("ground","air","naval")}}
    return {"complete":len(totals)==8,"shards":sorted(totals),"rows":len(rows),
            "exchanges":sum(t["exchanges"] for t in totals.values()),
            "legal_exchanges":sum(t["legal"] for t in totals.values()),
            "by_role":by_role,
            "legal_zero_damage_pairs":[[r["attacker"],r["defender"]] for r in rows if r["exchange"]["legal"] and r["exchange"]["damage"]==0],
            "warning":"One exchange at minimum range, clear terrain and no fog. Not a tier list. No assessment of reachability, supply, capture, support, weather or team composition. Input provenance must be the same certified workflow and commit; matching prices alone do not prove that."}

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("inputs",nargs="+",type=Path)
    p.add_argument("--allow-partial",action="store_true")
    p.add_argument("--output",type=Path,required=True)
    args=p.parse_args()
    result=consolidate((read_log(path) for path in args.inputs),args.allow_partial)
    with args.output.open("x",encoding="utf-8") as f:
        json.dump(result,f,indent=2,sort_keys=True)
        f.write("\n")
    print("Certified matchup rows:",result["rows"],"complete:",result["complete"])

if __name__=="__main__":
    main()
