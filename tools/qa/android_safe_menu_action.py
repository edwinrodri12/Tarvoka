#!/usr/bin/env python3
"""Pure SDK-aware selector for the existing measured native menu receipts.

No ADB calls or inferred device geometry. The runtime caller must obtain a
stable current receipt, verify foreground/PID, and recheck before dispatch.
"""
import math
from android_system_bar_policy import observe, native_bounds, check_action, need

TARGETS={'home':{'story','skirmish','arsenal','saves','settings','credits','continue'},
         'story':{'back'},'skirmish':{'back','factions'},'factions':{'back'},
         'arsenal':{'back'},'saves':{'back'},'settings':{'back'},'credits':{'back'}}


def rect(raw):
    need(isinstance(raw,list) and len(raw)==4 and
         all(type(x) in (int,float) and math.isfinite(x) for x in raw) and
         raw[2]>0 and raw[3]>0,'Invalid logical rectangle')
    return raw


def physical(raw,viewport,surface):
    x,y,w,h=rect(viewport)
    a,b,c,d=rect(raw)
    l,t,r,bot=surface
    return [l+(a-x)*(r-l)/w,t+(b-y)*(bot-t)/h,
            l+(a+c-x)*(r-l)/w,t+(b+d-y)*(bot-t)/h]


def enclosed(outer,inner,tol=.05):
    return (inner[0]<inner[2] and inner[1]<inner[3] and
            outer[0]-tol<=inner[0] and outer[1]-tol<=inner[1] and
            inner[2]<=outer[2]+tol and inner[3]<=outer[3]+tol)


def intersect(a,b):
    return [max(a[0],b[0]),max(a[1],b[1]),min(a[2],b[2]),min(a[3],b[3])]


def geometry(row,windows,sdk):
    screen=row['screen']
    need(screen in TARGETS and set(row['controls'])==TARGETS[screen],'Wrong menu target inventory')
    bars=observe(windows,sdk)
    safe=native_bounds(row['snapshot'],bars)
    surface=list(map(int,row['snapshot'].split(',')[1:5]))
    def map_rect(value):return physical(value,row['viewport'],surface)
    projected=map_rect(row['safe']);root=map_rect(row['root'])
    need(enclosed(safe,projected) and enclosed(projected,safe),'Menu safe projection mismatch')
    need(enclosed(surface,root) and enclosed(root,surface),'Opaque menu root not full render surface')
    result={}
    for name,target in row['controls'].items():
        need(set(target)=={'rect','clip','scroll','disabled'} and type(target['scroll']) is bool and type(target['disabled']) is bool,'Wrong menu control schema')
        raw=rect(target['rect'])
        need(raw[2]>=44 and raw[3]>=44,'Undersized menu button '+name)
        bound=map_rect(raw);clip=map_rect(target['clip'])
        need(enclosed(safe,clip if target['scroll'] else bound),'Menu button or scroll viewport overlaps system area')
        hit=intersect(intersect(bound,clip),safe)
        result[name]={'bounds':bound,'clip':intersect(clip,safe),'hit':hit,
                      'scroll':target['scroll'],'disabled':target['disabled']}
    if screen=='home':
        need(type(row['scroll_y']) is int and row['scroll_y']>=0,'Invalid home scroll position')
        need(enclosed(safe,map_rect(row['scroll_rect'])),'Home scroll viewport unsafe')
    return result


def choose(row,windows,sdk,target):
    controls=geometry(row,windows,sdk)
    need(target in controls,'Unknown menu target')
    c=controls[target]
    need(not c['disabled'],'Menu target disabled: '+target)
    hit=c['hit']
    if hit[2]-hit[0]>=32 and hit[3]-hit[1]>=32:
        points=[round((hit[0]+hit[2])/2),round((hit[1]+hit[3])/2)]
        # No numerical tolerance for the actual dispatched integer point.
        need(hit[0]<=points[0]<=hit[2] and hit[1]<=points[1]<=hit[3],'Rounded point outside visible target')
        check_action(windows,sdk,{'physical':points})
        return {'kind':'tap','points':points}
    need(c['scroll'],'Unreachable fixed menu target')
    clip=c['clip']
    need(clip[2]-clip[0]>=60 and clip[3]-clip[1]>=120,'Scroll area too small')
    x=round((clip[0]+clip[2])/2)
    a=round(clip[1]+.25*(clip[3]-clip[1]));b=round(clip[1]+.75*(clip[3]-clip[1]))
    for y in (a,b):check_action(windows,sdk,{'physical':[x,y]})
    return {'kind':'scroll','points':[x,a,x,b,450] if c['bounds'][1]<clip[1] else [x,b,x,a,450]}
