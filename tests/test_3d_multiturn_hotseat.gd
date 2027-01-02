extends SceneTree

const Storage = preload("res://tests/helpers/ExternalQaProfile.gd")

# End-to-end Godot 3D multi-turn regression, including the local second side.
# No mocking of movement/combat outcomes. The authoritative battle engine
# handles every committed turn and order.
const Hints = preload("res://scripts/core/TacticalHints.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Orders = preload("res://scripts/ui/Battle3DOrders.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const SiteInteraction = preload("res://scripts/ui/SiteInteractionData.gd")

func _initialize() -> void:
    call_deferred("_run")

func _check_visible_units(view: Control, state: Dictionary, side: int) -> void:
    assert(view._viewing_side == side)
    assert(int(view._scene.get_meta("viewer",-1)) == side)
    var sight: Dictionary = Visibility.visible_cells(state,side)
    for unit in state.get("units",[]):
        if not unit is Dictionary or int(unit.get("hp",0)) <= 0:
            continue
        var id: String = str(unit.get("id",""))
        var on_map: bool = view._scene.get_node_or_null("Unidad3D_%s" % id) != null
        var friendly: bool = int(unit.get("faction",-1)) == side
        # No opponent's hidden unit can be rendered or clicked in the 3D map.
        assert(on_map == (friendly or sight.has(unit.get("pos"))))
        if not friendly and not sight.has(unit.get("pos")):
            assert(Orders.visible_friends(state,unit["pos"]).is_empty())

func _exercise_side(main: Control, side: int) -> void:
    var board: Control = main.board
    var view: Control = main.battle_3d_view
    var hud: Control = view.immersive_hud
    assert(int(board.state["faction"]) == side)
    assert(view._immersive_mode and view.visible)
    assert(Orders.can_control(board))
    _check_visible_units(view,board.state,side)
    assert(hud.last_viewer == side)
    assert(hud.faction_crest.texture != null)
    assert(not hud.end_turn_button.disabled)
    var baseline: Dictionary = board.state.duplicate(true)

    # Camera/zoom/ranges are visual-only gestures, even while fog is active.
    var yaw_before: float = view._yaw
    var size_before: float = view._camera_size
    view._rotate_camera()
    assert(not is_equal_approx(view._yaw,yaw_before))
    view._zoom_in()
    assert(view._camera_size < size_before)
    view._zoom_out()
    view._toggle_ranges()
    view._toggle_ranges()
    assert(board.state == baseline)

    var chosen: Dictionary = {}
    var target := Vector2i(-1,-1)
    for unit in baseline["units"]:
        if not unit is Dictionary or int(unit.get("faction",-1)) != side:
            continue
        var valid: Dictionary = Hints.for_unit(baseline,str(unit.get("id",""))).get("moves",{})
        if not valid.is_empty():
            chosen = unit
            target = valid.keys()[0]
            break
    assert(not chosen.is_empty() and target.x >= 0)
    var start: Vector2i = chosen["pos"]
    assert(view.tap_battle_cell(start))
    assert(board.selected_id == str(chosen["id"]))
    assert(hud.unit_panel.visible)
    _check_external_pending_return(main,view,str(chosen["id"]),start,target)
    assert(view.visible and board.selected_id==str(chosen["id"]))
    assert(hud.unit_panel.visible)
    assert(view.tap_battle_cell(target))
    assert(hud.order_panel.visible and board.state == baseline)
    assert(view._cursor.material_override.albedo_color == Color("#5BD8FF"))
    hud.order_cancel.pressed.emit()
    assert(board.pending_order.is_empty())
    assert(board.selected_id == str(chosen["id"]))
    assert(board.state == baseline)
    assert(view.tap_battle_cell(target))
    assert(board.state == baseline)
    assert(view.tap_battle_cell(target))
    assert(board.pending_order.is_empty())
    assert(board.state != baseline)
    assert(int(board.state["faction"]) == side)
    var landed := false
    for unit in board.state["units"]:
        if unit is Dictionary and str(unit.get("id","")) == str(chosen["id"]):
            landed = unit["pos"] == target
    assert(landed)
    _check_visible_units(view,board.state,side)

# Both sides exercise an external quote with and without a retired local
# predecessor. Real 2D cancellation is the only way this view relinquishes it.
func _check_external_pending_return(main:Control,view:Control,uid:String,origin:Vector2i,target:Vector2i)->void:
    var board:Control=main.board
    var hud:Control=view.immersive_hud
    var baseline:Dictionary=board.state.duplicate(true)
    var turn_signals:Array=[]
    var production_signals:Array=[]
    var listener:Callable=func(): turn_signals.append(true)
    var production_listener:Callable=func(cell:Vector2i): production_signals.append(cell)
    view.end_turn_requested.connect(listener)
    view.site_production_requested.connect(production_listener)
    for replace_local in [false,true]:
        assert(board.pending_order.is_empty() and view._order_quote.is_empty())
        assert(board.selected_id==uid)
        if replace_local:
            assert(view.tap_battle_cell(target))
            assert(Orders.owns_preview(board,view._order_quote))
        # Establish a real unchanged-key baseline. Replacing the ticket
        # with equal content must invalidate UI without rebuilding scene.
        var sync_key:int=hash([board.state,board.selected_id,board.pending_order])
        view.sync_live_battle(sync_key)
        assert(not view._live_external_pending)
        var external:Dictionary=Orders.request_preview(board,Orders.legal_intent(board.state,uid,target))
        assert(Orders.owns_preview(board,external) and not Orders.owns_preview(board,view._order_quote))
        var pending_ref:Dictionary=board.pending_order
        var pending_before:Dictionary=pending_ref.duplicate(true)
        var scene_id:int=view._scene.get_instance_id()
        var camera:Vector3=view._look_at
        var selection:String=board.selected_id
        # A modal may have been open before an external order arrived.
        view.building_info_panel.show()
        view.unit_detail_panel.show()
        var next_key:int=hash([board.state,board.selected_id,board.pending_order])
        if replace_local:
            assert(next_key==sync_key)
        view.sync_live_battle(next_key)
        assert(view._live_external_pending and view._order_quote.is_empty())
        assert(not view.building_info_panel.visible and not view.unit_detail_panel.visible)
        view._open_3d_unit_detail(uid)
        assert(not view.unit_detail_panel.visible)
        assert(hud.order_panel.visible and hud.order_cancel.disabled)
        assert(hud.order_title.text=="ORDEN EN OTRA VISTA" and hud.order_detail.text=="Pendiente en otra pantalla.")
        assert(hud.order_detail.tooltip_text.is_empty() and hud.order_cancel.tooltip_text.contains("otra pantalla"))
        assert(not hud.attack_target_button.visible and not hud.camp_confirm_button.visible)
        assert(not hud.camp_action_button.visible and not view._choose_unit_button.visible and not view._move_here_button.visible)
        assert(hud.end_turn_button.disabled and not view._confirm_order_button.visible)
        # Even direct signals or methods cannot bypass the presentation lock.
        hud.end_turn_button.pressed.emit()
        assert(turn_signals.is_empty())
        # Prove a real friendly factory would otherwise authorize the
        # production navigation. Invalid/hidden sites cannot satisfy this.
        var factories_checked:=0
        for site in board.state["economy"]["sites"]:
            if site.get("kind")=="factory" and int(site.get("owner",-1))==view._viewing_side:
                assert(bool(SiteInteraction.describe(board.state,site["pos"],view._viewing_side).get("production",false)))
                view._request_3d_site_production(site["pos"])
                assert(view.visible and production_signals.is_empty())
                factories_checked+=1
        assert(factories_checked==1)
        assert(not view._select_3d_unit(uid))
        assert(not view._preview_3d_intent(Orders.legal_intent(board.state,uid,target)))
        assert(not view.tap_battle_cell(target))
        assert(not view.tap_battle_cell(origin))
        hud.order_cancel.pressed.emit()
        hud.end_turn_button.pressed.emit()
        assert(turn_signals.is_empty() and view._order_quote.is_empty())
        assert(board.state==baseline and board.selected_id==selection)
        assert(is_same(board.pending_order,pending_ref) and board.pending_order==pending_before and Orders.owns_preview(board,external))
        assert(view._scene.get_instance_id()==scene_id and view._look_at.is_equal_approx(camera))
        view.close_view()
        assert(not view.visible and Orders.owns_preview(board,external) and is_same(board.pending_order,pending_ref))
        var classic:Control=main.immersive_battle_hud
        classic.refresh_from_board()
        assert(classic.order_panel.visible and not classic.order_cancel.disabled)
        classic.order_cancel.pressed.emit()
        assert(board.pending_order.is_empty() and not Orders.owns_preview(board,external))
        assert(board.state==baseline and board.selected_id==uid)
        main._open_battle_3d()
        assert(view.visible and view._order_quote.is_empty())
        assert(not hud.order_panel.visible and not hud.order_cancel.disabled)
        assert(not view._live_external_pending and production_signals.is_empty())
        assert(not hud.end_turn_button.disabled)
        assert(board.selected_id==uid and board.state==baseline)
    # An external owner may discard its own ticket without a view change.
    # Refresh the visible controls automatically; do not strand a stale
    # local quote or require an extra tap to regain control.
    assert(view.tap_battle_cell(target))
    var old:Dictionary=view._order_quote.duplicate(true)
    var same_key:int=hash([board.state,board.selected_id,board.pending_order])
    view.sync_live_battle(same_key)
    var external:Dictionary=Orders.request_preview(board,Orders.legal_intent(board.state,uid,target))
    assert(Orders.owns_preview(board,external) and not Orders.owns_preview(board,old))
    assert(hash([board.state,board.selected_id,board.pending_order])==same_key)
    view.sync_live_battle(same_key)
    assert(view._live_external_pending and view._order_quote.is_empty())
    var unchanged_scene:int=view._scene.get_instance_id()
    var unchanged_camera:Vector3=view._look_at
    Orders.cancel_preview(board,external)
    view.sync_live_battle(hash([board.state,board.selected_id,board.pending_order]))
    assert(not view._live_external_pending and not hud.order_cancel.disabled)
    assert(not hud.order_panel.visible and not hud.end_turn_button.disabled)
    assert(board.pending_order.is_empty() and board.state==baseline and board.selected_id==uid)
    assert(view._scene.get_instance_id()==unchanged_scene and view._look_at.is_equal_approx(unchanged_camera))
    # A local 3D quote can also be cancelled by the shared board authority.
    # No external order exists in this case, but the stale local reference
    # would otherwise keep end-turn blocked despite an empty HUD panel.
    assert(view.tap_battle_cell(target))
    assert(Orders.owns_preview(board,view._order_quote))
    view.sync_live_battle(hash([board.state,board.selected_id,board.pending_order]))
    var locally_cancelled:Dictionary=view._order_quote.duplicate(true)
    board.cancel_prepared_order()
    assert(not Orders.owns_preview(board,locally_cancelled) and board.pending_order.is_empty())
    view.sync_live_battle(hash([board.state,board.selected_id,board.pending_order]))
    assert(view._order_quote.is_empty() and not view._live_external_pending)
    assert(not hud.order_panel.visible and not hud.end_turn_button.disabled)
    assert(not view._confirm_order_button.visible and not view._cancel_order_button.visible)
    assert(board.state==baseline and board.selected_id==uid)
    assert(view._scene.get_instance_id()==unchanged_scene and view._look_at.is_equal_approx(unchanged_camera))
    view.end_turn_requested.disconnect(listener)
    view.site_production_requested.disconnect(production_listener)

func _test_attack(main: Control) -> void:
    var board: Control = main.board
    var view: Control = main.battle_3d_view
    var hud: Control = view.immersive_hud
    assert(int(board.state["faction"]) == 0)
    var base: Dictionary = board.state.duplicate(true)
    var attacker: Dictionary = {}
    for unit in base.get("units",[]):
        if unit is Dictionary and str(unit.get("id","")) == "A":
            attacker = unit
    assert(not attacker.is_empty())
    # Test-only placement of X immediately next to A, checked for legality
    # by TacticalHints before issuing any order through the live game.
    var attack_cell := Vector2i(-1,-1)
    var attack_fixture: Dictionary = {}
    for offset in [Vector2i(1,0),Vector2i(0,1),
            Vector2i(-1,0),Vector2i(0,-1)]:
        var cell: Vector2i = attacker["pos"]+offset
        if not Rules.inside(cell,base.get("terrain",[])):
            continue
        var occupied_by_friend := false
        for unit in base["units"]:
            if unit is Dictionary and int(unit.get("faction",-1)) == 0 and unit.get("pos") == cell:
                occupied_by_friend = true
        if occupied_by_friend:
            continue
        var fixture: Dictionary = base.duplicate(true)
        for unit in fixture["units"]:
            if unit is Dictionary and str(unit.get("id","")) == "X":
                unit["pos"] = cell
        fixture = Visibility.update_exploration(fixture)
        if Hints.for_unit(fixture,"A").get("attacks",{}).has(cell):
            attack_cell = cell
            attack_fixture = fixture
            break
    assert(attack_cell.x >= 0)
    board.state = attack_fixture
    board.cancel_selection()
    view._refresh_from_board()
    assert(view.tap_battle_cell(attacker["pos"]))
    var before: Dictionary = board.state.duplicate(true)
    assert(view.tap_battle_cell(attack_cell))
    assert(hud.order_panel.visible and hud.order_title.text.contains("ATACAR"))
    assert(view._cursor.material_override.albedo_color == Color("#F76A60"))
    assert(board.state == before)
    assert(view.tap_battle_cell(attack_cell))
    assert(board.state != before)
    var initial_hp := 0
    var current_hp := 0
    for unit in before["units"]:
        if unit is Dictionary and str(unit.get("id","")) == "X":
            initial_hp = int(unit.get("hp",0))
    for unit in board.state["units"]:
        if unit is Dictionary and str(unit.get("id","")) == "X":
            current_hp = int(unit.get("hp",0))
    assert(current_hp < initial_hp)
    assert(board.pending_order.is_empty())

func _run() -> void:
    if not Storage.begin(["user://tarvoka_autosave_v1.json", "user://tarvoka_battle_v1.json", "user://tarvoka_display_preferences_v1.cfg"]):
        push_error("3d_multiturn_hotseat QA requires a pre-start isolated profile; use tools/run_isolated_godot_qa.py")
        quit(1)
        return
    var main: Control = load("res://scenes/Main.tscn").instantiate()
    root.add_child(main)
    await process_frame
    main.board.autosave_enabled = false
    main.board.ai_enabled = false
    main.board.require_order_confirmation = true
    main.board.new_game(0,false,true,false,false,true,false,0,0,Vector2i(10,8))
    main._open_battle_3d()
    var view: Control = main.battle_3d_view
    assert(view.visible)
    _exercise_side(main,0)
    view.immersive_hud.end_turn_button.pressed.emit()
    assert(int(main.board.state["faction"]) == 1)
    assert(view.visible and view._viewing_side == 1)
    _exercise_side(main,1)
    view.immersive_hud.end_turn_button.pressed.emit()
    assert(int(main.board.state["faction"]) == 0)
    assert(view.visible and view._viewing_side == 0)
    _test_attack(main)
    view.close_view()
    assert(not view.visible)
    main.queue_free()
    await process_frame
    print("PASS 3D external order sync: four returns, two external and two local releases, equal-hash replacement and modal isolation")
    print("PASS 3D external order return: four exact tickets, read-only 3D controls and 2D cancellation across both sides")
    print("PASS TARVOKA 3D multi-turn hotseat: both sides, own fog, camera gestures, safe movement, attack, round trip")
    if not Storage.finish():
        push_error("3d_multiturn_hotseat QA profile changed during test")
        quit(1)
        return
    print("PASS 3d_multiturn_hotseat profile isolation: temporary player data preserved through native scene lifecycle")
    quit(0)
