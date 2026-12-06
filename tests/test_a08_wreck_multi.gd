extends "res://tests/test_a08_live_battle_actions.gd"

# Two confirmed public defeats in the same view, with staggered timers.
# No manufactured mesh, no scene reopening between the two attacks.
func _run() -> void:
    root.size=Vector2i(1152,648)
    var board:=Board.new()
    board.ai_enabled=false
    board.autosave_enabled=false
    root.add_child(board)
    board.state=fixture()
    board.require_order_confirmation=true
    for spec in [["K1","E1",Vector2i(6,6),Vector2i(7,6)],["K2","E2",Vector2i(2,6),Vector2i(3,6)]]:
        board.state["units"].append(Roles.make_unit(spec[0],0,spec[2],"fighter"))
        var enemy:Dictionary=Roles.make_unit(spec[1],1,spec[3],"bomber")
        enemy["hp"]=1
        board.state["units"].append(enemy)
    var view:=View.new()
    root.add_child(view)
    view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    await process_frame
    check(prepare(view,board,"K1",Vector2i(7,6),"attack"),"first legal defeat")
    var first:=aircraft(view,"E1")
    var expected:Dictionary=Session.attack(board.state.duplicate(true),"K1","E1")
    view.call("_confirm_3d_order")
    var scene:=view.get("_scene") as Node3D
    var wrecks:=scene.get_node_or_null("A08_CrashEffects") as Terrain.BomberWrecks
    check(board.state==expected.get("state",{}) and wrecks!=null and wrecks.count()==1 and is_instance_valid(first) and first.get_parent()==wrecks,"first real defeat identity")
    if failures>0:
        quit(1)
        return
    wrecks.set_process(false)
    wrecks.advance(0.70)
    var first_position:Vector3=first.position
    # Selection/quote in the existing live scene preserves the first FX.
    check(Orders.select(board,"K2"),"second friendly selection")
    var intent:Dictionary=Orders.legal_intent(board.state,"K2",Vector2i(3,6))
    check(intent.get("kind")=="attack" and bool(view.call("_preview_3d_intent",intent)),"second legal quote")
    var second:=aircraft(view,"E2")
    expected=Session.attack(board.state.duplicate(true),"K2","E2")
    view.call("_confirm_3d_order")
    scene=view.get("_scene") as Node3D
    wrecks=scene.get_node_or_null("A08_CrashEffects") as Terrain.BomberWrecks
    check(board.state==expected.get("state",{}),"second action exact authority")
    check(wrecks!=null and wrecks.count()==2 and is_instance_valid(first) and is_instance_valid(second),"two real wrecks coexist")
    if failures>0:
        quit(1)
        return
    check(first.get_parent()==wrecks and second.get_parent()==wrecks and first!=second,"one controller owns both old models")
    check(first.position.is_equal_approx(first_position) and first.visible and second.visible and Art.stage(first)==4 and Art.stage(second)<4,"first timer preserved; second visible lead-in starts independently")
    check(scene.find_children("A08_CrashEffects*","",false,false).size()==1,"one controller only")
    wrecks.set_process(false)
    wrecks.advance(0.60)
    check(first.visible and second.visible and first.position.y<second.position.y,"staggered descent")
    wrecks.advance(0.71)
    check(wrecks.count()==1,"first expires independently")
    await process_frame
    check(not is_instance_valid(first) and is_instance_valid(second),"expired mesh freed, second lives")
    if not is_instance_valid(second):
        quit(1)
        return
    # Reopen the same board explicitly: this is not a same-board refresh.
    # Even a byte-identical state must not inherit transient presentation.
    wrecks.set_process(false)
    var unchanged:Dictionary=board.state.duplicate(true)
    check(bool(view.call("open_from_board",board)),"explicit reopen")
    scene=view.get("_scene") as Node3D
    check(not is_instance_valid(second) and scene.get_node_or_null("A08_CrashEffects")==null,"explicit reopen discards old effect")
    check(board.state==unchanged,"no state mutation")
    view.queue_free()
    board.queue_free()
    await process_frame
    if failures==0:
        print("PASS A08 MULTIPLE WRECKS: two real defeats, one controller, staggered expiry, explicit reopen")
    quit(0 if failures==0 else 1)
