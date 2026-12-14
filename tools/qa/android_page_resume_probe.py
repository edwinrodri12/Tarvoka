#!/usr/bin/env python3
"""Read-only EGL event ordering and opt-in background-dwell diagnostics."""
import hashlib
import json
import re
import time

LINE = re.compile(r'^[VDIWEAF]/([^(]+)\(\s*([1-9][0-9]*)\):\s*(.*)$')


def chronology(raw, pid):
    """Order within one archived log, not elapsed time or proof of causation."""
    if not re.fullmatch(r'[1-9][0-9]*', pid):
        raise ValueError('Invalid game PID')
    events = []
    for index, line in enumerate(raw.splitlines(), 1):
        match = LINE.fullmatch(line)
        if not match or match[2] != pid:
            continue
        tag, msg = match[1].strip(), match[3]
        kind = None
        if tag == 'Godot' and msg.startswith('OnPause:'):
            kind = 'pause'
        elif tag == 'Godot' and msg.startswith('OnResume:'):
            kind = 'resume'
        elif tag == 'GLThread' and 'eglSwapBuffers failed: EGL_BAD_SURFACE' in msg:
            kind = 'egl_bad_surface'
        elif tag == 'BufferQueueProducer' and 'BufferQueue has been abandoned' in msg:
            kind = 'abandoned_queue'
        elif tag == 'SurfaceSyncGroup' and 'Failed to receive transaction ready' in msg:
            kind = 'surface_sync_timeout'
        if kind:
            events.append(dict(line=index, kind=kind))
    lifecycle = [row for row in events if row['kind'] in ('pause','resume')]
    if [row['kind'] for row in lifecycle] != ['resume','pause','resume']:
        raise ValueError('Expected exact initial resume, pause and same-PID resume')
    paused, resumed = lifecycle[1]['line'], lifecycle[2]['line']
    counts = {'before_pause':0,'paused':0,'after_resume':0}
    for row in events:
        if row['kind'] == 'egl_bad_surface':
            phase = 'before_pause' if row['line'] < paused else ('paused' if row['line'] < resumed else 'after_resume')
            counts[phase] += 1
    return dict(events=events,egl_counts=counts,log_sha256=hashlib.sha256(raw.encode()).hexdigest())


def dwell_value(raw, *, experimental):
    if raw is None:
        return None
    if not experimental or raw not in ('3','15'):
        raise ValueError('Background dwell probe requires experimental page trial and 3 or 15 seconds')
    return int(raw)


def capture(out, stage, query):
    """Read-only, separate diagnostic files; a failed query is explicit."""
    if stage not in ('before_home','before_resume','after_resume','after_frame'):
        raise ValueError('Unknown resume diagnostic stage')
    result = {}
    for name,args in (
        ('logcat',('logcat','-d','-v','brief')),
        ('layers',('shell','dumpsys','SurfaceFlinger','--list')),
        ('windows',('shell','dumpsys','window','displays')),
        ('activities',('shell','dumpsys','activity','activities')),
    ):
        begin = time.monotonic()
        try:
            raw = query(*args)
            path = out / ('probe-'+stage+'-'+name+'.txt')
            path.write_text(raw)
            result[name] = dict(status='OK',sha256=hashlib.sha256(path.read_bytes()).hexdigest())
        except Exception as exc:
            result[name] = dict(status='ERROR',error=str(exc))
        result[name]['elapsed_seconds'] = round(time.monotonic()-begin,3)
    (out/('probe-'+stage+'.json')).write_text(json.dumps(result,indent=2)+'\n')
    return result
