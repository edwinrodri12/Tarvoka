"""Independent offline A08 evidence audit; never substitutes for live WebGL."""
import argparse
import hashlib
import itertools
import json
import re
from pathlib import Path
from urllib.parse import parse_qs, urlparse
from PIL import Image, ImageChops

IDENTITY = ("source_commit", "bundle_sha256", "a08", "a08_source_sha256")
ALIASES = {"a08": (1280, 720), "bombardero": (844, 390)}
ACTIONS = {"a08_move", "a08_attack", "a08_impact", "a08_lod6", "a08_lod8", "a08_lod13", "damage_4", "stop"}
NATIVE = ({f"a08_view_{i}.png" for i in range(6)}
          | {f"a08_damage_{i}.png" for i in range(5)}
          | {f"a08_faction_{i}.png" for i in range(8)}
          | {"a08_bay_open.png", "a08_impact.png", "a08_impact_rest.png",
             "a08_macro_nose.png", "a08_macro_engine.png", "a08_macro_bay.png"})

def need(ok, label):
    if not ok:
        raise ValueError(label)

def unique(root, name):
    found = list(Path(root).rglob(name))
    need(len(found) == 1 and found[0].is_file(), f"Expected exactly one {name}")
    need(found[0].stat().st_size <= 16_000_000, f"Oversized {name}")
    return found[0]

def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()

def read_json(path):
    def pairs(items):
        obj = {}
        for k, v in items:
            need(k not in obj, f"Duplicate JSON key {k}")
            obj[k] = v
        return obj
    def bad_constant(value):
        raise ValueError(f"Nonfinite JSON {value}")
    return json.loads(Path(path).read_text(), object_pairs_hook=pairs, parse_constant=bad_constant)

def rgb(path, dims):
    with Image.open(path) as im:
        need(im.format == "PNG" and im.size == dims, f"Wrong PNG format/size: {path.name}")
        im.verify()
    with Image.open(path) as im:
        return im.convert("RGB")

def identity(manifest, expected_source, expected_model, expected_finish=None):
    need(re.fullmatch(r"[0-9a-f]{40}", manifest.get("source_commit", "")), "Invalid commit")
    need(manifest["source_commit"] == expected_source, "Wrong source commit")
    need(re.fullmatch(r"[0-9a-f]{64}", manifest.get("bundle_sha256", "")), "Invalid package digest")
    need(re.fullmatch(r"V[0-9]+(?:\.[0-9]+)+ EN REVISION", manifest.get("a08", "")), "Wrong review revision")
    need(re.fullmatch(r"[0-9a-f]{64}", expected_model or ""), "Invalid independent model digest")
    need(manifest.get("a08_source_sha256") == expected_model, "Wrong A08 source digest")
    revision = tuple(map(int, manifest["a08"].split()[0][1:].split(".")))
    key = {k: manifest[k] for k in IDENTITY}
    finish_key = "a08_finish_source_sha256"
    if revision >= (1, 10, 3) or finish_key in manifest:
        need(bool(re.fullmatch(r"[0-9a-f]{64}", expected_finish or "")), "Missing independent finish digest")
        need(manifest.get(finish_key) == expected_finish, "Wrong A08 finish digest")
        key[finish_key] = expected_finish
    return key

def difference(a, b):
    return sum(ImageChops.difference(a, b).convert("L").histogram()[9:])

def native_plan(revision):
    """Explicit known archive contracts, never guess inventory from filenames."""
    supported = {"1.6", "1.7", "1.8", "1.9", "1.9.1", "1.10", "1.10.1", "1.10.2", "1.10.3"}
    need(revision in supported, f"Unsupported native revision: {revision}")
    expected = set(NATIVE)
    pairs = [(f"a08_damage_{i}.png", f"a08_damage_{i+1}.png") for i in range(4)]
    pairs.append(("a08_impact_rest.png", "a08_impact.png"))
    pairs.extend((f"a08_faction_{i}.png", f"a08_faction_{j}.png") for i,j in itertools.combinations(range(8),2))
    groups = []
    if revision in {"1.10", "1.10.1", "1.10.2", "1.10.3"}:
        groups.append(("finish", 4))
    if revision in {"1.10.1", "1.10.2", "1.10.3"}:
        groups.append(("rear", 2))
    if revision in {"1.10.2", "1.10.3"}:
        groups.append(("satin", 2))
    if revision == "1.10.3":
        groups.append(("panel", 3))
    for group, count in groups:
        for i in range(count):
            a, b = f"a08_{group}_{i}_old.png", f"a08_{group}_{i}_new.png"
            expected.update((a,b))
            pairs.append((a,b))
    return expected, pairs


