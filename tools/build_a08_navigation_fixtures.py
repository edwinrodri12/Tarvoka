"""Generate browser fixtures from the actual Pages shell, including Guard.

Only manifest version labels are synthetic. The production map links, catalog
badge, compact A08 menu and Guard drawer are executed from their own sources.
"""
import ast
import hashlib
import html
import json
import re
import textwrap
from pathlib import Path

from guard_studio_navigation import install as install_guard

ROOT=Path(__file__).resolve().parents[1]
WORKFLOW=ROOT/'.github/workflows/tarvoka-3d-pages.yml'
SOURCE=WORKFLOW.read_text(encoding='utf-8')
OUT=ROOT/'build/qa/a08-navigation-fixtures'
OUT.mkdir(parents=True,exist_ok=True)


def section(start,end):
    assert SOURCE.count(start)==1 and SOURCE.count(end)==1
    a=SOURCE.index(start)
    return textwrap.dedent(SOURCE[a:SOURCE.index(end,a)])


def shell_badge(info):
    # Exact production badge assignment, rather than a hand-written A08 link.
    a=SOURCE.index("          viewer = root / 'index.html'")
    b=SOURCE.index('          badge = (',a)
    e=SOURCE.index('          # On A02 and destroyer inspection URLs',b)
    code=textwrap.dedent(SOURCE[b:e])
    env=dict(info=info,html=html,commit='a'*40,patrol_revision='1.21')
    exec(code,env)
    return env['badge']


def actual_navigation(path):
    a=SOURCE.index('          def add_link(filepath, href, label, tooltip, top=16):')
    b=SOURCE.index('\n          PY',a)
    tree=ast.parse(textwrap.dedent(SOURCE[a:b]))
    def root_link(node):
        if not isinstance(node,ast.Expr) or not isinstance(node.value,ast.Call):
            return False
        call=node.value
        return isinstance(call.func,ast.Name) and call.func.id=='add_link' and ast.unparse(call.args[0])=="Path('build/web/index.html')"
    selected=[]
    for node in tree.body:
        if isinstance(node,ast.FunctionDef) and node.name=='add_link':
            selected.append(node)
        elif isinstance(node,ast.Assign) and any(isinstance(t,ast.Name) and t.id=='fighter_source' for t in node.targets):
            # Read the same exact model file from the checked-out repository.
            selected.append(node)
        elif root_link(node):
            node.value.args[0]=ast.Name(id='fixture_path',ctx=ast.Load())
            selected.append(node)
        elif isinstance(node,ast.If) and any(root_link(n) for n in node.body):
            for n in node.body:
                if root_link(n):
                    n.value.args[0]=ast.Name(id='fixture_path',ctx=ast.Load())
            selected.append(node)
    assert len(selected)>=7,'Incomplete actual root navigation extraction'
    module=ast.fix_missing_locations(ast.Module(body=selected,type_ignores=[]))
    exec(compile(module,str(WORKFLOW),'exec'),dict(Path=Path,re=re,fixture_path=path))


block=section('          a08_modes = [','          viewer.write_text(page.replace(')
info={'a08':'V1.10.3 EN REVISION','engineer':'G05 V17','a07':'V1.7','m07':'V1.3','m03':'V1.2','logistic_v95_revision':'V95-review'}
proof={}
for label,field,value in [
    ('legacy',None,None),
    ('structural','a08_optional_review','structural-v1'),
    ('cockpit','a08_cockpit_review','conformal-v1'),
    ('exhaust','a08_exhaust_review','conformal-v1'),
    ('macro','a08_engine_macro','rear-pair-v1'),
]:
    if field:info[field]=value
    env=dict(info=dict(info),html=html)
    exec(block,env)
    path=OUT/(label+'.html')
    path.write_text('<!doctype html><html><head><meta charset="utf-8"></head><body></body></html>',encoding='utf-8')
    actual_navigation(path)
    page=install_guard(path.read_text(encoding='utf-8'))
    assert page.count('</body>')==1
    page=page.replace('</body>',shell_badge(info)+env['a08_menu']+env['a02_menu']+'\n</body>')
    path.write_text(page,encoding='utf-8')
    assert page.count('id="tarvoka-engineer-build"')==1
    assert page.count('id="tarvoka-guard-navigation"')==1
    proof[label]={'sha256':hashlib.sha256(path.read_bytes()).hexdigest(),'map_links':len(re.findall(r'<nav aria-label="Navegacion TARVOKA Estudio 3D"',page))}
assert all(x['map_links']>=5 for x in proof.values())
(OUT/'source-shell-receipt.json').write_text(json.dumps({'workflow_sha256':hashlib.sha256(WORKFLOW.read_bytes()).hexdigest(),'guard_navigation_sha256':hashlib.sha256((ROOT/'tools/guard_studio_navigation.py').read_bytes()).hexdigest(),'fixtures':proof},indent=2)+'\n')
print('PASS A08 navigation fixture generation: real map links, real badge, real menu and Guard drawer; five capabilities')
