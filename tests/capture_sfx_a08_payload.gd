extends SceneTree
# Movie Maker captures the actual live tactical view, committed order and
# board-owned mixer. The Studio bay preview is intentionally a different clip.
const Board=preload("res://scripts/ui/TouchBoard.gd")
const View=preload("res://scripts/ui/Battle3DMapView.gd")
const Orders=preload("res://scripts/ui/Battle3DOrders.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Session=preload("res://scripts/core/BattleSession.gd")
const AI=preload("res://scripts/core/BasicAI.gd")
const Terrain=preload("res://scripts/ui/BattleTerrain3D.gd")
const Payload=preload("res://scripts/ui/A08PayloadImpact3D.gd")
const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
var board: Control
var view: Control
var audio: Node
var frame:int=0
var played:Array[String]=[]
var events:Array[Dictionary]=[]
var pulse_ref:WeakRef
var flash_confirmed:bool=false

func _initialize() -> void:
    call_deferred("_run")

func _arg(key:String) -> String:
    for arg in OS.get_cmdline_user_args():
        if arg.begins_with(key+"="):
            return arg.trim_prefix(key+"=")
    return ""

func _frames(count:int) -> void:
    for i in range(count):
        await process_frame
        frame+=1

func _fail(message:String) -> void:
    push_error("A08 payload capture: "+message)
    quit(1)

func _started(cue:String) -> void:
    played.append(cue)
    events.append({"cue":cue,"frame":frame})
    if cue=="explosion_light" and pulse_ref!=null:
        var pulse:Variant=pulse_ref.get_ref()
        if is_instance_valid(pulse):
            var flash:=pulse.get_node_or_null("Destello") as Node3D
            flash_confirmed=flash!=null and flash.is_visible_in_tree()

func _camera() -> void:
    view.set("_look_at",(Terrain.world_at(Vector2i(2,3))+Terrain.world_at(Vector2i(3,3)))*0.5+Vector3.UP*1.0)
    view.set("_camera_size",7.0)
    view.call("_refresh_camera")

func _run() -> void:
    var action:String=_arg("action")
    if DisplayServer.get_name()=="headless" or _arg("role")!="bomber" or action not in ["player_payload","ai_payload"]:
        _fail("real display and valid capture action required")
        return
    var is_ai:bool=action=="ai_payload"
    var side:int=1 if is_ai else 0
    var naval:bool=is_ai
    var tiles:Array=[]
    for y in range(8):
        var row:Array=[]
        row.resize(10)
        row.fill("water" if naval else "plain")
        tiles.append(row)
    var initial:Dictionary=Session.start([
        Roles.make_unit("source",side,Vector2i(3,3),"bomber"),
        Roles.make_unit("target",1-side,Vector2i(2,3),"landing_ship" if naval else "tank"),
        Roles.make_unit("reserve",1-side,Vector2i(9,7),"landing_ship" if naval else "line")],tiles,side,false)
    var expected:Dictionary=Session.attack(initial,"source","target")
    if not expected.get("valid",false) or int(expected.get("counter_damage",0))!=0:
        _fail("fixture must be a legal single public primary strike")
        return
    for unit in expected["state"]["units"]:
        if unit.get("id")=="target" and int(unit.get("hp",0))<=0:
            _fail("capture must isolate surviving target payload")
            return
    root.size=Vector2i(960,540)
    Mixer.ensure()
    # Evidence-only mix: isolate the payload without modifying saved options.
    AudioServer.set_bus_mute(AudioServer.get_bus_index(Mixer.AMBIENCE),true)
    AudioServer.set_bus_mute(AudioServer.get_bus_index(Mixer.SFX),false)
    AudioServer.set_bus_volume_db(AudioServer.get_bus_index(Mixer.SFX),-2.0)
    board=Board.new()
    board.set("autosave_enabled",false)
    root.add_child(board)
    board.set_process(false)
    board.set("ai_enabled",is_ai)
    board.set("ai_detailed",true)
    board.set("require_order_confirmation",true)
    board.set("state",initial.duplicate(true))
    view=View.new()
    root.add_child(view)
    if not view.call("open_from_board",board):
        _fail("actual live tactical view unavailable")
        return
    audio=board.get("_sfx") as Node
    if not is_instance_valid(audio):
        _fail("actual board mixer unavailable")
        return
    audio.set("prewarm_enabled",false)
    audio.connect("cue_started",_started)
    _camera()
    var layer:=CanvasLayer.new()
    layer.layer=100
    root.add_child(layer)
    var label:=Label.new()
    label.position=Vector2(18,12)
    label.text="TARVOKA / A08 / "+("IA · impacto naval" if is_ai else "Jugador · impacto terrestre")
    label.add_theme_font_size_override("font_size",18)
    label.add_theme_color_override("font_color",Color("#ffe4ad"))
    layer.add_child(label)
    await _frames(24)
    if not played.is_empty():
        _fail("audio before actual order")
        return
    if is_ai:
        var ai_order:Dictionary=AI.step(initial)
        if ai_order.get("action")!="attack" or ai_order.get("attacker_id")!="source" or ai_order.get("defender_id")!="target" or not bool(board.call("_begin_ai_turn")) or not bool(board.call("_advance_ai_action")):
            _fail("actual AI commit rejected")
            return
        view.call("sync_live_battle",809)
    else:
        if not Orders.select(board,"source"):
            _fail("actual selection rejected")
            return
        var intent:Dictionary=Orders.legal_intent(board.get("state"),"source",Vector2i(2,3))
        if not bool(view.call("_preview_3d_intent",intent)):
            _fail("actual quote rejected")
            return
        view.call("_confirm_3d_order")
    if board.get("state")!=expected["state"]:
        _fail("actual authoritative state differs")
        return
    _camera()
    var scene:=view.get("_scene") as Node3D
    var pulse:=scene.get_node_or_null(Payload.CONTROLLER) as Node3D
    if not is_instance_valid(pulse):
        _fail("actual target pulse not created")
        return
    pulse_ref=weakref(pulse)
    var lease:Variant=pulse.get("_sfx_lease")
    if not lease.live():
        _fail("native pulse did not own the sound receipt")
        return
    board.call("_flush_sfx_receipts")
    if not played.is_empty():
        _fail("generic duplicate or premature payload")
        return
    await _frames(90)
    if played!=["explosion_light"] or not flash_confirmed or board.get("state")!=expected["state"]:
        _fail("unexpected events or missing real visible flash: "+str(played))
        return
    if is_instance_valid(pulse_ref.get_ref()):
        _fail("payload did not expire")
        return
    print("SFX_CAPTURE_EVENTS "+JSON.stringify(events))
    audio.disconnect("cue_started",_started)
    view.call("close_view",false)
    audio.call("stop_all")
    await _frames(18)
    print("PASS native SFX capture: bomber "+action+" "+str(played))
    quit(0)
