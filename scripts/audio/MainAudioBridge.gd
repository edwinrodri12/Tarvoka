extends Node
# Explicit scene-owned adapter. No edits to Main.gd or TouchBoard.gd.
# Only the actual active Main scene binds; detached QA and the art viewer
# never start background music or write an audio profile.
const Identity=preload("res://scripts/ui/FactionIdentity.gd")
const Catalog=preload("res://scripts/audio/SoundtrackCatalog.gd")
const Director=preload("res://scripts/audio/AudioDirector.gd")
const SfxPlayer=preload("res://scripts/audio/SfxPlayerV1.gd")
var director: Director
var board: Node
var layout: Control
var host_scene: Node
var _context_queued: bool=false
var _battle_session_pending: bool=false
# The visibility signal is synchronous, but score routing is deferred.
# Keep the current presentation's intent across coalesced navigation.
var _intro_restart_pending: bool=false
var _intro_pause_requested: bool=false
var _credits_restart_pending: bool=false

func _ready() -> void:
    call_deferred("_attach")

func _attach() -> void:
    if not SfxPlayer.tree_accepts_audio(self) or is_instance_valid(director):
        return
    var host: Node=get_parent()
    if host==null or get_tree().current_scene!=host:
        return
    host_scene=host
    board=host.get("board") as Node
    layout=host.get("main_layout") as Control
    var settings: Control=host.get("home_settings_menu") as Control
    if board==null or layout==null or settings==null or not settings.has_method("bind_audio") or not board.has_signal("tactical_action_committed") or not board.has_signal("tactical_phase_completed"):
        return
    director=Director.new()
    director.name="Director"
    add_child(director)
    if director.music==null:
        director.queue_free()
        return
    settings.call("bind_audio",director)
    layout.visibility_changed.connect(_queue_context)
    for field in ["faction_selector","story_chapter_menu","saved_matches_menu","skirmish_setup","command_menu","results_panel","home_menu","home_credits_menu"]:
        var screen: Control=host.get(field) as Control
        if is_instance_valid(screen):
            screen.visibility_changed.connect(_queue_context)
    var credits: Control=host.get("home_credits_menu") as Control
    if is_instance_valid(credits):
        credits.visibility_changed.connect(_on_credits_visibility)
        _credits_restart_pending=credits.visible
    var story: Node=host.get("story_chapter_menu") as Node
    if is_instance_valid(story) and story.has_signal("prologue_visibility_changed"):
        story.connect("prologue_visibility_changed",_on_prologue_visibility)
        story.connect("prologue_pause_changed",_on_prologue_pause)
        story.connect("prologue_replay_requested",_on_prologue_replay)
    if host.has_signal("battle_session_replaced"):
        host.connect("battle_session_replaced",_on_battle_session_replaced)
    board.connect("tactical_action_committed",_on_action)
    board.connect("tactical_phase_completed",_on_phase)
    _queue_context()

func _prologue_open() -> bool:
    if not is_instance_valid(host_scene):
        return false
    var story: Node=host_scene.get("story_chapter_menu") as Node
    return SfxPlayer.tree_accepts_audio(story) and story.has_method("prologue_is_open") and bool(story.call("prologue_is_open"))

func _on_prologue_visibility() -> void:
    # An open is a new presentation, even if close/open coalesce before
    # the next deferred sync and the previous intro stream is still live.
    _intro_restart_pending=_prologue_open()
    _intro_pause_requested=false
    _queue_context()

func _on_prologue_pause(paused: bool) -> void:
    if not _prologue_open():
        return
    _intro_pause_requested=paused
    if not _intro_restart_pending and SfxPlayer.tree_accepts_audio(director) and director.active_track=="introduccion":
        director.set_intro_paused(paused)
    else:
        _queue_context()

func _on_prologue_replay() -> void:
    if not _prologue_open():
        return
    _intro_pause_requested=false
    if not _intro_restart_pending and SfxPlayer.tree_accepts_audio(director) and director.replay_intro():
        return
    _intro_restart_pending=true
    _queue_context()

