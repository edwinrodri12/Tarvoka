"""Strict replay of six native Godot suites, not an Android runtime approval."""
import hashlib
import json
import re
import sys
import zipfile
from pathlib import Path

PIN = 'fea7c05a447d6aa3c3edc95c83b2d360db6874711e0663167b6c5e7d4b7a8229'
SOURCE = '571731d9b510ff972616cd3faa3f224f6c58d314'
SUITES = {
    'back-original.log': ('official_brand_menus', 6),
    'dialog-safe.log': ('mobile_safe_embedded_dialogs', 4),
    'command-safe.log': ('mobile_safe_command_content', 2),
    'menu-safe.log': ('mobile_safe_menu_content', 5),
    'partial-safe.log': ('mobile_safe_tactical_overlays', 2),
    'production-original.log': ('road_command_menu', 9),
}
BOTTOM = (0.0, 0.0, 1520.0, 670.6667)
CUTOUT = (45.33334, 21.33333, 1449.333, 665.3334)


def need(condition, message):
    if not condition:
        raise ValueError(message)


def parse_geometry(line, marker):
    pattern = rf'{marker} (.*?) (?:controls|buttons)=(\d+) (?:area|viewport|rect)=\[P: \(([-\d.]+), ([-\d.]+)\), S: \(([-\d.]+), ([-\d.]+)\)\]'
    match = re.fullmatch(pattern, line)
    need(match is not None, 'Malformed geometry: ' + line)
    return match[1], int(match[2]), tuple(map(float, match.groups()[2:]))


def contains(outer, inner):
    x,y,w,h = outer
    a,b,c,d = inner
    return c > 0 and d > 0 and a >= x-.002 and b >= y-.002 and a+c <= x+w+.002 and b+d <= y+h+.002


def audit_logs(logs):
    need(set(logs) == set(SUITES) | {'source_commit.txt','import.log'}, 'Receipt inventory mismatch')
    need(logs['source_commit.txt'].strip() == SOURCE, 'Wrong source')
    results = {}
    for name, (suite, count) in SUITES.items():
        body = logs[name]; lines = body.splitlines()
        need(lines[0] == 'QA: tests/test_'+suite+'.gd', 'Wrong suite: '+name)
        need(body.count('Godot Engine v4.3.stable.official.77dcf97d8') == 2, 'Wrong engine: '+name)
        need(lines.count('PASS isolated QA profile probe') == 1, 'Missing profile probe: '+name)
        need(not re.search(r'(?im)^\s*(SCRIPT ERROR:|ERROR:|Parse Error:|FAIL\b|Assertion failed|WARNING:)', body), 'Error in '+name)
        receipts = [l for l in lines if l.startswith('PASS ') and l != 'PASS isolated QA profile probe']
        need(len(receipts) == len(set(receipts)) == count, 'Receipt count or duplicate: '+name)
        results[name] = receipts
    need('Godot Engine v4.3.stable.official.77dcf97d8' in logs['import.log'] and not re.search(r'(?im)^\s*(SCRIPT ERROR:|ERROR:|Parse Error:|FAIL\b|WARNING:)',logs['import.log']), 'Import error')
    for name, prefixes in {
        'back-original.log': ('PASS Android Back routing: one deferred navigation, cancel-only modals', 'PASS opaque navigation visibility: eight full-screen menus'),
        'dialog-safe.log': ('PASS four actual embedded dialogs', 'PASS fifth embedded Home exit dialog'),
        'command-safe.log': ('PASS safe command center four live tabs', 'PASS safe command reopen and clear'),
        'menu-safe.log': ('PASS eight opaque menus', 'PASS real safe menu transitions retain exactly one opaque screen', 'PASS safe menu geometry is idempotent'),
        'partial-safe.log': ('PASS safe radar three tabs', 'PASS safe results panel'),
        'production-original.log': ('PASS system Back cancels actual production quote only', 'PASS production dialog dismissals', 'PASS command production identity: ten denied stale confirmations'),
    }.items():
        need(all(any(line.startswith(prefix) for line in results[name]) for prefix in prefixes), 'Missing semantic receipt: '+name)
    menus = [parse_geometry(l,'SAFE_MENU') for l in logs['menu-safe.log'].splitlines() if l.startswith('SAFE_MENU ')]
    need(len(menus)==20, 'Wrong menu geometry inventory')
    menu_counts=[]; seen=set()
    for i in range(0,16,2):
        a,b=menus[i:i+2]
        need(a[:2]==b[:2] and a[0] not in seen and a[2]==BOTTOM and b[2]==CUTOUT,'Menu variant mismatch')
        seen.add(a[0]);menu_counts.append(a[1])
    need(menu_counts==[9,8,14,19,3,19,12,24], 'Menu control counts differ')
    lookup={row[0]:row[1] for row in menus[:16]}
    need(all(row[0] in lookup and row[1]==lookup[row[0]] and row[2]==BOTTOM for row in menus[16:]),'Menu transition geometry mismatch')
    tabs=[parse_geometry(l,'SAFE_COMMAND') for l in logs['command-safe.log'].splitlines() if l.startswith('SAFE_COMMAND ')]
    expected=[(f'tab={i}',n,rect) for rect in (BOTTOM,CUTOUT) for i,n in enumerate((9,7,2,5))]+[('tab=0',9,CUTOUT)]
    need(tabs==expected,'Command tab geometry mismatch')
    partial=[parse_geometry(l,'SAFE_PARTIAL') for l in logs['partial-safe.log'].splitlines() if l.startswith('SAFE_PARTIAL ')]
    need(len(partial)==8 and [p[1] for p in partial]==[1,1,3,1,1,3,3,3], 'Overlay sample mismatch')
    need(len({p[0] for p in partial[:6]})==1 and partial[6][0]==partial[7][0] and partial[6][0]!=partial[0][0], 'Overlay identity mismatch')
    need(all(contains(CUTOUT if i in (3,4,5,7) else BOTTOM,p[2]) for i,p in enumerate(partial)), 'Overlay outside safe rectangle')
    return {'source':SOURCE,'native_suites':len(SUITES),'functional_receipts':sum(map(len,results.values())),
            'menu_control_counts_per_variant':menu_counts,'menu_control_observations':2*sum(menu_counts),
            'menu_transition_samples':4,'command_control_observations':46,'command_reopen_samples':1,
            'overlay_samples':len(partial),'profile_probes':len(SUITES),'android_runtime_certified':False,'production_approved':False}


