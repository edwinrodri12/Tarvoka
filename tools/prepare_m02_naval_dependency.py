"""Replay the already validated native Web package with the reconciled
M02 navigation correction. Never alter PCK, WASM or loader; fixture only.
"""
import hashlib
import html
import json
from pathlib import Path
import re
import struct
import subprocess

root=Path("build/web")
pck=root/"index.pck"
def sha(data):
    return hashlib.sha256(data).hexdigest()
def git(*args):
    return subprocess.check_output(["git",*args])
manifest=root/"studio-version.json"
info=json.loads(manifest.read_text())
assert info["source_commit"]=="c5f2e742b235210ac3ba2639ccec06016767b3f3"
assert info["status"]=="isolated-preview-not-deployed"
assert sha(pck.read_bytes())==info["bundle_sha256"]
assert info["bundle_sha256"]=="fa0bcd3165898e2820356da29d4638791abc0c7663ba8dad3267d265b4fa16f1"
source=git("show",info["source_commit"]+":scripts/ui/M02MissileBoatV1.gd")
assert git("hash-object","scripts/ui/M02MissileBoatV1.gd").decode().strip()=="95d0023145f021e6b1ea85a64f15dae5dc79d0cf"
assert source==Path("scripts/ui/M02MissileBoatV1.gd").read_bytes()
assert re.findall(r'const REVISION: String = "([0-9.]+)"',source.decode())==["1.4.6"]
info.update(m02_revision="1.4.6",m02_entry="?unidad=m02",m02_source_sha256=sha(source))
# Independently validate the PCK v2 index, and the actual compiled module.
data=pck.read_bytes()
assert data[:4]==b"GDPC" and struct.unpack_from("<I",data,4)[0]==2
offset=struct.unpack_from("<Q",data,24)[0]
count=struct.unpack_from("<I",data,96)[0]
i=100; files={}
for _ in range(count):
    length=struct.unpack_from("<I",data,i)[0]; i+=4
    name=data[i:i+length].rstrip(b"\0").decode(); i+=length
    pos,size=struct.unpack_from("<QQ",data,i)
    digest=data[i+16:i+32]
    flags=struct.unpack_from("<I",data,i+32)[0]; i+=36
    assert name not in files and flags==0 and offset+pos+size<=len(data)
    raw=data[offset+pos:offset+pos+size]
    assert hashlib.md5(raw).digest()==digest,name
    files[name]=raw
assert i<=offset and len(files)==1668
for stem in ("M02MissileBoatV1","M02BattleActionsV1","BastionStudioAdapter"):
    key="res://scripts/ui/"+stem
    assert files[key+".gdc"].startswith(b"GDSC")
    assert files[key+".gd.remap"]==('[remap]\n\npath="'+key+'.gdc"\n').encode()
publisher=Path(".github/workflows/tarvoka-3d-pages.yml").read_text()
old_publisher=git("show",info["source_commit"]+":.github/workflows/tarvoka-3d-pages.yml").decode()
def compact(src):
    matches=re.findall(r'a02_menu = """(<script>[\s\S]*?</script>)"""',src)
    assert len(matches)==1
    return matches[0]
old,corrected=compact(old_publisher),compact(publisher)
assert corrected==old.replace("'m01','m07','landing_ship','m08','usv'","'m01','m07','landing_ship','m02','missile_boat','lancha_misilera','m08','usv'"),"only exact approved aliases may change"
# Reuse the exact full footer expression from the reconciled workflow.
# Supplement known demo labels for non-tested units only in the HTML fixture;
# do not manufacture manifest capabilities or certify those unrelated units.
blocks=re.findall(r'(?m)^          badge = \(\n([\s\S]*?)^          \)\n',publisher)
blocks=[b for b in blocks if 'tarvoka-engineer-build' in b and '?unidad=m02' in b]
assert len(blocks)==1
labels=dict(info,engineer="G05",m07="V1.6",m03="revisión",a07="revisión",a08="revisión")
badge=eval("("+blocks[0]+")",{"__builtins__":{},"html":html},{"info":labels,"commit":info["source_commit"],"patrol_revision":"revisión"})
assert badge.count('href="?unidad=m02"')==1
page=root/"index.html"
source_html=page.read_text()
assert source_html.count(old)==1
# The previous fixture's badge has no nested div. Replace it with the exact
# production footer expression, while retaining its original nav and loader.
source_html,n=re.subn(r'<div id="tarvoka-engineer-build"[^>]*>[\s\S]*?</div>',lambda _:badge,source_html)
assert n==1
fixed=source_html.replace(old,corrected,1)
assert fixed.count(corrected)==1
page.write_text(fixed)
info["preview_menu_scope"]="isolated exact production footer/compact menu; M02 fix replay, original validated PCK unchanged"
manifest.write_text(json.dumps(info,indent=2)+"\n")
assert sha(pck.read_bytes())==info["bundle_sha256"]
Path("build/qa/m02-dependency").mkdir(parents=True,exist_ok=True)
Path("build/qa/m02-dependency/assembly.json").write_text(json.dumps({
    "source_commit":info["source_commit"],"bundle_sha256":info["bundle_sha256"],
    "m02_source_sha256":info["m02_source_sha256"],"pck_resources":count,
    "old_menu_sha256":sha(old.encode()),"fixed_menu_sha256":sha(corrected.encode()),
    "html_sha256":sha(page.read_bytes()),"scope":"isolated fixture, no deploy"
},indent=2)+"\n")
print("PASS exact M02 pointer correction on immutable native Web package")
