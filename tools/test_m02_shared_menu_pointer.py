#!/usr/bin/env python3
"""Real browser regression for the exact inline shared Studio navigation script.
The canvas is an inert fixture, not the Godot/WebGL model. Full Pages gate still required.
"""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
from playwright.sync_api import sync_playwright

BASE="8c29590e41847a8343547256dad73e0f7d129ae4"
WORKFLOW=".github/workflows/tarvoka-3d-pages.yml"
ALIASES=("m02","missile_boat","lancha_misilera")
LINKS=("a02","destroyer","patrol","m07","m02","m03","a07","a08","medico","logistico","francotirador")
D2=(1123,695)
def script(source):
    matches=re.findall(r'a02_menu = """<script>\n(.*?)</script>"""',source,re.S)
    assert len(matches)==1,"Expected exact inline menu"
    return matches[0]
def fixture(js):
    nav=''.join('<nav aria-label="Navegacion TARVOKA Estudio 3D" style="position:fixed;left:16px;top:'+str(16+60*i)+'px;z-index:1000"><a href="?unidad='+a+'">'+a+'</a></nav>' for i,a in enumerate(("g05","a01","g16")))
    links=' · '.join('<a style="color:inherit" href="?unidad='+a+'">Revisar unidad '+a+' · revisión detallada</a>' for a in LINKS)
    return ('<!doctype html><html><body style="margin:0"><canvas id="canvas" width="1280" height="720" style="position:fixed;inset:0;width:100%;height:100%;background:#14202a"></canvas>'+nav+
            '<div id="tarvoka-engineer-build" role="status" style="position:fixed;right:8px;bottom:8px;z-index:950;padding:4px 7px;background:#14202acc;color:#ffe3a5;font:600 11px system-ui,Arial,sans-serif">Estudio · G05 V19 incluido · 8c29590e4184 · '+links+' · <a href="studio-version.json">versión</a></div><script>window.hits=0;document.getElementById("canvas").addEventListener("click",()=>window.hits++);</script><script>'+js+'</script></body></html>')
def run(old,new,chrome,out):
    assert new==old.replace("'m01','m07','landing_ship','m03'","'m01','m07','landing_ship','m02','missile_boat','lancha_misilera','m03'"),"Unexpected script changes"
    results=[]
    with sync_playwright() as p:
        browser=p.chromium.launch(executable_path=chrome,headless=True,args=["--no-sandbox"])
        try:
            for variant,js in (("old",old),("fixed",new)):
                for alias in (*ALIASES,"a02",""):
                    for width,height,touch in ((1280,720,False),(844,390,True)):
                        context=browser.new_context(viewport={"width":width,"height":height},has_touch=touch,device_scale_factor=1)
                        page=context.new_page()
                        errors=[];page.on("pageerror",lambda e:errors.append(str(e)))
                        page.route("http://studio.test/**",lambda route:route.fulfill(status=200,content_type="text/html",body=fixture(js)))
                        page.goto("http://studio.test/?unidad="+alias)
                        menu=page.locator("#tarvoka-a02-compact-nav")
                        expected=alias=="a02" or (variant=="fixed" and alias in ALIASES)
                        assert menu.count()==int(expected),(variant,alias)
                        x,y=(D2 if width==1280 else (int(width*.877),height-25))
                        hit=page.evaluate("p=>document.elementFromPoint(p.x,p.y)?.closest('#tarvoka-engineer-build,#canvas')?.id",{"x":x,"y":y})
                        if expected:
                            assert not menu.evaluate("el=>el.open")
                            assert hit=="canvas",(variant,alias,hit)
                            if touch:page.touchscreen.tap(x,y)
                            else:page.mouse.click(x,y)
                            assert page.evaluate("window.hits")==1
                            menu.locator("summary").click()
                            assert menu.evaluate("el=>el.open")
                            hrefs=menu.locator("#tarvoka-engineer-build a").evaluate_all("els=>els.map(e=>e.getAttribute('href'))")
                            assert hrefs==["?unidad="+a for a in LINKS]+["studio-version.json"]
                            assert menu.locator('a[href="?unidad=m02"]').count()==1
                            assert menu.locator('a[href="?unidad=m02"]').is_visible()
                            menu.locator("summary").click()
                            assert not menu.evaluate("el=>el.open")
                        elif variant=="old" and alias in ALIASES and width==1280:
                            assert hit=="tarvoka-engineer-build",(alias,hit)
                        assert not errors,errors
                        results.append({"variant":variant,"alias":alias,"viewport":[width,height],"touch":touch,"compact":expected,"hit":hit})
                        context.close()
        finally:browser.close()
    out.write_text(json.dumps({"scope":"actual_browser_fixture_not_webgl","original":BASE,
                               "source_commit":subprocess.check_output(["git","rev-parse","HEAD"],text=True).strip(),
                               "old_script_sha256":hashlib.sha256(old.encode()).hexdigest(),"new_script_sha256":hashlib.sha256(new.encode()).hexdigest(),
                               "cases":results,"full_webgl_certified":False},indent=2)+"\n")
    print("PASS",len(results),"actual Chromium pointer/navigation cases; full WebGL pending")
if __name__=="__main__":
    p=argparse.ArgumentParser();p.add_argument("--chrome",required=True);p.add_argument("--out",required=True,type=Path);a=p.parse_args()
    run(script(subprocess.check_output(["git","show",BASE+":"+WORKFLOW],text=True)),script(Path(WORKFLOW).read_text()),a.chrome,a.out)
