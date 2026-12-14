extends SceneTree
# Exercise the active Main scene, not a detached four-tab fixture.
const Profile=preload("res://tests/helpers/ExternalQaProfile.gd")
const Prefs=preload("res://scripts/audio/AudioPreferences.gd")
const Director=preload("res://scripts/audio/AudioDirector.gd")
const AudioPanelScript=preload("res://scripts/audio/AudioSettingsPanel.gd")
const Hints=preload("res://scripts/core/TacticalHints.gd")
const Codec=preload("res://scripts/core/SaveCodec.gd")
const Session=preload("res://scripts/core/BattleSession.gd")
const SLOTS=["user://tarvoka_autosave_v1.json","user://tarvoka_battle_v1.json","user://tarvoka_display_preferences_v1.cfg",Prefs.FILE_PATH]
var failures: int=0

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool, label: String) -> void:
    if not ok:
        failures+=1
        push_error("Android audio integration: "+label)

func settle() -> void:
    for i in range(8):
        await process_frame

func slots() -> Dictionary:
    var out: Dictionary={}
    for slot in SLOTS:
        for suffix in ["",".bak",".tmp"]:
            var path: String=slot+suffix
            out[path]={"exists":FileAccess.file_exists(path),"bytes":FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()}
    return out

func back_twice(host: Control) -> void:
    host.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
    host.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
    await settle()

func _run() -> void:
    if not Profile.begin(SLOTS):
        push_error("Android audio integration requires isolated empty user profile")
        quit(1)
        return
    var original: Dictionary={"master":63,"music":29,"effects":78}
    if not Prefs.write(original) or change_scene_to_file("res://scenes/Main.tscn")!=OK:
        quit(1)
        return
    await settle()
    var host: Control=current_scene as Control
    var bridge: Node=host.get_node_or_null("AudioBridge") if host!=null else null
    var live: Director=bridge.get("director") as Director if bridge!=null else null
    if live==null:
        push_error("Active Main audio bridge missing")
        quit(1)
        return
    host._show_home_menu()
    host._acquire_system_back()
    host._open_settings_from_home()
    await settle()
    var settings: Control=host.home_settings_menu
    check(settings.category_buttons.size()==5 and live.context=="menu","five tabs and menu music")
    if settings.category_buttons.size()!=5:
        quit(1)
        return
    settings.category_buttons[4].pressed.emit()
    await settle()
    var panel: AudioPanelScript=settings.audio_panel as AudioPanelScript
    if panel==null or not panel.is_visible_in_tree():
        push_error("Live audio panel missing")
        quit(1)
        return
    var before: Dictionary=slots()
    var before_count: int=live.effects_started
    panel.sliders["master"].value=11
    panel.sliders["music"].value=12
    await back_twice(host)
    check(host.home_menu.visible and not settings.visible and not host.home_menu.is_exit_confirmation_open(),"double Back closes only Settings")
    check(not host._system_back_queued and slots()==before and live.preferences()==original,"unapplied draft and all slot bytes preserved")
    check(live.effects_started==before_count and live.context=="menu","Back silent; menu music retained")
    host._open_settings_from_home()
    settings.category_buttons[4].pressed.emit()
    await settle()
    check(int(panel.sliders["master"].value)==63 and int(panel.sliders["music"].value)==29,"reopen discards draft")
    panel.sliders["master"].value=72
    panel.sliders["music"].value=34
    panel.apply_button.pressed.emit()
    var committed: Dictionary={"master":72,"music":34,"effects":78}
    check(live.preferences()==committed and Prefs.read()==committed,"explicit apply only")
    before=slots()
    await back_twice(host)
    check(slots()==before and live.preferences()==committed,"Back preserves applied mix and slots")
    host._continue_from_home()
    await settle()
    var board: Control=host.board
    board.autosave_enabled=false
    board.ai_enabled=false
    board.new_game()
    board.selected_id="A"
    var raw: Variant=Hints.for_unit(board.state,"A").get("moves",[])
    var moves: Array=raw.keys() if raw is Dictionary else (raw if raw is Array else [])
    if moves.is_empty():
        push_error("Expected a legal movement")
        quit(1)
        return
    check(live.context=="battle" and board.is_visible_in_tree(),"actual battle music")
    live.set_suspended(true)
    live.set_suspended(false)
    before_count=live.effects_started
    before=slots()
    var state_before: String=Codec.encode(board.state)
    var expected: Dictionary=Session.move(board.state,"A",moves[0])
    check(expected.get("valid",false),"authoritative move valid")
    board._request_order(moves[0],{})
    check(not board.pending_order.is_empty(),"real pending order")
    await back_twice(host)
    check(board.pending_order.is_empty() and board.selected_id=="A" and not host.command_menu.visible,"double Back cancels only pending order")
    check(Codec.encode(board.state)==state_before and slots()==before and live.effects_started==before_count,"cancel leaves battle, saves and audio untouched")
    board._request_order(moves[0],{})
    check(board.confirm_pending_order(),"real move commit")
    check(Codec.encode(board.state)==Codec.encode(expected.get("state",{})) and live.effects_started==before_count+1,"one legal move, one effect")
    check(not board.confirm_pending_order() and live.effects_started==before_count+1,"duplicate commit silent")
    live.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
    check(live.music.stream_paused and not live.play_effect("turn"),"application pause suspends audio")
    live.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
    check(not live.music.stream_paused and live.context=="battle" and Prefs.read()==committed,"application resume preserves context and mix")
    host._release_system_back()
    current_scene=null
    host.free()
    await settle()
    check(Profile.finish(),"isolated profile retained")
    if failures==0:
        print("PASS Android audio Back integration: active Main, draft discard, save parity, single committed cue and pause/resume")
    quit(0 if failures==0 else 1)
