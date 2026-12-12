extends Node
# Disposable Android diagnostic autoload; never part of the playable export.
# Counters observe the engine, not successful buffer presentation.
var post_draw_count := 0
var last_report_ms := 0
var resume_ms := -1
var saw_pause := false
var redraw_requested := false
var initialized := false
var occluded_layout: Control
var previous_layout_visibility := true

func _ready() -> void:
    process_mode = Node.PROCESS_MODE_ALWAYS
    RenderingServer.frame_post_draw.connect(_on_post_draw)
    initialized = true
    _report("ready")

func _exit_tree() -> void:
    if RenderingServer.frame_post_draw.is_connected(_on_post_draw):
        RenderingServer.frame_post_draw.disconnect(_on_post_draw)

func _on_post_draw() -> void:
    post_draw_count += 1

func _notification(what: int) -> void:
    if not initialized:
        return
    if what == NOTIFICATION_APPLICATION_PAUSED:
        saw_pause = true
        resume_ms = -1
        _report("paused")
    elif what == NOTIFICATION_APPLICATION_RESUMED:
        _report("resumed")
        if saw_pause:
            saw_pause = false
            resume_ms = Time.get_ticks_msec()
            redraw_requested = false
    elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
        _report("focus_in")
    elif what == NOTIFICATION_APPLICATION_FOCUS_OUT:
        _report("focus_out")

func _process(_delta: float) -> void:
    _control_occluded_battle_canvas()
    var now := Time.get_ticks_msec()
    if now - last_report_ms >= 5000:
        last_report_ms = now
        _report("heartbeat")
    # One controlled intervention, only after 30 seconds of observation.
    # Never restart, toggle the renderer, alter saves or loop redraw requests.
    if resume_ms >= 0 and not redraw_requested and now - resume_ms >= 30000:
        redraw_requested = true
        _report("before_redraw")
        var count := _redraw_visible(get_tree().current_scene)
        _report("redraw_requested", count)

# Diagnostic only. Main constructs its board beneath the full-screen opaque
# HomeMenu. Hide just that sibling canvas; do not pause processing, stop AI,
# change battle state, hide other HUD roots or alter navigation.
func _control_occluded_battle_canvas() -> void:
    var scene := get_tree().current_scene
    if scene == null or scene.scene_file_path != "res://scenes/Main.tscn":
        return
    var menu := scene.get("home_menu") as Control
    var layout := scene.get("main_layout") as Control
    if not is_instance_valid(menu) or not is_instance_valid(layout):
        return
    if menu.is_visible_in_tree():
        if occluded_layout != layout:
            previous_layout_visibility = layout.visible
            occluded_layout = layout
            layout.hide()
            print("TARVOKA_RESUME_LOAD_CONTROL " + JSON.stringify({
                "event":"battle_canvas_hidden","ticks_ms":Time.get_ticks_msec(),
                "original_visible":previous_layout_visibility,
                "layout_visible":layout.visible,"menu_visible":menu.is_visible_in_tree(),
                "process_mode":layout.process_mode
            }))
    elif is_instance_valid(occluded_layout):
        occluded_layout.visible = previous_layout_visibility
        occluded_layout = null
        print("TARVOKA_RESUME_LOAD_CONTROL battle_canvas_restored")

func _redraw_visible(node: Node) -> int:
    if node == null:
        return 0
    var count := 0
    if node is CanvasItem and node.is_visible_in_tree():
        node.queue_redraw()
        count += 1
    for child in node.get_children():
        count += _redraw_visible(child)
    return count

func _report(event: String, redraw_count: int = 0) -> void:
    var tree := get_tree()
    if tree == null:
        return
    var scene := tree.current_scene
    var row := {
        "event":event,
        "ticks_ms":Time.get_ticks_msec(),
        "process_frames":Engine.get_process_frames(),
        "post_draw_count":post_draw_count,
        "tree_paused":tree.paused,
        "scene":str(scene.scene_file_path) if scene != null else "",
        "root_visible":scene.is_visible_in_tree() if scene is CanvasItem else false,
        "viewport_size":str(get_viewport().get_visible_rect().size),
        "redraw_count":redraw_count,
        "resume_ms":resume_ms,
    }
    print("TARVOKA_RESUME_PROBE " + JSON.stringify(row))
