extends SceneTree
const Models=preload("res://scripts/ui/UnitModels3D.gd")
const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
var studio:Control
var audio:Node
var failures:int=0
var checks:int=0
var started:Array[String]=[]

func _initialize()->void:
    call_deferred("_run")

func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:
        failures+=1
        push_error("Naval Studio SFX: "+label)

func _started(cue:String)->void:
    started.append(cue)

func click(code:String,kind:String)->void:
    studio.call("_studio_run_animation",code+"_"+kind)

func snap(code:String)->Dictionary:
    return studio.call("_"+code+"_web_snapshot")

func step(code:String,seconds:float)->void:
    var tween:=studio.get("_"+code+"_tween") as Tween
    check(tween!=null,"actual "+code+" tween")
    if tween!=null:
        tween.custom_step(seconds)

func silent(label:String)->void:
    for voice in audio.get("_voices"):
        check(not voice.playing,label)

func _run()->void:
    if DisplayServer.get_name()=="headless":
        push_error("Naval audio needs actual display and Dummy driver")
        quit(1)
        return
    root.size=Vector2i(1280,720)
    studio=(load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene).instantiate()
    root.add_child(studio)
    await process_frame
    await process_frame
    audio=studio.get("_studio_sfx_player") as Node
    if not is_instance_valid(audio):
        push_error("missing shared audio player")
        quit(1)
        return
    audio.prewarm_enabled=false
    audio.cue_started.connect(_started)
    Mixer.set_level("effects",80)
    var selector:=studio.get("role_picker") as OptionButton
    for role in ["missile_boat","submarine"]:
        var code:String="m02" if role=="missile_boat" else "m06"
        var motor:String="boat_light" if code=="m02" else "submarine"
        var shot:String="missile" if code=="m02" else "torpedo"
        var hit:String="impact_metal" if code=="m02" else "impact_water"
        var index:int=Models.ROLES.find(role)
        selector.select(index)
        selector.item_selected.emit(index)
        await process_frame
        await process_frame
        var actor:=studio.get("model_root") as Node3D
        check(actor!=null and snap(code).get("role")==role,"same native role "+role)
        studio.call("_set_damage",0)
        started.clear()
        click(code,"move")
        check(started==[motor],"one native movement voice "+role)
        step(code,0.35)
        click(code,"move")
        var held:Dictionary=snap(code)
        check(held.get("paused")==true,"same button pauses "+role)
        silent("paused motor retired "+role)
        var pose:Transform3D=actor.get_node("Body").transform
        await create_timer(0.20).timeout
        check(snap(code).get("phase")==held.get("phase") and actor.get_node("Body").transform.is_equal_approx(pose),"pause holds actual pose "+role)
        click(code,"move")
        check(snap(code).get("playback_id")==held.get("playback_id") and started==[motor,motor],"resume only continuous motor "+role)
        step(code,5.0)
        silent("natural completion retires motor "+role)
        started.clear()
        click(code,"attack")
        step(code,0.20)
        click(code,"attack")
        check(started.is_empty(),"no early shot "+role)
        silent("pre-marker pause "+role)
        click(code,"attack")
        step(code,1.0)
        check(started==[shot],"one shot at crossed visual marker "+role)
        click(code,"attack")
        silent("post-shot pause retires one-shot "+role)
        click(code,"attack")
        check(started==[shot],"resume never repeats shot "+role)
        step(code,6.0)
        check(started==[shot],"completion never repeats shot "+role)
        started.clear()
        click(code,"attack")
        step(code,0.15)
        click(code,"attack")
        Mixer.set_level("effects",0)
        Mixer.set_level("effects",80)
        click(code,"attack")
        step(code,6.0)
        check(started.is_empty(),"mute generation while paused invalidates pending shot "+role)
        studio.call("_set_damage",3)
        started.clear()
        click(code,"impact")
        step(code,1.0)
        check(started==[hit,"fire_loop"],"D3 actual impact and fire "+role)
        click(code,"impact")
        silent("paused D3 fire retired "+role)
        click(code,"impact")
        check(started==[hit,"fire_loop","fire_loop"],"only visible continuous fire resumes "+role)
        step(code,6.0)
        check(started.count(hit)==1,"hit never repeated "+role)
        silent("completed fire retired "+role)
        studio.call("_set_damage",0)
        if role=="submarine":
            started.clear()
            click(code,"dive")
            step(code,0.3)
            check(started==[motor] and actor.get_node("WaterFX/Disturbance").is_visible_in_tree(),"dive movement with actual bubbles")
            studio.call("_studio_quick_stop")
            silent("dive stop retires motor")
            var depth:float=float(actor.get_meta("m06_studio_depth"))
            check(depth>0.0 and depth<1.0,"dive depth preserved")
            started.clear()
            click(code,"surface")
            step(code,2.0)
            check(started==[motor] and float(actor.get_meta("m06_studio_depth"))==0.0,"surface ends with one finite motor")
            silent("surface completion")
            started.clear()
            click(code,"sink")
            step(code,1.05)
            check(started==["sinking_hull"] and not actor.get_node("Body/Damage/Fire").visible,"one actual sink without false fire")
            step(code,2.0)
            check(started==["sinking_hull"],"no repeat sink")
            studio.call("_set_damage",0)
        started.clear()
        click(code,"move")
        studio.call("_studio_run_animation",code+"_lod6")
        await process_frame
        await process_frame
        silent("LOD invalidates active motor "+role)
        check(int((studio.get("model_root") as Node3D).get_meta(code+"_lod",0))==6,"real LOD replacement "+role)
    audio.cue_started.disconnect(_started)
    studio.call("_studio_quick_stop")
    await create_timer(0.35,true,false,true).timeout
    studio.queue_free()
    await process_frame
    await process_frame
    check(not is_instance_valid(studio) and not is_instance_valid(audio),"actual shared host and audio freed")
    print("Naval Studio pause SFX: checks=%d failures=%d"%[checks,failures])
    quit(1 if failures else 0)
