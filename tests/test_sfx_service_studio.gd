extends SceneTree
# Actual source Studio, native G15/G16 actions and production sound player.
const Models=preload("res://scripts/ui/UnitModels3D.gd")
const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
const P06=preload("res://scripts/ui/APCWeaponAudioV8.gd")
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
    # A01 LOD replacement retires its old motor and actor, no fake sound.
    await _select("uav_recon")
    tween=_play("a01_move","_a01_tween")
    check(started==["drone_rotor"],"A01 fresh rotor")
    var before_a01:=studio.get("model_root") as Node3D
    var lod:int=8 if int(studio.get("_a01_review_lod"))==13 else 13
    check(bool(studio.call("_a01_review_set_lod",lod)),"A01 real LOD replacement")
    check(studio.get("model_root")!=before_a01,"A01 distinct replacement actor")
    await _retired(tween,"_a01_tween","A01 LOD")
    tween=_play("a01_move","_a01_tween")
    studio.call("_a01_play","idle")
    await _retired(tween,"_a01_tween","A01 idle")
    tween=_play("a01_move","_a01_tween")
    studio.call("_studio_run_animation","damage_2")
    await _retired(tween,"_a01_tween","A01 static damage")
    check(started==["drone_rotor"],"A01 static damage has no fake impact")
    studio.call("_studio_run_animation","damage_0")
    tween=_play("a01_move","_a01_tween")
    studio.call("_studio_run_animation","stop")
    await _retired(tween,"_a01_tween","A01 stop")
    await _select("aa_mobile")
    tween=_play("move","_g13_v4_tween")
    check(started==["engine_wheeled"],"G13 fresh motor")
    studio.call("_g13_demo_v1","aim",0.72)
    await _retired(tween,"_g13_v4_tween","G13 static aim")
    check(started==["engine_wheeled"],"G13 aim never fakes a report")
    tween=_play("move","_g13_v4_tween")
    if tween!=null:
        tween.custom_step(1.4)
        _quiet("G13 natural motion")
    tween=_play("g13_attack_ground","_g13_v4_tween")
    studio.call("_studio_run_animation","stop")
    await _retired(tween,"_g13_v4_tween","G13 stop before firing")
    check(started.is_empty(),"G13 no late firing")
    await _select("line")
    tween=_play("move","_infantry_tween")
    check(started==["step_grass"],"infantry fresh step")
    studio.call("_studio_run_animation","damage_2")
    await _retired(tween,"_infantry_tween","infantry static damage")
    check(started==["step_grass"],"infantry static damage has no fake impact")
    studio.call("_studio_run_animation","damage_0")
    tween=_play("move","_infantry_tween")
    check(bool(studio.call("_infantry_review_rebuild",true,8)),"infantry actual LOD replacement")
    await _retired(tween,"_infantry_tween","infantry LOD")
    tween=_play("move","_infantry_tween")
    await _select("infantry_engineer")
    check(tween!=null and not tween.is_valid(),"infantry role change retires old actor callback")
    _quiet("infantry role replacement")
    tween=_play("move","_infantry_tween")
    studio.call("_studio_run_animation","engineer_v6_pack")
    check(studio.get("_infantry_tween")==null,"engineer hinge detaches gait")
    await process_frame
    await process_frame
    check(tween!=null and not tween.is_valid(),"engineer hinge retires paused gait")
    for voice in audio.get("_voices"):
        check(not voice.playing or voice.get_meta("cue","")=="bay_servo","no gait survives hinge")
    studio.call("_studio_run_animation","stop")
    _quiet("engineer final stop")
    # Original P06 player must follow the same Studio visibility contract.
    await _select("apc")
    var p06_actor:=studio.get("model_root") as Node3D
    var p06_voice:=P06.player(p06_actor)
    check(is_instance_valid(p06_voice),"actual original P06 burst player")
    if is_instance_valid(p06_voice):
        started.clear()
        studio.call("_studio_run_animation","attack")
        check(p06_voice.playing and Mixer.managed_voice_count()==1,"actual P06 attack uses single managed original burst")
        check(started.is_empty(),"no duplicate generic P06 attack")
        studio.hide()
        check(not p06_voice.playing and Mixer.managed_voice_count()==0,"P06 hide stops immediately")
        studio.call("_studio_run_animation","attack")
        check(not p06_voice.playing and Mixer.managed_voice_count()==0,"hidden P06 cannot restart")
        studio.show()
        await process_frame
        check(not p06_voice.playing,"show does not replay old P06")
        studio.call("_studio_run_animation","attack")
        check(p06_voice.playing,"fresh visible original P06 burst")
        studio.call("_studio_run_animation","stop")
        check(not p06_voice.playing and Mixer.managed_voice_count()==0,"native stop clears original P06")
        studio.call("_studio_run_animation","attack")
        check(p06_voice.playing,"original burst active before role replacement")
        var picker:=studio.get("role_picker") as OptionButton
        var next_index:int=Models.ROLES.find("logistics_mobile")
        picker.select(next_index)
        picker.item_selected.emit(next_index)
        check(not is_instance_valid(p06_voice) or not p06_voice.playing,"role replacement retires original burst immediately")
        check(Mixer.managed_voice_count()==0,"replacement clears original reservation")
        await process_frame
        await process_frame
        _quiet("original P06 replacement")
    audio.cue_started.disconnect(_on_started)
    studio.queue_free()
    await process_frame
    await process_frame
    check(not is_instance_valid(studio) and not is_instance_valid(audio),"actual host and player retired")
    await create_timer(0.35,true,false,true).timeout
    print("SFX service Studio: failures=%d"%failures)
    quit(1 if failures else 0)