func _on_credits_visibility() -> void:
    if not SfxPlayer.tree_accepts_audio(self) or not is_instance_valid(host_scene):
        return
    _credits_restart_pending=_visible("home_credits_menu")
    _queue_context()

func _on_battle_session_replaced() -> void:
    _battle_session_pending=true
    _queue_context()

func _queue_context() -> void:
    # Visibility changes often arrive together when switching full-screen menus.
    if _context_queued or not SfxPlayer.tree_accepts_audio(self):
        return
    _context_queued=true
    call_deferred("_sync_context")

static func battle_track(state: Dictionary,ai_enabled: bool) -> String:
    # AI turns retain the human faction; local two-player turns use the public active side.
    var side: Variant=state.get("faction",0)
    var viewer: int=0 if ai_enabled or not side is int or side not in [0,1] else int(side)
    return Catalog.faction(Identity.key_for(state,viewer))

func _sync_context() -> void:
    _context_queued=false
    if not SfxPlayer.tree_accepts_audio(self) or get_tree().current_scene!=host_scene or not SfxPlayer.tree_accepts_audio(director) or not SfxPlayer.tree_accepts_audio(layout) or not SfxPlayer.tree_accepts_audio(board):
        return
    if not layout.visible:
        var id: String="estandarte_de_acero_v3"
        if _visible("faction_selector"):
            id="seleccion_comandantes"
        elif _visible("home_credits_menu"):
            id="mas_alla_de_meridian"
        elif _visible("story_chapter_menu"):
            id="introduccion" if _prologue_open() else "mapas_de_meridian"
        elif _visible("saved_matches_menu"):
            id="mapas_de_meridian"
        elif _visible("skirmish_setup") or _visible("command_menu"):
            id="sala_de_estrategia"
        var previous_intro: bool=director.active_track=="introduccion" and director.base_track=="introduccion"
        var previous_credits: bool=director.active_track=="mas_alla_de_meridian" and director.base_track=="mas_alla_de_meridian" and director.context=="menu"
        if director.set_track(id,"menu"):
            if id=="mas_alla_de_meridian" and _credits_restart_pending and previous_credits:
                if not director.replay_menu_credits():
                    return
            _credits_restart_pending=false
            if id=="introduccion":
                if _intro_restart_pending and previous_intro and not director.replay_intro():
                    return
                _intro_restart_pending=false
                director.set_intro_paused(_intro_pause_requested)
            else:
                _intro_restart_pending=false
                _intro_pause_requested=false
        return
    _credits_restart_pending=false
    var state: Dictionary=board.get("state")
    var winner: int=int(state.get("winner",-1))
    var id: String=battle_track(state,bool(board.get("ai_enabled")))
    if _battle_session_pending:
        # Even a terminal save with the same faction/result is a new
        # presentation session. Retire its old fanfare before re-presenting.
        if not director.clear_result(true) or not director.set_track(id,"battle"):
            return
        _battle_session_pending=false
    elif winner==-1 or director.context!="battle":
        director.set_track(id,"battle")
    if winner in [0,1] and _visible("results_panel"):
        var viewer: int=int(host_scene.call("_results_viewer"))
        director.show_result(winner==viewer)
    elif winner==-1:
        director.clear_result()

func _visible(field: String) -> bool:
    var screen: Control=host_scene.get(field) as Control
    return is_instance_valid(screen) and screen.visible

# Tactical move/attack/impact receipts belong exclusively to native SFX.
func _on_action(_facts: Dictionary) -> void:
    _queue_context()

func _on_phase(side: int) -> void:
    _queue_context()
    if not SfxPlayer.tree_accepts_audio(self) or get_tree().current_scene!=host_scene or not SfxPlayer.tree_accepts_audio(director) or not SfxPlayer.tree_accepts_audio(board) or not SfxPlayer.tree_accepts_audio(layout) or not layout.is_visible_in_tree():
        return
    if side in [0,1] and (not bool(board.get("ai_enabled")) or side==0):
        director.play_effect("turn")
