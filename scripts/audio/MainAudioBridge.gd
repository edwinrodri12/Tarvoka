extends Node
# Explicit scene-owned adapter. No edits to Main.gd or TouchBoard.gd.
# Only the actual active Main scene binds; detached QA and the art viewer
# never start background music or write an audio profile.
const Director=preload("res://scripts/audio/AudioDirector.gd")
const SfxPlayer=preload("res://scripts/audio/SfxPlayerV1.gd")
var director: Director
var board: Node
var layout: Control

func _ready() -> void:
    call_deferred("_attach")

func _attach() -> void:
    if not SfxPlayer.tree_accepts_audio(self) or is_instance_valid(director):
        return
    var host: Node=get_parent()
    if host==null or get_tree().current_scene!=host:
        return
    board=host.get("board") as Node
    layout=host.get("main_layout") as Control
    var settings: Control=host.get("home_settings_menu") as Control
    if board==null or layout==null or settings==null or not settings.has_method("bind_audio") or not board.has_signal("tactical_phase_completed"):
        return
    director=Director.new()
    director.name="Director"
    add_child(director)
    if director.music==null:
        director.queue_free()
        return
    settings.call("bind_audio",director)
    layout.visibility_changed.connect(_queue_context)
    board.connect("tactical_phase_completed",_on_phase)
    _queue_context()

func _queue_context() -> void:
    if SfxPlayer.tree_accepts_audio(self):
        call_deferred("_sync_context")

func _sync_context() -> void:
    if not SfxPlayer.tree_accepts_audio(self) or get_tree().current_scene!=get_parent():
        return
    if SfxPlayer.tree_accepts_audio(director) and SfxPlayer.tree_accepts_audio(layout):
        director.set_context("battle" if layout.visible else "menu")

# Tactical move/attack/impact receipts belong exclusively to TouchBoard SFX.
func _on_phase(side: int) -> void:
    if not SfxPlayer.tree_accepts_audio(self) or get_tree().current_scene!=get_parent() or not SfxPlayer.tree_accepts_audio(director) or not SfxPlayer.tree_accepts_audio(board) or not SfxPlayer.tree_accepts_audio(layout) or not layout.is_visible_in_tree():
        return
    if side in [0,1] and (not bool(board.get("ai_enabled")) or side==0):
        director.play_effect("turn")
