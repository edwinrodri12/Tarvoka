extends Node
# Explicit scene-owned adapter. No edits to Main.gd or TouchBoard.gd.
# Only the actual active Main scene binds; detached QA and the art viewer
# never start background music or write an audio profile.
const Director=preload("res://scripts/audio/AudioDirector.gd")
var director: Director
var board: Node
var layout: Control

func _ready() -> void:
    call_deferred("_attach")

func _attach() -> void:
    var host: Node=get_parent()
    if host==null or get_tree().current_scene!=host:
        return
    board=host.get("board") as Node
    layout=host.get("main_layout") as Control
    var settings: Control=host.get("home_settings_menu") as Control
    if board==null or layout==null or settings==null or not settings.has_method("bind_audio") or not board.has_signal("tactical_action_committed") or not board.has_signal("tactical_phase_completed"):
        return
    director=Director.new()
    director.name="Director"
    add_child(director)
    settings.call("bind_audio",director)
    layout.visibility_changed.connect(_queue_context)
    board.connect("tactical_action_committed",_on_action)
    board.connect("tactical_phase_completed",_on_phase)
    _queue_context()

func _queue_context() -> void:
    call_deferred("_sync_context")

func _sync_context() -> void:
    if is_instance_valid(director) and is_instance_valid(layout):
        director.set_context("battle" if layout.visible else "menu")

func _human_action_allowed() -> bool:
    if not is_instance_valid(director) or not is_instance_valid(board) or not is_instance_valid(layout) or not layout.is_visible_in_tree():
        return false
    var state: Variant=board.get("state")
    # Conservative first release: no audio for AI orders, including visible
    # ones. Never infer hidden enemies from the authoritative result payload.
    return state is Dictionary and (not bool(board.get("ai_enabled")) or state.get("faction",-1)==0)

func _on_action(facts: Dictionary) -> void:
    if not _human_action_allowed():
        return
    var result: Variant=facts.get("result")
    if not result is Dictionary or result.get("valid",false)!=true:
        return
    match facts.get("kind",""):
        "move":
            director.play_effect("move")
        "attack","attack_camp":
            director.play_effect("attack")

func _on_phase(side: int) -> void:
    if not is_instance_valid(director) or not is_instance_valid(board) or not is_instance_valid(layout) or not layout.is_visible_in_tree():
        return
    if side in [0,1] and (not bool(board.get("ai_enabled")) or side==0):
        director.play_effect("turn")
