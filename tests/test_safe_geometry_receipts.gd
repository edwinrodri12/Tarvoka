extends SceneTree
const Layout=preload("res://scripts/ui/MenuSafeLayout.gd")
const Mapper=preload("res://scripts/ui/MobileSafeRect.gd")
var checks:=0
var failures:=0

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool,label: String) -> void:
    checks+=1
    if not ok:
        failures+=1
        push_error("Safe geometry: "+label)

func _run() -> void:
    var canvas:=Rect2(0,0,1520,720)
    var raw: String="1,0,0,2280,1080,0,0,2280,1014"
    var measured: Dictionary=Mapper.decode_canvas_snapshot(raw,canvas)
    check(not measured.is_empty() and measured["logical_safe"].is_equal_approx(Rect2(0,0,1520,1006.0/1.5)),"valid native measurement")
    check(not Mapper.decode_canvas_snapshot("1,-120,-40,2160,1040,-120,-40,2160,974",canvas).is_empty(),"negative screen origin")
    for invalid in ["",raw.replace("2280","0002280"),raw.replace("1080","+1080"),raw.replace("0,0,2280","-0,0,2280"),raw.replace("2280","9223372036854775808"),raw.replace("2280","-9223372036854775808"),raw.replace("2280","100001"),raw.replace("2280","2.28e3"),raw+",0",raw.replace("1014"," 1014"),raw.replace("1014","1".repeat(200))]:
        check(Mapper.decode_canvas_snapshot(invalid,canvas).is_empty(),"reject malformed native measurement")
    check(Mapper.decode_canvas_snapshot(raw,Rect2(0,0,1280,720)).is_empty(),"reject incompatible canvas")
    check(not Mapper.project(Rect2(0,0,2280,1080),Rect2(0,0,2280,1014),canvas).is_equal_approx(Rect2()),"ordinary projection preserved")
    root.size=Vector2i(1520,720)
    var screen:=Control.new()
    root.add_child(screen)
    screen.size=Vector2(800,600)
    var outer:=Control.new()
    screen.add_child(outer)
    outer.position=Vector2(100,100)
    outer.size=Vector2(400,300)
    outer.clip_contents=true
    var inner:=Control.new()
    outer.add_child(inner)
    inner.position=Vector2(50,20)
    inner.size=Vector2(220,140)
    inner.clip_contents=true
    var button:=Button.new()
    inner.add_child(button)
    button.position=Vector2(100,80)
    button.size=Vector2(180,80)
    await process_frame
    var g: Dictionary=Layout.target_geometry(button,screen)
    check(g.get("rect")==[250.0,200.0,180.0,80.0],"unclipped allocation")
    check(g.get("clip")==[150.0,120.0,220.0,140.0] and not g.get("scroll",true),"non-scroll nested clip")
    inner.clip_contents=false
    check(Layout.target_geometry(button,screen).get("clip")==[100.0,100.0,400.0,300.0],"outer clip remains")
    outer.clip_contents=false
    check(Layout.target_geometry(button,screen).get("clip")==[0.0,0.0,800.0,600.0],"root clip remains")
    button.disabled=true
    check(Layout.target_geometry(button,screen).get("disabled")==true,"disabled target")
    button.disabled=false
    button.mouse_filter=Control.MOUSE_FILTER_IGNORE
    check(Layout.target_geometry(button,screen).get("disabled")==true,"touch ignored target")
    button.mouse_filter=Control.MOUSE_FILTER_STOP
    button.hide()
    check(Layout.target_geometry(button,screen).is_empty(),"hidden target")
    button.show()
    inner.rotation=0.2
    check(Layout.target_geometry(button,screen).is_empty(),"rotated target")
    inner.rotation=0.0
    inner.scale=Vector2(-1,1)
    check(Layout.target_geometry(button,screen).is_empty(),"reflected target")
    inner.scale=Vector2.ONE
    check(Layout.target_geometry(button,null).is_empty(),"missing owner")
    var foreign:=Control.new()
    root.add_child(foreign)
    foreign.size=Vector2(800,600)
    check(Layout.target_geometry(button,foreign).is_empty(),"foreign owner")
    inner.position=Vector2(1000,1000)
    outer.clip_contents=true
    inner.clip_contents=true
    check(Layout.target_geometry(button,screen).is_empty(),"disjoint ancestor clipping")
    screen.free()
    foreign.free()
    print("SAFE_GEOMETRY_CONTRACT checks=",checks," failures=",failures)
    quit(0 if failures==0 else 1)
