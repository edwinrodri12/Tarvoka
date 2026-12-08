"""Extract the actual embedded publication menu; create synthetic browser fixtures."""
import html
import textwrap
from pathlib import Path

root=Path(__file__).resolve().parents[1]
workflow=(root/'.github/workflows/tarvoka-3d-pages.yml').read_text()
start='          a08_modes = ['
end='          viewer.write_text(page.replace('
assert workflow.count(start)==workflow.count(end)==1
block=textwrap.dedent(workflow[workflow.index(start):workflow.index(end)])
out=root/'build/qa/a08-navigation-fixtures'
out.mkdir(parents=True,exist_ok=True)
caps={}
for label,field,value in [
    ('legacy',None,None),
    ('structural','a08_optional_review','structural-v1'),
    ('cockpit','a08_cockpit_review','conformal-v1'),
    ('exhaust','a08_exhaust_review','conformal-v1'),
    ('macro','a08_engine_macro','rear-pair-v1'),
    ('neutral','a08_neutral_review','neutral-v1'),
    ('wing','a08_wing_review','wing-v1'),
]:
    if field: caps[field]=value
    env=dict(info=dict(caps),html=html)
    exec(block,env)
    page='<!doctype html><html><head><meta charset="utf-8"></head><body><nav aria-label="Navegacion TARVOKA Estudio 3D"><a href="batalla/">Batalla 3D</a></nav><div id="tarvoka-engineer-build">Estudio · <a href="?unidad=a08" aria-label="Revisar A08 en el mismo visor">A08</a></div>'+env['a08_menu']+env['a02_menu']+'</body></html>'
    (out/(label+'.html')).write_text(page,encoding='utf-8')
print('PASS A08 navigation fixture generation: actual embedded source, seven capability levels')
