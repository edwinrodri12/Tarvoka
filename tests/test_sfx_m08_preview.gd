extends SceneTree
# Actual M08 inspector controls, approved native geometry and SFX player.
# Requires a real display (Xvfb) and native Dummy mixer, not a physical speaker.
const Art=preload("res://scripts/ui/M08SurfaceDroneV1.gd")
const Controls=preload("res://scripts/ui/M08StudioControlsV1.gd")
const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
var checks:int=0
var failures:int=0
var requests:Array[String]=[]
var started:Array[String]=[]

func _initialize()->void:
    call_deferred("_run")

func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:
        failures+=1
        push_error("M08 preview SFX: "+label)

func playing(panel:Controls,cue:String="")->int:
    var count:int=0
    if is_instance_valid(panel._sfx):
        for voice in panel._sfx._voices:
            if voice.playing and (cue.is_empty() or voice.get_meta("cue","")==cue):
                count+=1
    return count

func _run()->void:
    if DisplayServer.get_name()=="headless":
        push_error("M08 preview SFX requires real display")
        quit(1)
        return
    Mixer.ensure()
    check(Mixer.set_level("effects",100),"isolated actual effects profile")
    var original:=Art.build(2,13)
    var replacement:=Art.build(7,6)
    root.add_child(original)
    root.add_child(replacement)
    var panel:=Controls.new()
    root.add_child(panel)
    panel.set_process(false)
    check(panel.attach_model(original,2),"actual model attached")
    panel._sfx.cue_requested.connect(func(cue:String):requests.append(cue))
    panel._sfx.cue_started.connect(func(cue:String):started.append(cue))
    for stage in [1,2,3,4,0]:
        panel.select_damage(stage)
        panel.advance_preview(.2)
    check(requests.is_empty() and started.is_empty() and playing(panel)==0,"static damage and repair silent")
    panel.play_action("move")
    check(started==["boat_light"] and playing(panel,"boat_light")==1 and original.get_node("Estela").visible,"native move starts one motor")
    panel.advance_preview(.4)
    check(panel.attach_model(replacement,7),"replace active model")
    check(started==["boat_light"] and playing(panel,"boat_light")==1 and replacement.get_node("Estela").visible,"same phase LOD/faction retains motor")
    check(not original.get_node("Estela").visible,"old visual cleared")
    panel.play_impact()
    check(started.size()==1 and not replacement.get_node("Buque/Impacto").visible,"impact command silent until visible")
    panel.advance_preview(.1)
    check(started==["boat_light","impact_water"] and replacement.get_node("Buque/Impacto").visible,"first impact frame owns one cue")
    panel.advance_preview(.4)
    check(started.size()==2 and not replacement.get_node("Buque/Impacto").visible,"impact naturally expires without replay")
    panel.stop()
    check(playing(panel)==0 and Mixer.managed_voice_count()==0 and not replacement.get_node("Estela").visible,"stop retires every owned voice")
    panel.play_action("scan")
    panel.advance_preview(.3)
    check(started.back()=="radar" and started.size()==3 and absf(replacement.get_node("Buque/SensorGiratorio").rotation.y)>0,"sensor action one radar")
    panel.play_action("sink")
    check(started.size()==3,"sink waits for first animation tick")
    panel.advance_preview(.4)
    check(started==["boat_light","impact_water","radar","fire_loop","sinking_hull"],"visible fire and one sinking marker")
    check(playing(panel,"fire_loop")==1,"actual fire loop while hull descends")
    panel.play_action("move")
    panel.play_impact()
    check(started.size()==5,"D4 rejected movement and hit silent")
    panel.advance_preview(4.0)
    check(playing(panel,"fire_loop")==0 and started.size()==5 and not replacement.get_node("Buque").visible,"natural end stops fire, no duplicate sinking")
    panel.select_damage(0)
    check(playing(panel)==0,"repair retires sinking tail")
    panel.play_action("move")
    check(playing(panel,"boat_light")==1,"fresh motor before mute")
    check(Mixer.set_level("effects",0),"mute actual bus")
    panel._sfx._advance_voice_lifetimes(0.0)
    check(playing(panel)==0,"mute kills owned motor")
    check(Mixer.set_level("effects",100),"restore actual bus")
    var before:int=started.size()
    panel.advance_preview(.2)
    check(started.size()==before and playing(panel)==0,"unmute never replays stale action")
    panel.stop()
    panel.play_impact()
    check(Mixer.set_level("effects",0) and Mixer.set_level("effects",100),"invalidate pending impact scope")
    panel.advance_preview(.2)
    check(started.size()==before and playing(panel)==0,"mute/unmute before impact marker never resurrects it")
    panel.play_action("sink")
    check(Mixer.set_level("effects",0) and Mixer.set_level("effects",100),"invalidate pending sink scope")
    panel.advance_preview(.4)
    check(started.size()==before and playing(panel)==0,"mute/unmute before sink marker never resurrects it")
    panel.select_damage(0)
    panel.play_action("move")
    check(playing(panel)==1,"fresh action after unmute")
    panel.detach_model()
    check(playing(panel)==0 and Mixer.managed_voice_count()==0,"detach stops motor")
    check(panel.attach_model(original,2),"reattach")
    # Model and panel visibility are independent of native animation time.
    # Disable automatic processing above: signals must retire audio immediately.
    panel.play_action("move")
    check(playing(panel,"boat_light")==1,"motor before actor hide")
    var hidden_before:int=started.size()
    original.hide()
    check(playing(panel)==0 and Mixer.managed_voice_count()==0,"hidden actor immediately retires motor")
    panel.play_action("scan")
    panel.play_impact()
    panel.advance_preview(.2)
    check(started.size()==hidden_before and playing(panel)==0,"hidden actor cannot start scanner or impact")
    original.show()
    panel.advance_preview(.2)
    check(started.size()==hidden_before and playing(panel)==0,"show does not replay hidden action")
    panel.play_action("move")
    check(playing(panel)==1,"fresh visible actor motor")
    panel.hide()
    check(playing(panel)==0 and Mixer.managed_voice_count()==0,"hidden inspector retires motor immediately")
    var hidden_sink_before:int=started.size()
    panel.play_action("sink")
    panel.advance_preview(.4)
    check(started.size()==hidden_sink_before and playing(panel)==0,"hidden inspector cannot start sink or fire")
    panel.show()
    panel.advance_preview(.4)
    check(started.size()==hidden_sink_before and playing(panel)==0,"show cannot resurrect sinking markers")
    panel.select_damage(0)
    panel.play_action("move")
    check(playing(panel)==1,"fresh motor after repair")
    check(panel.attach_model(replacement,7),"visible replacement inherits phase")
    check(playing(panel)==1,"visible replacement preserves owned motor")
    original.hide()
    check(playing(panel)==1,"old model visibility cannot retire new model audio")
    original.show()
    root.remove_child(replacement)
    check(playing(panel)==0 and Mixer.managed_voice_count()==0,"actor removal retires audio without ticking")
    var detached_before:int=started.size()
    panel.play_action("move")
    panel.play_impact()
    panel.advance_preview(.2)
    check(started.size()==detached_before and playing(panel)==0,"detached actor cannot emit audio")
    root.add_child(replacement)
    panel.advance_preview(.2)
    check(started.size()==detached_before and playing(panel)==0,"reattachment does not resurrect audio")
    panel.play_action("move")
    check(playing(panel)==1,"reattached actor accepts fresh action")
    replacement.queue_free()
    panel.advance_preview(.01)
    check(playing(panel)==0,"queued actor retires before destruction")
    await process_frame
    await process_frame
    check(not is_instance_valid(replacement),"queued model was freed")
    check(panel.attach_model(original,2),"rebind after freed actor")
    _check_unavailable_preview(panel)
    panel.select_damage(0)
    panel.play_action("move")
    check(playing(panel)==1,"active audio before deleting panel")
    # Same actor reattach must not accumulate signal connections.
    check(panel.attach_model(original,2) and panel.attach_model(original,2),"idempotent attach")
    check(original.visibility_changed.is_connected(panel._audio_visibility_changed) and original.tree_exiting.is_connected(panel._audio_model_exiting),"live actor owns exactly one signal subscription per event")
    var player:WeakRef=weakref(panel._sfx)
    panel.queue_free()
    await process_frame
    await process_frame
    await create_timer(.35,true,false,true).timeout
    check(player.get_ref()==null and Mixer.managed_voice_count()==0,"exit retires mixer and gain reservations")
    original.queue_free()
    if is_instance_valid(replacement):
        replacement.queue_free()
    await process_frame
    await process_frame
    print("M08 preview SFX: checks=%d failures=%d"%[checks,failures])
    quit(1 if failures else 0)

# Additional independent assertions preserve the original 53-check receipt.
func _check_unavailable_preview(panel:Controls)->void:
    var result:Array[bool]=[]
    panel.select_damage(0)
    for mode in ["disabled","suspended","inactive"]:
        var count:int=started.size()
        match mode:
            "disabled": panel._sfx.enabled=false
            "suspended": panel._sfx.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
            "inactive": panel._sfx.set_weather("clear",false,"")
        panel.play_impact()
        result.append(panel._impact_scope.is_empty() and started.size()==count)
        match mode:
            "disabled": panel._sfx.enabled=true
            "suspended": panel._sfx.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
            "inactive": panel._sfx.set_weather("clear",true,"")
        panel.advance_preview(.1)
        result.append(panel._model.get_node("Buque/Impacto").visible and playing(panel)==0 and started.size()==count)
        panel.stop()
        panel.play_impact()
        panel.advance_preview(.1)
        result.append(started.size()==count+1 and started.back()=="impact_water")
        panel.stop()
    if result.size()!=9 or not result.all(func(ok:bool):return ok):
        failures+=1
        push_error("M08 unavailable preview: "+str(result))
    else:
        print("M08 unavailable preview: 9 checks, zero failures")
