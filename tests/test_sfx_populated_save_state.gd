extends SceneTree
# Real Main and legitimately populated save slots, never a player's profile.
const Prefs=preload("res://scripts/audio/AudioPreferencesV2.gd")
const Director=preload("res://scripts/audio/AudioDirector.gd")
const Legacy=preload("res://scripts/audio/AudioPreferences.gd")
const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
const Display=preload("res://scripts/ui/DisplayPreferences.gd")
const Store=preload("res://scripts/core/SaveStore.gd")
const Codec=preload("res://scripts/core/SaveCodec.gd")
const Hints=preload("res://scripts/core/TacticalHints.gd")
const AUTO="user://tarvoka_autosave_v1.json"
const INITIAL={"master":75,"music":45,"effects":80,"ambience":65}
const CHANGED={"master":25,"music":0,"effects":60,"ambience":100}
var checks=0
var failures=0

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool,label: String) -> bool:
    checks+=1
    if not ok:
        failures+=1
        push_error("Populated audio state: "+label)
    return ok

func settle() -> void:
    for i in range(8):
        await process_frame

func snapshot() -> Dictionary:
    var result: Dictionary={}
    for base in [Display.FILE_PATH,Store.DEFAULT_PATH,AUTO,Prefs.LEGACY_AUDIO,Prefs.LEGACY_SFX]:
        for suffix in ["",".bak",".tmp"]:
            var path: String=base+suffix
            result[path]=FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else null
    return result

func open_sound(main: Control) -> Control:
    main._show_home_menu()
    main.home_menu.primary_buttons["Ajustes"].pressed.emit()
    main.home_settings_menu.category_buttons[4].pressed.emit()
    return main.home_settings_menu.audio_panel

func draft(panel: Control,values: Dictionary) -> void:
    for key in Prefs.FIELDS:
        panel.sliders[key].value=values[key]

