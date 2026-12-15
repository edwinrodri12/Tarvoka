extends SceneTree
# Run only in the actual assembled shared Pages project, not a replacement
# host. No geometry, camera, faction or animation timing is mocked.
const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
var failures: int=0
var started: Array[String]=[]
var studio: Control
var audio: Node

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool,label: String) -> void:
    if not ok:
        failures+=1
        push_error("Shared naval SFX: "+label)

func _on_started(cue: String) -> void:
    started.append(cue)

func _run() -> void:
    if DisplayServer.get_name()=="headless":
        push_error("Shared naval SFX needs real display and Dummy audio")
        quit(1)
        return
    root.size=Vector2i(1280,720)
    Mixer.ensure()
    AudioServer.set_bus_mute(AudioServer.get_bus_index(Mixer.SFX),false)
    AudioServer.set_bus_volume_db(AudioServer.get_bus_index(Mixer.SFX),-2.0)
    var packed:=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    if packed==null:
        push_error("Shared naval SFX requires the assembled scene")
        quit(1)
        return
    studio=packed.instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    audio=studio.get("_studio_sfx_player") as Node
    if not is_instance_valid(audio) or not studio.has_method("_naval_studio_audio_tick") or not studio.has_method("_patrol_studio_play") or not studio.has_method("_destroyer_studio_play"):
        push_error("Shared naval SFX requires exact assembled audio host")
        quit(1)
        return
    audio.cue_started.connect(_on_started)
    audio.prewarm_enabled=false
    for role in ["patrol","destroyer"]:
        studio.call("_display_role",role)
        check(studio.get("_role")==role,"real shared role selected "+role)
        var model: Node3D=studio.get("model_root") as Node3D
        if not is_instance_valid(model):
            check(false,"real shared model "+role)
            continue
        var prefix: String="_"+role+"_studio_"
        var tween_key: String="_patrol_tween" if role=="patrol" else "_destroyer_studio_tween"
        var flash_path: NodePath=NodePath("ModuloVisualPatrulla/DestelloVisual" if role=="patrol" else "TorretaNavalPivot/CanonNavalPivot/DestelloVisual")
        var flash:=model.get_node_or_null(flash_path) as Node3D
        if flash==null:
            check(false,"real flash "+role)
            continue
        started.clear()
        studio.call(prefix+"play","attack")
        var tween: Tween=studio.get(tween_key) as Tween
        if tween==null:
            check(false,"real attack tween "+role)
            continue
        tween.pause()
        check(started.is_empty() and not flash.is_visible_in_tree(),"attack has no early shot "+role)
        tween.custom_step(0.10)
        check(started==["mounted_mg" if role=="patrol" else "naval_cannon"] and flash.is_visible_in_tree(),"actual flash and mixer report "+role)
        tween.custom_step(1.5)
        check(started.size()==1 and not flash.is_visible_in_tree(),"normal completion has no duplicate shot "+role)
        started.clear()
        studio.call(prefix+"play","move")
        tween=studio.get(tween_key) as Tween
        if tween==null:
            check(false,"real movement tween "+role)
            continue
        tween.pause()
        tween.custom_step(0.10)
        check(started==["boat_light" if role=="patrol" else "ship_heavy"],"actual movement loop "+role)
        tween.custom_step(3.0)
        for voice in audio.get("_voices"):
            if voice.get_meta("cue","") in ["boat_light","ship_heavy"]:
                check(not voice.playing,"natural naval movement completes without motor tail "+role)
        started.clear()
        studio.call(prefix+"play","move")
        tween=studio.get(tween_key) as Tween
        if tween!=null:
            tween.pause()
            tween.custom_step(0.10)
        check(started==["boat_light" if role=="patrol" else "ship_heavy"],"fresh movement after completion "+role)
        studio.call(prefix+"stop")
        for voice in audio.get("_voices"):
            check(not voice.playing,"explicit stop clears active voice "+role)
        started.clear()
        studio.call(prefix+"play","sink")
        tween=studio.get(tween_key) as Tween
        if tween==null:
            check(false,"real sinking tween "+role)
            continue
        tween.pause()
        check(started==["fire_loop"],"actual visible D4 fire begins "+role)
        tween.custom_step(0.80)
        check(started==["fire_loop","sinking_hull"],"actual sinking report once "+role)
        tween.custom_step(0.70)
        for voice in audio.get("_voices"):
            if voice.get_meta("cue","")=="fire_loop":
                check(not voice.playing,"fire stops during second half "+role)
        tween.custom_step(2.0)
        check(started==["fire_loop","sinking_hull"],"finished descent has no repeat "+role)
        studio.call("_display_role","tank")
        for voice in audio.get("_voices"):
            check(not voice.playing,"role transition cancels naval tails "+role)
    # Exit the actual assembled host during active motion, not just after a
    # completed animation. Native player teardown must retire its stream.
    studio.call("_display_role","patrol")
    started.clear()
    var patrol: Node3D=studio.get("model_root") as Node3D
    check(is_instance_valid(patrol) and int(patrol.get_meta("patrol_damage",-1))==4,"returning to the patrol preserves the previous D4 selection")
    studio.call("_patrol_studio_play","move")
    check(studio.get("_patrol_tween")==null and started.is_empty(),"destroyed patrol must reject movement and audio")
    # D4 persists intentionally across roles. Repair through the same
    # connected native selector before requesting a real active motor.
    var damage:=studio.get("patrol_damage") as OptionButton
    if damage!=null:
        damage.select(0)
        damage.item_selected.emit(0)
    check(damage!=null and is_instance_valid(patrol) and int(patrol.get_meta("patrol_damage",-1))==0,"native selector explicitly repairs the patrol")
    _check_unavailable_shared_preview()
    _check_hidden_shared_preview()
    started.clear()
    studio.call("_patrol_studio_play","move")
    var active_tween: Tween=studio.get("_patrol_tween") as Tween
    if active_tween==null:
        check(false,"active motion exists before closing Studio")
    else:
        active_tween.pause()
        active_tween.custom_step(0.10)
    check(started==["boat_light"],"active patrol motor before closing Studio")
    var active_playbacks: Array[WeakRef]=[]
    for voice in audio.get("_voices"):
        if voice.playing and voice.has_stream_playback():
            active_playbacks.append(weakref(voice.get_stream_playback()))
    check(not active_playbacks.is_empty(),"actual native playback before owner deletion")
    audio.cue_started.disconnect(_on_started)
    await create_timer(0.08,true,false,true).timeout
    studio.queue_free()
    await process_frame
    await process_frame
    check(not is_instance_valid(studio) and not is_instance_valid(audio),"actual shared host and mixer deleted")
    await create_timer(0.35,true,false,true).timeout
    for playback in active_playbacks:
        check(playback.get_ref()==null,"native playback retired after shared host deletion")
    print("SFX shared naval Studio: failures=%d"%failures)
    quit(1 if failures else 0)

