extends SceneTree
# Exercise the actual committed player/AI order and actual public target pulse.
const Board=preload("res://scripts/ui/TouchBoard.gd")
const View=preload("res://scripts/ui/Battle3DMapView.gd")
const Orders=preload("res://scripts/ui/Battle3DOrders.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Session=preload("res://scripts/core/BattleSession.gd")
const AI=preload("res://scripts/core/BasicAI.gd")
const Payload=preload("res://scripts/ui/A08PayloadImpact3D.gd")
const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
var failures:int=0
var requested:Array[String]=[]
var started:Array[String]=[]
var active_pulse:WeakRef
var actual_flash:bool=false

func _initialize() -> void:
    call_deferred("_run")

func check(ok:bool,label:String) -> void:
    if not ok:
        failures+=1
        push_error("A08 SFX: "+label)

func _requested(cue:String) -> void:
    requested.append(cue)

func _started(cue:String) -> void:
    started.append(cue)
    if cue=="explosion_light" and active_pulse!=null:
        var pulse:Variant=active_pulse.get_ref()
        if is_instance_valid(pulse):
            var flash:Node3D=pulse.get_node_or_null("Destello") as Node3D
            actual_flash=flash!=null and flash.is_visible_in_tree()

func fixture(side:int,naval:bool,lethal:bool) -> Dictionary:
    var tiles:Array=[]
    for y in range(8):
        var row:Array=[]
        row.resize(10)
        row.fill("water" if naval else "plain")
        tiles.append(row)
    var target:Dictionary=Roles.make_unit("target",1-side,Vector2i(2,3),"landing_ship" if naval else "tank")
    if lethal:
        target["hp"]=1
    return Session.start([
        Roles.make_unit("source",side,Vector2i(3,3),"bomber"),
        target,
        Roles.make_unit("reserve",1-side,Vector2i(9,7),"landing_ship" if naval else "line")],tiles,side,false)

func _run() -> void:
    if DisplayServer.get_name()=="headless":
        push_error("A08 SFX needs native display and Dummy audio")
        quit(1)
        return
    root.size=Vector2i(1152,648)
    check(Mixer.set_level("effects",80),"effects enabled")
    check(Mixer.set_level("ambience",65),"ambience enabled")
    for is_ai in [false,true]:
        for naval in [false,true]:
            for lethal in [false,true]:
                await exercise(is_ai,naval,lethal,"normal")
    for mode in ["hidden_origin","hidden_target","expired","mute","late_frame"]:
        await exercise(true,false,false,mode)
    print("A08 SFX payload: failures=%d"%failures)
    quit(0 if failures==0 else 1)

func exercise(is_ai:bool,naval:bool,lethal:bool,mode:String) -> void:
    var side:int=1 if is_ai else 0
    var label:String=str([is_ai,naval,lethal,mode])
    var initial:Dictionary=fixture(side,naval,lethal)
    var expected:Dictionary=Session.attack(initial,"source","target")
    check(expected.get("valid",false),"legal engine attack "+label)
    if not expected.get("valid",false):
        return
    var board:=Board.new()
    board.autosave_enabled=false
    root.add_child(board)
    board.set_process(false)
    board.ai_enabled=is_ai
    board.ai_detailed=true
    board.require_order_confirmation=true
    board.state=initial.duplicate(true)
    var view:=View.new()
    root.add_child(view)
    if not view.open_from_board(board):
        check(false,"actual live view "+label)
        view.free()
        board.free()
        return
    var audio:Node=board.get("_sfx") as Node
    if not is_instance_valid(audio):
        check(false,"actual board mixer "+label)
        view.close_view(false)
        view.free()
        board.free()
        return
    audio.set_process(false)
    audio.prewarm_enabled=false
    requested.clear()
    started.clear()
    actual_flash=false
    active_pulse=null
    audio.cue_requested.connect(_requested)
    audio.cue_started.connect(_started)
    if is_ai:
        var ai_order:Dictionary=AI.step(initial)
        check(ai_order.get("action")=="attack" and ai_order.get("attacker_id")=="source" and ai_order.get("defender_id")=="target","actual AI strike "+label)
        check(bool(board.call("_begin_ai_turn")) and bool(board.call("_advance_ai_action")),"actual AI commit "+label)
        view.sync_live_battle(809)
    else:
        check(Orders.select(board,"source"),"actual player selection "+label)
        var intent:Dictionary=Orders.legal_intent(board.state,"source",Vector2i(2,3))
        check(bool(view.call("_preview_3d_intent",intent)),"actual preview "+label)
        check(requested.is_empty(),"preview silent "+label)
        view.call("_confirm_3d_order")
    check(board.state==expected["state"],"authoritative result "+label)
    var scene:=view.get("_scene") as Node3D
    var pulse:=scene.get_node_or_null(Payload.CONTROLLER) as Node3D
    check(is_instance_valid(pulse),"actual accepted pulse "+label)
    if is_instance_valid(pulse):
        pulse.set_process(false)
        active_pulse=weakref(pulse)
        var lease:Variant=pulse.get("_sfx_lease")
        check(lease.live(),"actual native ownership "+label)
        board._flush_sfx_receipts()
        check(not requested.has("bomb_release") and not requested.has("explosion_light"),"no premature generic payload "+label)
        var delay:float=float(pulse.get("_delay"))
        pulse.call("advance",delay*0.5,true)
        check(not pulse.visible and not requested.has("explosion_light"),"silent before visible flash "+label)
        var cells:Dictionary=scene.get_meta("public_cells",{})
        if mode=="hidden_origin":
            cells[Vector2i(3,3)]["visible"]=false
        elif mode=="hidden_target":
            cells[Vector2i(2,3)]["visible"]=false
        elif mode=="mute":
            check(Mixer.set_level("effects",0) and Mixer.set_level("effects",80),"mute transition "+label)
        var rest:float=delay*0.5+0.01
        if mode=="expired":
            rest=delay*0.5+Payload.PULSE_TIME+0.01
        elif mode=="late_frame":
            rest=delay*0.5+Payload.PULSE_TIME*0.80
        pulse.call("advance",rest,true)
        if mode in ["normal","late_frame"]:
            check(pulse.visible and requested.count("explosion_light")==1 and started.count("explosion_light")==1 and actual_flash,"one native report at actual flash "+label)
        else:
            check(not requested.has("explosion_light") and not started.has("explosion_light"),"no stale/hidden report "+label)
        if not pulse.is_queued_for_deletion():
            pulse.call("advance",Payload.PULSE_TIME+0.01,true)
        audio._process(2.0)
        check(not requested.has("bomb_release"),"no generic launch duplicate "+label)
        check(requested.count("explosion_light")==(1 if mode in ["normal","late_frame"] else 0),"no repeated payload tail "+label)
    check(board.state==expected["state"],"presentation never changes authority "+label)
    active_pulse=null
    audio.cue_requested.disconnect(_requested)
    audio.cue_started.disconnect(_started)
    view.close_view(false)
    audio.stop_all()
    await create_timer(0.35,true,false,true).timeout
    view.queue_free()
    board.queue_free()
    await process_frame
    await process_frame
    check(not is_instance_valid(audio),"actual owner released "+label)