def bastion(root, require_neutral):
    path = unique(root, "hashes.json")
    recorded = read_json(path)
    expected = {f"{role}_{i}.png" for role in ("apc","bomber") for i in range(3)}
    need(set(recorded) == expected, "Wrong Bastion comparison inventory")
    need({p.name for p in path.parent.glob("*.png")} == expected, "Unexpected comparison frames")
    sizes, backgrounds, decoded = set(), set(), set()
    for name in sorted(expected):
        p = unique(path.parent, name)
        need(sha(p) == recorded[name], f"Comparison hash mismatch: {name}")
        with Image.open(p) as im:
            dims = im.size
        need(min(dims) >= 120 and max(dims) <= 4096, "Wrong comparison dimensions")
        im = rgb(p, dims)
        need(any(lo != hi for lo,hi in im.getextrema()), "Blank comparison image")
        sizes.add(dims)
        backgrounds.add(im.getpixel((0,0)))
        decoded.add(hashlib.sha256(im.tobytes()).hexdigest())
    need(len(sizes) == 1 and len(decoded) == 6, "Duplicate or inconsistent comparison frames")
    if require_neutral:
        need(len(backgrounds) == 1, "Bastion comparison lighting/background mismatch")
    metrics = read_json(unique(path.parent, "metrics.json"))
    need(set(metrics) == {"apc","bomber"}, "Wrong comparison metric inventory")
    for role, row in metrics.items():
        for key in ("visible_meshes","triangles","distinct_override_materials","textured_meshes"):
            need(type(row.get(key)) is int and row[key] > 0, f"Invalid {role} metric {key}")
        need(row["textured_meshes"] <= row["visible_meshes"], "Invalid textured mesh count")
    return {"hashes":recorded, "metrics":metrics, "same_background":len(backgrounds)==1}


def native(root, revision="1.6"):
    expected, pairs = native_plan(revision)
    evidence_path = unique(root, "evidence.json")
    evidence = read_json(evidence_path)
    need(set(evidence) == expected, "Native inventory mismatch")
    modern = revision in {"1.10", "1.10.1", "1.10.2", "1.10.3"}
    if modern:
        need({p.name for p in evidence_path.parent.glob("*.png")} == expected | {"a08-shared-studio.png"}, "Unexpected native frames")
    images, digests = {}, {}
    for name in sorted(expected):
        path = unique(evidence_path.parent, name)
        digest = sha(path)
        need(evidence[name] == digest, f"Native hash mismatch: {name}")
        image = rgb(path, (900, 650))
        bg = image.getpixel((0, 0))
        pixels = sum(max(abs(a-b) for a,b in zip(px,bg)) > 12 for px in image.getdata())
        need(pixels > 1200, f"Blank native frame: {name}")
        images[name], digests[name] = image, digest
    diffs = {a+" -> "+b:difference(images[a], images[b]) for a,b in pairs}
    need(min(diffs.values()) >= 20, "Invisible native transition")
    if revision not in {"1.6", "1.7"}:
        need(diffs["a08_damage_2.png -> a08_damage_3.png"] >= 600, "Invisible critical damage")
    if modern:
        observed = read_json(unique(evidence_path.parent, "pixel-differences.json"))
        need(observed == diffs and all(type(v) is int for v in observed.values()), "Native difference receipt mismatch")
    studio = unique(evidence_path.parent, "a08-shared-studio.png")
    with Image.open(studio) as im:
        need(im.format == "PNG" and min(im.size) >= 120, "Invalid shared Studio image")
        im.verify()
    result = {"native_revision":revision,"native_hashes":digests,"native_differences":diffs,"shared_frame_sha256":sha(studio)}
    result.update(comparison_evidence(root, revision))
    return result

def comparison_evidence(root, revision):
    # Later inspection revisions must preserve the six independent
    # same-lighting Bastion comparison frames. A valid native inventory
    # alone is not enough to certify the new art.
    if revision in {"1.10.1","1.10.2","1.10.3"}:
        return {"bastion_comparison": bastion(root, require_neutral=True)}
    if revision == "1.10" and list(Path(root).rglob("hashes.json")):
        return {"bastion_comparison": bastion(root, require_neutral=False)}
    return {}


