# Texts of the game that English does not have yet. The string literals of the
# scripts reachable from Main are compared with scripts/lang/English.gd; those
# that are not texts of the game are listed in not_texts.json.
#   python tools/lang/untranslated.py            fails if one is missing
#   python tools/lang/untranslated.py --accept   they are not texts: note them
import re,sys,json,collections
from pathlib import Path
here=Path(__file__).resolve().parent; root=here.parents[1]
S=root/'scripts'
classes={}; texts={}
for p in S.rglob('*.gd'):
    t=p.read_text(encoding='utf-8',errors='replace'); texts[p]=t
    m=re.search(r'^class_name\s+(\w+)',t,re.M)
    if m: classes[m.group(1)]=p
def tokens(t):
    """(kind,value,line) with strings and the rest of the code."""
    i=0;n=len(t);line=1;code=[]
    while i<n:
        c=t[i]
        if c=='#':
            j=t.find('\n',i); i=n if j<0 else j; continue
        if c in '"\'':
            q=t[i:i+3] if t[i:i+3] in ('"""',"'''") else c
            j=i+len(q); buf=[]
            while j<n and not t.startswith(q,j):
                if t[j]=='\\' and j+1<n: buf.append(t[j:j+2]); j+=2
                else: buf.append(t[j]); j+=1
            yield 's',''.join(buf),line,''.join(code[-160:]),len(q)
            line+=t.count('\n',i,j); i=j+len(q); code.append('§'); continue
        if c=='\n': line+=1
        code.append(c); i+=1
todo=[]; seen=set()
def add(p):
    if p in texts and p not in seen: seen.add(p); todo.append(p)
main=root/'scenes/Main.tscn'
for s in root.glob('scenes/*.tscn'):
    for m in re.findall(r'res://(scripts/[^"]+\.gd)',s.read_text(encoding='utf-8')): add(root/m)
add(S/'audio/CampaignAudioRouter.gd')
while todo:
    p=todo.pop(); t=texts[p]
    for m in re.findall(r'res://(scripts/[^"]+\.gd)',t): add(root/m)
    for w in set(re.findall(r'\b[A-Z]\w+',t)):
        if w in classes: add(classes[w])
    for m in re.findall(r'res://(scenes/[^"]+\.tscn)',t):
        q=root/m
        if q.exists():
            for k in re.findall(r'res://(scripts/[^"]+\.gd)',q.read_text(encoding='utf-8')): add(root/k)
skip=re.compile(r'(push_error|push_warning|print|printerr|assert|preload|load|has_meta|get_meta|set_meta|get_node|find_child|shader_parameter|RegEx|compile)\s*\(\s*(?:[^()]*,)?\s*$')
def useful(v,code):
    if not re.search(r'[A-Za-zÁÉÍÓÚÑáéíóúñ]{2}',v): return False
    if re.match(r'^(res|user|uid|http)s?:',v) or skip.search(code): return False
    if 'void fragment' in v or 'shader_type' in v or 'uniform ' in v: return False
    if re.fullmatch(r'[a-z0-9_./:%\-{}$]+',v): return False         # identifiers
    if re.fullmatch(r'#?[0-9a-fA-F]{6,8}',v): return False
    if re.fullmatch(r'[A-Za-z]+[0-9]*[A-Z_]\w*|[A-Z][a-z]+\d\w*',v) and ' ' not in v and not v.isupper(): return False # CamelCase
    return True
def joined(t):
    """Literals that the code adds to one another are one text."""
    last=None
    for _,v,line,code,q in tokens(t):
        v=v.replace('\\n','\n').replace('\\t','\t').replace('\\"','"').replace("\\'","'").replace('\\\\','\\')
        gap=code[code.rfind('§')+1:] if '§' in code else code
        if last and re.fullmatch(r'[\s\\]*\+[\s\\]*',gap): last=(last[0]+v,last[1],last[2]); continue
        if last: yield last
        last=(v,line,code)
    if last: yield last
MODEL=re.compile(r'(Sculpt|Studio|3D|Hero|Finish|Armor|Damage|Surface|Detail|Architecture|Kinematics|Mechanics|Visual|Carrier|Bake|Renderer|Warmup)[A-Za-z]*(V\d+)?\.gd$|V\d+\.gd$')
KEEP={'Battle3DMapView.gd','Battle3DOrders.gd','UnitStatusOverlay3D.gd','UnitDetailData.gd','ArmyDetail.gd'}
AWAY=('online/','ui/BastionStudio','ui/CombinedArt','community/CommunityMapEditorScreenV1','community/CommunityMapCanvasV1')
NODE=re.compile(r'(\.name|\bname)\s*(:?=|\+=)\s*$|\.(add_theme_\w+|theme_type_variation|begins_with|ends_with|get_theme_\w+|play_cue|emit_signal|connect|call|call_deferred|has_signal|has_method|get|set|has|erase)\(\s*$')
rows=collections.OrderedDict()
for p in sorted(seen):
    rel=p.relative_to(S).as_posix()
    if rel.startswith(AWAY) or 'scripts/lang' in p.as_posix(): continue
    if re.search(r'Studio|Hero\d|InspectionFinish',p.name): continue
    model=MODEL.search(p.name) and p.name not in KEEP
    for v,line,code in joined(texts[p]):
        if model and ' ' not in v.strip(): continue
        if useful(v,code) and not NODE.search(code): rows.setdefault(v,[]).append('%s:%d'%(p.relative_to(S).as_posix(),line))
unquote=lambda v: v.replace('\\n','\n').replace('\\"','"').replace('\\\\','\\')
english={unquote(k) for k in re.findall(r'^\t\t"((?:[^"\\]|\\.)*)": "',(S/'lang/English.gd').read_text(encoding='utf-8'),re.M)}
noted=here/'not_texts.json'
known=set(json.loads(noted.read_text(encoding='utf-8'))) if noted.exists() else set()
new=[v for v in rows if v not in english and v not in known]
if '--accept' in sys.argv:
    noted.write_text(json.dumps(sorted((known|set(new))&set(rows)),ensure_ascii=False,indent=0)+'\n',encoding='utf-8',newline='\n')
    print('noted',len(new)); sys.exit()
sys.stdout.reconfigure(encoding='utf-8')
for v in new: print(rows[v][0],repr(v))
print('texts',len(rows),'in English',len(english),'without translation',len(new))
sys.exit(1 if new else 0)