func _run() -> void:
    # The focused native runner sets a fresh XDG profile before Godot starts.
    # Never redirect user:// after GLES3 has initialized its shader cache.
    var profile_root:String=OS.get_environment("TARVOKA_QA_USER_ROOT")
    if not profile_root.is_empty():
        var actual_dir:String=OS.get_user_data_dir().simplify_path()
        var expected_root:String=profile_root.simplify_path().trim_suffix("/")
        var isolated:bool=expected_root.is_absolute_path() and expected_root!="/" and actual_dir.begins_with(expected_root+"/") and DirAccess.dir_exists_absolute(actual_dir)
        if isolated:
            for base in [Display.FILE_PATH,Store.DEFAULT_PATH,AUTO,Prefs.LEGACY_AUDIO,Prefs.LEGACY_SFX,Prefs.PATH,"user://tarvoka_audio_reentry_fixture.cfg"]:
                for suffix in ["",".bak",".tmp"]:
                    var candidate:String=base+suffix
                    var absolute:String=ProjectSettings.globalize_path(candidate)
                    if FileAccess.file_exists(candidate) or DirAccess.dir_exists_absolute(absolute):
                        isolated=false
        if not check(isolated,"fresh isolated user directory") or not check(OS.get_user_data_dir().simplify_path()==actual_dir,"stable startup user directory"):
            quit(1)
            return
    else:
        # Preserve legacy standalone headless safety. Display tests must use
        # an isolated process profile supplied before engine initialization.
        if DisplayServer.get_name()!="headless":
            push_error("Populated audio state: display requires fresh TARVOKA_QA_USER_ROOT and XDG profile before launch")
            quit(1)
            return
        var original_dir:=OS.get_user_data_dir()
        ProjectSettings.set_setting("application/config/use_custom_user_dir",true)
        ProjectSettings.set_setting("application/config/custom_user_dir_name","tarvoka-audio-populated-%s-%s"%[OS.get_process_id(),Time.get_ticks_usec()])
        var isolated_dir:=OS.get_user_data_dir()
        if not check(isolated_dir!=original_dir and not DirAccess.dir_exists_absolute(isolated_dir),"fresh isolated user directory") or not check(DirAccess.make_dir_absolute(isolated_dir)==OK,"create isolated directory"):
            quit(1)
            return
    root.size=Vector2i(1280,720)
    var display_values={"isometric":false,"battery_saver":true,"minimap_enabled":false,"ai_detailed":false}
    check(Display.save_config(display_values),"real display settings written")
    check(Legacy.write({"master":65,"music":40,"effects":25}),"legacy music written")
    check(Mixer.set_level("effects",78) and Mixer.set_level("ambience",55),"legacy SFX written")
    check(Prefs.write(INITIAL),"existing unified profile written")
    if not check(change_scene_to_file("res://scenes/Main.tscn")==OK,"load actual Main"):
        quit(1)
        return
    await settle()
    var main: Control=current_scene as Control
    if not check(main!=null and main.board!=null,"actual board ready"):
        quit(1)
        return
    var board: Control=main.board
    board.autosave_enabled=false
    board.ai_enabled=false
    board.new_game()
    var before_move: String=Codec.encode(board.state)
    check(not before_move.is_empty(),"valid first checkpoint")
    check(board.save_game() and Store.save(board.state,AUTO),"write both real save slots")
    board.selected_id="A"
    var raw_moves: Variant=Hints.for_unit(board.state,"A").get("moves",[])
    var moves: Array=raw_moves.keys() if raw_moves is Dictionary else (raw_moves if raw_moves is Array else [])
    if not check(not moves.is_empty(),"legitimate move available"):
        quit(1)
        return
    board._request_order(moves[0],{})
    if not check(board.confirm_pending_order(),"confirm real move"):
        quit(1)
        return
    await settle()
    var moved: String=Codec.encode(board.state)
    check(not moved.is_empty() and moved!=before_move,"second checkpoint differs")
    check(board.save_game() and Store.save(board.state,AUTO),"rotate both real backups")
    for path in [Store.DEFAULT_PATH,AUTO]:
        check(Codec.encode(Store.load(path))==moved,"valid primary "+path)
        check(Codec.encode(Codec.decode(FileAccess.get_file_as_string(path+".bak")))==before_move,"valid distinct backup "+path)
    var baseline: Dictionary=snapshot()
    var populated=0
    for value in baseline.values():
        if value!=null:
            populated+=1
    if not check(populated==7 and baseline.size()==15,"seven populated protected paths, eight absent"):
        quit(1)
        return
    var state_before: Dictionary=board.state.duplicate(true)
    var audio_before: PackedByteArray=FileAccess.get_file_as_bytes(Prefs.PATH)
    var panel: Control=open_sound(main)
    await settle()
    if not check(panel!=null and panel.visible and panel._draft()==INITIAL,"actual four-slider panel with existing profile"):
        quit(1)
        return
    draft(panel,CHANGED)
    check(snapshot()==baseline and board.state==state_before and FileAccess.get_file_as_bytes(Prefs.PATH)==audio_before,"draft preserves populated files and prior audio")
    panel.apply_button.pressed.emit()
    check(Prefs.open_or_migrate()["values"]==CHANGED,"actual Apply persists new values")
    check(snapshot()==baseline and board.state==state_before,"Apply preserves all populated and absent paths")
    var committed: PackedByteArray=FileAccess.get_file_as_bytes(Prefs.PATH)
    var obstruction: String=ProjectSettings.globalize_path(Prefs.PATH+".tmp")
    if not check(DirAccess.make_dir_absolute(obstruction)==OK,"obstruct temporary audio write"):
        quit(1)
        return
    draft(panel,INITIAL)
    panel.apply_button.pressed.emit()
    check(panel._draft()==CHANGED and FileAccess.get_file_as_bytes(Prefs.PATH)==committed,"failed Apply preserves previous audio")
    check(snapshot()==baseline and board.state==state_before,"failed Apply preserves populated files")
    check(DirAccess.remove_absolute(obstruction)==OK,"remove isolated obstruction")
    main.home_settings_menu.close_requested.emit()
    check(snapshot()==baseline,"close preserves all files")
    if not check(change_scene_to_file("res://scenes/Main.tscn")==OK,"recreate actual Main"):
        quit(1)
        return
    await settle()
    main=current_scene as Control
    if not check(main!=null and main.board!=null,"recreated board"):
        quit(1)
        return
    board=main.board
    board.autosave_enabled=false
    check(Codec.encode(board.state)==moved,"real startup restores saved checkpoint")
    check(Display.load_config(false)==display_values,"restored display preferences")
    panel=open_sound(main)
    await settle()
    check(panel!=null and panel._draft()==CHANGED,"recreated actual settings preserve audio")
    check(snapshot()==baseline and FileAccess.get_file_as_bytes(Prefs.PATH)==committed,"recreation preserves populated files byte for byte")
    var bridge: Node=main.get_node_or_null("AudioBridge")
    var director: Director=bridge.get("director") as Director if bridge!=null else null
    if not check(director!=null and director.music!=null and director.music.is_inside_tree(),"actual scene-owned audio director"):
        quit(1)
        return
    var last_context: String=director.context
    var effects_before: int=director.effects_started
    var opposite: String="battle" if last_context!="battle" else "menu"
    # Same-frame retirement must reject new music/UI playback and profile writes.
    main.queue_free()
    check(not director.set_context(opposite),"queued Main rejects music")
    check(not director.play_effect("turn") and director.effects_started==effects_before,"queued Main rejects UI cue")
    check(not director.set_preferences(INITIAL),"queued Main rejects preference write")
    bridge._sync_context()
    check(director.context==last_context,"queued bridge cannot change context")
    await settle()
    # Exercise a genuinely detached, still-valid subtree, not just a freed owner.
    var owner:=Node.new()
    root.add_child(owner)
    var detached:=Director.new()
    owner.add_child(detached)
    if not check(detached.music!=null and detached.set_context("menu") and detached.play_effect("turn"),"fresh live replacement owner starts real music and UI effect"):
        owner.free()
        quit(1)
        return
    var exit_probe:Dictionary={}
    detached.music.tree_exiting.connect(func():
        exit_probe["inside"]=detached.music.is_inside_tree()
        exit_probe["accepted"]=detached.set_context("battle")
    ,CONNECT_ONE_SHOT)
    root.remove_child(owner)
    check(exit_probe.get("inside",false) and not exit_probe.get("accepted",true) and is_instance_valid(detached) and not detached.is_inside_tree() and not detached.music.playing and detached.music.stream==null and detached._clips.is_empty() and detached.effects.all(func(voice:AudioStreamPlayer):return not voice.playing and voice.stream==null),"music exit callback cannot restart, detached director releases every stream and clip cache")
    check(not detached.set_context("battle") and detached.context=="menu","detached owner rejects new music")
    check(not detached.play_effect("turn"),"detached owner rejects new cue")
    check(not detached.set_preferences(INITIAL),"detached owner rejects preference write")
    owner.free()
    await _check_foreign_director_voice()
    await _check_director_reentry()
    check(snapshot()==baseline and FileAccess.get_file_as_bytes(Prefs.PATH)==committed,"retirement preserves all protected files")
    print("Populated audio state: checks=%d failures=%d populated=%d"%[checks,failures,populated])
    quit(1 if failures else 0)

