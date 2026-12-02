extends SceneTree

const Board=preload("res://scripts/ui/TouchBoard.gd")
const View=preload("res://scripts/ui/Battle3DMapView.gd")
const Terrain=preload("res://scripts/ui/BattleTerrain3D.gd")
const Orders=preload("res://scripts/ui/Battle3DOrders.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Session=preload("res://scripts/core/BattleSession.gd")
const Art=preload("res://scripts/ui/A08BomberV1.gd")
var failures: int=0

func check(ok: bool,label: String) -> void:
    if not ok:
        failures+=1
        push_error("A08 battle: "+label)

func _initialize() -> void:
    call_deferred("_run")

func fixture() -> Dictionary:
    var tiles: Array=[]
    for y in range(8):
        var row: Array=[]
        for x in range(10):
            row.append("plain")
        tiles.append(row)
    return Session.start([
        Roles.make_unit("A08-M",0,Vector2i(2,2),"bomber"),
        Roles.make_unit("A08-A",0,Vector2i(5,4),"bomber"),
        Roles.make_unit("G01-E",1,Vector2i(6,4),"line"),
        Roles.make_unit("G01-F",1,Vector2i(9,7),"line")],tiles,0,false,false,false,false,false)

func prepare(view: Control,board: Control,id: String,target: Vector2i,kind: String) -> bool:
    if not Orders.select(board,id) or not bool(view.call("open_from_board",board)):
        return false
    var intent: Dictionary=Orders.legal_intent(board.get("state"),id,target)
    return str(intent.get("kind",""))==kind and bool(view.call("_preview_3d_intent",intent))

func driver(view: Control) -> Node:
    var scene := view.get("_scene") as Node3D
    return scene.get_node_or_null("A08_AccionesBatalla") if scene!=null else null

func aircraft(view: Control,id: String) -> Node3D:
    var scene := view.get("_scene") as Node3D
    return scene.get_node_or_null("Unidad3D_"+id) as Node3D if scene!=null else null

func _run() -> void:
    root.size=Vector2i(1152,648)
    var board:=Board.new()
    board.ai_enabled=false
    board.autosave_enabled=false
    root.add_child(board)
    board.state=fixture()
    board.require_order_confirmation=true
    var view:=View.new()
    root.add_child(view)
    view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    await process_frame
    var before: Dictionary=board.state.duplicate(true)
    var dest:=Vector2i(3,2)
    check(prepare(view,board,"A08-M",dest,"move"),"legal move quote")
    var actions:=driver(view)
    check(actions!=null and not bool(actions.call("active")) and not actions.is_processing() and board.state==before,"preview no mutation or animation")
    var expected: Dictionary=Session.move(before,"A08-M",dest)
    view.call("_confirm_3d_order")
    actions=driver(view)
    var model:=aircraft(view,"A08-M")
    check(board.state==expected.get("state",{}) and Art.has_model(model) and actions!=null and bool(actions.call("active")),"authoritative move and actual model")
    if actions!=null and model!=null:
        actions.set_process(false)
        var origin: Vector3=model.position
        check(not bool(actions.call("play","missing","move",origin)),"missing model rejected")
        actions.call("advance",0.425)
        actions.set_process(false)
        check(model.position.distance_to(origin)>0.2 and model.position.y>2.0,"native flight")
        actions.call("advance",0.6)
        actions.set_process(false)
        check(not bool(actions.call("active")) and not model.has_meta("tarvoka_a08_live_action"),"flight restored")
    before=board.state.duplicate(true)
    check(prepare(view,board,"A08-A",Vector2i(6,4),"attack"),"legal ground attack quote")
    expected=Session.attack(before,"A08-A","G01-E")
    view.call("_confirm_3d_order")
    actions=driver(view)
    model=aircraft(view,"A08-A")
    check(board.state==expected.get("state",{}) and actions!=null and Art.has_model(model),"exact authoritative attack")
    if actions!=null and model!=null:
        actions.set_process(false)
        actions.call("advance",0.55)
        actions.set_process(false)
        var door:=model.get_node("Airframe/Bay/Door_1") as Node3D
        check(door.rotation.z>0.8,"confirmed attack moves actual bay")
        actions.call("advance",0.7)
        actions.set_process(false)
        check(absf(door.rotation.z)<0.001 and not bool(actions.call("active")),"attack closes and stops")
    board.state=fixture()
    check(prepare(view,board,"A08-M",dest,"move"),"stale setup")
    board.state["a08_nonce"]=1
    before=board.state.duplicate(true)
    view.call("_confirm_3d_order")
    actions=driver(view)
    check(board.state==before and actions!=null and not bool(actions.call("active")),"stale quote no animation")
    view.queue_free()
    board.queue_free()
    await process_frame
    if failures==0:
        print("PASS A08 real confirmed battle orders")
    quit(0 if failures==0 else 1)
