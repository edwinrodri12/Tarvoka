#!/usr/bin/env python3
"""Install an accessible, Guard-only navigation drawer in the existing Studio HTML."""
import argparse
import re
from pathlib import Path

NAV = re.compile(r'<nav aria-label="Navegacion TARVOKA Estudio 3D"[^>]*>(<a\b[^>]*>[^<]+</a>)</nav>')
MARKER = 'id="tarvoka-guard-navigation"'
STYLE = '''<style id="tarvoka-guard-navigation-style">
#tarvoka-guard-navigation { display:none; position:fixed; top:12px; left:12px; z-index:1001; color:#ffe5a0; font:700 14px system-ui,Arial,sans-serif; max-width:calc(100vw - 24px); }
html[data-tarvoka-guard-nav="1"][data-tarvoka-guard-nav-ready="1"] body > nav[aria-label="Navegacion TARVOKA Estudio 3D"] { display:none !important; }
html[data-tarvoka-guard-nav="1"][data-tarvoka-guard-nav-ready="1"] #tarvoka-guard-navigation { display:block; }
html[data-tarvoka-guard-nav="1"][data-tarvoka-guard-nav-ready="1"] #tarvoka-engineer-build,
html[data-tarvoka-guard-nav="1"][data-tarvoka-guard-nav-ready="1"] #tarvoka-a02-compact-nav { display:none !important; }
#tarvoka-guard-navigation #tarvoka-guard-build-label { font:600 12px system-ui,Arial,sans-serif; overflow-wrap:anywhere; color:#ffe3a5; padding:8px 3px; border-top:1px solid #e1c275; }
#tarvoka-guard-navigation a[data-guard-build-link] { border:1px solid #e1c275; border-radius:6px; padding:8px; text-decoration:none; color:#ffe5a0; background:#14202a; }
#tarvoka-guard-navigation > summary { box-sizing:border-box; cursor:pointer; min-height:44px; padding:11px 12px; border:2px solid #e1c275; border-radius:9px; background:#111d2e; box-shadow:0 4px 15px #0009; }
#tarvoka-guard-navigation > div { box-sizing:border-box; display:grid; gap:6px; margin-top:6px; padding:8px; max-height:calc(100dvh - 76px); max-width:min(320px,calc(100vw - 24px)); overflow:auto; background:#111d2e; border:1px solid #e1c275; border-radius:9px; }
#tarvoka-guard-navigation:not([open]) > div { display:none; }
#tarvoka-guard-navigation a { box-sizing:border-box; display:flex !important; align-items:center; min-height:44px; white-space:normal; }
#tarvoka-guard-navigation :focus-visible { outline:3px solid white; outline-offset:2px; }
</style>'''
SCRIPT = r'''<script id="tarvoka-guard-navigation-init">
(() => {
  const root = document.documentElement;
  const drawer = document.getElementById('tarvoka-guard-navigation');
  const key = (new URLSearchParams(location.search).get('unidad') || '').trim().toLowerCase();
  if (['g01','guardia','line','infanteria','infantería'].includes(key)) root.dataset.tarvokaGuardNav = '1';
  const panel = drawer.querySelector('div');
  const syncDrawer = () => {
    // Do not leave hidden duplicate direct links in specialist pages.
    // The original links and their IDs stay owned by the publisher.
    if (root.dataset.tarvokaGuardNav !== '1') {
      drawer.open = false;
      panel.replaceChildren();
      delete root.dataset.tarvokaGuardNavReady;
      return;
    }
    if (root.dataset.tarvokaGuardNavReady === '1') return;
    const badge = document.getElementById('tarvoka-engineer-build');
    const originals = [...document.querySelectorAll('body > nav[aria-label="Navegacion TARVOKA Estudio 3D"] a[href]')];
    if (!badge || originals.length < 3) return;
    const items = [];
    const seen = new Set();
    const add = (anchor, buildLink) => {
      const href = anchor.getAttribute('href');
      if (!href || seen.has(href)) return;
      const copy = anchor.cloneNode(true);
      copy.removeAttribute('id');
      if (buildLink) {
        copy.removeAttribute('style');
        copy.setAttribute('data-guard-build-link','');
      }
      items.push(copy);
      seen.add(href);
    };
    originals.forEach(a => add(a, false));
    const label = document.createElement('div');
    label.id = 'tarvoka-guard-build-label';
    label.textContent = (badge.firstChild?.textContent || '').trim().replace(/·\s*$/, '').trim();
    items.push(label);
    badge.querySelectorAll('a[href]').forEach(a => add(a, true));
    panel.replaceChildren(...items);
    root.dataset.tarvokaGuardNavReady = '1';
  };
  new MutationObserver(syncDrawer).observe(root, {attributes:true, attributeFilter:['data-tarvoka-guard-nav']});
  // The publisher adds the badge after this script during HTML assembly.
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', syncDrawer, {once:true});
  else syncDrawer();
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
    hrefs = [re.search(r'\bhref="([^"]+)"', link) for link in links]
    if len(links) < 3 or any(item is None for item in hrefs):
        raise ValueError('missing expected Studio links')
    destinations = [item.group(1) for item in hrefs]
    if len(set(destinations)) != len(destinations) or not {'batalla/', 'batalla-g09/', 'apc/'}.issubset(destinations):
        raise ValueError('unexpected Studio navigation destinations')
    # Copy only existing trusted export anchors; never evaluate URL input.
    drawer = ('<details id="tarvoka-guard-navigation" data-guard-nav-version="3"><summary>Menú del Estudio</summary>'
              '<div aria-label="Navegación del Estudio"></div></details>')
    return html.replace('</body>', STYLE + '\n' + drawer + '\n' + SCRIPT + '\n</body>', 1)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('html', type=Path)
    args = parser.parse_args()
    html = args.html.read_text(encoding='utf-8')
    args.html.write_text(install(html), encoding='utf-8')


if __name__ == '__main__':
    main()
