extends SceneTree

# Exercise actual Board -> quote -> confirmation -> native A08 animation,
# including opt-in camp rules. No new gameplay rule is authored here.
const Board=preload("res://scripts/ui/TouchBoard.gd")
const View=preload("res://scripts/ui/Battle3DMapView.gd")
const Terrain=preload("res://scripts/ui/BattleTerrain3D.gd")
const Orders=preload("res://scripts/ui/Battle3DOrders.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Session=preload("res://scripts/core/BattleSession.gd")
const Hints=preload("res://scripts/core/TacticalHints.gd")
const Art=preload("res://scripts/ui/A08BomberV1.gd")
const Visibility=preload("res://scripts/core/Visibility.gd")
const Camps=preload("res://scripts/core/CampTactics.gd")
const TARGET=Vector2i(4,2)
const HIDDEN=Vector2i(8,6)
var failures:int=0

func _initialize() -> void:
    call_deferred("_run")

func check(ok:bool,message:String) -> void:
    if not ok:
        failures+=1
        push_error("A08 camp: "+message)

func fixture(fog:bool=false) -> Dictionary:
    var map:Array=[]
    for y in range(8):
        var row:Array=[]
        row.resize(10)
        row.fill("plain")
        map.append(row)
    var state:Dictionary=Session.start([
        Roles.make_unit("bomber",0,Vector2i(3,2),"bomber"),
        Roles.make_unit("guard",1,TARGET,"line"),
        Roles.make_unit("enemy",1,HIDDEN,"tank")
    ],map,0,false,false,true,true)
    var rules:Dictionary={"construction":{"defensivo":{"cost":80,"hp":7},
        "reconocimiento":{"cost":70,"hp":5,"vision":2},
        "suministros":{"cost":90,"hp":6},"medico":{"cost":60,"hp":5}},
        "medical":{"medical_hp":2,"medical_cost":40}}
    var configured:Dictionary=Session.configure_camps(state,rules)
    check(bool(configured.get("valid",false)),"scenario rules accepted")
    state=configured.get("state",{})
    state["camps"]=[
        {"kind":"defensivo","owner":1,"pos":TARGET,"hp":7,"max_hp":7,"vision":0},
        {"kind":"reconocimiento","owner":1,"pos":HIDDEN,"hp":5,"max_hp":5,"vision":2}]
    check(Camps.valid(state),"valid camp fixture")
    if fog:
        state["fog_enabled"]=true
        state=Visibility.update_exploration(state)
    return state

func driver(view:Control) -> Node:
    var scene:=view.get("_scene") as Node3D
    return scene.get_node_or_null("A08_AccionesBatalla") if scene!=null else null

func prepare(view:Control,board:Control) -> bool:
    if not Orders.select(board,"bomber") or not bool(view.call("open_from_board",board)):
        return false
    var intent:Dictionary=Hints.camp_intent(board.state,"bomber",TARGET)
    return intent.get("kind")=="attack_camp" and bool(view.call("_preview_3d_intent",intent))

func _run() -> void:
    root.size=Vector2i(1152,648)
    var board:=Board.new()
    board.ai_enabled=false
    board.autosave_enabled=false
    root.add_child(board)
    board.require_order_confirmation=true
    board.state=fixture()
    var view:=View.new()
    root.add_child(view)
    view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    await process_frame
    var before:Dictionary=board.state.duplicate(true)
    var ordinary:Dictionary=Orders.legal_intent(before,"bomber",TARGET)
    check(ordinary.get("kind")=="attack" and ordinary.get("target_id")=="guard","occupied camp retains separate ordinary target")
    check(prepare(view,board),"explicit camp quote")
    var actions:=driver(view)
    check(actions!=null and not bool(actions.call("active")) and board.state==before,"no mutation or animation on preview")
    view.call("_cancel_3d_order")
    check(board.pending_order.is_empty() and board.state==before and actions!=null and not bool(actions.call("active")),"cancel does not attack")
    check(prepare(view,board),"reopen quote")
    var expected:Dictionary=Session.attack_camp(before,"bomber",TARGET)
    check(bool(expected.get("valid",false)),"engine accepts the structural attack")
    view.call("_confirm_3d_order")
    actions=driver(view)
    var scene:=view.get("_scene") as Node3D
    var model:=scene.get_node_or_null("Unidad3D_bomber") as Node3D
    check(board.state==expected.get("state",{}),"exact authoritative state after confirmed camp attack")
    check(board.state["units"][1]==before["units"][1],"occupant untouched")
    check(actions!=null and Art.has_model(model) and bool(actions.call("active")),"real A08 animation after confirmation")
    if actions!=null and model!=null:
        actions.set_process(false)
        actions.call("advance",0.55)
        actions.set_process(false)
        var door:=model.get_node("Airframe/Bay/Door_1") as Node3D
        check(door.rotation.z>0.8,"actual bay opens")
        actions.call("advance",0.70)
        actions.set_process(false)
        check(absf(door.rotation.z)<0.001 and not bool(actions.call("active")),"bay closes and driver stops")
    check(scene.get_node_or_null("CampamentoTactico_defensivo_4_2")==null if expected.get("destroyed",false) else scene.get_node_or_null("CampamentoTactico_defensivo_4_2")!=null,"camp presentation follows confirmed state")
    board.state=fixture()
    check(prepare(view,board),"stale quote setup")
    board.state["a08_camp_nonce"]=1
    before=board.state.duplicate(true)
    view.call("_confirm_3d_order")
    actions=driver(view)
    check(board.state==before and actions!=null and not bool(actions.call("active")),"stale order never plays")
    board.state=fixture(true)
    check(Orders.select(board,"bomber") and bool(view.call("open_from_board",board)),"fogged scene")
    scene=view.get("_scene") as Node3D
    check(scene.get_node_or_null("CampamentoTactico_reconocimiento_8_6")==null,"hidden camp absent from public renderer")
    check(Hints.camp_intent(board.state,"bomber",HIDDEN).is_empty(),"hidden camp not targetable")
    check(scene.get_node_or_null("CampamentoTactico_defensivo_4_2")!=null,"public camp retained")
    # Existing distant hidden target also exceeds weapon range; use a second
    # fixture at distance two, with a mountain blocking LOS. The same target
    # must be legal without fog, proving the denial is caused by privacy.
    var near:=Vector2i(5,2)
    var blocked:Dictionary=fixture()
    blocked["camps"][1]["pos"]=near
    blocked["terrain"][2][4]="mountain"
    check(Camps.valid(blocked),"within-range camp fixture valid")
    check(Hints.camp_intent(blocked,"bomber",near).get("kind")=="attack_camp","within-range camp legal without fog")
    blocked["fog_enabled"]=true
    blocked=Visibility.update_exploration(blocked)
    check(not Visibility.visible_cells(blocked,0).has(near),"mountain actually occludes target")
    var public_before:Dictionary=blocked.duplicate(true)
    check(Hints.camp_intent(blocked,"bomber",near).is_empty(),"in-range hidden camp quote denied")
    var denied:Dictionary=Session.attack_camp(blocked,"bomber",near)
    check(not denied.get("valid",false) and denied.get("state",{})==public_before,"in-range hidden camp attack denied without mutation")
    board.state=blocked
    check(Orders.select(board,"bomber") and bool(view.call("open_from_board",board)),"occluded scene opens")
    scene=view.get("_scene") as Node3D
    check(scene.get_node_or_null("CampamentoTactico_reconocimiento_5_2")==null,"occluded in-range camp absent from public renderer")
    var forged:Dictionary={"kind":"attack_camp","unit_id":"bomber","target_id":"reconocimiento","cell":near}
    check(not bool(view.call("_preview_3d_intent",forged)) and board.pending_order.is_empty() and board.state==public_before,"forged hidden structure order rejected")
    actions=driver(view)
    check(actions!=null and not bool(actions.call("active")),"no animation for rejected hidden order")
    view.queue_free()
    board.queue_free()
    await process_frame
    if failures==0:
        print("PASS A08 CAMP: explicit structural attack, unchanged occupant, native bay, cancel/stale/fog")
    quit(0 if failures==0 else 1)