def optional_browser(root, standard, expected_source, expected_optional, cockpit=False):
    """Verify each opt-in against its already certified predecessor."""
    manifest_key = "a08_cockpit_review" if cockpit else "a08_optional_review"
    report_name = "cockpit-review.json" if cockpit else "optional-review.json"
    marker = standard["manifest"].get(manifest_key)
    need(marker == expected_optional, "Wrong independently expected optional review: " + manifest_key)
    if marker is None:
        need(not list(Path(root).rglob(report_name)), "Unexpected optional receipt: " + report_name)
        prefix = "a08-cockpit-" if cockpit else "a08-review-"
        need(not list(Path(root).rglob(prefix+"*.png")), "Unexpected optional screenshots")
        return None
    need(marker == ("conformal-v1" if cockpit else "structural-v1"), "Unsupported optional review")
    if cockpit:
        need(standard["manifest"].get("a08_optional_review") == "structural-v1", "Missing certified structural predecessor")
    report = read_json(unique(root, report_name))
    for field in ("manifest", "served", "base"):
        need(report.get(field) == standard[field], "Optional/standard receipt mismatch: " + field)
    need(report["manifest"] == report["served"], "Optional full served manifest mismatch")
    rows = report["reports"]
    need(len(rows)==2 and {r["alias"] for r in rows}==set(ALIASES), "Wrong optional alias inventory")
    defaults = {r["alias"]: r for r in standard["reports"]}
    hashes, differences = {}, {}
    for row in rows:
        alias = row["alias"]
        default = defaults[alias]
        dims = ALIASES[alias]
        old, new = default["info"], row["info"]
        if cockpit:
            need(old.get("review")=="structural" and old.get("review_active") is True
                 and old.get("review_extra_triangles")==476
                 and (old["visible_meshes"],old["triangles"])==(100,4132), "Wrong structural predecessor")
        else:
            need(not any(k.startswith("review") for k in old), "Standard entry unexpectedly experimental")
            need((old["visible_meshes"], old["triangles"]) == (83,3656), "Standard exact topology")
        url = urlparse(row["url"])
        base = urlparse(report["base"])
        need((url.scheme,url.netloc,url.path)==(base.scheme,base.netloc,base.path)
             and not url.fragment and parse_qs(url.query)=={"unidad":[alias],"rev":[expected_source],"arte":["revision-cabina" if cockpit else "revision-estructural"]},
             "Wrong optional inspected URL")
        need((row["width"],row["height"])==dims and row["errors"]==[], "Wrong optional viewport or browser errors")
        for field in ("role","revision","same_selector","lod","stage","factions","damage_states","transparent","actions"):
            need(new[field]==old[field], "Optional mode changed " + field)
        need(new.get("review")==("cockpit" if cockpit else "structural") and new.get("review_active") is True
             and new.get("review_extra_triangles")== (916 if cockpit else 476)
             and (new["visible_meshes"],new["triangles"])==((106,4572) if cockpit else (100,4132))
             and 0<new["width_ratio"]<=.84 and 0<new["height_ratio"]<=.80, "Wrong optional topology or framing")
        images = []
        pair = (f"a08-review-{alias}.png", f"a08-cockpit-{alias}.png") if cockpit else (f"a08-{alias}.png", f"a08-review-{alias}.png")
        for filename in pair:
            p=unique(root,filename)
            rgb(p,dims)  # verify actual PNG and dimensions
            with Image.open(p) as im:
                rgba=im.convert("RGBA")
                need(rgba.getchannel("A").getextrema()==(255,255), "Nonopaque optional framebuffer")
                image=rgba.convert("RGB")
            need(len(image.resize((160,90)).quantize(colors=64).getcolors() or [])>=16, "Flat optional framebuffer")
            images.append(image)
            hashes[filename]=sha(p)
        dr,dg,db=ImageChops.difference(*images).split()
        difference=sum(ImageChops.lighter(ImageChops.lighter(dr,dg),db).histogram()[19:])
        need(type(row.get("changed")) is int and difference==row["changed"] and difference>=100,
             "Optional framebuffer difference mismatch")
        differences[alias]=difference
    need(len(set(hashes.values()))==4,"Duplicate optional screenshots")
    return {"review":marker,"hashes":hashes,"pixel_differences":differences}

