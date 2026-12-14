extends SceneTree
# Diagnostic of real M08 UI nodes via Godot's GUI event routing.
# This is the original panel and model, NOT the combined web host or a phone.
const Art=preload("res://scripts/ui/M08SurfaceDroneV1.gd")
const Controls=preload("res://scripts/ui/M08StudioControlsV1.gd")
var failures:int=0
var counts:Dictionary={}
var observations:Array=[]
var panel:Controls
var actor:Node3D
var ui:Control
var visual:Node3D

func _initialize()->void:
    call_deferred("run")

func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        printerr("FAIL M08 GUI: "+label)

func frames(n:int=3)->void:
    for i in range(n):
        await process_frame

func button(label:String)->Button:
    return panel.find_child(label,true,false) as Button

func state(label:String)->Dictionary:
    var s:Dictionary={
        "label":label,"actor":str(actor.get_instance_id()),
        "action":str(panel.get("_action")),"playing":bool(panel.get("_playing")),
        "phase":float(panel.get("_phase")),"wake":actor.get_node("Estela").visible,
        "rotor":actor.get_node("Buque/Propulsor_-1/Rotor").rotation.z,
        "sensor":actor.get_node("Buque/SensorGiratorio").rotation.y,
        "pressed":counts.duplicate(true),"panel_processing":panel.is_processing(),
        "stage":int(actor.get_meta("m08_damage",-1))}
    observations.append(s)
    print("M08_GUI_STATE "+JSON.stringify(s))
    return s

func press_mouse(target:Button)->void:
    var point:Vector2=target.get_global_rect().get_center()
    var move:=InputEventMouseMotion.new()
    move.position=point
    move.global_position=point
    Input.parse_input_event(move)
    Input.flush_buffered_events()
    await frames()
    for down in [true,false]:
        var e:=InputEventMouseButton.new()
        e.button_index=MOUSE_BUTTON_LEFT
        e.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
        e.pressed=down
        e.position=point
        e.global_position=point
        Input.parse_input_event(e)
        Input.flush_buffered_events()
        await frames()
    await create_timer(.15).timeout

func press_key(target:Button)->void:
    target.grab_focus()
    await frames()
    for down in [true,false]:
        var e:=InputEventKey.new()
        e.keycode=KEY_SPACE
        e.physical_keycode=KEY_SPACE
        e.pressed=down
        Input.parse_input_event(e)
        Input.flush_buffered_events()
        await frames()
    await create_timer(.15).timeout

func press_touch(target:Button)->void:
    # Injected ScreenTouch is not a physical touch device. Some native
    # backends do not synthesize mouse input from parse_input_event.
    var point:Vector2=target.get_global_rect().get_center()
    for down in [true,false]:
        var e:=InputEventScreenTouch.new()
        e.index=0
        e.position=point
        e.pressed=down
        Input.parse_input_event(e)
        Input.flush_buffered_events()
        await frames()
    await create_timer(.2).timeout

func finish()->void:
    var folder:String="res://build/qa/m08-native-input"
    DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
    var file:=FileAccess.open(folder+"/receipt.json",FileAccess.WRITE)
    if file!=null:
        file.store_string(JSON.stringify({"scope":"original panel + actual model in native diagnostic scene, no shared WebGL or hardware claim","failures":failures,"observations":observations,"emulate_mouse_from_touch":ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch",true)},"  "))
        file.close()
    else:
        failures+=1
    if is_instance_valid(ui):
        ui.free()
    if is_instance_valid(visual):
        visual.free()
    if failures==0:
        print("PASS M08 NATIVE GUI INPUT: routed mouse and keyboard, live animation, replacement actor")
    quit(0 if failures==0 else 1)

func run()->void:
    root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
    root.size=Vector2i(844,390)
    root.title="TARVOKA M08 native GUI input diagnostic"
    visual=Node3D.new()
    root.add_child(visual)
    actor=Art.build(-1,13)
    check(is_instance_valid(actor),"actual model built")
    if not is_instance_valid(actor):
        finish()
        return
    visual.add_child(actor)
    ui=Control.new()
    root.add_child(ui)
    ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    panel=Controls.new()
    ui.add_child(panel)
    panel.position=Vector2(500,12)
    panel.size=Vector2(320,350)
    check(panel.attach_model(actor,-1),"actual model attached")
    await frames(6)
    for label in ["Navegar","Detener","Explorar","Impacto","Hundimiento","Reparar"]:
        var b:=button(label)
        check(is_instance_valid(b) and b.is_visible_in_tree(),"visible control "+label)
        if is_instance_valid(b):
            counts[label]=0
            b.pressed.connect(func():counts[label]=int(counts.get(label,0))+1)
    if failures>0:
        finish()
        return
    var initial:Dictionary=state("idle")
    check(initial["action"]=="idle" and not initial["wake"],"initial idle")
    await press_mouse(button("Navegar"))
    var moving:Dictionary=state("mouse move")
    check(counts["Navegar"]==1 and moving["playing"] and moving["wake"] and moving["phase"]>0.0,"routed mouse starts live wake")
    await create_timer(.22).timeout
    var advanced:Dictionary=state("live phase")
    check(advanced["phase"]!=moving["phase"] and advanced["rotor"]!=moving["rotor"],"natural frame processing rotates propeller")
    await press_mouse(button("Detener"))
    var stopped:Dictionary=state("mouse stop")
    check(counts["Detener"]==1 and stopped["action"]=="idle" and not stopped["playing"] and not stopped["wake"] and is_zero_approx(stopped["rotor"]),"routed stop restores pose")
    await press_key(button("Explorar"))
    var scan:Dictionary=state("keyboard scan")
    check(counts["Explorar"]==1 and scan["playing"] and scan["action"]=="scan" and not is_zero_approx(scan["sensor"]),"keyboard starts actual scanner")
    await press_key(button("Detener"))
    check(counts["Detener"]==2 and not bool(panel.get("_playing")),"keyboard stop")
    var previous:Node3D=actor
    actor=Art.build(0,13)
    visual.add_child(actor)
    panel.detach_model()
    check(panel.attach_model(actor,0),"replacement attached")
    await frames()
    await press_mouse(button("Navegar"))
    var replacement:Dictionary=state("replacement move")
    check(counts["Navegar"]==2 and replacement["wake"] and not previous.get_node("Estela").visible,"replacement moves without leaking pose")
    await press_mouse(button("Detener"))
    var before_touch:int=counts["Navegar"]
    await press_touch(button("Navegar"))
    var touch:Dictionary=state("injected touch")
    touch["native_touch_signal_received"]=counts["Navegar"]>before_touch
    if counts["Navegar"]>before_touch:
        check(touch["playing"] and touch["wake"],"injected touch signal drives model")
    await press_mouse(button("Detener"))
    state("final")
    finish()
