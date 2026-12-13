"""Stage the reusable real Android board QA without changing source templates."""
import argparse
import re
from pathlib import Path
from verify_m03_android_live_board import need

def authored_revision(source):
    rows=re.findall(r'root\.set_meta\("m03_art_revision","([0-9]+\.[0-9]+)"\)',source)
    need(len(rows)==1,"one canonical authored M03 revision")
    return rows[0]

def substitute(text,old,new):
    need(text.count(old)==1,"exact runner template anchor: "+old)
    return text.replace(old,new)

def prepare(art,runner,scene,out,receipt):
    revision=authored_revision(art.read_text())
    gd=substitute(runner.read_text(),'const EXPECTED_REVISION:="CANONICAL_REVISION"',f'const EXPECTED_REVISION:="{revision}"')
    tscn=substitute(scene.read_text(),"res://tests/android_m03_live_board/runner.gd","res://qa_android_m03_live_board/runner.gd")
    out.mkdir(parents=True,exist_ok=True)
    (out/"runner.gd").write_text(gd)
    (out/"runner.tscn").write_text(tscn)
    receipt.write_text(revision+"\n")
    return revision

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("out",type=Path)
    p.add_argument("receipt",type=Path)
    a=p.parse_args()
    revision=prepare(Path("scripts/ui/M03CorvetteV1.gd"),Path("tests/android_m03_live_board/runner.gd"),Path("tests/android_m03_live_board/runner.tscn"),a.out,a.receipt)
    print("Prepared exact authored M03 revision",revision)
