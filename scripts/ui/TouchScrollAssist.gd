extends Node

# Edwin (S23 Ultra, 20-dic): every menu could only be scrolled with its thin
# scrollbar; swiping over the content did nothing. Godot only drag-scrolls a
# ScrollContainer when the touch reaches it, and cards and buttons (mouse
# filter STOP) swallow it. This helper watches finger swipes before the GUI:
# once a swipe passes a small dead zone it scrolls the nearest ScrollContainer
# under the finger that can move along that axis (with momentum), and cancels
# the press of any button where the swipe began, so scrolling never confirms,
# buys or opens anything. Taps, mouse input and non-scrollable areas (the 3D
# map, the board, sliders dragged sideways) are left untouched.
const DEAD_ZONE := 14.0
const FRICTION := 5.5
const MIN_FLING := 40.0

var _touch_index := -1
var _start := Vector2.ZERO
var _travel := Vector2.ZERO
var _dragging := false
var _target: ScrollContainer
var _axis := Vector2.ZERO
var _velocity := Vector2.ZERO
var _last_us := 0
var _fling_target: ScrollContainer
var _fling := Vector2.ZERO

# Edwin (21-dic): "lo mejor es que te puedas deslizar sin estos scrollbar".
# On touch screens every scroll bar is made invisible and zero-wide (empty
# styles, no arrows); the scroll mode is untouched, so lists keep scrolling
# by swipe, wheel or code and layouts that switch modes keep working.
var hide_bars: bool = DisplayServer.is_touchscreen_available() or OS.has_feature("mobile")
var _empty_style: StyleBoxEmpty
var _empty_icon: Texture2D

func _ready() -> void:
    name = "DesplazamientoTactil"
    process_mode = Node.PROCESS_MODE_ALWAYS
    set_process(false)
    if hide_bars:
        hide_scroll_bars()

# Applies now to every existing scroll area and to every one added later.
func hide_scroll_bars() -> void:
    hide_bars = true
    if not get_tree().node_added.is_connected(_on_node_added):
        get_tree().node_added.connect(_on_node_added)
    for box in get_tree().root.find_children("*", "ScrollContainer", true, false):
        strip(box as ScrollContainer)

func _on_node_added(node: Node) -> void:
    if node is ScrollContainer:
        strip(node as ScrollContainer)

func strip(box: ScrollContainer) -> void:
    if box == null or box.has_meta("tarvoka_touch_bars_hidden"):
        return
    if _empty_style == null:
        _empty_style = StyleBoxEmpty.new()
        var blank := Image.create(1, 1, false, Image.FORMAT_RGBA8)
        _empty_icon = ImageTexture.create_from_image(blank)
    for bar in [box.get_v_scroll_bar(), box.get_h_scroll_bar()]:
        var scroll_bar := bar as ScrollBar
        for style in ["scroll", "scroll_focus", "grabber", "grabber_highlight", "grabber_pressed"]:
            scroll_bar.add_theme_stylebox_override(style, _empty_style)
        for icon in ["increment", "increment_highlight", "increment_pressed",
                "decrement", "decrement_highlight", "decrement_pressed"]:
            scroll_bar.add_theme_icon_override(icon, _empty_icon)
        scroll_bar.custom_minimum_size = Vector2.ZERO
        # Never steal a swipe that starts on the right edge of a list.
        scroll_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
    box.set_meta("tarvoka_touch_bars_hidden", true)
    box.update_minimum_size()

func dragging() -> bool:
    return _dragging

func _input(event: InputEvent) -> void:
    if event is InputEventScreenTouch:
        _on_touch(event as InputEventScreenTouch)
    elif event is InputEventScreenDrag:
        _on_drag(event as InputEventScreenDrag)
    elif _dragging and event is InputEventMouseMotion and event.device == InputEvent.DEVICE_ID_EMULATION:
        # The emulated mouse would keep dragging sliders or the native
        # ScrollContainer at the same time: the swipe belongs to us now.
        get_viewport().set_input_as_handled()

func _on_touch(touch: InputEventScreenTouch) -> void:
    if touch.pressed:
        if _touch_index != -1 and touch.index != _touch_index:
            # A second finger (pinch) cancels the swipe; never fight it.
            _reset()
            _touch_index = -2
            return
        _stop_fling()
        _touch_index = touch.index
        _start = touch.position
        _travel = Vector2.ZERO
        _dragging = false
        _target = null
        _velocity = Vector2.ZERO
        _last_us = Time.get_ticks_usec()
        return
    if touch.index != _touch_index and _touch_index != -2:
        return
    if _dragging and is_instance_valid(_target) and _velocity.length() >= MIN_FLING:
        _fling_target = _target
        _fling = _velocity
        set_process(true)
    _reset()

