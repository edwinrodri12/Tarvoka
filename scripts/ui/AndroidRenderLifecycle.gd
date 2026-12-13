extends RefCounted
## Android-only caller owns this temporary rendering suspension.
## Do not pause SceneTree, reset a board, or touch saved game state.
## Resume is authoritative: some devices deliver focus before/after resume.
## A focus-in while still paused must not restart drawing.

var _paused := false
var _suspended := false
var _previous_enabled := true

func apply_event(what: int, enabled: bool) -> bool:
    match what:
        MainLoop.NOTIFICATION_APPLICATION_PAUSED:
            _paused = true
            return _suspend(enabled)
        MainLoop.NOTIFICATION_APPLICATION_FOCUS_OUT:
            return _suspend(enabled)
        MainLoop.NOTIFICATION_APPLICATION_RESUMED:
            _paused = false
            return release(enabled)
        MainLoop.NOTIFICATION_APPLICATION_FOCUS_IN:
            return false if _paused and _suspended else release(enabled)
    return enabled

func _suspend(enabled: bool) -> bool:
    if not _suspended:
        _previous_enabled = enabled
        _suspended = true
    return false

func release(enabled: bool) -> bool:
    if not _suspended:
        return enabled
    _suspended = false
    return _previous_enabled

func is_suspended() -> bool:
    return _suspended
