extends SceneTree
# Real shared A06 inspector and actual M04 native panel with Dummy mixer.
# No physical speaker or public Web deployment is implied by these tests.
const Models=preload("res://scripts/ui/UnitModels3D.gd")
const FrigateArt=preload("res://scripts/ui/M04FrigateV1.gd")
const FrigatePanel=preload("res://scripts/ui/M04StudioControlsV1.gd")
const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
const Clock=preload("res://scripts/audio/SfxRigClockV1.gd")
var checks:int=0
var failures:int=0
var cues:Array[String]=[]
var studio:Control
var audio:Node

func _initialize()->void:
    _run.call_deferred()

func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:
        failures+=1
        push_error("A06/M04 preview audio: "+label)

func voices(player:Node,cue:String="")->int:
    var count:int=0
    for voice in player.get("_voices"):
        if voice.playing and (cue.is_empty() or voice.get_meta("cue","")==cue):
            count+=1
    return count

func a06_action(kind:String)->Tween:
    studio.call("_a06_play",kind)
    var tween:=studio.get("_a06_tween") as Tween
    check(tween!=null and tween.is_valid(),"actual A06 tween "+kind)
    if tween!=null:tween.pause()
    return tween

func _a06()->void:
    var packed:=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    if packed==null:
        check(false,"actual shared Studio")
        return
    studio=packed.instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    var picker:=studio.get("role_picker") as OptionButton
    var index:int=Models.ROLES.find("transport_heli")
    if index<0 or index>=picker.item_count:
        check(false,"A06 native selector")
        studio.free()
        return
    picker.select(index)
    picker.item_selected.emit(index)
    await process_frame
    studio.set_process(false)
    audio=studio.get("_studio_sfx_player") as Node
    var actor:=studio.get("model_root") as Node3D
    if audio==null or actor==null or not actor.has_meta("tarvoka_a06_transport_v1"):
        check(false,"actual native A06 and existing audio host")
        studio.free()
        return
    audio.set_process(false)
    audio.prewarm_enabled=false
    audio.cue_started.connect(func(cue:String):cues.append(cue))
    for stage in [1,2,3,0]:
        studio.call("_set_damage",stage)
    check(cues.is_empty() and voices(audio)==0,"static A06 damage is silent")
    check(Clock.markers("transport_heli","attack").is_empty(),"unarmed A06 cannot synthesize attack")
    var tween:=a06_action("move")
    if tween!=null:
        check(cues.is_empty(),"button alone silent")
        tween.custom_step(.2)
        check(cues==["rotor_heavy"] and voices(audio,"rotor_heavy")==1,"one actual rotor loop")
        tween.custom_step(1.2)
        check(voices(audio,"rotor_heavy")==0 and cues.size()==1,"natural completion retires rotor")
    cues.clear()
    tween=a06_action("load")
    if tween!=null:
        tween.custom_step(.55)
        check(cues==["ramp"] and absf((actor.get_node("Airframe/CargoRamp") as Node3D).rotation.x)>0.5,"opening ramp marker")
        tween.custom_step(.6)
        check(cues==["ramp","ramp"],"closing ramp marker exactly once")
    studio.call("_a06_stop")
    cues.clear()
    tween=a06_action("impact")
    if tween!=null:
        tween.custom_step(.06)
        check(cues.is_empty(),"before visible impact silent")
        tween.custom_step(.2)
        check(cues==["impact_airframe"] and actor.get_node("Airframe/Effects/Impact").is_visible_in_tree(),"one visible impact")
    studio.call("_a06_stop")
    cues.clear()
    tween=a06_action("hover")
    if tween!=null:
        tween.custom_step(.2)
        check(voices(audio,"rotor_heavy")==1,"hover motor")
        studio.call("_a06_rebuild",6,0)
        check(voices(audio)==0 and cues==["rotor_heavy"],"LOD change stops old action without replay")
    cues.clear()
    tween=a06_action("land")
    if tween!=null:
        Mixer.set_level("effects",0)
        Mixer.set_level("effects",100)
        tween.custom_step(.3)
        check(cues.is_empty() and voices(audio)==0,"mute generation invalidates pending rotor")
    studio.call("_a06_stop")
    cues.clear()
    tween=a06_action("destroy")
    if tween!=null:
        tween.custom_step(.25)
        check(cues==["fire_loop"] and voices(audio,"fire_loop")==1,"visible destruction fire")
        tween.custom_step(1.2)
        check(cues.count("airframe_crash")==1 and voices(audio,"fire_loop")==0,"contact one crash and fire ends")
    studio.call("_a06_stop")
    studio.call("_set_damage",0)
    cues.clear()
    tween=a06_action("move")
    if tween!=null:
        tween.custom_step(.2)
        studio.hide()
        check(voices(audio)==0,"hidden A06 retires motor")
        studio.show()
        tween.custom_step(.2)
        check(cues==["rotor_heavy"] and voices(audio)==0,"show cannot resurrect old motor")
    studio.call("_a06_stop")
    studio.queue_free()
    await process_frame
    await process_frame