func _on_drag(drag: InputEventScreenDrag) -> void:
    if drag.index != _touch_index:
        return
    var now := Time.get_ticks_usec()
    var dt: float = maxf(float(now - _last_us) / 1000000.0, 0.001)
    _last_us = now
    if not _dragging:
        _travel = drag.position - _start
        if _travel.length() < DEAD_ZONE:
            return
        if not _begin(drag.position):
            _touch_index = -2
            return
    get_viewport().set_input_as_handled()
    if not is_instance_valid(_target) or not _target.is_visible_in_tree():
        _reset()
        return
    var moved: Vector2 = drag.relative * _axis
    _scroll(_target, -moved)
    _velocity = _velocity.lerp(-moved / dt, 0.35)

# Pick the scroll area and axis; release the control the finger pressed.
func _begin(at: Vector2) -> bool:
    var vertical: bool = absf(_travel.y) >= absf(_travel.x)
    var hit: Control = get_viewport().gui_get_hovered_control()
    if hit == null or not hit.get_global_rect().has_point(at):
        hit = _control_at(get_tree().root, at)
    var node: Node = hit
    while node != null:
        if node is ScrollContainer and _can_scroll(node as ScrollContainer, vertical):
            break
        if node is Slider or node is TextEdit or node is ItemList or node is Tree:
            return false # These own their drag.
        node = node.get_parent()
    if node == null:
        return false
    _target = node as ScrollContainer
    _axis = Vector2(0, 1) if vertical else Vector2(1, 0)
    _dragging = true
    _cancel_press(hit, _target)
    return true

static func _can_scroll(box: ScrollContainer, vertical: bool) -> bool:
    if not box.is_visible_in_tree():
        return false
    if vertical:
        var bar := box.get_v_scroll_bar()
        return box.vertical_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED and bar.max_value - bar.page > 0.5
    var hbar := box.get_h_scroll_bar()
    return box.horizontal_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED and hbar.max_value - hbar.page > 0.5

# A disabled flip clears BaseButton's press attempt in the same frame, so the
# finger lifting over the (scrolled) button does not fire it.
static func _cancel_press(hit: Control, stop_at: Node) -> void:
    var node: Node = hit
    while node != null and node != stop_at:
        if node is BaseButton and not (node as BaseButton).disabled:
            var button := node as BaseButton
            button.disabled = true
            button.disabled = false
        node = node.get_parent()

func _scroll(box: ScrollContainer, delta: Vector2) -> bool:
    var before := Vector2(box.scroll_horizontal, box.scroll_vertical)
    if _axis.y != 0.0:
        box.scroll_vertical = int(round(box.scroll_vertical + delta.y))
    else:
        box.scroll_horizontal = int(round(box.scroll_horizontal + delta.x))
    return Vector2(box.scroll_horizontal, box.scroll_vertical) != before

func _process(delta: float) -> void:
    if not is_instance_valid(_fling_target) or not _fling_target.is_visible_in_tree() or _fling.length() < MIN_FLING * 0.5:
        _stop_fling()
        return
    if not _scroll(_fling_target, _fling * delta):
        _stop_fling()
        return
    _fling *= maxf(0.0, 1.0 - FRICTION * delta)

func _stop_fling() -> void:
    _fling_target = null
    _fling = Vector2.ZERO
    set_process(false)

func _reset() -> void:
    _touch_index = -1
    _dragging = false
    _target = null

# Fallback picking: deepest visible Control under the point, topmost first.
# 3D scenes and sub-viewports are skipped.
static func _control_at(node: Node, at: Vector2) -> Control:
    for i in range(node.get_child_count() - 1, -1, -1):
        var child: Node = node.get_child(i)
        if child is Node3D or child is SubViewport:
            continue
        if child is CanvasItem and not (child as CanvasItem).visible:
            continue
        var found: Control = _control_at(child, at)
        if found != null:
            return found
        if child is Control and (child as Control).mouse_filter != Control.MOUSE_FILTER_IGNORE and (child as Control).get_global_rect().has_point(at):
            return child as Control
    return null