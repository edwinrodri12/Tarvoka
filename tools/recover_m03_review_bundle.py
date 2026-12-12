"""Recover the exact review tar without trusting short-lived Pages artifacts.

The wrapper is regenerated, never the tar or PCK. A full replay additionally
recomputes the real mobile input/pixel proof against the original browser ZIP.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import tempfile
from zipfile import ZipFile, ZIP_STORED
from review_m03_cross_proof import need, digest, commit, read_zip, browser_sources, verify_bundle
from review_m03_mobile_touch import verify, verify_browser_baseline

FILES={"artifact.tar","tar-sha256.txt","mobile-independent.json","studio-version.json"}
TAR_PATH="build/qa/m03-exact-review/artifact.tar"

def file_sha(path):
    h=hashlib.sha256()
    with Path(path).open("rb") as src:
        for block in iter(lambda:src.read(1024*1024),b""):
            h.update(block)
    return h.hexdigest()

def exact_archive(path,expected):
    need(digest(expected) and file_sha(path)==expected,"archive SHA256 mismatch")

def recover_review(review,expected,manifest,output):
    exact_archive(review,expected)
    need(commit(manifest.get("source_commit")) and digest(manifest.get("bundle_sha256"))
         and manifest.get("m03") in ("V1.38","V1.39"),"unexpected M03 review manifest")
    output=Path(output)
    need(not output.exists(),"refusing to overwrite existing proof wrapper")
    temp=None
    try:
        with ZipFile(review) as original:
            names=original.namelist()
            need(len(names)==len(FILES) and set(names)==FILES,"retained archive inventory")
            need(all(original.getinfo(n).file_size<=1024*1024 for n in FILES-{"artifact.tar"}),
                 "oversized retained metadata")
            need(0<original.getinfo("artifact.tar").file_size<=2*1024**3,"invalid retained tar size")
            need(json.loads(original.read("studio-version.json"))==manifest,"retained manifest mismatch")
            report=json.loads(original.read("mobile-independent.json"))
            need(report.get("source_commit")==manifest["source_commit"] and
                 report.get("bundle_sha256")==manifest["bundle_sha256"] and
                 report.get("revision")==manifest["m03"],"retained mobile identity mismatch")
            line=original.read("tar-sha256.txt").decode().strip()
            parts=line.split("  ")
            need(len(parts)==2 and digest(parts[0]) and parts[1]==TAR_PATH,"retained tar receipt")
            with tempfile.NamedTemporaryFile(dir=output.parent,prefix=output.name+".",suffix=".part",delete=False) as f:
                temp=Path(f.name)
            h=hashlib.sha256()
            with ZipFile(temp,"w",compression=ZIP_STORED,allowZip64=True) as wrapped:
                with original.open("artifact.tar") as src, wrapped.open("artifact.tar","w",force_zip64=True) as dest:
                    for block in iter(lambda:src.read(1024*1024),b""):
                        h.update(block)
                        dest.write(block)
            need(h.hexdigest()==parts[0],"retained tar SHA256 mismatch")
            need(verify_bundle(temp,manifest)==manifest["bundle_sha256"],"retained PCK identity mismatch")
        os.replace(temp,output)
        return dict(review_archive_sha256=expected,tar_sha256=h.hexdigest(),
                    wrapper_sha256=file_sha(output),source_commit=manifest["source_commit"],
                    bundle_sha256=manifest["bundle_sha256"],revision=manifest["m03"],
                    claimed_mobile=report)
    finally:
        if temp is not None:
            temp.unlink(missing_ok=True)

def audit(review,review_sha,browser,browser_sha,touch,touch_sha,output):
    exact_archive(browser,browser_sha)
    exact_archive(touch,touch_sha)
    web=read_zip(browser)
    manifest=browser_sources(web,{})
    recovered=recover_review(review,review_sha,manifest,output)
    try:
        frames=read_zip(touch)
        proof=verify(frames,manifest)
        proof["independent_mobile_D0"]=verify_browser_baseline(frames,web)
        need(proof==recovered.pop("claimed_mobile"),"retained mobile proof differs from independent replay")
        recovered.update(browser_archive_sha256=browser_sha,touch_archive_sha256=touch_sha,mobile=proof)
        return recovered
    except Exception:
        output.unlink(missing_ok=True)
        raise

def main():
    p=argparse.ArgumentParser(description=__doc__)
    for name in ("review","browser","touch","output"):
        p.add_argument("--"+name,type=Path,required=True)
    for name in ("review","browser","touch"):
        p.add_argument("--"+name+"-sha",required=True)
    a=p.parse_args()
    print(json.dumps(audit(a.review,a.review_sha,a.browser,a.browser_sha,a.touch,a.touch_sha,a.output),sort_keys=True))

if __name__=="__main__":main()
