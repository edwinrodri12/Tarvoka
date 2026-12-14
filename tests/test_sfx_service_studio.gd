extends SceneTree
# Actual source Studio, native G15/G16 actions and production sound player.
const Models=preload("res://scripts/ui/UnitModels3D.gd")
const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
const Service=preload("res://scripts/ui/G16DeployableSupplyHardwareV6.gd")
var failures:int=0
var studio:Control
var audio:Node
var started:Array[String]=[]

func _initialize()->void:
    call_deferred("_run")

func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("SFX service Studio: "+label)

func _on_started(cue:String)->void:
    started.append(cue)

func _select(role:String)->void:
    var picker:=studio.get("role_picker") as OptionButton
    var index:int=Models.ROLES.find(role)
    check(index>=0 and index<picker.item_count,"actual role catalog "+role)
    if index>=0 and index<picker.item_count:
        picker.select(index)
        picker.item_selected.emit(index)
    await process_frame
    await process_frame
    check(studio.get("_role")==role,"selected native "+role)

func _play(action:String,property:String)->Tween:
    started.clear()
    studio.call("_studio_run_animation",action)
    var tween:=studio.get(property) as Tween
    check(tween!=null and tween.is_valid(),"actual tween "+action)
    if tween!=null:
        tween.pause()
    return tween

func _quiet(label:String)->void:
    for voice in audio.get("_voices"):
        check(not voice.playing,label+" stops every old voice")
    check(not bool(studio.get("_studio_sfx_clock").get("_running")),label+" clears marker clock")

func _retired(tween:Tween,property:String,label:String)->void:
    check(tween!=null and not tween.is_running(),label+" immediately stops paused tween")
    check(studio.get(property)==null,label+" clears tween reference")
    _quiet(label)
    var count:int=started.size()
    # Godot's Tween.kill marks the Tween dead immediately; SceneTree
    # removes/invalidate it on its processing pass, not inside the callback.
    await process_frame
    await process_frame
    check(tween!=null and not tween.is_valid(),label+" removes paused tween after SceneTree processing")
    check(started.size()==count,label+" no stale marker in subsequent frames")
    _quiet(label+" after processing")

func _run()->void:
    if DisplayServer.get_name()=="headless":
        push_error("SFX service Studio requires real display")
        quit(1)
        return
    root.size=Vector2i(1280,720)
    Mixer.ensure()
    AudioServer.set_bus_mute(AudioServer.get_bus_index(Mixer.SFX),false)
    var packed:=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    if packed==null:
        push_error("SFX service Studio requires actual packed scene")
        quit(1)
        return
    studio=packed.instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    audio=studio.get("_studio_sfx_player") as Node
    if not is_instance_valid(audio):
        push_error("SFX service Studio requires actual audio host")
        quit(1)
        return
    audio.prewarm_enabled=false
    audio.cue_started.connect(_on_started)
    await _select("logistics_mobile")
    var actor:=studio.get("model_root") as Node3D
    check(Service.has_model(actor),"G16 V6 actual model")
    var tween:=_play("g16_v6_connect","_g16_tween")
    if tween!=null:
        tween.custom_step(0.75)
        check(started==["supply"],"first native service cue only")
    studio.call("_g16_review_look",0.0,"suministros")
    await _retired(tween,"_g16_tween","static service closeup")
    check(float(actor.get_meta("tarvoka_g16_v6_service_extension",0.0))>0.95,"closeup preserves actual fully extended hose")
    check(started==["supply"],"static service closeup emits no synthetic supply cue")
    tween=_play("g16_move","_g16_tween")
    check(started==["engine_wheeled"],"fresh G16 move starts engine")
    studio.call("_studio_run_animation","g16_damage_2")
    await _retired(tween,"_g16_tween","G16 static damage")
    check(started==["engine_wheeled"],"static damage emits no fake impact")
    tween=_play("g16_move","_g16_tween")
    studio.call("_g16_play","idle")
    await _retired(tween,"_g16_tween","G16 idle")
    tween=_play("g16_move","_g16_tween")
    if tween!=null:
        tween.custom_step(1.40)
        check(started==["engine_wheeled"],"natural G16 motion starts one motor")
        _quiet("natural G16 motion")
    tween=_play("g16_move","_g16_tween")
    studio.call("_studio_run_animation","stop")
    await _retired(tween,"_g16_tween","G16 stop")
    await _select("ew_mobile")
    tween=_play("move","_g15_tween")
    check(started==["engine_wheeled"],"fresh G15 motor")
    studio.call("_studio_run_animation","g15_damage_2")
    await _retired(tween,"_g15_tween","G15 static damage")
    check(started==["engine_wheeled"],"G15 static damage emits no fake impact")
    tween=_play("move","_g15_tween")
    studio.call("_g15_play","idle")
    await _retired(tween,"_g15_tween","G15 idle")
    tween=_play("move","_g15_tween")
    studio.call("_studio_run_animation","stop")
    await _retired(tween,"_g15_tween","G15 stop")
    tween=_play("move","_g15_tween")
    await _select("logistics_mobile")
    check(tween!=null and not tween.is_valid(),"role switch retires paused G15 tween")
    _quiet("role switch")
    tween=_play("g16_v6_connect","_g16_tween")
    if tween!=null:
        tween.custom_step(2.20)
        check(started==["supply","supply"],"fresh service retains both native markers exactly once")
    studio.call("_studio_run_animation","stop")
    _quiet("final stop")
    audio.cue_started.disconnect(_on_started)
    studio.queue_free()
    await process_frame
    await process_frame
    check(not is_instance_valid(studio) and not is_instance_valid(audio),"actual host and player retired")
    await create_timer(0.35,true,false,true).timeout
    print("SFX service Studio: failures=%d"%failures)
    quit(1 if failures else 0)
