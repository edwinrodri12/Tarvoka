extends SceneTree
# Evidence runner, not a mock: source Studio scene and native naval panels.
# Movie Maker records both actual engine frames and actual engine mixer.
const Corvette=preload("res://scripts/ui/M03CorvetteV1.gd")
const Landing=preload("res://scripts/ui/M07LandingShipV1.gd")
const CorvetteControls=preload("res://scripts/ui/M03StudioControlsV1.gd")
const LandingControls=preload("res://scripts/ui/M07StudioControlsV1.gd")
const Frame=preload("res://scripts/ui/M03StudioFrameV1.gd")
const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
var played: Array[String]=[]
var event_frames: Array[Dictionary]=[]
var _capture_frame:=0
var studio: Control
var panel: Control
var caption: Label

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
        _capture_frame+=1

func _listen(player: Node) -> bool:
    if not is_instance_valid(player) or not player.has_signal("cue_started"):
        return false
    player.connect("cue_started",func(cue: String):
        played.append(cue)
        event_frames.append({"cue":cue,"frame":_capture_frame}))
    return true

func _label(content: String) -> void:
    var layer:=CanvasLayer.new()
    layer.layer=100
    root.add_child(layer)
    caption=Label.new()
    caption.position=Vector2(18,12)
    caption.text=content
    caption.add_theme_font_size_override("font_size",18)
    caption.add_theme_color_override("font_color",Color("#ffe4ad"))
    caption.add_theme_color_override("font_shadow_color",Color("#101922"))
    caption.add_theme_constant_override("shadow_offset_x",2)
    caption.add_theme_constant_override("shadow_offset_y",2)
    layer.add_child(caption)

func _fail(message: String) -> void:
    push_error("SFX capture: "+message)
    quit(1)

func _naval(role: String) -> bool:
    var host:=Node3D.new()
    root.add_child(host)
    var model: Node3D=Corvette.build(0,13,true) if role=="corvette" else Landing.build(0,13)
    if not is_instance_valid(model):
        return false
    host.add_child(model)
    var world:=WorldEnvironment.new()
    var env:=Environment.new()
    env.background_mode=Environment.BG_COLOR
    env.background_color=Color("#152938")
    env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color=Color("#bcd4de")
    env.ambient_light_energy=0.82
    world.environment=env
    host.add_child(world)
    var camera:=Camera3D.new()
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.size=6.5
    host.add_child(camera)
    camera.position=Vector3(7,6,-7)
    camera.look_at(Vector3(0,0.4,0))
    camera.current=true
    var key:=DirectionalLight3D.new()
    key.rotation_degrees=Vector3(-45,-40,0)
    key.light_energy=1.6
    host.add_child(key)
    var fill:=DirectionalLight3D.new()
    fill.rotation_degrees=Vector3(-20,135,0)
    fill.light_energy=0.75
    host.add_child(fill)
    panel=CorvetteControls.new() if role=="corvette" else LandingControls.new()
    root.add_child(panel)
    panel.hide()
    if not panel.call("attach_model",model):
        return false
    return _listen(panel.get("_sfx") as Node)

func _run() -> void:
    if DisplayServer.get_name()=="headless":
        _fail("capture requires a real display driver; use xvfb, never --headless")
        return
    var role: String=_arg("role")
    var action: String=_arg("action")
    root.size=Vector2i(960,540)
    Mixer.ensure()
    # Isolated QA profile, don't overwrite local player config.
    AudioServer.set_bus_mute(AudioServer.get_bus_index(Mixer.SFX),false)
    AudioServer.set_bus_volume_db(AudioServer.get_bus_index(Mixer.SFX),-2.0)
    var naval: bool=role in ["corvette","landing_ship"]
    if naval:
        if not _naval(role):
            _fail("native naval panel not attached")
            return
    else:
        var scene:=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
        if scene==null:
            _fail("source Studio scene unavailable")
            return
        studio=scene.instantiate() as Control
        root.add_child(studio)
        await _frames(3)
        studio.call("_display_role",role)
        if str(studio.get("_role"))!=role or not is_instance_valid(studio.get("model_root")):
            _fail("actual Studio role unavailable: "+role)
            return
        if role=="missile_boat" and action=="m02_impact":
            studio.call("_set_damage",3)
        if not _listen(studio.get("_studio_sfx_player") as Node):
            _fail("Studio sound player not attached")
            return
        var found: bool=false
        for spec in studio.call("_studio_animation_specs",role):
            if str(spec.get("action",""))==action:
                found=true
                break
        if not found:
            _fail("action missing from native catalog: "+action)
            return
    _label("TARVOKA · QA NATIVO / "+role+" / "+action)
    await _frames(24)
    if naval:
        if action in ["bullet","explosive"]:
            panel.call("play_impact",action)
        else:
            panel.call("play_action",action)
    else:
        studio.call("_studio_run_animation",action)
    await _frames(180 if action=="heli_destroy_slow" else 120)
    # APC's preserved existing native player does not belong to the bank.
    # Its audio is independently verified from the actual AVI audio track.
    if role!="apc" and played.is_empty():
        _fail("no actual playback signal for "+role+" / "+action)
        return
    if role=="mlrs" and action=="attack" and played.count("rocket_pulse")!=12:
        _fail("expected 12 actual G11 sound reports; got "+str(played))
        return
    if role=="attack_heli" and action=="hit_bullet" and played.count("impact_airframe")!=3:
        _fail("expected three ricochet reports")
        return
    if role=="uav_recon" and action=="damage_4" and played.count("airframe_crash")!=1:
        _fail("expected one A01 ground impact")
        return
    if role=="logistics_mobile" and action=="g16_v4_wreck" and played!=["impact_metal","debris","explosion_heavy","fire_loop"]:
        _fail("G16 D4 fire must follow the actual visible flame stage: "+str(played))
        return
    if role=="attack_heli" and action=="heli_destroy_slow" and played!=["explosion_heavy","explosion_light","fire_loop","debris"]:
        _fail("helicopter destruction pulse/fire sequence: "+str(played))
        return
    if role=="logistics_mobile" and action=="g16_v4_wreck" or role=="attack_heli" and action=="heli_destroy_slow":
        var player: Node=studio.get("_studio_sfx_player") as Node
        for voice in player.get("_voices"):
            if voice.get_meta("cue","")=="fire_loop" and voice.playing:
                _fail("fire loop survives completed preview")
                return
    if role=="missile_boat":
        var expected: Dictionary={"m02_move":["boat_light"],"m02_attack":["missile"],"m02_impact":["impact_metal","fire_loop"],"m02_sink":["fire_loop","sinking_hull"]}
        if not expected.has(action) or played!=expected[action]:
            _fail("M02 actual capture cue inventory: "+str(played))
            return
        for voice in studio.get("_studio_sfx_player").get("_voices"):
            if voice.get_meta("cue","") in ["fire_loop","boat_light"] and voice.playing:
                _fail("M02 loop survives completed preview")
                return
    print("SFX_CAPTURE_EVENTS "+JSON.stringify(event_frames))
    if naval:
        panel.call("stop")
    else:
        studio.call("_studio_quick_stop")
    await _frames(12)
    print("PASS native SFX capture: "+role+" "+action+" "+str(played))
    quit(0)
