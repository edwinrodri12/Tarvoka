extends SceneTree
const Terrain=preload("res://scripts/ui/BattleTerrain3D.gd")
const Session=preload("res://scripts/core/BattleSession.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Board=preload("res://scripts/ui/TouchBoard.gd")
const View=preload("res://scripts/ui/Battle3DMapView.gd")
const AI=preload("res://scripts/core/BasicAI.gd")
const Bridge=preload("res://scripts/ui/M03BattleReceiptsV1.gd")
var failures:int=0
func _initialize()->void:
    call_deferred("_run")
func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("M03 live: "+label)
func water()->Array:
    var rows:Array=[]
    for y in range(8):
        var row:Array=[]
        for x in range(10):
            row.append("plain" if y==0 else "water")
        rows.append(row)
    return rows
func live_scene(view:Control)->Node3D:
    return view.get("_scene") as Node3D
func driver(view:Control)->Node:
    var d:Node=live_scene(view).get_node_or_null(Bridge.DRIVER)
    check(d!=null,"public driver present")
    if d!=null:
        d.set_process(false)
    return d
func _run()->void:
    var board:Control=Board.new()
    root.add_child(board)
    board.set_process(false)
    board.ai_enabled=false
    board.autosave_enabled=false
    board.require_order_confirmation=true
    var view:Control=View.new()
    root.add_child(view)
    var a:Dictionary=Roles.make_unit("a",0,Vector2i(2,2),"corvette")
    var b:Dictionary=Roles.make_unit("b",1,Vector2i(4,2),"corvette")
    b["hp"]=1
    var remote:Dictionary=Roles.make_unit("remote",1,Vector2i(9,7),"corvette")
    var baseline:Dictionary=Session.start([a,b,remote],water(),0,true)
    board.state=baseline.duplicate(true)
    board.selected_id=""
    await process_frame
    check(view.open_from_board(board),"actual live map")
    var d:Node=driver(view)
    if d==null:
        view.free()
        board.free()
        quit(1)
        return
    check(not live_scene(view).has_node("Unidad3D_remote"),"hidden contact not rendered")
    check(view.tap_battle_cell(Vector2i(2,2)) and view.tap_battle_cell(Vector2i(3,2)),"real preview")
    check(board.state==baseline and d.get("_moves").is_empty(),"preview has no playback")
    view.call("_cancel_3d_order")
    check(board.state==baseline and d.get("_moves").is_empty(),"cancel has no playback")
    check(view.tap_battle_cell(Vector2i(3,2)),"new quote")
    board.selected_id=""
    view.call("_confirm_3d_order")
    d=driver(view)
    check(d!=null and d.get("_moves").is_empty() and board.state==baseline,"stale quote does not animate")
    var expected:Dictionary=Session.move(baseline,"a",Vector2i(3,2))
    check(expected.get("valid",false),"independent engine movement reference")
    check(view.tap_battle_cell(Vector2i(2,2)) and view.tap_battle_cell(Vector2i(3,2)) and view.tap_battle_cell(Vector2i(3,2)),"actual live confirmation")
    d=driver(view)
    var m:Node3D=live_scene(view).get_node("Unidad3D_a")
    check(board.state==expected["state"] and d!=null and d.get("_moves").size()==1,"one authoritative move and active wake")
    check((m.get_node("Estela") as Node3D).visible and is_equal_approx(m.position.x,2*Terrain.CELL),"public origin actual model")
    d._process(0.3)
    d._process(5.0)
    check(is_equal_approx(m.position.x,3*Terrain.CELL) and not (m.get_node("Estela") as Node3D).visible,"navigation settles")
    var combat:Dictionary=Session.attack(board.state,"a","b")
    check(combat.get("valid",false),"independent engine attack reference")
    check(view.tap_battle_cell(Vector2i(4,2)) and view.tap_battle_cell(Vector2i(4,2)),"actual live attack confirmation")
    check(board.state==combat["state"],"one authoritative combat")
    d=driver(view)
    check(live_scene(view).has_node("EfectoHundimientoM03_b") and not live_scene(view).has_node("Unidad3D_b"),"confirmed fatal effect separate from actor")
    check(d!=null and d.get("_attacks").size()==1,"confirmed shooter flash")
    d._process(0.2)
    view.call("_refresh_from_board")
    d=driver(view)
    check(live_scene(view).has_node("EfectoHundimientoM03_b") and d!=null and board.state==combat["state"],"wreck continuity and exact state")
    view.close_view()
    check(not board.is_connected("tactical_action_committed",view._record_m03_ai_action),"live signal disconnected")

    # Compare the same real BasicAI action in detailed and fast presentation.
    for mode in ["detailed","fast","disabled","stale"]:
        var own:Dictionary=Roles.make_unit("own",0,Vector2i(2,3),"corvette")
        var enemy:Dictionary=Roles.make_unit("enemy",1,Vector2i(3,3),"corvette")
        var spare:Dictionary=Roles.make_unit("spare",0,Vector2i(1,6),"corvette")
        var initial:Dictionary=Session.start([own,enemy,spare],water(),1)
        var reference:Dictionary=AI.step(initial)
        check(reference.get("valid",false) and reference.get("action")=="attack","deterministic actual AI fixture "+mode)
        if not reference.get("valid",false) or reference.get("action")!="attack":
            continue
        board.state=initial.duplicate(true)
        board.selected_id=""
        board.ai_enabled=true
        board.ai_detailed=mode!="fast"
        check(view.open_from_board(board),"actual AI live map "+mode)
        check(board.call("_begin_ai_turn") and board.call("_advance_ai_action"),"real AI commit "+mode)
        check(board.state==reference["state"],"AI state equality "+mode)
        var receipt:Dictionary=view.get("_m03_ai_receipt")
        check(receipt.is_empty()==(mode=="fast"),"detailed receipt only "+mode)
        if mode=="disabled":
            board.ai_detailed=false
        elif mode=="stale":
            board.state=board.state.duplicate(true)
        view.sync_live_battle(100)
        d=driver(view)
        if d!=null:
            check((not d.get("_attacks").is_empty() or not d.get("_hits").is_empty())==(mode=="detailed"),"presentation policy on consumption "+mode)
        check(board.state==reference["state"],"visual playback read-only "+mode)
        view.close_view()
        board.call("_reset_ai_presentation")
    view.free()
    board.free()
    if failures==0:
        print("PASS M03 live map: real player preview, cancel, movement, attack, wreck refresh, detailed and fast AI")
    quit(0 if failures==0 else 1)
