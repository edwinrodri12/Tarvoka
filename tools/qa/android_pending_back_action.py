"""Explicit native Back variant of the disposable pending-order QA trial."""
import hashlib
import re
from android_qa_focus import background_component, foreground_component

CANCEL = 'cancel_a'
BACK = 'KEYCODE_BACK'
EDGE = 'SYSTEM_EDGE_SWIPE'
# Fixed landscape emulator coordinates; never a user device.
SWIPE = (1,540,340,540,450)


def require(ok, message):
    if not ok:
        raise ValueError(message)


def action_record(name, point, pid, cancel_with_back=False, *, edge=False):
    require(type(edge) is bool and (not edge or cancel_with_back), 'Invalid edge action mode')
    require(type(cancel_with_back) is bool and isinstance(pid, str) and
            re.fullmatch(r'[1-9][0-9]*', pid), 'Invalid action mode or PID')
    require(isinstance(point, (list, tuple)) and len(point) == 2 and
            all(type(v) in (int, float) and 0 < v < 1 for v in point), 'Invalid action point')
    if cancel_with_back and name == CANCEL:
        if edge:
            return dict(name=name, physical=None, pid=pid, method=EDGE, swipe=list(SWIPE))
        return dict(name=name, physical=None, pid=pid, method=BACK)
    return dict(name=name, physical=[round(2280*point[0]), round(1080*point[1])], pid=pid)


def dispatch(action, adb, current_pid):
    """Caller owns emulator isolation and pre/post focus and visual captures."""
    pid = action['pid']
    require(isinstance(pid, str) and re.fullmatch(r'[1-9][0-9]*', pid), 'Invalid action PID')
    if action.get('method') == EDGE:
        require(action == dict(name=CANCEL, physical=None, pid=pid, method=EDGE, swipe=list(SWIPE)),
                'Edge swipe restricted to exact pending-order cancellation')
        args = ('shell', 'input', 'touchscreen', 'swipe', *map(str,SWIPE))
    elif 'method' in action:
        require(action == dict(name=CANCEL, physical=None, pid=pid, method=BACK),
                'Native Back restricted to pending-order cancellation')
        args = ('shell', 'input', 'keyevent', BACK)
    else:
        point = action['physical']
        require(set(action) == {'name', 'physical', 'pid'} and isinstance(point, list) and
                len(point) == 2 and all(type(v) is int for v in point) and
                0 < point[0] < 2280 and 0 < point[1] < 1080, 'Invalid physical touch')
        args = ('shell', 'input', 'tap', *map(str, point))
    require(current_pid() == pid, 'Process changed immediately before pending-order action')
    adb(*args)


def require_foreground(sample, component):
    require(foreground_component(sample['activities'], sample['windows']) == component,
            'Pending-order foreground activity changed')


TERMINAL_FILES = ('launcher.txt', 'background-activities.txt', 'background-pid.txt',
                  'stopped-pid.txt', 'stopped-pid-status.txt', 'stopped-pid-stderr.txt',
                  'events.txt', 'final-logcat.txt')


def terminal_receipt(root):
    return {name: hashlib.sha256((root / name).read_bytes()).hexdigest() for name in TERMINAL_FILES}


def capture_receipt(root, name):
    """Bind the before/after captures to the native variant's action record."""
    return {phase: hashlib.sha256((root / f'{name}-{phase}.png').read_bytes()).hexdigest()
            for phase in ('before', 'after')}


def contract(total_actions, cancel_with_back=False, *, edge=False):
    require(type(edge) is bool and (not edge or cancel_with_back), 'Invalid edge contract mode')
    require(type(total_actions) is int and total_actions >= 1 and type(cancel_with_back) is bool,
            'Invalid pending-order action contract')
    if edge:
        return dict(schema=6,taps=total_actions-1,back_events=1,cancel_method=EDGE)
    if cancel_with_back:
        return dict(schema=5, taps=total_actions-1, back_events=1, cancel_method=BACK)
    return dict(schema=4, taps=total_actions)


def validate_contract(receipt, total_actions, cancel_with_back=False, *, edge=False):
    expected = contract(total_actions, cancel_with_back, edge=edge)
    keys = {'schema', 'taps', 'back_events', 'cancel_method'}
    actual = {key: receipt[key] for key in keys if key in receipt}
    require(actual == expected and all(type(actual[k]) is type(v) for k, v in expected.items()),
            'Pending-order cancellation mode or action count mismatch')
    return expected

def verify_edge_callback(log,pid):
    """Exactly one committed bridge dispatch, from the pre-swipe process."""
    require(isinstance(pid,str) and re.fullmatch(r"[1-9][0-9]*",pid),"Invalid callback PID")
    rows=[l for l in log.splitlines() if "TARVOKA_BACK_BRIDGE" in l]
    require(len(rows)==1 and re.fullmatch(r"I/TARVOKA_BACK_BRIDGE\s*\(\s*"+pid+r"\): committed",rows[0]),
            "No unique original-process AndroidX committed callback for edge swipe")
    return 1
