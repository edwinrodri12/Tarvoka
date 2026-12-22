extends RefCounted

# QA-only frame interval collector. A paused or interrupted window cannot
# produce a completed result. Clock is monotonic microseconds, not game delta.
var _warmup: int = 0
var _limit: int = 0
var _seen: int = 0
var _last_usec: int = -1
var _invalid: bool = true
var _intervals: Array[int] = []
var _draws: Array[int] = []
var _memory: Array[int] = []

func begin(warmup: int, count: int) -> void:
    _warmup = warmup
    _limit = count
    _seen = 0
    _last_usec = -1
    _invalid = warmup < 1 or count < 2 or count > 3600
    _intervals.clear()
    _draws.clear()
    _memory.clear()

func invalidate() -> void:
    _invalid = true

func count() -> int:
    return _intervals.size()

func complete() -> bool:
    return not _invalid and count() == _limit

func active() -> bool:
    return not _invalid and not complete()

func record(ticks_usec: int, draw_calls: int, static_bytes: int) -> void:
    if not active():
        return
    if ticks_usec < 0 or draw_calls < 0 or static_bytes < 0 or (_last_usec >= 0 and ticks_usec <= _last_usec):
        invalidate()
        return
    var previous := _last_usec
    _last_usec = ticks_usec
    _seen += 1
    if _seen <= _warmup or previous < 0:
        return
    _intervals.append(ticks_usec - previous)
    _draws.append(draw_calls)
    _memory.append(static_bytes)

func summary() -> Dictionary:
    if not complete():
        return {}
    var elapsed: int = 0
    var draw_total: int = 0
    var peak: int = 0
    for i in range(_limit):
        elapsed += _intervals[i]
        draw_total += _draws[i]
        peak = maxi(peak,_memory[i])
    var ordered: Array[int] = _intervals.duplicate()
    ordered.sort()
    return {
        "samples": _limit,
        "warmup_frames": _warmup,
        "elapsed_usec": elapsed,
        "frame_intervals_usec": _intervals.duplicate(),
        "draw_calls_samples": _draws.duplicate(),
        "engine_static_bytes_samples": _memory.duplicate(),
        "fps_mean": float(_limit)*1000000.0/float(elapsed),
        "frame_mean_ms": float(elapsed)/float(_limit)/1000.0,
        "frame_p95_ms": float(ordered[ceili(float(_limit)*0.95)-1])/1000.0,
        "frame_p99_ms": float(ordered[ceili(float(_limit)*0.99)-1])/1000.0,
        "frame_max_ms": float(ordered.back())/1000.0,
        "draw_calls_mean": float(draw_total)/float(_limit),
        "memory_static_bytes": _memory.back(),
        "memory_static_peak_bytes": peak,
    }
