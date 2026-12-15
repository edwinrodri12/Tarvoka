#!/usr/bin/env python3
"""API35/36 landscape QA geometry, not a general Android inset parser.

Preserve API36's status-hidden/navigation-visible contract. For API35,
observe the status bar instead of requiring or changing its visibility.
Unknown dump formats and unsupported screens fail closed.
"""
import re
import math

WIDTH, HEIGHT, MARGIN = 2280, 1080, 8
SWIPE = (2240, 540, 1940, 540, 450)


def need(ok, reason):
    if not ok:
        raise ValueError(reason)


def observe(dump, sdk):
    need(sdk in ('35', '36'), 'Unsupported QA SDK')
    result = {}
    for name, side in (('statusBars', 'TOP'), ('navigationBars', 'BOTTOM')):
        pattern = (r'type='+name+r'\b[^\n]*?frame=\[(-?\d+),(-?\d+)\]'
                   r'\[(-?\d+),(-?\d+)\] visible=(true|false)([^\n]*)')
        rows = set()
        for l,t,r,b,visible,tail in re.findall(pattern,dump):
            hint = re.search(r'\bsideHint=(\w+)',tail)
            need((hint is not None and hint[1]==side) or (sdk=='35' and hint is None),
                 'Unexpected '+name+' side hint')
            rows.add((int(l),int(t),int(r),int(b),visible=='true'))
        need(len(rows)==1,'Missing or ambiguous '+name)
        l,t,r,b,visible = next(iter(rows))
        if name=='statusBars':
            need((l,t,r)==(0,0,WIDTH) and 0<b<=120,'Unexpected status bar geometry')
            need(sdk!='36' or not visible,'API36 status bar must remain hidden')
        else:
            need(visible and l==0 and r==WIDTH and b==HEIGHT and 960<=t<HEIGHT,
                 'Unexpected visible navigation geometry')
        result[name]={'visible':visible,'rect':[l,t,r,b],'side':side}
    return result


def bar_bounds(bars):
    top=bars['statusBars']['rect'][3] if bars['statusBars']['visible'] else 0
    return [0,top,WIDTH,bars['navigationBars']['rect'][1]]


def check_action(dump, sdk, action):
    bars=observe(dump,sdk)
    if action.get('method')=='SYSTEM_EDGE_SWIPE':
        need(action.get('name')=='cancel_a' and action.get('swipe')==list(SWIPE)
             and action.get('physical') is None,'Unexpected edge action')
        points=(SWIPE[:2],SWIPE[2:4])
    else:
        p=action.get('physical')
        need(isinstance(p,list) and len(p)==2 and all(type(v) is int for v in p),
             'Missing physical action point')
        points=(p,)
    l,t,r,b=bar_bounds(bars)
    need(all(l+MARGIN<=x<=r-MARGIN and t+MARGIN<=y<=b-MARGIN for x,y in points),
         'Action intersects system bar or lacks safe margin')
    return bars


def contains(outer, inner):
    return (len(inner)==4 and all(type(v) in (float,int) and math.isfinite(v) for v in inner)
            and outer[0]<=inner[0]<inner[2]<=outer[2]
            and outer[1]<=inner[1]<inner[3]<=outer[3])


def native_bounds(raw, bars):
    need(isinstance(raw,str) and re.fullmatch(r'1(?:,-?\d+){8}',raw) is not None,
         'Invalid native snapshot')
    values=list(map(int,raw.split(',')[1:]))
    surface,safe=values[:4],values[4:]
    need(contains([0,0,WIDTH,HEIGHT],surface),'Render surface outside display')
    need(contains(bar_bounds(bars),safe),'Native safe area overlaps measured bars')
    clipped=[max(surface[0],safe[0]),max(surface[1],safe[1]),
             min(surface[2],safe[2]),min(surface[3],safe[3])]
    guarded=[v+((MARGIN if i<2 else -MARGIN) if v!=surface[i] else 0)
             for i,v in enumerate(clipped)]
    need(contains(surface,guarded),'Empty guarded native area')
    return guarded


def check_controls(raw, bars, controls):
    guarded=native_bounds(raw,bars)
    need(isinstance(controls,dict) and controls,'Missing sampled controls')
    for name,rect in controls.items():
        need(isinstance(rect,list) and contains(guarded,rect),'Control outside guarded native area: '+name)
    return guarded
