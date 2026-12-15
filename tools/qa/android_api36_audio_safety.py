#!/usr/bin/env python3
"""Extra bounds and dispatch checks for the API36 audio trial only.
The proven API33 driver is not modified. Exact fixed emulator geometry, not
an adaptive-phone or scroll certification.
"""
import copy
import math

CANVAS = (1520, 720)
PHYSICAL = (2280, 1080)
SAFE = (0, 0, 2280, 1014)
LOGICAL_SAFE = (0, 0, 1520, 676)
FIELDS = ('master', 'music', 'effects', 'ambience')
RECTS = {'settings', 'sound', 'back', 'apply'} | {
    key + suffix for key in FIELDS for suffix in ('_slider', '_label')}


def require(ok, message):
    if not ok:
        raise ValueError(message)


def validate_reference(ref):
    require(set(ref) == {'schema', 'canvas', 'physical', 'physical_safe', 'logical_safe', 'rects'}
            and type(ref['schema']) is int and ref['schema'] == 3
            and ref['canvas'] == list(CANVAS) and ref['physical'] == list(PHYSICAL)
            and ref['physical_safe'] == list(SAFE) and ref['logical_safe'] == list(LOGICAL_SAFE),
            'Wrong API36 safe reference geometry')
    rects = ref['rects']
    require(type(rects) is dict and set(rects) == RECTS, 'Incomplete safe control roster')
    for name, rect in rects.items():
        require(type(rect) is list and len(rect) == 4 and
                all(type(x) in (int, float) and math.isfinite(x) for x in rect), 'Invalid rect: '+name)
        x0, y0, x1, y1 = rect
        # Only allow subpixel JSON serialization error at the safe bottom.
        require(0 <= x0 < x1 <= 1 and 0 <= y0 < y1 <= SAFE[3]/PHYSICAL[1]+1e-7,
                'Control clipped by API36 safe bounds: '+name)
    return rects


def validate_bars(bars):
    require(set(bars) == {'statusBars', 'navigationBars'}, 'Ambiguous Android bars')
    require(bars['statusBars']['visible'] is False and bars['statusBars']['side'] == 'TOP'
            and bars['navigationBars'] == {'visible':True, 'rect':[0,1014,2280,1080], 'side':'BOTTOM'},
            'Actual API36 bars differ from native reference')
    return bars


def verify_window(sample, parse_bars):
    return validate_bars(parse_bars(sample['windows']))


def verify_action(sample, action, rects, check_bars):
    require(sample['pid'] == action['pid'], 'Dispatch PID differs from tap')
    name = action['control']
    key = name.rsplit('_',1)[0]+'_slider' if name.endswith(('_low','_high')) else name
    require(key in rects and type(action['physical']) is list and len(action['physical']) == 2
            and all(type(v) is int for v in action['physical']), 'Invalid action target')
    x,y = action['physical']
    l,t,r,b = rects[key]
    require(l*PHYSICAL[0] <= x <= r*PHYSICAL[0] and t*PHYSICAL[1] <= y <= b*PHYSICAL[1],
            'Tap outside native control: '+name)
    require(8 <= x <= 2272 and 8 <= y <= 1006, 'Tap intersects system margin')
    return validate_bars(check_bars(sample['windows'], {'physical':[x,y]}))


def self_test():
    rects = {'settings':[.08,.65,.32,.74], 'sound':[.80,.10,.99,.18],
             'back':[.90,.015,.99,.095], 'apply':[.02,.63,.48,.70]}
    for i, key in enumerate(FIELDS):
        y = .25+i*.09
        rects[key+'_slider'] = [.10,y,.39,y+.065]
        rects[key+'_label'] = [.40,y,.46,y+.065]
    ref = dict(schema=3, canvas=list(CANVAS), physical=list(PHYSICAL), physical_safe=list(SAFE),
               logical_safe=list(LOGICAL_SAFE), rects=rects)
    bars = {'statusBars':{'visible':False,'rect':[0,0,2280,36],'side':'TOP'},
            'navigationBars':{'visible':True,'rect':[0,1014,2280,1080],'side':'BOTTOM'}}
    sample = {'pid':'123','windows':'fixture'}
    action = {'pid':'123','control':'master_low','physical':[231,300]}
    validate_reference(ref)
    verify_window(sample, lambda _:bars)
    verify_action(sample, action, rects, lambda *_:bars)
    mutations = [
        lambda r,b,s,a:r.update(schema=2),
        lambda r,b,s,a:r.update(physical_safe=[0,0,2280,1080]),
        lambda r,b,s,a:r.update(logical_safe=[0,0,1520,720]),
        lambda r,b,s,a:r['rects']['apply'].__setitem__(3,.96),
        lambda r,b,s,a:r['rects']['master_slider'].__setitem__(0,True),
        lambda r,b,s,a:r['rects'].pop('sound'),
        lambda r,b,s,a:b['navigationBars']['rect'].__setitem__(1,1000),
        lambda r,b,s,a:b['navigationBars'].update(visible=False),
        lambda r,b,s,a:b['statusBars'].update(visible=True),
        lambda r,b,s,a:a.update(physical=[4,300]),
        lambda r,b,s,a:a.update(physical=[231,1008]),
        lambda r,b,s,a:s.update(pid='456'),
        lambda r,b,s,a:a.update(control='missing'),
    ]
    for mutate in mutations:
        r,b,s,a = copy.deepcopy((ref,bars,sample,action))
        mutate(r,b,s,a)
        try:
            checked = validate_reference(r)
            verify_window(s, lambda _:b)
            verify_action(s,a,checked,lambda *_:b)
        except ValueError:
            continue
        raise RuntimeError('Accepted malformed safe geometry or tap')
    print('PASS API36 audio safe reference and dispatch boundaries; 13 mutations rejected')


if __name__ == '__main__':
    self_test()
