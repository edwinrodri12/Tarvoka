extends SceneTree
const Board=preload("res://scripts/ui/TouchBoard.gd")
const View=preload("res://scripts/ui/Battle3DMapView.gd")
const Terrain=preload("res://scripts/ui/BattleTerrain3D.gd")
const Orders=preload("res://scripts/ui/Battle3DOrders.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Session=preload("res://scripts/core/BattleSession.gd")
const Payload=preload("res://scripts/ui/A08PayloadImpact3D.gd")
const Anchor=preload("res://scripts/ui/A08PayloadAnchor.gd")
const AI=preload("res://scripts/core/BasicAI.gd")
var checks:int=0
var failures:int=0

func _initialize() -> void:
    call_deferred("_run")

func check(ok:bool,label:String) -> void:
    checks+=1
    if not ok:
        failures+=1
        push_error("A08 payload domain: "+label)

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
    root.size=Vector2i(1152,648)
    # Each legal terrain domain is exercised with both sides and a real
    # survivor or defeat. Include AI attacks on both domains too.
    var specs:Array=[]
    for side in [0,1]:
        for naval in [false,true]:
            for lethal in [false,true]:
                specs.append([side,naval,false,lethal])
                if side==1:
                    specs.append([side,naval,true,lethal])
    for spec in specs:
        var side:int=spec[0]
        var naval:bool=spec[1]
        var is_ai:bool=spec[2]
        var lethal:bool=spec[3]
        var initial:Dictionary=fixture(side,naval,lethal)
        var expected:Dictionary=Session.attack(initial,"source","target")
        check(expected.get("valid",false),"actual engine legal strike "+str(spec))
        if not expected.get("valid",false):
            continue
        var expected_hp:int=-1
        for unit in expected["state"]["units"]:
            if unit.get("id")=="target":
                expected_hp=int(unit["hp"])
        check(expected_hp>=0 and (expected_hp==0)==lethal,"actual engine intended survival/defeat "+str(spec))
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
        check(view.open_from_board(board),"actual live view "+str(spec))
        var scene:=view.get("_scene") as Node3D
        var prior:Dictionary=Anchor.capture(scene,"target",Vector2i(2,3),1-side,0 if is_ai else side)
        check(not prior.is_empty(),"exact prior target surface "+str(spec))
        if not is_ai:
            check(Orders.select(board,"source"),"select bomber")
            var intent:Dictionary=Orders.legal_intent(board.state,"source",Vector2i(2,3))
            check(intent.get("kind")=="attack","legal public quote")
            check(bool(view.call("_preview_3d_intent",intent)),"preview accepted")
            check(scene.get_node_or_null(Payload.CONTROLLER)==null,"preview cannot emit pulse")
            # Stale quote must not commit, then prepare a new exact quote.
            board.state["_test_nonce"]=1
            view.call("_confirm_3d_order")
            scene=view.get("_scene") as Node3D
            check(scene.get_node_or_null(Payload.CONTROLLER)==null,"stale quote cannot emit pulse")
            board.state=initial.duplicate(true)
            check(Orders.select(board,"source") and view.open_from_board(board),"restore valid state")
            intent=Orders.legal_intent(board.state,"source",Vector2i(2,3))
            check(bool(view.call("_preview_3d_intent",intent)),"fresh public quote")
            view.call("_confirm_3d_order")
        else:
            var ai_order:Dictionary=AI.step(initial)
            check(ai_order.get("action")=="attack" and ai_order.get("attacker_id")=="source" and ai_order.get("defender_id")=="target","actual AI naval strike")
            check(bool(board.call("_begin_ai_turn")) and bool(board.call("_advance_ai_action")),"real AI commit")
            view.sync_live_battle(809)
        check(board.state==expected["state"],"exact authoritative result "+str(spec))
        scene=view.get("_scene") as Node3D
        var pulse:=scene.get_node_or_null(Payload.CONTROLLER) as Node3D
        check(pulse!=null,"public target pulse "+str(spec))
        if pulse!=null:
            pulse.set_process(false)
            var cells:Dictionary=scene.get_meta("public_cells",{})
            var target:=Vector2i(2,3)
            var world:Vector3=Terrain.world_at(target)
            check(Vector2(pulse.position.x,pulse.position.z).is_equal_approx(Vector2(world.x,world.z)),"exact target grid anchor")
            var surface:Dictionary=Anchor.capture(scene,"target",target,1-side,0 if is_ai else side)
            check(surface.is_empty()==lethal,"surviving model present, defeated model absent")
            if not prior.is_empty():
                var expected_top:float=float(prior["top"])
                if not surface.is_empty():
                    expected_top=maxf(expected_top,float(surface["top"]))
                check(is_equal_approx(pulse.position.y,expected_top+0.24),"exact maximum prior/current public geometry plus flash clearance")
            if lethal:
                check(scene.get_node_or_null("Unidad3D_target")==null,"no selectable defeated target resurrected")
            check(pulse.position.y<=Terrain.height_at(cells,target)+Payload.MAX_SURFACE_HEIGHT+Payload.CLEARANCE,"bounded tactical altitude")
            check(not pulse.visible and not pulse.has_meta("cell") and pulse.get_meta("visual_only",false),"delayed and not selectable")
            var delay:float=float(pulse.get("_delay"))
            pulse.call("advance",delay+0.01)
            check(pulse.visible,"visible confirmed effect")
            pulse.call("advance",Payload.PULSE_TIME+0.01)
            check(not pulse.visible and pulse.is_queued_for_deletion(),"expires")
        check(board.state==expected["state"],"presentation read only")
        view.close_view(false)
        view.free()
        board.free()
        await process_frame
    if failures==0:
        print("PASS A08 PAYLOAD DOMAINS: ",checks," checks")
    quit(0 if failures==0 else 1)
