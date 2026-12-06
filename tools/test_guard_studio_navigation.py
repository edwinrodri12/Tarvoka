"""Ensure the Guard-only HTML transform preserves every original link."""
import unittest
from guard_studio_navigation import install, NAV, MARKER

class NavigationTest(unittest.TestCase):
    def setUp(self):
        self.links=['batalla/','batalla-g09/','apc/','?unidad=g16','?unidad=a01','?unidad=a07']
        self.html='<html><body>'+''.join('<nav aria-label="Navegacion TARVOKA Estudio 3D" style="position:fixed"><a href="%s" title="entry">Link</a></nav>'%url for url in self.links)+'</body></html>'
    def test_all_links_preserved(self):
        out=install(self.html)
        self.assertEqual(NAV.findall(out),NAV.findall(self.html))
        self.assertEqual(out.count(MARKER),1)
        for url in self.links: self.assertEqual(out.count('href="%s"'%url),1)
        self.assertIn('data-tarvoka-guard-nav="1"',out)
        self.assertIn('min-height:44px',out)
    def test_v3_scopes_badge_copy_and_preserves_original(self):
        badge='<div id="tarvoka-engineer-build">Estudio · a123 · <a href="?unidad=a02">A02</a><a href="?unidad=a07">A07</a></div>'
        out=install(self.html.replace('</body>',badge+'</body>'))
        self.assertIn(badge,out)
        self.assertIn('data-guard-nav-version="3"',out)
        self.assertIn('DOMContentLoaded',out)
        self.assertIn('root.dataset.tarvokaGuardNavReady',out)
        self.assertIn('seen.has(href)',out)
    def test_specialist_direct_link_unique_before_activation(self):
        badge='<div id="tarvoka-engineer-build"><a href="?unidad=francotirador">Francotirador</a></div>'
        out=install(self.html.replace('</body>',badge+'</body>'))
        self.assertEqual(out.count('href="?unidad=francotirador"'),1)
        self.assertIn('panel.replaceChildren();',out)
        self.assertIn('delete root.dataset.tarvokaGuardNavReady;',out)
        self.assertIn('panel.replaceChildren(...items)',out)
        self.assertIn('document.querySelectorAll(\'nav[aria-label="Navegacion TARVOKA Estudio 3D"] a[href]\')',out)
    def test_missing_expected_link(self):
        self.assertRaises(ValueError,install,self.html.replace('href="apc/"','href="missing/"'))
    def test_repeated_destination(self):
        self.assertRaises(ValueError,install,self.html.replace('href="apc/"','href="batalla/"'))
    def test_already_installed(self): self.assertRaises(ValueError,install,install(self.html))
    def test_incomplete_html(self): self.assertRaises(ValueError,install,self.html.replace('</body>',''))

if __name__=='__main__': unittest.main()