# Exercise the real assembled attack control before the shot marker.
func _check_unavailable_shared_preview() -> void:
    var before:int=failures
    for mode in ["disabled","suspended","inactive"]:
        started.clear()
        match mode:
            "disabled": audio.enabled=false
            "suspended": audio.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
            "inactive": audio.set_weather("clear",false,"")
        studio.call("_patrol_studio_play","attack")
        var tween:Tween=studio.get("_patrol_tween") as Tween
        check(tween!=null and int(studio.get("_studio_sfx_generation"))==-1 and started.is_empty(),"unavailable shared attack cannot arm "+mode)
        if tween!=null:
            tween.pause()
        match mode:
            "disabled": audio.enabled=true
            "suspended": audio.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
            "inactive": audio.set_weather("clear",true,"")
        if tween!=null:
            tween.custom_step(.10)
        var model:Node3D=studio.get("model_root") as Node3D
        var flash:Node3D=model.get_node_or_null("ModuloVisualPatrulla/DestelloVisual") as Node3D if is_instance_valid(model) else null
        check(flash!=null and flash.is_visible_in_tree() and started.is_empty(),"reactivation preserves flash without stale shot "+mode)
        studio.call("_patrol_studio_stop")
        studio.call("_patrol_studio_play","attack")
        tween=studio.get("_patrol_tween") as Tween
        if tween!=null:
            tween.pause()
            tween.custom_step(.10)
        check(tween!=null and started==["mounted_mg"],"fresh shared attack only "+mode)
        studio.call("_patrol_studio_stop")
    if failures==before:
        print("Shared Studio unavailable preview: 9 checks, zero failures")

# The actual CanvasItem signal must retire audio without a tween tick.
# Hide/show in one frame must not reactivate a previously armed action.
func _check_hidden_shared_preview() -> void:
    var before:int=failures
    started.clear()
    check(studio.visibility_changed.is_connected(Callable(studio,"_sfx_preview_visibility_changed")),"assembled host owns native visibility signal")
    studio.call("_patrol_studio_play","move")
    var tween:Tween=studio.get("_patrol_tween") as Tween
    if tween!=null:
        tween.pause()
        tween.custom_step(.10)
    check(tween!=null and started==["boat_light"] and Mixer.managed_voice_count()==1,"active shared motor before hide")
    studio.hide()
    check(Mixer.managed_voice_count()==0 and int(studio.get("_studio_sfx_generation"))==-1 and audio.get("_voices").all(func(voice:AudioStreamPlayer):return not voice.playing and voice.stream==null),"hide synchronously retires all preview audio")
    studio.show()
    if tween!=null:
        tween.custom_step(.10)
    check(started==["boat_light"] and Mixer.managed_voice_count()==0,"same-frame show cannot resurrect motor")
    studio.call("_patrol_studio_stop")
    started.clear()
    studio.hide()
    studio.call("_patrol_studio_play","attack")
    tween=studio.get("_patrol_tween") as Tween
    if tween!=null:
        tween.pause()
    check(tween!=null and int(studio.get("_studio_sfx_generation"))==-1 and started.is_empty(),"hidden action cannot arm shot")
    studio.show()
    if tween!=null:
        tween.custom_step(.10)
    var model:Node3D=studio.get("model_root") as Node3D
    var flash:Node3D=model.get_node_or_null("ModuloVisualPatrulla/DestelloVisual") as Node3D if is_instance_valid(model) else null
    check(flash!=null and flash.is_visible_in_tree() and started.is_empty() and Mixer.managed_voice_count()==0,"shown action retains visual flash without stale report")
    studio.call("_patrol_studio_stop")
    studio.call("_patrol_studio_play","move")
    tween=studio.get("_patrol_tween") as Tween
    if tween!=null:
        tween.pause()
        tween.custom_step(.10)
    check(tween!=null and started==["boat_light"] and Mixer.managed_voice_count()==1,"fresh visible action starts new motor")
    studio.call("_sfx_preview_pause")
    check(bool(studio.get("_studio_sfx_paused")) and Mixer.managed_voice_count()==0,"preview audio paused before hide")
    studio.hide()
    studio.show()
    studio.call("_sfx_preview_resume","patrol","move",.2)
    check(not bool(studio.get("_studio_sfx_paused")) and started==["boat_light"] and Mixer.managed_voice_count()==0,"hide invalidates paused audio resume")
    studio.call("_patrol_studio_stop")
    if failures==before:
        print("Shared Studio hidden preview: 9 checks, zero failures")
