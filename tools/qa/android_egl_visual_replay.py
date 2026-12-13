"""Replay archived Godot 4.3 training-map pixels and touch receipts.

Predicates mirror the historical harness at 295a8b6. No OCR, new input,
rendering, device execution or proof of continuous foreground focus.
"""
import io
import re
from PIL import Image, ImageChops, ImageStat
from android_lifecycle_diagnostics import require, PACKAGE
from audit_android_egl_archives import FRAMES, TOUCHES, read, obj, sha

VIEWPORT = (2280, 1080)
REFS = {
    'launch': (None, False), 'battle-initial': ('launch', True),
    'battle-first': ('launch', True), 'command': ('battle-first', True),
    'battle-saved': ('launch', True), 'battle-resumed': ('battle-saved', False),
    'battle-second': ('launch', True), 'cold-home': ('launch', False),
    'battle-cold': ('cold-home', True), 'battle-third': ('cold-home', True),
}
HUD = {'signal': (300, 110, 371, 175), 'attention': (377, 110, 471, 175),
       'risk': (476, 110, 558, 175), 'alerts': (563, 110, 665, 175)}
RESUMED = re.compile(r'mResumedActivity|topResumedActivity|ResumedActivity:')


def decode(raw):
    with Image.open(io.BytesIO(raw)) as image:
        require(image.format == 'PNG' and image.size == VIEWPORT, 'Invalid physical PNG viewport')
        return image.convert('RGB')