def audit(path):
    raw=Path(path).read_bytes()
    need(hashlib.sha256(raw).hexdigest()==PIN,'Archive SHA mismatch')
    with zipfile.ZipFile(path) as z:
        need(len(z.namelist())==len(set(z.namelist()))==8 and z.testzip() is None,'Archive inventory/CRC mismatch')
        return audit_logs({n:z.read(n).decode() for n in z.namelist()})


def self_test(path):
    audit(path)
    with zipfile.ZipFile(path) as z:
        logs={n:z.read(n).decode() for n in z.namelist()}
    cases=[
        ('wrong source','source_commit.txt',lambda s:'0'*40),
        ('missing Back receipt','back-original.log',lambda s:s.replace('PASS Android Back routing:', 'IGNORED Android Back routing:')),
        ('duplicate receipt','dialog-safe.log',lambda s:s+s.splitlines()[-2]+'\n'),
        ('shifted menu bounds','menu-safe.log',lambda s:s.replace('670.6667','710.0',1)),
        ('missing command control','command-safe.log',lambda s:s.replace('buttons=9','buttons=8',1)),
        ('clipped overlay','partial-safe.log',lambda s:s.replace('927.2001','1400.0',1)),
        ('runtime error','production-original.log',lambda s:s+'\nSCRIPT ERROR: injected\n'),
        ('wrong engine','back-original.log',lambda s:s.replace('v4.3.stable','v4.4.stable')),
    ]
    for name,key,mutate in cases:
        changed=dict(logs);changed[key]=mutate(changed[key]);need(changed[key]!=logs[key],'Fixture unchanged: '+name)
        try:audit_logs(changed)
        except ValueError as exc:print('PASS reject',name,str(exc))
        else:raise AssertionError(name)


if __name__=='__main__':
    print(json.dumps(audit(sys.argv[1]),indent=2))
    if '--self-test' in sys.argv[2:]:self_test(sys.argv[1])
