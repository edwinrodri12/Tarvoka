extends SceneTree
# Actual shared Studio, its own native A04 playback and single existing player.
const Models=preload("res://scripts/ui/UnitModels3D.gd")
const Art=preload("res://scripts/ui/A04CombatDroneV1.gd")
const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
var studio:Control
var audio:Node
var cues:Array[String]=[]
var checks:int=0
var failures:int=0

func _initialize()->void:
    call_deferred("_run")

func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:
        failures+=1
        push_error("A04 native Studio SFX: "+label)

func click(action:String)->void:
    var inventory:Control=studio.get("studio_animation_inventory")
    for node in inventory.find_children("*","Button",true,false):
        if node.get_meta("a04_native_action","")==action:
            node.pressed.emit()
            return
    check(false,"missing actual button "+action)

func tick(seconds:float)->void:
    studio.call("_process",seconds)

func active(cue:String="")->int:
    var count:int=0
    for voice in audio.get("_voices"):
        if voice.playing and (cue.is_empty() or voice.get_meta("cue","")==cue):
            count+=1
    return count

func _run()->void:
    if DisplayServer.get_name()=="headless":
        push_error("A04 native Studio SFX requires display")
        quit(1)
        return
    Mixer.ensure()
    check(Mixer.set_level("effects",100),"isolated effects")
    root.size=Vector2i(1280,720)
    var packed:=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    studio=packed.instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    var picker:=studio.get("role_picker") as OptionButton
    var index:int=Models.ROLES.find("ucav")
    check(index>=0 and index<picker.item_count,"actual common A04 selection")
    picker.select(index)
    picker.item_selected.emit(index)
    await process_frame
    studio.set_process(false)
    audio=studio.get("_studio_sfx_player") as Node
    if not is_instance_valid(audio) or not Art.has_model(studio.get("model_root")):
        check(false,"native model and single audio host")
        quit(1)
        return
    audio.set_process(false)
    audio.prewarm_enabled=false
    audio.cue_started.connect(func(cue:String):cues.append(cue))
    var playback:RefCounted=studio.get("_a04_control")
    for stage in range(5):
        click("damage_%d"%stage)
    click("damage_0")
    check(cues.is_empty() and active()==0,"all static damage levels and repair silent")
    click("a04_move")
    check(cues.is_empty(),"button alone is silent")
    tick(.2)
    check(cues==["jet_light"] and active("jet_light")==1,"first motion starts one jet loop")
    var prior:Dictionary=playback.snapshot()
    click("a04_lod6")
    check(playback.snapshot().playback_id==prior.playback_id and active("jet_light")==1 and cues.size()==1,"same-phase LOD preserves jet")
    click("a04_move")
    check(playback.snapshot().paused and active()==0,"pause silences actual voice")
    tick(.4)
    check(cues.size()==1 and playback.snapshot().progress==prior.progress,"paused phase and markers frozen")
    click("a04_move")
    check(cues==["jet_light","jet_light"] and active("jet_light")==1,"resume only continuous jet")
    tick(3.0)
    check(active("jet_light")==0 and not playback.snapshot().playing,"completion retires jet")
    cues.clear()
    click("a04_attack")
    tick(.05)
    check(cues.is_empty(),"before authored attack marker silent")
    tick(.2)
    var model:Node3D=studio.get("model_root")
    check(cues==["missile"] and model.get_node("Airframe/Effects/Flash").is_visible_in_tree(),"one missile at visible flash")
    click("a04_attack")
    click("a04_lod13")
    click("a04_attack")
    tick(2.0)
    check(cues==["missile"],"pause and resume never repeat shot")
    cues.clear()
    click("damage_3")
    click("a04_impact")
    tick(.2)
    check(cues==["impact_airframe","fire_loop"] and active("fire_loop")==1,"native damage and bounded visible fire")
    click("a04_lod8")
    check(cues.size()==2 and active("fire_loop")==1,"LOD transfers flame visibility without new loop")
    click("stop")
    check(active()==0,"stop retires audio")
    cues.clear()
    click("a04_attack")
    Mixer.set_level("effects",0)
    Mixer.set_level("effects",100)
    tick(.4)
    check(cues.is_empty(),"mute generation cancels pending marker")
    click("stop")
    click("damage_0")
    click("a04_wreck")
    tick(.3)
    check(cues==["fire_loop"] and active("fire_loop")==1,"real fall begins visible fire")
    click("a04_wreck")
    click("a04_lod6")
    click("a04_wreck")
    check(cues.count("fire_loop")==2 and active("fire_loop")==1,"paused wreck LOD resume only fire")
    tick(1.3)
    check(cues.count("airframe_crash")==1,"one crash near settling marker")
    tick(2.0)
    check(active("fire_loop")==0 and cues.count("airframe_crash")==1,"natural wreck completes")
    click("damage_0")
    cues.clear()
    click("a04_move")
    tick(.2)
    studio.hide()
    check(active()==0,"hidden Studio stops actual loop immediately")
    studio.show()
    tick(.4)
    check(cues==["jet_light"] and active()==0,"show does not resurrect old action")
    click("stop")
    studio.queue_free()
    await process_frame
    await process_frame
    await create_timer(.35,true,false,true).timeout
    check(Mixer.managed_voice_count()==0,"teardown retires every reservation")
    print("A04 native Studio SFX: checks=%d failures=%d"%[checks,failures])
    quit(1 if failures else 0)
