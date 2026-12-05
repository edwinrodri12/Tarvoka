extends SceneTree

const Board=preload("res://scripts/ui/TouchBoard.gd")
const View=preload("res://scripts/ui/Battle3DMapView.gd")
const Terrain=preload("res://scripts/ui/BattleTerrain3D.gd")
const Orders=preload("res://scripts/ui/Battle3DOrders.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Session=preload("res://scripts/core/BattleSession.gd")
const Art=preload("res://scripts/ui/A08BomberV1.gd")
const Payload=preload("res://scripts/ui/A08PayloadImpact3D.gd")
const Visibility=preload("res://scripts/core/Visibility.gd")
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
    check((view.get("_scene") as Node3D).get_node_or_null(Payload.CONTROLLER)==null,"preview never creates target effect")
    view.call("_confirm_3d_order")
    actions=driver(view)
    model=aircraft(view,"A08-A")
    check(board.state==expected.get("state",{}) and actions!=null and Art.has_model(model),"exact authoritative attack")
    var pulse:Node3D=(view.get("_scene") as Node3D).get_node_or_null(Payload.CONTROLLER) as Node3D
    check(pulse!=null,"player confirmed strike has target effect")
    if pulse!=null:
        pulse.set_process(false)
        check(not pulse.visible and pulse.get_meta("visual_only",false) and not pulse.has_meta("cell"),"visual only delayed player pulse")
        pulse.call("advance",0.54)
        check(not pulse.visible,"player pulse not before release")
        pulse.call("advance",0.02)
        check(pulse.visible,"player pulse visible after release")
        pulse.call("advance",0.21)
        check(not pulse.visible and pulse.is_queued_for_deletion(),"player pulse expires")
    check(board.state==expected.get("state",{}),"player pulse preserves engine state")
    if actions!=null and model!=null:
        actions.set_process(false)
        actions.call("advance",0.55)
        actions.set_process(false)
        var door:=model.get_node("Airframe/Bay/Door_1") as Node3D
        check(door.rotation.z>0.8,"confirmed attack moves actual bay")
        actions.call("advance",0.7)
        actions.set_process(false)
        check(absf(door.rotation.z)<0.001 and not bool(actions.call("active")),"attack closes and stops")
    # Real confirmed defeat: actual old public aircraft, never a duplicate.
    board.state=fixture()
    var fighter: Dictionary=Roles.make_unit("A07-K",0,Vector2i(6,6),"fighter")
    var enemy: Dictionary=Roles.make_unit("A08-E",1,Vector2i(7,6),"bomber")
    enemy["hp"]=1
    board.state["units"].append(fighter)
    board.state["units"].append(enemy)
    before=board.state.duplicate(true)
    check(prepare(view,board,"A07-K",Vector2i(7,6),"attack"),"confirmed defeat quote")
    # Select the actual target cell before confirming, reproducing a tap on
    # the public map. The rebuilt inspection ring must not mark the wreck.
    check(view.inspect_cell(Vector2i(7,6),false),"target explicitly inspected before defeat")
    var cursor_before:=view.get("_cursor") as MeshInstance3D
    check(cursor_before!=null and cursor_before.visible,"normal cursor visible before defeat")
    var old_enemy:=aircraft(view,"A08-E")
    var old_id: int=old_enemy.get_instance_id() if old_enemy!=null else 0
    var old_stage:int=Art.stage(old_enemy) if old_enemy!=null else -1
    expected=Session.attack(before,"A07-K","A08-E")
    view.call("_confirm_3d_order")
    var battle := view.get("_scene") as Node3D
    var wrecks := battle.get_node_or_null("A08_CrashEffects") as Terrain.BomberWrecks
    check(board.state==expected.get("state",{}) and aircraft(view,"A08-E")==null,"only engine confirms defeat")
    check(wrecks!=null and wrecks.count()==1,"one transient wreck")
    if wrecks!=null and wrecks.count()==1:
        wrecks.set_process(false)
        var wreck := wrecks.get_child(0) as Node3D
        check(wreck.get_instance_id()==old_id and not wreck.has_meta("cell") and wreck.visible and Art.stage(wreck)==old_stage,"same old public mesh remains visible without tactical identity")
        var flash:=wreck.get_node("Effects/Impact") as Node3D
        check(flash.scale.x>=1.40 and flash.scale.x<=2.10,"bounded player tactical flash")
        check((wreck.get_node("Effects/Impact") as Node3D).visible,"actual initial defeat impact")
        var inherited_cursor:=view.get("_cursor") as MeshInstance3D
        check(inherited_cursor!=null and not inherited_cursor.visible,"newly defeated A08 does not retain inspection ring")
        check(view.inspect_cell(Vector2i(7,6),false),"wreck cell remains explicitly inspectable")
        var explicit_cursor:=view.get("_cursor") as MeshInstance3D
        check(explicit_cursor!=null and explicit_cursor.visible,"explicit inspection restores ordinary ring")
        check(board.state==expected.get("state",{}),"cursor changes never mutate authoritative state")
        # Re-adopt before advancing the clock: elapsed==0 is not sufficient
        # to identify a new wreck after an explicit same-frame inspection.
        view.call("_refresh_from_board")
        battle=view.get("_scene") as Node3D
        wrecks=battle.get_node_or_null("A08_CrashEffects") as Terrain.BomberWrecks
        explicit_cursor=view.get("_cursor") as MeshInstance3D
        check(wrecks!=null and wrecks.count()==1 and is_instance_valid(wreck) and wreck.get_parent()==wrecks,"real same-frame refresh preserves exact model")
        check(explicit_cursor!=null and explicit_cursor.visible,"same-frame refresh preserves explicit inspection")
        if wrecks==null or not is_instance_valid(wreck):
            quit(1)
            return
        wrecks.set_process(false)
        var old_altitude: float=wreck.position.y
        wrecks.advance(0.10)
        check(wreck.visible and is_equal_approx(wreck.position.y,old_altitude) and Art.stage(wreck)==old_stage,"visible impact lead-in retains altitude and prior damage")
        wrecks.advance(0.60)
        check(wreck.visible and wreck.position.y<old_altitude and Art.stage(wreck)==4,"native wreck descends")
        var falling_position:Vector3=wreck.position
        view.call("_refresh_from_board")
        battle=view.get("_scene") as Node3D
        var replacement:=battle.get_node_or_null("A08_CrashEffects") as Terrain.BomberWrecks
        explicit_cursor=view.get("_cursor") as MeshInstance3D
        check(replacement!=null and replacement.count()==1 and is_instance_valid(wreck) and wreck.get_instance_id()==old_id and wreck.get_parent()==replacement,"ordinary refresh preserves same bounded FX")
        check(is_instance_valid(wreck) and wreck.position.is_equal_approx(falling_position),"elapsed and exact falling position retained")
        check(explicit_cursor!=null and explicit_cursor.visible,"carried wreck does not suppress explicit inspection")
        if replacement==null:
            quit(1)
            return
        replacement.set_process(false)
        replacement.advance(1.31)
        await process_frame
        check(not is_instance_valid(wreck),"expired mesh freed")
    # Reproduce a second real defeat, then lose public sight before the
    # ordinary refresh. The detached effect must be freed, not hidden
    # under a new scene or carried into the fog.
    board.state=fixture()
    board.state["units"].append(Roles.make_unit("A07-K",0,Vector2i(6,6),"fighter"))
    var fog_enemy:Dictionary=Roles.make_unit("A08-E",1,Vector2i(7,6),"bomber")
    fog_enemy["hp"]=1
    board.state["units"].append(fog_enemy)
    check(prepare(view,board,"A07-K",Vector2i(7,6),"attack"),"second public defeat")
    view.call("_confirm_3d_order")
    var fog_scene:=view.get("_scene") as Node3D
    var fog_driver:=fog_scene.get_node_or_null("A08_CrashEffects") as Terrain.BomberWrecks
    check(fog_driver!=null and fog_driver.count()==1,"second effect exists")
    if fog_driver!=null and fog_driver.count()==1:
        fog_driver.set_process(false)
        var hidden_wreck:=fog_driver.get_child(0) as Node3D
        board.state["fog_enabled"]=true
        var safe_cells:Array[Vector2i]=[Vector2i(0,0),Vector2i(1,0),Vector2i(0,1)]
        var next_cell:int=0
        for unit in board.state["units"]:
            if unit.get("faction")==0 and unit.get("hp",0)>0:
                unit["pos"]=safe_cells[next_cell]
                next_cell+=1
        check(not Visibility.visible_cells(board.state,0).has(Vector2i(7,6)),"fog fixture truly hides defeated cell")
        var fog_before:Dictionary=board.state.duplicate(true)
        view.call("_refresh_from_board")
        var refreshed:=view.get("_scene") as Node3D
        check(not is_instance_valid(hidden_wreck) and refreshed.get_node_or_null("A08_CrashEffects")==null,"loss of sight frees wreck")
        check(board.state==fog_before,"privacy filter never changes battle")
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
