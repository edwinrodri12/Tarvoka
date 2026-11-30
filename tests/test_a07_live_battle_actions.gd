extends SceneTree

# The actual production TouchBoard, confirmation bridge and modal 3D scene.
# No simulated board, mock order engine or separate preview actor.
const Board=preload("res://scripts/ui/TouchBoard.gd")
const View=preload("res://scripts/ui/Battle3DMapView.gd")
const Terrain=preload("res://scripts/ui/BattleTerrain3D.gd")
const Orders=preload("res://scripts/ui/Battle3DOrders.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Session=preload("res://scripts/core/BattleSession.gd")
const Models=preload("res://scripts/ui/UnitModels3D.gd")
const OUT="res://build/qa/a07-v3"
var failures: int=0

func check(ok: bool,message: String) -> void:
    if not ok:
        failures+=1
        push_error("A07 live orders: "+message)

func _initialize() -> void:
    call_deferred("_run")

func _state() -> Dictionary:
    var tiles: Array=[]
    for y in range(8):
        var row: Array=[]
        for x in range(10):
            row.append("plain")
        tiles.append(row)
    var units: Array=[
        Roles.make_unit("A07-M",0,Vector2i(2,2),"fighter"),
        Roles.make_unit("A07-A",0,Vector2i(5,4),"fighter"),
        Roles.make_unit("A08-E",1,Vector2i(6,4),"bomber"),
        Roles.make_unit("G01-E",1,Vector2i(9,7),"line")]
    return Session.start(units,tiles,0,false,false,false,false,false)

func _unit(state: Dictionary,id: String) -> Dictionary:
    for unit in state.get("units",[]):
        if str(unit.get("id",""))==id:
            return unit
    return {}

func _actions(view: Control) -> Node:
    var scene:=view.get("_scene") as Node3D
    return scene.get_node_or_null("A07_AccionesBatalla") if scene!=null else null

func _model(view: Control,id: String) -> Node3D:
    var scene:=view.get("_scene") as Node3D
    return scene.get_node_or_null("Unidad3D_"+id) as Node3D if scene!=null else null

func _prepare(view: Control,board: Control,id: String,target: Vector2i,kind: String) -> bool:
    if not Orders.select(board,id) or not bool(view.call("open_from_board",board)):
        return false
    var intent: Dictionary=Orders.legal_intent(board.get("state"),id,target)
    return str(intent.get("kind",""))==kind and bool(view.call("_preview_3d_intent",intent))

func _capture(filename: String) -> void:
    if DisplayServer.get_name()=="headless":
        return
    await process_frame
    await process_frame
    await process_frame
    var shot: Image=root.get_texture().get_image()
    check(shot!=null and not shot.is_empty(),"real battle viewport screenshot")
    if shot!=null and not shot.is_empty():
        check(shot.save_png(OUT+"/"+filename+".png")==OK,"archive "+filename)

func _run() -> void:
    root.size=Vector2i(1152,648)
    var board:=Board.new()
    board.ai_enabled=false
    board.autosave_enabled=false
    root.add_child(board)
    board.state=_state()
    board.require_order_confirmation=true
    var view:=View.new()
    root.add_child(view)
    view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    await process_frame
    var before: Dictionary=board.state.duplicate(true)
    var dest:=Vector2i(3,2)
    check(_prepare(view,board,"A07-M",dest,"move"),"real move preview")
    var actions:=_actions(view)
    check(actions!=null and not bool(actions.call("active")) and board.state==before,
        "preview never changes state or plays a flight")
    var old_position: Vector3=Terrain.world_at(Vector2i(2,2))+Vector3(
        0,Terrain.height_at(view.get("_cells"),Vector2i(2,2))+2.45,0)
    var expected: Dictionary=Session.move(before,"A07-M",dest)
    check(bool(expected.get("valid",false)),"reference engine move legal")
    view.call("_confirm_3d_order")
    actions=_actions(view)
    var model:=_model(view,"A07-M")
    check(actions!=null and model!=null and bool(actions.call("active")),
        "confirmed move starts native playback on rebuilt authoritative aircraft")
    check(board.state==expected.get("state",{}),"one authoritative move, no duplicate state writes")
    if actions!=null and model!=null and bool(actions.call("active")):
        actions.set_process(false)
        var final_position: Vector3=Terrain.world_at(dest)+Vector3(
            0,Terrain.height_at(view.get("_cells"),dest)+2.45,0)
        check(model.position.is_equal_approx(old_position),"starts at old air altitude")
        check(not bool(actions.call("play","missing","move",old_position)),"missing/hidden model rejected")
        actions.call("advance",0.425)
        check(model.position.distance_to(final_position)>0.2 and model.position.y>2.0,
            "actual interpolated flight at air altitude")
        await _capture("a07-battle-flight")
        actions.call("advance",0.5)
        check(not bool(actions.call("active")) and model.position.is_equal_approx(final_position),
            "flight settles at authoritative destination")
        check(not model.has_meta("tarvoka_a07_live_action"),"flight marker cleared")
    var after_move: Dictionary=board.state.duplicate(true)
    var target:=Vector2i(6,4)
    check(_prepare(view,board,"A07-A",target,"attack"),"real attack preview")
    actions=_actions(view)
    check(actions!=null and not bool(actions.call("active")) and board.state==after_move,
        "attack preview leaves HP and action untouched")
    var expected_attack: Dictionary=Session.attack(after_move,"A07-A","A08-E")
    check(bool(expected_attack.get("valid",false)),"reference engine attack legal")
    view.call("_confirm_3d_order")
    actions=_actions(view)
    model=_model(view,"A07-A")
    check(board.state==expected_attack.get("state",{}),"only engine resolves damage/turn/stock")
    check(actions!=null and model!=null and bool(actions.call("active")),"confirmed attack starts native playback")
    if actions!=null and model!=null and bool(actions.call("active")):
        actions.set_process(false)
        var position_before: Vector3=model.position
        var rig:=model.get_node_or_null("FighterAirframe") as Node3D
        var flash:=rig.get_node_or_null("FighterAttackFlash") as Node3D if rig!=null else null
        actions.call("advance",0.22)
        check(flash!=null and flash.visible,"actual attack flash at animation midpoint")
        await _capture("a07-battle-attack")
        actions.call("advance",1.0)
        check(not bool(actions.call("active")) and model.position.is_equal_approx(position_before),
            "attack ends at original cell")
        check(flash!=null and not flash.visible,"attack flash clears")
    # Stale quote: mutate the board outside the quote, then confirm. No VFX.
    board.state=_state()
    check(_prepare(view,board,"A07-M",dest,"move"),"stale quote setup")
    board.state["a07_test_nonce"]=1
    var stale: Dictionary=board.state.duplicate(true)
    view.call("_confirm_3d_order")
    actions=_actions(view)
    check(board.state==stale and actions!=null and not bool(actions.call("active")),
        "stale confirmation is rejected and cannot animate")
    check(not bool(actions.call("play","G01-E","attack",Vector3.ZERO)),
        "unrelated ground model cannot enter A07 playback")
    view.queue_free()
    board.queue_free()
    await process_frame
    await process_frame
    if failures==0:
        print("PASS A07 real confirmed battle orders")
    quit(0 if failures==0 else 1)
