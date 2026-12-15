extends SceneTree
const Art=preload("res://scripts/ui/M08SurfaceDroneV1.gd")
const DroneControls=preload("res://scripts/ui/M08StudioControlsV1.gd")
const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
var failures:int=0
var received:Array[Vector2i]=[]

func check(ok:bool,message:String)->void:
    if not ok:
        failures+=1
        printerr("FAIL M08 controls: "+message)

func _initialize()->void:
    call_deferred("run")

func run()->void:
    var original:Node3D=Art.build(2,13)
    var replacement:Node3D=Art.build(7,6)
    root.add_child(original)
    root.add_child(replacement)
    var panel:DroneControls=DroneControls.new()
    check(panel.attach_model(original,2),"attach before ready")
    root.add_child(panel)
    panel.set_process(false)
    check(panel.faction_picker.item_count==9 and panel.lod_picker.item_count==3 and panel.damage_picker.item_count==5,"selector inventory")
    check(panel.faction_picker.selected==3 and panel.lod_picker.selected==2,"initial selector sync")
    for child in panel.find_children("*","BaseButton",true,false):
        check((child as BaseButton).custom_minimum_size.y>=44,"mobile tap target")
    panel.rebuild_requested.connect(func(faction:int,lod:int):received.append(Vector2i(faction,lod)))
    panel.faction_picker.select(8)
    panel.lod_picker.select(0)
    panel.lod_picker.item_selected.emit(0)
    check(received==[Vector2i(7,6)],"actual rebuild signal")
    var invalid:=Node3D.new()
    invalid.set_meta("m08_art_revision","1.1")
    invalid.set_meta("m08_lod",13)
    check(not panel.attach_model(invalid,0) and not panel.attach_model(replacement,8),"reject invalid model/faction")
    invalid.free()
    panel.select_damage(3)
    panel.play_action("move")
    panel.advance_preview(.3)
    panel.play_impact()
    panel.advance_preview(.2)
    check(original.get_node("Estela").visible and original.get_node("Buque/Impacto").visible,"active wake and impact")
    check(panel.attach_model(replacement,7),"replace during active preview")
    check(not original.get_node("Estela").visible and not original.get_node("Buque/Impacto").visible,"outgoing effects cleared")
    check(replacement.get_node("Estela").visible and replacement.get_node("Buque/Impacto").visible and int(replacement.get_meta("m08_damage"))==3,"incoming damage and phase preserved")
    check(panel.faction_picker.selected==8 and panel.lod_picker.selected==0 and panel.damage_picker.selected==3,"replacement selector sync")
    panel.stop()
    check(not replacement.get_node("Estela").visible and not replacement.get_node("Buque/Impacto").visible,"stop clears transient FX")
    panel.play_action("scan")
    panel.advance_preview(.5)
    check(not is_zero_approx((replacement.get_node("Buque/SensorGiratorio") as Node3D).rotation.y),"sensor preview")
    panel.play_action("sink")
    panel.advance_preview(5.0)
    var hull:=replacement.get_node("Buque") as Node3D
    check(hull.visible and hull.position.y<0 and hull.position.y>-1.0,"long frame retains intermediate sinking")
    var before:Transform3D=hull.transform
    panel.play_action("move")
    panel.play_impact()
    panel.advance_preview(NAN)
    panel.advance_preview(-1.0)
    check(hull.transform==before and not replacement.get_node("Buque/Impacto").visible,"reject invalid delta and actions during sink")
    check(panel.attach_model(original,2),"replace during sink")
    var old_hull:=original.get_node("Buque") as Node3D
    check(old_hull.transform.is_equal_approx(before) and old_hull.visible,"sink phase inherited")
    panel.advance_preview(5.0)
    check(not old_hull.visible,"sink completes")
    panel.select_damage(0)
    check(old_hull.visible and old_hull.transform.is_equal_approx(Transform3D.IDENTITY),"repair restores original pose")
    panel.play_impact()
    panel.advance_preview(4.0)
    check(original.get_node("Buque/Impacto").visible,"long frame retains impact")
    panel.advance_preview(4.0)
    check(not original.get_node("Buque/Impacto").visible,"impact expires")
    panel.play_action("move")
    panel.advance_preview(.2)
    panel.detach_model()
    check(not original.get_node("Estela").visible and panel.damage_picker.selected==0,"detach releases effects and resets controls")
    check(panel.attach_model(replacement,7),"reattach after detach")
    panel.play_action("move")
    panel.advance_preview(.2)
    # Keep the synchronous destruction assertion: changing to a pre-stop
    # would hide a real owner exit failure. Only settle the actual mixer
    # after the node is destroyed, as in test_sfx_m08_preview.
    var retiring_player:WeakRef=weakref(panel._sfx)
    panel.free()
    check(not replacement.get_node("Estela").visible,"panel exit clears preview")
    check(retiring_player.get_ref()==null,"panel exit frees owned audio player")
    original.free()
    replacement.free()
    await process_frame
    await process_frame
    await create_timer(.35,true,false,true).timeout
    check(Mixer.managed_voice_count()==0,"panel destruction releases all gain reservations")
    if failures==0:
        print("PASS M08 studio controls: selectors, touch targets, replacement, sink, impact, detach")
    quit(0 if failures==0 else 1)
