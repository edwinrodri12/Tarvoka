"""Chromium DOM-only fixture for proposed navigation fix; not native Godot QA."""
import argparse
import json
from pathlib import Path
from playwright.sync_api import sync_playwright

ROOT=Path(__file__).resolve().parent

def exercise(script, browser_executable=None):
    links = ['?unidad=a02', '?unidad=destroyer', '?unidad=patrol', '?unidad=m07',
             '?unidad=a07', '?unidad=a08', '?unidad=medico', '?unidad=medico&vista=casco',
             '?unidad=logistico', '?unidad=francotirador', 'studio-version.json']
    navs = ''.join('<nav aria-label="Navegacion TARVOKA Estudio 3D" style="position:fixed;left:16px;top:%dpx;z-index:1000"><a href="?unidad=a02">Acceso %d</a></nav>' % (16 + i*60, i) for i in range(6))
    badge = '<div id="tarvoka-engineer-build" role="status" style="position:fixed;right:8px;bottom:8px;z-index:950">Estudio · G05 V19 · ' + ' · '.join('<a href="%s">Acceso %d</a>' % (u.replace('&', '&amp;'), i) for i, u in enumerate(links)) + '</div>'
    page_html = '<!doctype html><html><body style="margin:0"><canvas id="native" style="position:fixed;inset:0;width:100vw;height:100vh;background:#253743"></canvas>' + navs + badge + script + '</body></html>'
    with sync_playwright() as p:
        browser = p.chromium.launch(executable_path=browser_executable, args=['--no-sandbox'])
        for width, height in [(1280,720),(844,390),(390,844)]:
            for alias in ['', 'a08']:
                ctx = browser.new_context(viewport={'width':width,'height':height})
                page = ctx.new_page()
                errors=[]
                page.on('pageerror', lambda e: errors.append(str(e)))
                # Synthetic DOM fixture only; inject the route value, not behavior.
                route_expr = "(new URLSearchParams(location.search).get('unidad') || '').trim().toLowerCase()"
                assert page_html.count(route_expr)==1
                page.set_content(page_html.replace(route_expr,json.dumps(alias)),wait_until='load')
                menu = page.locator('#tarvoka-a02-compact-nav' if alias else '#tarvoka-catalog-version-menu')
                assert menu.count()==1 and menu.get_attribute('open') is None
                assert page.locator('#tarvoka-engineer-build').count()==1
                assert page.locator('#tarvoka-engineer-build a').evaluate_all('(links)=>links.map(a=>a.getAttribute("href"))')==links
                assert page.locator('nav[aria-label="Navegacion TARVOKA Estudio 3D"]').count()==6
                summary=menu.locator('summary')
                assert summary.is_visible()
                bounds=summary.bounding_box()
                assert bounds and bounds['x']<16 and bounds['width']<200 and bounds['height']<45
                points=[(width-20,height-20),(int(width*.81),height-44)]
                if (width,height)==(1280,720): points.append((1035,676))
                for x,y in points:
                    assert page.evaluate('([x,y])=>document.elementFromPoint(x,y).id',[x,y])=='native',(width,height,alias,x,y)
                summary.click()
                assert menu.get_attribute('open') is not None
                assert menu.locator('#tarvoka-engineer-build a[href="?unidad=a08"]').is_visible()
                if not alias:
                    page.mouse.click(width-20,height-20)
                    assert menu.get_attribute('open') is None
                    summary.focus()
                    page.keyboard.press('Enter')
                    assert menu.get_attribute('open') is not None
                    page.keyboard.press('Escape')
                    assert menu.get_attribute('open') is None and summary.evaluate('(el)=>document.activeElement===el')
                else:
                    summary.click()
                    assert menu.get_attribute('open') is None
                assert not errors, errors
                print('PASS',width,height,alias or 'catalog')
                ctx.close()
        browser.close()
    print('PASS STUDIO FOOTER: six browser viewport/route cases; 11 links and 6 navigation entries retained')

if __name__=='__main__':
    ap=argparse.ArgumentParser()
    ap.add_argument('--chromium')
    ap.add_argument('--fragment',type=Path,default=ROOT/'catalog_navigation_candidate.html')
    args=ap.parse_args()
    exercise(args.fragment.read_text(encoding='utf-8'),args.chromium)
