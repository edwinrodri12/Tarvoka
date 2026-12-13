extends SceneTree
# Run on the real normal or assembled shared scene, never a substitute host.
const Models=preload("res://scripts/ui/UnitModels3D.gd")
const Art=preload("res://scripts/ui/M02MissileBoatV1.gd")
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
        push_error("M02 SFX Studio: "+label)

func _on_started(cue: String) -> void:
    started.append(cue)

func play(kind: String) -> Tween:
    started.clear()
    studio.call("_studio_run_animation","m02_"+kind)
    var tween:=studio.get("_m02_tween") as Tween
    check(tween!=null,"actual "+kind+" tween")
    if tween!=null:
        tween.pause()
    return tween

func _run() -> void:
    if DisplayServer.get_name()=="headless":
        push_error("M02 SFX Studio needs real display and Dummy audio")
        quit(1)
        return
    root.size=Vector2i(1280,720)
    Mixer.ensure()
    AudioServer.set_bus_mute(AudioServer.get_bus_index(Mixer.SFX),false)
    var packed:=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    if packed==null:
        push_error("M02 SFX Studio requires actual packed scene")
        quit(1)
        return
    studio=packed.instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    audio=studio.get("_studio_sfx_player") as Node
    var selector:=studio.get("role_picker") as OptionButton
    var index: int=Models.ROLES.find("missile_boat")
    if not is_instance_valid(audio) or selector==null or index<0 or index>=selector.item_count:
        push_error("M02 SFX Studio requires actual audio host and catalog")
        quit(1)
        return
    selector.select(index)
    selector.item_selected.emit(index)
    await process_frame
    await process_frame
    var actor:=studio.get("model_root") as Node3D
    if not Art.has_model(actor):
        push_error("M02 SFX Studio requires actual model")
        quit(1)
        return
    audio.prewarm_enabled=false
    audio.cue_started.connect(_on_started)
    studio.call("_set_damage",0)
    var tween:=play("move")
    check(started==["boat_light"] and actor.get_node("WaterFX/Wake").is_visible_in_tree(),"actual wake and motor")
    studio.call("_studio_quick_stop")
    for voice in audio.get("_voices"):
        check(not voice.playing,"stop clears movement")
    tween=play("move")
    if tween!=null:
        tween.custom_step(1.20)
        check(started==["boat_light"] and not actor.get_node("WaterFX/Wake").is_visible_in_tree(),"actual motion completed once")
        for voice in audio.get("_voices"):
            if voice.get_meta("cue","")=="boat_light":
                check(not voice.playing,"natural tween completion retires motor immediately")
    tween=play("attack")
    if tween!=null:
        tween.custom_step(0.20)
        check(started.is_empty(),"no early missile")
        tween.custom_step(0.16)
        check(started==["missile"] and actor.get_node("Body/Damage/ActionFlash").is_visible_in_tree(),"missile at visible flash")
        tween.custom_step(1.20)
        check(started==["missile"],"no duplicate on natural completion")
    tween=play("attack")
    check(Mixer.set_level("effects",0) and Mixer.set_level("effects",80),"quick mute before Studio flash")
    if tween!=null:
        tween.custom_step(0.36)
        check(started.is_empty() and actor.get_node("Body/Damage/ActionFlash").is_visible_in_tree(),"visual flash survives without stale audio")
    studio.call("_studio_quick_stop")
    check(Mixer.set_level("effects",0),"start Studio action while muted")
    tween=play("attack")
    check(Mixer.set_level("effects",80),"unmute before Studio marker")
    if tween!=null:
        tween.custom_step(0.36)
        check(started.is_empty(),"muted-start Studio clock never resurrects")
    studio.call("_studio_quick_stop")
    tween=play("attack")
    check(Mixer.set_level("ambience",0) and Mixer.set_level("ambience",65),"separate ambient preference")
    if tween!=null:
        tween.custom_step(0.36)
        check(started==["missile"],"ambient change preserves fresh Studio effect")
    studio.call("_studio_quick_stop")
    studio.call("_set_damage",3)
    tween=play("impact")
    if tween!=null:
        tween.custom_step(0.10)
        check(started.is_empty(),"no early surviving hit or fire")
        tween.custom_step(0.15)
        check(started==["impact_metal","fire_loop"] and actor.get_node("Body/Damage/ImpactFlash").is_visible_in_tree(),"actual D3 hit and fire")
        tween.custom_step(1.20)
        check(started==["impact_metal","fire_loop"],"surviving impact emitted once")
        for voice in audio.get("_voices"):
            if voice.get_meta("cue","")=="fire_loop":
                check(not voice.playing,"completed hit releases fire")
    tween=play("sink")
    if tween!=null:
        check(started==["fire_loop"] and actor.get_node("Body/Damage/Fire").is_visible_in_tree(),"D4 fire begins on actual wreck")
        tween.custom_step(0.90)
        check(started==["fire_loop"],"silent before sinking midpoint")
        tween.custom_step(0.15)
        check(started==["fire_loop","sinking_hull"] and actor.get_node("WaterFX/Disturbance").is_visible_in_tree(),"one sink report with visible water")
        tween.custom_step(2.0)
        check(started==["fire_loop","sinking_hull"],"natural sink does not repeat")
    studio.call("_set_damage",0)
    tween=play("move")
    studio.call("_studio_run_animation","m02_lod6")
    await process_frame
    await process_frame
    actor=studio.get("model_root") as Node3D
    check(Art.has_model(actor) and int(actor.get_meta("m02_lod",-1))==6,"actual LOD replaced")
    for voice in audio.get("_voices"):
        check(not voice.playing,"LOD replacement cancels active sound")
    tween=play("move")
    var playbacks: Array[WeakRef]=[]
    for voice in audio.get("_voices"):
        if voice.playing and voice.has_stream_playback():
            playbacks.append(weakref(voice.get_stream_playback()))
    check(started==["boat_light"] and not playbacks.is_empty(),"real active motor before host deletion")
    audio.cue_started.disconnect(_on_started)
    await create_timer(0.08,true,false,true).timeout
    studio.queue_free()
    await process_frame
    await process_frame
    check(not is_instance_valid(studio) and not is_instance_valid(audio),"shared host and mixer freed")
    await create_timer(0.35,true,false,true).timeout
    for playback in playbacks:
        check(playback.get_ref()==null,"actual motor playback retired")
    print("M02 SFX Studio: failures=%d"%failures)
    quit(1 if failures else 0)
