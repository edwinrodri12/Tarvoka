extends SceneTree
# Movie Maker evidence for actual accepted public tactical wreck controllers.
# Neutral QA stage only: no alternate poses, audio mock, or battle state changes.
const Player=preload("res://scripts/audio/SfxPlayerV1.gd")
const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
const Models=preload("res://scripts/ui/UnitModels3D.gd")
const Corvette=preload("res://scripts/ui/M03CorvetteV1.gd")
const Landing=preload("res://scripts/ui/M07LandingShipV1.gd")
const Bomber=preload("res://scripts/ui/A08BomberV1.gd")
const Terrain=preload("res://scripts/ui/BattleTerrain3D.gd")
const Motion=preload("res://scripts/ui/M03BattleMotionV1.gd")
const Patrol=preload("res://scripts/ui/PatrolBattleActionsV1.gd")
const M02Art=preload("res://scripts/ui/M02MissileBoatV1.gd")
const M02Actions=preload("res://scripts/ui/M02BattleActionsV1.gd")
var played: Array[String]=[]
var events: Array[Dictionary]=[]
var frame:=0
var host: Node3D
var model: Node3D
var owner: Control
var audio: Node
var contact_ok:=true

func _initialize() -> void:
    call_deferred("_run")

func _arg(key: String) -> String:
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with(key+"="):
            return arg.trim_prefix(key+"=")
    return ""

func _frames(count: int) -> void:
    for i in range(count):
        await process_frame
        frame+=1

func _fail(message: String) -> void:
    push_error("SFX wreck capture: "+message)
    quit(1)

func _stage(naval: bool) -> void:
    host=Node3D.new()
    host.set_meta("visual_only",true)
    host.set_meta("viewer",0)
    host.set_meta("public_cells",{Vector2i(2,2):{"kind":"water","seen":true,"visible":true}})
    root.add_child(host)
    var center:=Vector3(4.8,0,4.8) if naval else Vector3.ZERO
    var world:=WorldEnvironment.new()
    var env:=Environment.new()
    env.background_mode=Environment.BG_COLOR
    env.background_color=Color("#273c4d")
    env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color=Color("#cfdfeb")
    env.ambient_light_energy=0.82
    world.environment=env
    host.add_child(world)
    var surface:=MeshInstance3D.new()
    var plane:=PlaneMesh.new()
    plane.size=Vector2(30,30)
    surface.mesh=plane
    var mat:=StandardMaterial3D.new()
    mat.albedo_color=Color("#294c60") if naval else Color("#55664e")
    mat.roughness=0.86
    surface.material_override=mat
    surface.position=center+Vector3(0,-0.05 if naval else 0.22,0)
    host.add_child(surface)
    var camera:=Camera3D.new()
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.size=7.4 if naval else 6.5
    host.add_child(camera)
    camera.position=center+Vector3(7,5,-8)
    camera.look_at(center+Vector3(0,0.6 if naval else 1.3,0))
    camera.current=true
    var key:=DirectionalLight3D.new()
    key.rotation_degrees=Vector3(-45,-40,0)
    key.light_energy=1.6
    host.add_child(key)
    var fill:=DirectionalLight3D.new()
    fill.rotation_degrees=Vector3(-20,135,0)
    fill.light_energy=0.7
    host.add_child(fill)

func _prepare(role: String) -> bool:
    match role:
        "patrol": model=Models.build("patrol",1,true,6)
        "missile_boat": model=M02Art.build(1,6)
        "corvette": model=Corvette.build(1,6)
        "landing_ship": model=Landing.build(1,6)
        "fighter": model=Models.build("fighter",1,true,6)
        "bomber": model=Bomber.build(1,6)
    if not is_instance_valid(model):
        return false
    model.name="Unidad3D_QA"
    model.set_meta("cell",Vector2i(2,2))
    model.set_meta("faction",1)
    model.set_meta("selected",false)
    var naval: bool=role in ["patrol","corvette","landing_ship","missile_boat"]
    model.set_meta("visual_layer","surface" if naval else "air")
    model.position=Vector3(4.8,0,4.8) if naval else Vector3(0,2.8,0)
    if role=="corvette":
        model.set_meta("tarvoka_m03_game_role",role)
    elif role=="landing_ship":
        model.set_meta("tarvoka_m07_game_role",role)
    host.add_child(model)
    return true