# Separate assertions keep the original 45 populated-save checks identifiable.
func _check_foreign_director_voice() -> void:
    var owner:=Director.new()
    root.add_child(owner)
    var foreign:=Node.new()
    root.add_child(foreign)
    var result: Array[bool]=[]
    var ready: bool=owner.music!=null and owner.set_context("menu") and owner.play_effect("turn")
    result.append(ready)
    if ready:
        var music: AudioStreamPlayer=owner.music
        var voice: AudioStreamPlayer=owner.effects[0]
        var music_clip: AudioStream=music.stream
        var effect_clip: AudioStream=voice.stream
        owner.remove_child(music)
        owner.remove_child(voice)
        result.append(music.stream==null and voice.stream==null)
        foreign.add_child(music)
        foreign.add_child(voice)
        music.bus="Master"
        voice.bus="Master"
        music.stream=music_clip
        voice.stream=effect_clip
        # The populated profile intentionally has music at zero. Independent
        # foreign playback must not inherit the previous owner's pause state.
        music.stream_paused=false
        voice.stream_paused=false
        music.play()
        result.append(not owner.set_context("battle") and owner.context=="menu" and music.stream==music_clip)
        result.append(owner.play_effect("turn") and not voice.playing and owner.effects[1].playing)
        owner.set_suspended(true)
        result.append(music.playing and not music.stream_paused and voice.stream==effect_clip and not owner.effects[1].playing)
        owner._release_finished_stream(voice)
        result.append(voice.stream==effect_clip)
        voice.play()
        owner.free()
        result.append(music.playing and voice.playing and music.stream==music_clip and voice.stream==effect_clip)
        music.stop()
        voice.stop()
        music.stream=null
        voice.stream=null
    else:
        owner.free()
    foreign.queue_free()
    await settle()
    await create_timer(.35,true,false,true).timeout
    result.append(not is_instance_valid(foreign))
    if result.size()!=8 or not result.all(func(ok:bool):return ok):
        failures+=1
        push_error("Foreign director playback isolation: "+str(result))
    else:
        print("Foreign director playback isolation: 8 checks, zero failures")