func _m04()->void:
    var original:=FrigateArt.build(0,13)
    var replacement:=FrigateArt.build(1,6)
    root.add_child(original)
    root.add_child(replacement)
    var panel:=FrigatePanel.new()
    root.add_child(panel)
    panel.set_process(false)
    panel._sfx.set_process(false)
    cues.clear()
    panel._sfx.cue_started.connect(func(cue:String):cues.append(cue))
    check(panel.attach_model(original,0),"real M04 model")
    for stage in [1,2,3,4,0]:
        panel.select_damage(stage)
        panel.advance_preview(.2)
    check(cues.is_empty() and voices(panel._sfx)==0,"static frigate damage and repair silent")
    panel.play_action("move")
    check(cues==["ship_heavy"] and voices(panel._sfx,"ship_heavy")==1 and original.get_node("Wake").visible,"one navigation motor")
    panel.advance_preview(.2)
    check(panel.attach_model(replacement,1),"actual LOD replacement")
    check(cues.size()==1 and voices(panel._sfx,"ship_heavy")==1 and replacement.get_node("Wake").visible and not original.get_node("Wake").visible,"preserve same-phase motor")
    panel.play_impact(true)
    check(cues.size()==1,"impact waits for native advance")
    panel.advance_preview(.12)
    check(cues==["ship_heavy","explosion_heavy"] and replacement.get_node("Buque/Impact").visible,"actual heavy impact")
    panel.advance_preview(.5)
    check(cues.size()==2,"no impact replay")
    panel.stop()
    check(voices(panel._sfx)==0,"stop retires motor and tail")
    cues.clear()
    panel.play_action("scan")
    panel.advance_preview(.2)
    panel.advance_preview(.2)
    check(cues==["radar"],"one sensor report")
    panel.play_action("sink")
    panel.advance_preview(.4)
    check(cues==["radar","fire_loop","sinking_hull"] and voices(panel._sfx,"fire_loop")==1,"actual fire and sinking")
    panel.advance_preview(3.0)
    check(cues.count("sinking_hull")==1 and voices(panel._sfx,"fire_loop")==0,"sink completes without replay")
    panel.select_damage(0)
    cues.clear()
    panel.play_impact(false)
    Mixer.set_level("effects",0)
    Mixer.set_level("effects",100)
    panel.advance_preview(.2)
    check(cues.is_empty(),"invalidated light impact silent")
    panel.stop()
    panel.play_impact(false)
    panel.advance_preview(.1)
    check(cues==["impact_metal"],"fresh light impact")
    panel.play_action("move")
    panel.hide()
    check(voices(panel._sfx)==0,"hidden frigate stops sound")
    panel.show()
    panel.advance_preview(.2)
    check(voices(panel._sfx)==0,"show never restarts motor")
    # The shared viewport may retire the model before retiring its panel.
    # A detached but structurally valid model must not keep the motor alive.
    panel.play_action("move")
    check(voices(panel._sfx,"ship_heavy")==1,"fresh motor before external removal")
    root.remove_child(replacement)
    panel.advance_preview(.1)
    check(voices(panel._sfx)==0,"detached actor invalidates indefinite motor")
    root.add_child(replacement)
    panel.advance_preview(.1)
    check(voices(panel._sfx)==0,"reattaching old actor cannot resurrect motor")
    panel.play_action("move")
    check(voices(panel._sfx,"ship_heavy")==1,"new accepted action after reattach")
    replacement.hide()
    panel.advance_preview(.1)
    check(voices(panel._sfx)==0,"hidden actor retires sound even when panel stays visible")
    replacement.show()
    panel.advance_preview(.1)
    check(voices(panel._sfx)==0,"showing actor does not replay stale sound")
    panel.detach_model()
    panel.queue_free()
    original.queue_free()
    replacement.queue_free()
    await process_frame
    await process_frame