func _defeat(role: String) -> bool:
    var state: Dictionary={"units":[{"id":"QA","role":role,"hp":0,"pos":Vector2i(2,2),"faction":1}]}
    if role=="corvette":
        var driver:=Motion.new()
        driver.cell_span=2.4
        host.add_child(driver)
        var record:=driver.take_defeated("QA",state)
        if record.is_empty() or not driver.adopt_wreck(record):
            return false
        driver.bind_confirmed_wreck_sfx(model,audio,owner)
    elif role=="landing_ship":
        var driver:=Terrain.LandingActions.new()
        driver.cell_span=2.4
        host.add_child(driver)
        var record:=driver.take_defeated("QA",state)
        if record.is_empty() or not driver.adopt_wreck(record):
            return false
        driver.bind_confirmed_wreck_sfx(model,audio,owner)
    elif role=="missile_boat":
        host.remove_child(model)
        var driver:=M02Actions.new()
        host.add_child(driver)
        if not driver.play_wreck({"actor":model,"unit_id":"QA","cell":Vector2i(2,2),"faction":1,"viewer":0}):
            return false
        driver.bind_confirmed_wreck_sfx(model,audio,owner)
    elif role=="patrol":
        host.remove_child(model)
        var driver:=Patrol.new()
        host.add_child(driver)
        if not driver.play_wreck(model):
            return false
        driver.bind_confirmed_wreck_sfx(model,audio,owner)
    elif role=="fighter":
        var origin: Vector3=model.position
        host.remove_child(model)
        var driver:=Terrain.FighterWrecks.new()
        host.add_child(driver)
        if not driver.adopt(model,origin,0.23,0.25):
            return false
        driver.bind_confirmed_wreck_sfx(model,audio,owner)
    elif role=="bomber":
        var origin: Vector3=model.position
        host.remove_child(model)
        var driver:=Terrain.BomberWrecks.new()
        host.add_child(driver)
        if not driver.adopt({"model":model,"origin":origin,"elapsed":0.0},0.23):
            return false
        driver.bind_confirmed_wreck_sfx(model,audio,owner)
    else:
        return false
    return true

func _run() -> void:
    if DisplayServer.get_name()=="headless":
        _fail("real display required")
        return
    var role: String=_arg("role")
    var action: String=_arg("action")
    if action!="tactical_wreck" or role not in ["patrol","corvette","landing_ship","fighter","bomber","missile_boat"]:
        _fail("unsupported role/action")
        return
    root.size=Vector2i(960,540)
    _stage(role in ["patrol","corvette","landing_ship","missile_boat"])
    if not _prepare(role):
        _fail("actual model unavailable")
        return
    owner=Control.new()
    root.add_child(owner)
    audio=Player.new()
    root.add_child(audio)
    audio.set("prewarm_enabled",false)
    Mixer.ensure()
    AudioServer.set_bus_mute(AudioServer.get_bus_index(Mixer.SFX),false)
    AudioServer.set_bus_volume_db(AudioServer.get_bus_index(Mixer.SFX),-2.0)
    audio.connect("cue_started",func(cue: String):
        played.append(cue)
        events.append({"cue":cue,"frame":frame})
        if cue=="airframe_crash":
            contact_ok=is_instance_valid(model) and is_equal_approx(model.position.y,0.23)
    )
    var layer:=CanvasLayer.new()
    layer.layer=100
    root.add_child(layer)
    var label:=Label.new()
    label.position=Vector2(18,12)
    label.text="TARVOKA / QA TACTICO / "+role+" / destruccion"
    label.add_theme_font_size_override("font_size",18)
    layer.add_child(label)
    await _frames(24)
    if not played.is_empty() or not _defeat(role):
        _fail("pre-defeat audio or rejected public wreck")
        return
    await _frames(120)
    var expected: Array[String]=["sinking_hull"]
    if role in ["patrol","missile_boat"]:
        expected=["fire_loop","sinking_hull"]
    elif role in ["fighter","bomber"]:
        expected=["fire_loop","airframe_crash"]
    if played!=expected or not contact_ok:
        _fail("unexpected native events "+str(played)+" expected "+str(expected))
        return
    for voice in audio.get("_voices"):
        if voice.get_meta("cue","")=="fire_loop" and voice.playing:
            _fail("fire survives wreck lifetime")
            return
    print("SFX_CAPTURE_EVENTS "+JSON.stringify(events))
    await _frames(12)
    print("PASS native SFX capture: "+role+" "+action+" "+str(played))
    quit(0)