def browser(root, expected_source, expected_model, public=False, expected_identity=None, expected_finish=None, expected_optional=None, expected_cockpit=None):
    report = read_json(unique(root, "report.json"))
    manifest = report["manifest"]
    key = identity(manifest, expected_source, expected_model, expected_finish)
    served = identity(report["served"], expected_source, expected_model, expected_finish)
    need(served == key, "Served identity differs")
    if expected_identity is not None:
        need(key == expected_identity, "Public identity differs from tested build")
    if not public:
        local = read_json(unique(root, "studio-version.json"))
        need(local == manifest, "Preserved manifest mismatch")
    origin = urlparse(report["base"])
    if public:
        need(origin.scheme == "https" and origin.netloc == "edwinrodri12.github.io" and origin.path == "/Tarvoka/", "Wrong public origin")
    else:
        need(origin.scheme == "http" and origin.netloc == "127.0.0.1:8129", "Wrong predeploy origin")
    rows = report["reports"]
    need(len(rows) == 2 and {row["alias"] for row in rows} == set(ALIASES), "Wrong alias inventory")
    hashes = {}
    for row in rows:
        alias = row["alias"]
        dims = ALIASES[alias]
        url = urlparse(row["url"])
        need((url.scheme,url.netloc,url.path) == (origin.scheme,origin.netloc,origin.path), "Wrong inspected URL")
        q = parse_qs(url.query)
        need(q.get("unidad") == [alias] and q.get("rev") == [expected_source], "Wrong inspected alias/revision")
        need((row["width"],row["height"]) == dims and row["errors"] == [], "Wrong viewport or browser errors")
        info = row["info"]
        need(info["role"] == "bomber" and info["revision"] == key["a08"].split()[0][1:]
             and info["same_selector"] is True and info["lod"] == 13 and info["stage"] == 0
             and info["factions"] == 8 and info["damage_states"] == 5
             and info["visible_meshes"] >= 20 and info["triangles"] >= 500 and info["transparent"] == 0
             and 0 < info["width_ratio"] <= .84 and 0 < info["height_ratio"] <= .80
             and ACTIONS <= set(info["actions"]), "Wrong model/control/framing evidence")
        path = unique(root, f"a08-{alias}.png")
        img = rgb(path, dims)
        # Detect blank or nearly flat images; not artistic approval or a
        # substitute for runtime selector/model evidence above.
        reduced = img.resize((160,90)).quantize(colors=64)
        need(len(reduced.getcolors() or []) >= 16, "Flat browser screenshot")
        hashes[alias] = sha(path)
    need(len(set(hashes.values())) == 2, "Duplicate browser screenshots")
    result={"identity":key, "browser_hashes":hashes, "public_origin_verified":public}
    optional=optional_browser(root, report, expected_source, expected_optional)
    if optional is not None: result["optional"]=optional
    need(not expected_cockpit or optional is not None, "Cockpit requires certified structural evidence")
    predecessor=read_json(unique(root,"optional-review.json")) if optional is not None else report
    cockpit=optional_browser(root,predecessor,expected_source,expected_cockpit,cockpit=True)
    if cockpit is not None:
        need(len(set(optional["hashes"].values())|set(cockpit["hashes"].values()))==6,
             "Duplicate three-mode screenshots")
        result["cockpit"]=cockpit
    return result

def model_identity(model, finish=None):
    source = Path(model).read_bytes()
    found = re.findall(rb'const REVISION := "([0-9.]+)"', source)
    need(len(found) == 1, "Missing or ambiguous source revision")
    revision = found[0].decode("ascii")
    native_plan(revision)
    dependency = b'res://scripts/ui/A08InspectionFinishV110.gd' in source
    need(dependency == (finish is not None), "Inspection dependency must match exact model source")
    result = {"revision":revision,"model_sha256":sha(model)}
    if dependency:
        need(Path(finish).is_file() and Path(finish).stat().st_size > 0, "Missing inspection finish source")
        result["finish_sha256"] = sha(finish)
        finish_bytes=Path(finish).read_bytes()
        if b'const STRUCTURE_FLAG:String="a08_structural_panel_review"' in finish_bytes:
            result["optional_review"]="structural-v1"
        if b'const COCKPIT_FLAG:String="a08_cockpit_intake_review"' in finish_bytes:
            need(result.get("optional_review")=="structural-v1"
                 and b'const COCKPIT_TRIANGLE_BUDGET:int=440' in finish_bytes
                 and b'func _conformal_canopy_frame(' in finish_bytes,
                 "Unsupported independent cockpit source")
            result["cockpit_review"]="conformal-v1"
    return result


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--native", type=Path, required=True)
    p.add_argument("--browser", type=Path)
    p.add_argument("--model", type=Path, required=True)
    p.add_argument("--finish", type=Path)
    p.add_argument("--source")
    p.add_argument("--public", type=Path)
    p.add_argument("--out", type=Path, required=True)
    args = p.parse_args()
    need(bool(args.browser) == bool(args.source), "Browser/source must be supplied together")
    need(not args.public or args.browser, "Public proof requires predeployment evidence")
    model = model_identity(args.model, args.finish)
    result = native(args.native, model["revision"])
    result["model_identity"] = model
    if args.browser:
        result.update(browser(args.browser, args.source, model["model_sha256"],
                              expected_finish=model.get("finish_sha256"), expected_optional=model.get("optional_review"), expected_cockpit=model.get("cockpit_review")))
        need(result["identity"]["a08"] == "V"+model["revision"]+" EN REVISION", "Manifest/source revision mismatch")
        if args.public:
            result["public"] = browser(args.public, args.source, model["model_sha256"], True,
                                       result["identity"], expected_finish=model.get("finish_sha256"), expected_optional=model.get("optional_review"), expected_cockpit=model.get("cockpit_review"))
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(json.dumps(result, indent=2, allow_nan=False))
    print("PASS INDEPENDENT A08 ARCHIVE AUDIT:", model, len(result["native_hashes"]), "native frames;", len(result["native_differences"]), "differences; browser:", bool(args.browser), "public:", bool(args.public))

if __name__ == "__main__":
    main()