def inspect(rgb, raw):
    sample = rgb.resize((80, 45), Image.Resampling.BOX)
    colors = sample.getcolors(80 * 45)
    require(len(colors) >= 24 and ImageStat.Stat(sample.convert('L')).stddev[0] >= 8., 'Blank or nearly uniform frame')
    informative, edges = 0, [0, 0]
    for row in range(3):
        for column in range(4):
            tile = sample.crop((column * 20, row * 15, (column + 1) * 20, (row + 1) * 15))
            if ImageStat.Stat(tile.convert('L')).stddev[0] >= 5.:
                informative += 1
                if column in (0, 3):
                    edges[column // 3] += 1
    black = sum(count for count, color in colors if max(color) < 8) / 3600
    require(informative >= 8 and min(edges) >= 2 and black <= .45, 'Missing edge content or mostly black')
    return dict(sha256=sha(raw), width=2280, height=1080, sample_colors=len(colors),
                informative_tiles=informative, edge_tiles=edges, black_fraction=round(black, 4))


def surface(rgb):
    def fraction(rect, predicate):
        pixels = rgb.crop(rect).resize((160, 90), Image.Resampling.BOX)
        return sum(predicate(*p) for p in pixels.getdata()) / 14400
    gold = lambda r, g, b: r > 150 and g > 105 and r > g and g > b+30
    green = lambda r, g, b: g > r+8 and g > b+8 and g > 45
    return dict(map_green=fraction((350,100,1930,980), green),
                battle_title_gold=fraction((850,12,1430,85), gold),
                battle_end_gold=fraction((1940,930,2260,1050), gold),
                left_title_gold=fraction((15,12,740,85), gold),
                command_resume_gold=fraction((45,310,1160,410), gold))


def require_surface(stage, marks):
    battle = marks['map_green'] >= .25 and marks['battle_title_gold'] >= .005
    if stage.startswith('battle-'):
        require(battle, 'Expected battle HUD and training map')
    elif stage == 'command':
        require(not battle and marks['map_green'] < .18 and marks['left_title_gold'] >= .06
                and marks['command_resume_gold'] >= .015, 'Command identity missing')
    elif stage in ('launch', 'cold-home'):
        require(not battle and marks['map_green'] < .18 and .005 <= marks['left_title_gold'] < .055
                and marks['command_resume_gold'] < .015, 'Home identity missing')
    else:
        raise ValueError('Unknown frame stage')


def difference(a, b):
    diff = ImageChops.difference(a.resize((160,90), Image.Resampling.BOX), b.resize((160,90), Image.Resampling.BOX))
    return sum(max(pixel) >= 24 for pixel in diff.getdata()) / 14400


def hud_clear(battle, command):
    result = {}
    for name, box in HUD.items():
        a, b = list(battle.crop(box).getdata()), list(command.crop(box).getdata())
        mask = [i for i,p in enumerate(a) if max(p) >= 100 and max(p)-min(p) >= 25]
        require(len(mask) >= 64, 'Missing battle HUD reference: '+name)
        overlap = sum(max(abs(x-y) for x,y in zip(a[i],b[i])) <= 12 for i in mask) / len(mask)
        require(overlap < .65, 'Tactical HUD overlaps command center: '+name)
        result[name] = dict(reference_pixels=len(mask), retained_fraction=round(overlap,4))
    return result


def compute(raw, stage, reference):
    rgb = decode(raw)
    evidence = inspect(rgb, raw)
    marks = surface(rgb)
    require_surface(stage, marks)
    delta = difference(reference, rgb) if reference is not None else None
    if REFS[stage][1]:
        require(delta is not None and delta >= .15, 'Still showing prior screen')
    elif reference is not None:
        require(delta <= .15, 'Returned to a different screen')
    result = dict(evidence=evidence, surface=marks, delta=delta)
    if stage == 'command':
        result['hud_clear'] = hud_clear(reference, rgb)
    return result


def replay_frames(run):
    final = {}
    checked = rejected = 0
    for stage in FRAMES:
        ref_name, _ = REFS[stage]
        reference = final.get(ref_name)
        require(ref_name is None or reference is not None, 'Missing visual reference')
        rows = obj(run, 'android/'+stage+'-trace.json')
        for row in rows:
            raw = read(run, 'android/'+row['file'], 32*1024*1024)
            if row['status'] == 'REJECT':
                try:
                    compute(raw, stage, reference)
                except (OSError, ValueError, RuntimeError):
                    rejected += 1
                else:
                    raise ValueError('Rejected frame passes visual predicates: '+row['file'])
            else:
                expected = compute(raw, stage, reference)
                require(all(row.get(key) == value for key,value in expected.items()), 'Recorded visual metrics disagree: '+row['file'])
                checked += 1
        final[stage] = decode(read(run, 'android/'+stage+'.png', 32*1024*1024))
    return dict(accepted_frames=checked, rejected_frames=rejected, hud_regions=len(HUD),
                resumed_delta=difference(final['battle-saved'], final['battle-resumed']))


def replay_actions(run, reference, pid, cold):
    points = reference['points']
    require(set(points) == set(TOUCHES), 'Unexpected touch controls')
    require({n for n in run.namelist() if n.startswith('android/') and n.endswith('-tap.json')} ==
            {'android/'+name+'-tap.json' for name in TOUCHES}, 'Unexpected touch receipt inventory')
    for name in TOUCHES:
        point = points[name]
        require(isinstance(point, list) and len(point) == 2 and all(type(v) in (int,float) and 0<v<1 for v in point), 'Invalid normalized touch reference')
        expected = [2216,60] if name == 'menu_after_first' else [round(2280*point[0]), round(1080*point[1])]
        row = obj(run, 'android/'+name+'-tap.json')
        require(row == dict(control=name, desktop_normalized=point, physical=expected,
                            pid=cold if name in ('home_relaunch','end_relaunch') else pid), 'Touch receipt mismatch: '+name)
        for phase in ('before','after'):
            decode(read(run, 'android/'+name+'-'+phase+'-tap.png', 32*1024*1024))
    component = read(run, 'android/launcher.txt').decode().strip()
    require(component == PACKAGE+'/com.godot.game.GodotApp', 'Unexpected launcher component')
    for path, foreground in (('android/background-activities.txt',False),('final-activities.txt',True)):
        lines = [l for l in read(run,path).decode().splitlines() if RESUMED.search(l)]
        require(lines and all((component in l) == foreground for l in lines), 'Activity snapshot mismatch: '+path)
    for path in ('android/events.txt','final-events.txt'):
        require(not any(PACKAGE in l and re.search(r'am_crash|am_anr',l) for l in read(run,path).decode().splitlines()), 'Recorded crash or ANR: '+path)
    log = read(run,'android/final-logcat.txt',16*1024*1024).decode(errors='replace')
    require(not re.search(r'SCRIPT ERROR:|Parse Error:|Assertion failed|FATAL EXCEPTION',log), 'Runtime error in archived log')
    return dict(touch_receipts=len(TOUCHES), touch_captures=2*len(TOUCHES), activity_snapshots=2,
                crash_event_logs=2, runtime_error_markers=0)


def replay(run, reference, pid, cold):
    return dict(scope='Archived pixel predicates and touch/activity receipts only',
                **replay_frames(run), **replay_actions(run,reference,pid,cold))
