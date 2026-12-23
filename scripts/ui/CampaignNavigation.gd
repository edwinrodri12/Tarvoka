extends Node

const SafeDialogs = preload("res://scripts/ui/EmbeddedDialogSafeLayout.gd")
const SafeRect = preload("res://scripts/ui/MobileSafeRect.gd")

var _leave: Callable
var _cancel_order: Callable
var _dialogs: Array[ConfirmationDialog]
var _quit_on_back := true
var _back_queued := false
var _insets: Object
var _inset_poll: Timer

func _init(leave: Callable, cancel_order: Callable, dialogs: Array[ConfirmationDialog]) -> void:
    _leave = leave
    _cancel_order = cancel_order
    _dialogs = dialogs

func _enter_tree() -> void:
    _quit_on_back = get_tree().quit_on_go_back
    get_tree().quit_on_go_back = false

func _ready() -> void:
    for dialog in _dialogs:
        dialog.visibility_changed.connect(_dialog_visibility.bind(dialog))
    if Engine.has_singleton("TarvokaSafeInsets"):
        _insets = Engine.get_singleton("TarvokaSafeInsets")
        _inset_poll = Timer.new()
        _inset_poll.wait_time = 0.35
        _inset_poll.timeout.connect(_fit_visible_dialogs)
        add_child(_inset_poll)
        get_viewport().size_changed.connect(_fit_visible_dialogs)

func _exit_tree() -> void:
    get_tree().quit_on_go_back = _quit_on_back

func _notification(what: int) -> void:
    if what == NOTIFICATION_WM_GO_BACK_REQUEST and is_node_ready() and not _back_queued:
        _back_queued = true
        _route_back.call_deferred()

func _route_back() -> void:
    _back_queued = false
    if not is_inside_tree() or not get_parent().is_visible_in_tree():
        return
    for dialog in _dialogs:
        if dialog.visible:
            dialog.get_cancel_button().pressed.emit()
            return
    if not _cancel_order.call():
        _leave.call()

func _dialog_visibility(dialog: ConfirmationDialog) -> void:
    if not dialog.visible:
        SafeDialogs.clear(dialog)
        if _inset_poll != null and not _dialogs.any(func(window: Window): return window.visible):
            _inset_poll.stop()
        return
    _focus_cancel.call_deferred(dialog)
    if _inset_poll != null:
        _inset_poll.start()
        _fit_visible_dialogs.call_deferred()

func _focus_cancel(dialog: ConfirmationDialog) -> void:
    if is_instance_valid(dialog) and dialog.visible:
        dialog.get_cancel_button().grab_focus()

func _fit_visible_dialogs() -> void:
    if not is_inside_tree() or _inset_poll.is_stopped():
        return
    var snapshot := str(_insets.call("requestSnapshot"))
    var measured := SafeRect.decode_canvas_snapshot(snapshot, get_viewport().get_visible_rect())
    if not measured.is_empty():
        apply_safe_dialogs(measured["logical_safe"])

func apply_safe_dialogs(safe: Rect2) -> bool:
    var fitted := false
    for dialog in _dialogs:
        if dialog.visible:
            fitted = SafeDialogs.apply(dialog, safe) or fitted
    return fitted
