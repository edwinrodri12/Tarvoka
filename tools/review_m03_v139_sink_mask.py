"""Independently certify physical masks and exact restores during partial sinking."""
import argparse
import json
from pathlib import Path
from review_m03_cross_proof import need, commit, digest, sha, read_zip
from review_m03_material_delta import native_frame_rgb, receipts
from review_m03_v139_housing_full_pose import physical_mask_inventory, WIDTH, HEIGHT

ART="scripts/ui/M03CorvetteV1.gd"
TEST="tests/test_m03_v139_sink_mask.gd"
PREFIX="build/qa/m03-v139-sink-mask/"
PHASES=(0.25,0.5,0.75)
MODES=("baseline","baseline_restored","candidate","candidate_restored",
       "shape_baseline","shape_candidate")
EXACT=dict(changed=0, exact=True, max_delta=0, over_3=0)

def verify_case(row,frames,index,width=WIDTH,height=HEIGHT):
    need(type(index) is int and 0<=index<len(PHASES),"invalid phase index")
    need(row["phase"]==PHASES[index] and row["prefix"]==f"{index}_","phase identity")
    need(set(frames)==set(MODES) and
         all(len(frame)==width*height*3 for frame in frames.values()),"RGB inventory")
    for key,first,second in (
        ("physical","shape_baseline","shape_candidate"),
        ("baseline_restore","baseline","baseline_restored"),
        ("candidate_restore","candidate","candidate_restored")):
        need(row[key]==EXACT and row[key]["exact"] is True,"nonexact receipt "+key)
        need(frames[first]==frames[second],"nonexact raster "+key)
    foreground=physical_mask_inventory(frames["shape_baseline"],width,height)
    need(foreground==physical_mask_inventory(frames["shape_candidate"],width,height),
         "physical foreground mismatch")
    return dict(phase=PHASES[index],foreground=foreground,physical_xor=0,exact_restores=2)

def audit(path,expected,checkout,baseline):
    need(digest(expected) and sha(path.read_bytes())==expected,"archive SHA")
    archive=read_zip(path)
    need(commit(checkout) and archive["checkout.txt"].decode().strip()==checkout,"checkout identity")
    sources=receipts(archive["source-sha256.txt"])
    need(sources=={str(baseline):sha(baseline.read_bytes()),ART:sha(Path(ART).read_bytes()),
                   TEST:sha(Path(TEST).read_bytes())},"source identity")
    need(sources[str(baseline)]!=sources[ART],"identical art")
    names={f"{i}_{m}.png" for i in range(len(PHASES)) for m in MODES}
    hashes=receipts(archive["raster-sha256.txt"])
    need(set(hashes)=={PREFIX+n for n in names|{"stability.json"}},"hash inventory")
    need({n for n in archive if n.endswith(".png")}==names,"PNG inventory")
    need(all(sha(archive[n])==hashes[PREFIX+n] for n in names|{"stability.json"}),"raster SHA")
    rows=json.loads(archive["stability.json"])["records"]
    need(len(rows)==len(PHASES),"phase inventory")
    results=[]
    for i,row in enumerate(rows):
        frames={m:native_frame_rgb(f"{i}_{m}.png",archive[f"{i}_{m}.png"]) for m in MODES}
        results.append(verify_case(row,frames,i))
    need(all(a["foreground"]>b["foreground"] for a,b in zip(results,results[1:])),
         "physical footprint did not decrease during sinking")
    return dict(checkout=checkout,archive_sha256=expected,frames=18,
                physical_masks=3,exact_restores=6,cases=results)

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("archive",type=Path)
    p.add_argument("sha256")
    p.add_argument("checkout")
    p.add_argument("baseline",type=Path)
    p.add_argument("--output",required=True,type=Path)
    a=p.parse_args()
    result=audit(a.archive,a.sha256,a.checkout,a.baseline)
    a.output.write_text(json.dumps(result,sort_keys=True,indent=2)+"\n")
    print("PASS independent M03 sink masks: 18 decoded PNGs, three exact physical masks and six exact restores")

if __name__=="__main__":
    main()