# The private assembled Studio must exercise its real inherited M04 host,
# rather than treating the independent panel fixture as host integration.
func _m04_composed()->void:
    var packed:=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    if packed==null:
        check(false,"composed M04 scene")
        return
    var host:=packed.instantiate() as Control
    root.add_child(host)
    await process_frame
    await process_frame
    var picker:=host.get("role_picker") as OptionButton
    var panel:=host.get("m04_controls") as Control
    var preview:=host.get("preview") as SubViewport
    check(picker!=null and panel!=null and preview!=null,"actual composed M04 panel and viewport")
    if picker==null or panel==null or preview==null:
        host.free()
        return
    var frigate:int=-1
    var other:int=-1
    for i in range(picker.item_count):
        if str(picker.get_item_metadata(i))=="m04_frigate":
            frigate=i
        if picker.get_item_text(i).begins_with("Bastión P06"):
            other=i
    check(frigate>=0 and other>=0,"actual M04 and Bastion selectors")
    if frigate<0 or other<0:
        host.free()
        return
    picker.select(frigate)
    picker.item_selected.emit(frigate)
    await process_frame
    await process_frame
    var actor:=host.get("model_root") as Node3D
    var player:=panel.get("_sfx") as Node
    check(is_instance_valid(actor) and actor.get_parent()==preview and panel.is_visible_in_tree() and player!=null,"M04 actor in actual shared viewport")
    if not is_instance_valid(actor) or player==null:
        host.free()
        return
    host.set_process(false)
    panel.set_process(false)
    player.set_process(false)
    var move:=panel.find_child("Navegar",true,false) as Button
    var stop_button:=panel.find_child("Detener",true,false) as Button
    var repair:=panel.find_child("Reparar",true,false) as Button
    check(move!=null and stop_button!=null and repair!=null,"real M04 native buttons")
    if move==null or stop_button==null or repair==null:
        host.free()
        return
    cues.clear()
    player.cue_started.connect(func(cue:String):cues.append(cue))
    repair.pressed.emit()
    move.pressed.emit()
    check(cues==["ship_heavy"] and voices(player,"ship_heavy")==1 and actor.get_node("Wake").visible,"shared native button starts one motor")
    var lod:=panel.get("lod_picker") as OptionButton
    var first_id:int=actor.get_instance_id()
    lod.select(0)
    lod.item_selected.emit(0)
    await process_frame
    actor=host.get("model_root") as Node3D
    check(is_instance_valid(actor) and actor.get_instance_id()!=first_id and actor.get_parent()==preview and int(actor.get_meta("m04_lod"))==6,"shared LOD changes actor, not viewport")
    check(cues==["ship_heavy"] and voices(player,"ship_heavy")==1,"shared LOD preserves one motor")
    stop_button.pressed.emit()
    check(voices(player)==0,"shared native stop clears motor")
    move.pressed.emit()
    check(cues==["ship_heavy","ship_heavy"] and voices(player,"ship_heavy")==1,"new native action gets one fresh motor")
    # Role switch exercises CampUnifiedStudioAdapter._m04_leave(), not
    # direct detach_model() on a test-created panel.
    picker.select(other)
    picker.item_selected.emit(other)
    await process_frame
    check(not panel.is_visible_in_tree() and voices(player)==0,"leaving shared role retires motor")
    picker.select(frigate)
    picker.item_selected.emit(frigate)
    await process_frame
    await process_frame
    check(panel.is_visible_in_tree() and host.get("preview")==preview and voices(player)==0 and cues==["ship_heavy","ship_heavy"],"shared return never resurrects motor")
    move.pressed.emit()
    check(cues.count("ship_heavy")==3 and voices(player,"ship_heavy")==1,"fresh motor after role return")
    host.queue_free()
    await process_frame
    await process_frame
    check(not is_instance_valid(player),"shared host disposal releases audio owner")

func _run()->void:
    if DisplayServer.get_name()=="headless":
        push_error("A06/M04 preview audio requires display")
        quit(1)
        return
    root.size=Vector2i(1280,720)
    Mixer.ensure()
    check(Mixer.set_level("effects",100),"isolated audio profile")
    await _a06()
    await _m04()
    if "--require-composed" in OS.get_cmdline_user_args():
        await _m04_composed()
    await create_timer(.35,true,false,true).timeout
    check(Mixer.managed_voice_count()==0,"all reservations retired")
    print("A06/M04 preview audio: checks=%d failures=%d"%[checks,failures])
    quit(1 if failures else 0)
