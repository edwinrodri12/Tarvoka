"""Strict foreground identity for TARVOKA's disposable API 33 QA emulator.

Do not treat a package substring in an ANR, stale activity or second display
as proof that the game is receiving input. This does not operate ADB.
"""
import re

PACKAGE = 'com.edwinrodri12.tarvoka.playableqa'
ACTIVITY = re.compile(r'^\s*(?:mResumedActivity|topResumedActivity|ResumedActivity)\s*[:=]\s*(.*)$')
WINDOW = re.compile(r'^\s*mCurrentFocus\s*=\s*(.*)$')
COMPONENT = re.compile(r'(?<![\w.])' + re.escape(PACKAGE) + r'/([\w.$]+)(?![\w.$])')
BLOCKED = re.compile(r'Application Not Responding|Application Error|ImmersiveModeConfirmation|Splash Screen|Starting Window|Keyguard', re.I)


def foreground_component(activities, displays):
    if not isinstance(activities, str) or not isinstance(displays, str):
        raise ValueError('Invalid foreground evidence')
    resumed = [m.group(1) for line in activities.splitlines() if (m := ACTIVITY.match(line))]
    components = [COMPONENT.findall(value) for value in resumed]
    if not components or any(len(c) != 1 for c in components) or len({c[0] for c in components}) != 1:
        raise ValueError('Game not resumed: ambiguous or foreign activity')
    component = components[0][0]
    current = [m.group(1) for line in displays.splitlines() if (m := WINDOW.match(line))]
    if (len(current) != 1 or not re.fullmatch(r'Window\{[^}]+\}', current[0])
            or BLOCKED.search(current[0]) or COMPONENT.findall(current[0]) != [component]):
        raise ValueError('Game not focused: ambiguous, blocked or foreign window')
    return PACKAGE + '/' + component


def background_component(raw):
    rows = [m.group(1) for line in raw.splitlines() if (m := ACTIVITY.match(line))]
    components = [re.findall(r'(?<![\w.])([\w.]+)/([\w.$]+)(?![\w.$])', row) for row in rows]
    if not (components and all(len(c) == 1 and c[0][0] != PACKAGE for c in components) and
            len({c[0] for c in components}) == 1):
        raise ValueError('Missing or ambiguous foreign background activity')
    return '/'.join(components[0][0])