# Independent fixture path: the original populated audio and save profile
# remain byte-for-byte unchanged, including their absence/presence markers.
func _check_director_reentry() -> void:
    const FIXTURE: String="user://tarvoka_audio_reentry_fixture.cfg"
    var result: Array[bool]=[]
    # This isolated fixture must be audible to exercise the outgoing voice;
    # the original populated profile intentionally remains muted.
    var audible: Dictionary=CHANGED.duplicate()
    audible["music"]=45
    var initial_written: bool=Prefs.write(audible,FIXTURE)
    result.append(initial_written)
    var owner:=Director.new()
    owner.config_path=FIXTURE
    root.add_child(owner)
    var ready: bool=Mixer._combined_owned_by(owner) and owner.music!=null and owner.effects.size()==Director.VOICES
    result.append(ready)
    if ready:
        var old_music: AudioStreamPlayer=owner.music
        var old_outgoing: AudioStreamPlayer=owner._outgoing
        var old_effects: Array[AudioStreamPlayer]=owner.effects.duplicate()
        var child_count: int=owner.get_child_count()
        result.append(owner.set_context("menu") and owner.play_effect("turn"))
        # Force a live crossfade; both soundtrack voices must retire.
        result.append(owner.set_context("battle") and owner._outgoing.stream!=null)
        result.append(owner.set_context("menu"))
        var started_count: int=owner.effects_started
        root.remove_child(owner)
        result.append(not Mixer._combined_owned_by(owner) and old_music.stream==null and old_outgoing.stream==null and not old_outgoing.playing and owner._clips.is_empty() and old_effects.all(func(voice:AudioStreamPlayer):return voice.stream==null and not voice.playing))
        var competitor:=Director.new()
        competitor.config_path=FIXTURE
        root.add_child(competitor)
        result.append(Mixer._combined_owned_by(competitor) and competitor.set_preferences(INITIAL))
        root.add_child(owner)
        result.append(owner.profile_status=="owner_busy" and Mixer._combined_owned_by(competitor) and not owner.set_context("battle") and not owner.play_effect("turn") and not owner.set_preferences(CHANGED))
        result.append(owner.music==old_music and owner._outgoing==old_outgoing and owner.effects==old_effects and owner.get_child_count()==child_count)
        root.remove_child(owner)
        competitor.free()
        root.add_child(owner)
        result.append(Mixer._combined_owned_by(owner) and owner.preferences()==INITIAL and Mixer.level("effects")==INITIAL["effects"] and Mixer.level("ambience")==INITIAL["ambience"])
        result.append(owner.music==old_music and owner._outgoing==old_outgoing and owner.effects==old_effects and owner.get_child_count()==child_count)
        result.append(owner.context=="menu" and not old_music.playing and old_music.stream==null and not old_outgoing.playing and old_outgoing.stream==null and owner.effects_started==started_count and old_effects.all(func(voice:AudioStreamPlayer):return voice.stream==null and not voice.playing))
        result.append(owner.set_context("menu") and old_music.stream!=null and owner.play_effect("turn") and owner.effects_started==started_count+1)
        # A director whose first admission was blocked must be able to
        # initialize later after a real detach/re-entry, exactly once.
        var blocked:=Director.new()
        blocked.config_path=FIXTURE
        root.add_child(blocked)
        result.append(blocked.profile_status=="owner_busy" and blocked.music==null and blocked.effects.is_empty())
        root.remove_child(blocked)
        owner.free()
        root.add_child(blocked)
        result.append(Mixer._combined_owned_by(blocked) and blocked.music!=null and blocked.effects.size()==Director.VOICES and blocked.get_child_count()==Director.VOICES+2 and blocked._outgoing!=null and blocked.context.is_empty() and blocked.effects_started==0)
        blocked.free()
    else:
        owner.free()
    await settle()
    await create_timer(.35,true,false,true).timeout
    result.append(not FileAccess.file_exists(FIXTURE+".tmp") and DirAccess.remove_absolute(ProjectSettings.globalize_path(FIXTURE))==OK)
    if result.size()!=16 or not result.all(func(ok:bool):return ok):
        failures+=1
        push_error("Director re-entry isolation: "+str(result))
    else:
        print("Director re-entry isolation: 16 checks, zero failures")
