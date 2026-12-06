#!/usr/bin/env python3
"""Install an accessible, Guard-only navigation drawer in the existing Studio HTML."""
import argparse
import re
from pathlib import Path

NAV = re.compile(r'<nav aria-label="Navegacion TARVOKA Estudio 3D"[^>]*>(<a\b[^>]*>[^<]+</a>)</nav>')
MARKER = 'id="tarvoka-guard-navigation"'
STYLE = '''<style id="tarvoka-guard-navigation-style">
#tarvoka-guard-navigation { display:none; position:fixed; top:12px; left:12px; z-index:1001; color:#ffe5a0; font:700 14px system-ui,Arial,sans-serif; max-width:calc(100vw - 24px); }
html[data-tarvoka-guard-nav="1"] body > nav[aria-label="Navegacion TARVOKA Estudio 3D"] { display:none !important; }
html[data-tarvoka-guard-nav="1"] #tarvoka-guard-navigation { display:block; }
#tarvoka-guard-navigation > summary { box-sizing:border-box; cursor:pointer; min-height:44px; padding:11px 12px; border:2px solid #e1c275; border-radius:9px; background:#111d2e; box-shadow:0 4px 15px #0009; }
#tarvoka-guard-navigation > div { box-sizing:border-box; display:grid; gap:6px; margin-top:6px; padding:8px; max-height:calc(100dvh - 76px); max-width:min(320px,calc(100vw - 24px)); overflow:auto; background:#111d2e; border:1px solid #e1c275; border-radius:9px; }
#tarvoka-guard-navigation:not([open]) > div { display:none; }
#tarvoka-guard-navigation a { box-sizing:border-box; display:flex !important; align-items:center; min-height:44px; white-space:normal; }
#tarvoka-guard-navigation :focus-visible { outline:3px solid white; outline-offset:2px; }
</style>'''
SCRIPT = '''<script id="tarvoka-guard-navigation-init">
(() => {
  const root = document.documentElement;
  const drawer = document.getElementById('tarvoka-guard-navigation');
  const key = (new URLSearchParams(location.search).get('unidad') || '').trim().toLowerCase();
  if (['g01','guardia','line','infanteria','infantería'].includes(key)) root.dataset.tarvokaGuardNav = '1';
  new MutationObserver(() => { if (root.dataset.tarvokaGuardNav !== '1') drawer.open = false; }).observe(root, {attributes:true, attributeFilter:['data-tarvoka-guard-nav']});
  drawer.addEventListener('keydown', event => {
    if (event.key === 'Escape' && drawer.open) { drawer.open = false; drawer.querySelector('summary').focus(); event.preventDefault(); }
  });
})();
</script>'''


def install(html: str) -> str:
    if MARKER in html or 'id="tarvoka-guard-navigation-style"' in html or 'id="tarvoka-guard-navigation-init"' in html:
        raise ValueError('Guard navigation already installed or incomplete')
    if html.count('</body>') != 1:
        raise ValueError('expected one HTML body end')
    links = NAV.findall(html)
    hrefs = [re.search(r'\bhref="([^\\"]+)"', link) for link in links]
    if len(links) < 3 or any(item is None for item in hrefs):
        raise ValueError('missing expected Studio links')
    destinations = [item.group(1) for item in hrefs]
    if len(set(destinations)) != len(destinations) or not {'batalla/', 'batalla-g09/', 'apc/'}.issubset(destinations):
        raise ValueError('unexpected Studio navigation destinations')
    # Copy only existing trusted export anchors; never evaluate URL input.
    drawer = ('<details id="tarvoka-guard-navigation"><summary>Menú del Estudio</summary>'
              '<div aria-label="Navegación del Estudio">' + ''.join(links) + '</div></details>')
    return html.replace('</body>', STYLE + '\n' + drawer + '\n' + SCRIPT + '\n</body>', 1)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('html', type=Path)
    args = parser.parse_args()
    html = args.html.read_text(encoding='utf-8')
    args.html.write_text(install(html), encoding='utf-8')


if __name__ == '__main__':
    main()
