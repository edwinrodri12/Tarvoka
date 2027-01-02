extends SceneTree

const Board = preload("res://scripts/ui/TouchBoard.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const SaveStore = preload("res://scripts/core/SaveStore.gd")
const Orders = preload("res://scripts/ui/Battle3DOrders.gd")
const Hints = preload("res://scripts/core/TacticalHints.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    assert(ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch") == true) # Enables Android UI buttons; board filters synthetic mouse
    _check_direct_pending_turn_boundary()
    _check_cancelled_tactical_touch()
    var board = Board.new()
    board.size = Vector2(800, 640)
    board.ai_enabled = false
    root.add_child(board)
    assert(board.state["units"][0]["pos"] == Vector2i(1,2))
    board._tap(Vector2(120,200))
    assert(board.selected_id == "A")
    board._tap(Vector2(200,200))
    assert(board.state["units"][0]["pos"] == Vector2i(2,2))
    assert(board.state["units"][0]["moved"] and not board.state["units"][0]["acted"])
    board._tap(Vector2(200,200))
    assert(board.selected_id == "A") # Can still attack if an enemy becomes visible.
    assert(board.legal_action_hints()["moves"].is_empty()) # But cannot move twice.
    board._tap(Vector2(200,200))
    assert(board.selected_id == "")
    board._tap(Vector2(120,440))
    assert(board.selected_id == "B")
    board._tap(Vector2(120,440))
    assert(board.selected_id == "")
    assert(board.message == "Selección cancelada.")
    board.finish_turn()
    assert(board.state["faction"] == 1)
    board._tap(Vector2(200,200))
    assert(board.selected_id == "")
    # A touchscreen tap acts on release; a swipe must not select or move units.
    var gesture_board = Board.new()
    gesture_board.size = Vector2(800, 640)
    gesture_board.ai_enabled = false
    root.add_child(gesture_board)
    var touch_down := InputEventScreenTouch.new()
    touch_down.pressed = true
    touch_down.position = Vector2(120, 200)
    gesture_board._gui_input(touch_down)
    assert(gesture_board.selected_id == "")
    var touch_up := InputEventScreenTouch.new()
    touch_up.pressed = false
    touch_up.position = Vector2(120, 200)
    gesture_board._gui_input(touch_up)
    assert(gesture_board.selected_id == "A")
    # Godot synthesizes this mouse event after a touchscreen tap. It must not
    # deselect the unit or execute a second action on the board.
    var synthetic_click := InputEventMouseButton.new()
    synthetic_click.pressed = true
    synthetic_click.button_index = MOUSE_BUTTON_LEFT
    synthetic_click.device = InputEvent.DEVICE_ID_EMULATION
    synthetic_click.position = Vector2(120, 200)
    gesture_board._gui_input(synthetic_click)
    assert(gesture_board.selected_id == "A")
    # A genuine mouse click must remain supported for desktop play.
    var desktop_click := InputEventMouseButton.new()
    desktop_click.pressed = true
    desktop_click.button_index = MOUSE_BUTTON_LEFT
    desktop_click.device = 0 # Physical mouse input is not emulated
    desktop_click.position = Vector2(120, 200)
    gesture_board._gui_input(desktop_click)
    assert(gesture_board.selected_id == "")
    gesture_board._gui_input(touch_down)
    gesture_board._gui_input(touch_up)
    assert(gesture_board.selected_id == "A")
    gesture_board._gui_input(touch_down)
    touch_up.position = Vector2(200, 200)
    gesture_board._gui_input(touch_up)
    assert(gesture_board.selected_id == "A")
    assert(gesture_board.state["units"][0]["pos"] == Vector2i(1, 2))
    gesture_board._gui_input(touch_down)
    touch_up.position = Vector2(120, 200)
    gesture_board._gui_input(touch_up)
    assert(gesture_board.selected_id == "")
    # Moving away and returning must not count as a tap.
    gesture_board._gui_input(touch_down)
    var drag := InputEventScreenDrag.new()
    drag.index = 0
    drag.position = Vector2(220, 200)
    gesture_board._gui_input(drag)
    touch_up.position = Vector2(120, 200)
    gesture_board._gui_input(touch_up)
    assert(gesture_board.selected_id == "")
    # Any simultaneous second finger is a camera gesture, never an order.
    # After the second finger lifts, the remaining finger must also release
    # without tapping (otherwise a pinch could attack or move a unit).
    var other_down := InputEventScreenTouch.new()
    other_down.index = 1
    other_down.pressed = true
    other_down.position = Vector2(200, 200)
    var other_up := InputEventScreenTouch.new()
    other_up.index = 1
    other_up.pressed = false
    other_up.position = Vector2(200, 200)
    gesture_board._gui_input(touch_down)
    gesture_board._gui_input(other_down)
    gesture_board._gui_input(other_up)
    assert(gesture_board.touch_active)
    assert(gesture_board.selected_id == "")
    touch_up.position = Vector2(120, 200)
    gesture_board._gui_input(touch_up)
    assert(gesture_board.selected_id == "")
    gesture_board._gui_input(other_up)
    assert(gesture_board.selected_id == "")
    gesture_board._gui_input(touch_down)
    gesture_board._gui_input(touch_up)
    assert(gesture_board.selected_id == "A")
    gesture_board._gui_input(touch_down)
    gesture_board._gui_input(touch_up)
    assert(gesture_board.selected_id == "")
    # A touch outside the board must not select or move any unit.
    # With an 800x640 control, valid cells occupy [0,800) x [0,640).
    var edge_snapshot: Dictionary = gesture_board.state.duplicate(true)
    var edge_down := InputEventScreenTouch.new()
    edge_down.pressed = true
    edge_down.position = Vector2(800, 200)
    var edge_up := InputEventScreenTouch.new()
    edge_up.pressed = false
    edge_up.position = edge_down.position
    gesture_board._gui_input(edge_down)
    gesture_board._gui_input(edge_up)
    assert(gesture_board.selected_id == "")
    assert(gesture_board.state == edge_snapshot)
    edge_down.position = Vector2(-1, 200)
    edge_up.position = edge_down.position
    gesture_board._gui_input(edge_down)
    gesture_board._gui_input(edge_up)
    assert(gesture_board.selected_id == "")
    assert(gesture_board.state == edge_snapshot)
    gesture_board.queue_free()
    # Regression: the final enemy's defeat must be visible immediately.
    var duel = Board.new()
    duel.size = Vector2(800, 640)
    duel.ai_enabled = false
    root.add_child(duel)
    var units: Array = duel.state["units"].duplicate(true)
    units[0]["pos"] = Vector2i(1, 2)
    units[0]["attack"] = 10
    units[1]["hp"] = 0
    units[2]["pos"] = Vector2i(2, 2)
    units[2]["hp"] = 1
    units[3]["hp"] = 0
    duel.state = Session.start(units, duel.state["terrain"])
    duel._tap(Vector2(120, 200))
    duel._tap(Vector2(200, 200))
    assert(duel.state["winner"] == 0)
    assert(duel.message == "Victoria de %s." % preload("res://scripts/ui/FactionIdentity.gd").name_for(duel.state,0))
    duel.finish_turn()
    assert(duel.state["winner"] == 0)
    # Human vs AI: ending faction 0 turn triggers bounded AI actions and returns control.
    var vs_ai = Board.new()
    vs_ai.size = Vector2(800, 640)
    root.add_child(vs_ai)
    assert(vs_ai.ai_enabled)
    vs_ai.finish_turn()
    assert(vs_ai.state["faction"] == 0)
    var ai_acted := 0
    for unit in vs_ai.state["units"]:
        if int(unit["faction"]) == 1 and unit["pos"] != Vector2i(8, 2) and unit["pos"] != Vector2i(8, 5):
            ai_acted += 1
    assert(ai_acted > 0)
    assert(vs_ai.message == "Tu turno.")
    # Defensive AI entry: accidental calls on a human turn must be no-ops.
    var human_snapshot: Dictionary = vs_ai.state.duplicate(true)
    vs_ai._play_ai_turn()
    assert(vs_ai.state == human_snapshot)
    # P0-07: the pacing preference never changes authoritative decisions.
    for options in [[false,false,false,false],[true,true,true,false],[true,true,true,true]]:
        var fast = Board.new()
        var paced = Board.new()
        fast.size = Vector2(800,640)
        paced.size = fast.size
        root.add_child(fast)
        root.add_child(paced)
        fast.new_game(0,true,options[0],options[1],options[2],options[2],options[3])
        paced.state = fast.state.duplicate(true)
        paced.set_ai_detailed(true)
        var fast_actions: Array = []
        var paced_actions: Array = []
        var fast_phases: Array = []
        var paced_phases: Array = []
        fast.tactical_action_committed.connect(func(facts: Dictionary): fast_actions.append(facts.duplicate(true)))
        paced.tactical_action_committed.connect(func(facts: Dictionary): paced_actions.append(facts.duplicate(true)))
        fast.tactical_phase_completed.connect(func(side: int): fast_phases.append(side))
        paced.tactical_phase_completed.connect(func(side: int): paced_phases.append(side))
        fast.finish_turn()
        paced.finish_turn()
        assert(paced._ai_running)
        assert(int(paced.state["faction"]) == 1)
        var locked_state: Dictionary = paced.state.duplicate(true)
        paced.finish_turn()
        paced._tap(Vector2(120,200))
        assert(not paced.save_game("user://tarvoka_paced_partial_test.json"))
        assert(paced.state == locked_state)
        # Large delta still consumes at most one action per frame.
        paced._process(10.0)
        assert(paced_actions.size() <= 1)
        if options[3]:
            paced.set_ai_detailed(false)
        else:
            for frame in range(256):
                if not paced._ai_running:
                    break
                paced._process(1.0)
        assert(not paced._ai_running)
        assert(paced.state == fast.state)
        assert(paced_actions == fast_actions)
        assert(paced_phases == fast_phases)
        assert(paced.last_enemy_turn_report == fast.last_enemy_turn_report)
        assert(paced.last_economy_report == fast.last_economy_report)
        assert(paced.message == fast.message)
        var completed: Dictionary = paced.state.duplicate(true)
        paced._process(10.0)
        assert(paced.state == completed)
        fast.queue_free()
        paced.queue_free()
    # Fog presentation must not disclose hidden source, production or counts.
    var fog_board = Board.new()
    root.add_child(fog_board)
    fog_board.new_game(0,true,true)
    fog_board.set_isometric(true)
    var concealed: Dictionary = fog_board.state.duplicate(true)
    for unit in concealed["units"]:
        if int(unit["faction"]) == 0:
            unit["vision"] = 1
    var hidden_move: Dictionary = concealed.duplicate(true)
    for unit in hidden_move["units"]:
        if str(unit["id"]) == "X":
            unit["pos"] = Vector2i(7,2)
    var hidden_order := {"action":"move","unit_id":"X","state":hidden_move}
    assert(not Board._ai_action_observable(concealed,hidden_order))
    fog_board._record_move_effect(concealed,hidden_move,"X")
    assert(fog_board.motion_effects.is_empty())
    var visible_move: Dictionary = concealed.duplicate(true)
    for unit in visible_move["units"]:
        if str(unit["id"]) == "X":
            unit["pos"] = Vector2i(2,2)
    assert(Board._ai_action_observable(concealed,{"action":"move","unit_id":"X","state":visible_move}))
    fog_board._record_move_effect(concealed,visible_move,"X")
    assert(fog_board.motion_effects.is_empty()) # Never draw a hidden starting point.
    var hidden_attack: Dictionary = concealed.duplicate(true)
    for unit in hidden_attack["units"]:
        if str(unit["id"]) == "A":
            unit["hp"] = 7
    var shot := {"action":"attack","attacker_id":"X","defender_id":"A","state":hidden_attack,"counter_damage":2,"consumed_unit_id":"X"}
    assert(Board._ai_action_observable(concealed,shot))
    fog_board._record_attack_effect(concealed,shot,"X","A")
    assert(fog_board.combat_effects.size() == 1)
    var visible_impact: Dictionary = fog_board.combat_effects[0]
    assert(visible_impact["origin"] == Vector2i(-1,-1))
    assert(visible_impact["attacker_role"] == "")
    assert(visible_impact["counter_damage"] == 0 and not visible_impact["consumed"])
    assert(visible_impact["damage"] == 3)
    var produced: Dictionary = concealed.duplicate(true)
    produced["units"].append({"id":"new_hidden","faction":1,"pos":Vector2i(9,2),"hp":10})
    assert(not Board._ai_action_observable(concealed,{"action":"produce","state":produced}))
    fog_board.state = concealed
    fog_board.finish_turn()
    assert(fog_board.last_enemy_turn_report.begins_with("Turno enemigo finalizado. Inteligencia limitada por niebla."))
    assert(not fog_board.last_enemy_turn_report.to_lower().contains("refuerzos"))
    fog_board.queue_free()
    # Interruption/recovery: checkpoint at start of AI phase, not after an
    # arbitrary number of actions. Reopening must replay exactly once.
    var checkpoint_path := "user://tarvoka_paced_checkpoint_test.json"
    var checkpoint_fast = Board.new()
    var checkpoint_paced = Board.new()
    var checkpoint_recovered = Board.new()
    for checkpoint_board in [checkpoint_fast,checkpoint_paced,checkpoint_recovered]:
        root.add_child(checkpoint_board)
    checkpoint_fast.new_game(0,true,true,true,true,true,true)
    checkpoint_paced.state = checkpoint_fast.state.duplicate(true)
    checkpoint_paced.autosave_path = checkpoint_path
    checkpoint_paced.autosave_enabled = true
    checkpoint_paced.set_ai_detailed(true)
    checkpoint_fast.finish_turn()
    checkpoint_paced.finish_turn()
    var phase_start: Dictionary = SaveStore.load(checkpoint_path)
    assert(int(phase_start.get("faction",-1)) == 1)
    checkpoint_paced._process(1.0)
    assert(SaveStore.load(checkpoint_path) == phase_start)
    checkpoint_recovered.autosave_path = checkpoint_path
    checkpoint_recovered.set_ai_detailed(true)
    assert(checkpoint_recovered.resume_autosave())
    assert(not checkpoint_recovered._ai_running)
    assert(checkpoint_recovered.state == checkpoint_fast.state)
    for frame in range(256):
        if not checkpoint_paced._ai_running:
            break
        checkpoint_paced._process(1.0)
    assert(checkpoint_paced.state == checkpoint_fast.state)
    assert(SaveStore.load(checkpoint_path) == checkpoint_fast.state)
    # Replacing a running battle cancels all remaining paced work.
    checkpoint_paced.finish_turn()
    checkpoint_paced.autosave_enabled = false
    checkpoint_paced.new_game()
    var fresh_state: Dictionary = checkpoint_paced.state.duplicate(true)
    checkpoint_paced._process(10.0)
    assert(not checkpoint_paced._ai_running and checkpoint_paced.state == fresh_state)
    for checkpoint_board in [checkpoint_fast,checkpoint_paced,checkpoint_recovered]:
        checkpoint_board.queue_free()
    for suffix in ["",".bak",".tmp"]:
        if FileAccess.file_exists(checkpoint_path + suffix):
            DirAccess.remove_absolute(ProjectSettings.globalize_path(checkpoint_path + suffix))
    # Input ownership: a loaded computer turn must not accept human taps.
    var locked = Board.new()
    locked.size = Vector2(800, 640)
    root.add_child(locked)
    var computer_turn: Dictionary = Session.end_turn(locked.state)
    assert(computer_turn.get("valid", false))
    locked.state = computer_turn["state"]
    locked.selected_id = ""
    var before_tap: Dictionary = locked.state.duplicate(true)
    locked._tap(Vector2(120, 200)) # Human faction unit must also be blocked.
    assert(locked.selected_id == "")
    locked._tap(Vector2(680, 200)) # Computer faction unit cannot be selected by human.
    assert(locked.selected_id == "")
    assert(locked.state == before_tap)
    locked.queue_free()
    # Local two-player mode must still allow selecting faction 1 on its turn.
    board._tap(Vector2(680, 200))
    assert(board.selected_id == "X")
    board._tap(Vector2(680, 200))
    assert(board.selected_id == "")
    # Save and restore through board integration, including selection reset.
    var save_path := "user://tarvoka_touch_test.json"
    assert(board.save_game(save_path))
    var snapshot: Dictionary = board.state.duplicate(true)
    board.state["faction"] = 0
    board.selected_id = "A"
    assert(board.load_game(save_path))
    assert(board.state["faction"] == snapshot["faction"])
    assert(board.state["units"][0]["pos"] == snapshot["units"][0]["pos"])
    assert(board.selected_id == "")
    assert(not board.load_game("user://tarvoka_touch_missing_123456.json"))
    assert(board.state["faction"] == snapshot["faction"])
    # Loading an AI turn must not leave the player permanently locked out.
    var ai_save_path := "user://tarvoka_ai_resume_test.json"
    var ai_turn: Dictionary = Session.end_turn(vs_ai.state)
    assert(ai_turn.get("valid", false))
    assert(SaveStore.save(ai_turn["state"], ai_save_path))
    assert(vs_ai.load_game(ai_save_path))
    assert(int(vs_ai.state["faction"]) == 0 or int(vs_ai.state.get("winner", -1)) != -1)
    # A completed battle must display the victor and never start another AI turn.
    var finished_path := "user://tarvoka_finished_load_test.json"
    var finished: Dictionary = ai_turn["state"].duplicate(true)
    for unit in finished["units"]:
        if int(unit["faction"]) == 1:
            unit["hp"] = 0
    finished["winner"] = 0
    assert(SaveStore.save(finished, finished_path))
    assert(vs_ai.load_game(finished_path))
    assert(vs_ai.state["winner"] == 0)
    assert(vs_ai.message == "Victoria de %s." % preload("res://scripts/ui/FactionIdentity.gd").name_for(vs_ai.state,0))
    # Symmetry: restoring a completed victory for faction 2 must not trigger AI.
    var enemy_victory: Dictionary = ai_turn["state"].duplicate(true)
    for unit in enemy_victory["units"]:
        if int(unit["faction"]) == 0:
            unit["hp"] = 0
    enemy_victory["winner"] = 1
    assert(SaveStore.save(enemy_victory, finished_path))
    assert(vs_ai.load_game(finished_path))
    assert(int(vs_ai.state["winner"]) == 1)
    assert(vs_ai.message == "Victoria de %s." % preload("res://scripts/ui/FactionIdentity.gd").name_for(vs_ai.state,1))
    var terminal_snapshot: Dictionary = vs_ai.state.duplicate(true)
    vs_ai._tap(Vector2(680, 200))
    vs_ai.finish_turn()
    assert(vs_ai.state == terminal_snapshot)
    DirAccess.remove_absolute(ProjectSettings.globalize_path(finished_path))
    DirAccess.remove_absolute(ProjectSettings.globalize_path(ai_save_path))
    DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
    vs_ai.queue_free()
    duel.queue_free()
    board.queue_free()
    print("PASS touch board: touch/mouse dedup setting, selection, movement, consumed action, deselect, turn ownership")
    quit(0)

# Both hotseat owners exercise the real pending ticket and the stale-order
# path. Direct finish_turn must not silently cancel either kind of preview.
func _check_direct_pending_turn_boundary()->void:
    var board:Control=Board.new()
    board.autosave_enabled=false
    board.ai_enabled=false
    board.size=Vector2(800,640)
    root.add_child(board)
    board.require_order_confirmation=true
    var phases:Array=[]
    var listener:Callable=func(side:int): phases.append(side)
    board.tactical_phase_completed.connect(listener)
    var denied:=0
    for side in [0,1]:
        assert(int(board.state["faction"])==side and board.pending_order.is_empty())
        var chosen:String=""
        var cell:=Vector2i(-1,-1)
        for unit in board.state["units"]:
            if int(unit.get("faction",-1))!=side:
                continue
            var moves:Dictionary=Hints.for_unit(board.state,str(unit["id"]))["moves"]
            if not moves.is_empty():
                chosen=str(unit["id"])
                cell=moves.keys()[0]
                break
        assert(not chosen.is_empty())
        board.selected_id=chosen
        var quote:Dictionary=Orders.request_preview(board,Orders.legal_intent(board.state,chosen,cell))
        assert(Orders.owns_preview(board,quote))
        var state_ref:Dictionary=board.state
        var snapshot:Dictionary=state_ref.duplicate(true)
        var pending_ref:Dictionary=board.pending_order
        var pending_snapshot:Dictionary=pending_ref.duplicate(true)
        var phase_count:int=phases.size()
        var selected:String=board.selected_id
        var pan:Vector2=board.view_pan
        board.finish_turn()
        assert(board.state==snapshot and is_same(board.state,state_ref))
        assert(is_same(board.pending_order,pending_ref) and board.pending_order==pending_snapshot)
        assert(Orders.owns_preview(board,quote) and phases.size()==phase_count and board.selected_id==selected and board.view_pan==pan)
        denied+=1
        Orders.cancel_preview(board,quote)
        assert(board.pending_order.is_empty() and not Orders.owns_preview(board,quote))
        board.pending_order={"kind":"unknown","cell":"malformed"}
        pending_ref=board.pending_order
        pending_snapshot=pending_ref.duplicate(true)
        board.finish_turn()
        assert(board.state==snapshot and is_same(board.state,state_ref) and phases.size()==phase_count)
        assert(is_same(board.pending_order,pending_ref) and board.pending_order==pending_snapshot)
        assert(board.selected_id==selected and board.view_pan==pan)
        denied+=1
        board.cancel_prepared_order()
        var expected:Dictionary=Session.end_turn(snapshot)
        assert(expected.get("valid",false))
        board.finish_turn()
        assert(board.state==expected["state"] and board.pending_order.is_empty())
        assert(phases.size()==phase_count+1 and int(phases.back())==side)
    assert(denied==4 and phases==[0,1])
    board.tactical_phase_completed.disconnect(listener)
    board.free()
    print("PASS board pending turn boundary: four direct denials, exact tickets and two legal hotseat transitions")


func _send_touch(board: Control, index: int, point: Vector2, pressed: bool, cancelled: bool = false) -> void:
    var event := InputEventScreenTouch.new()
    event.index = index
    event.position = point
    event.pressed = pressed
    event.canceled = cancelled
    board._gui_input(event)

func _assert_touch_idle(board: Control) -> void:
    assert(not board.touch_active and board.touch_finger_index == -1)
    assert(board._touch_points.is_empty() and board._pinch_distance == 0.0)

# Real input handler: cancellation is not a release authorizing an order.
# Preserve existing selection/ticket so a later intentional tap can act.
func _check_cancelled_tactical_touch() -> void:
    var board: Control = Board.new()
    board.autosave_enabled = false
    board.ai_enabled = false
    board.size = Vector2(800,640)
    board.require_order_confirmation = true
    root.add_child(board)
    board.set_isometric(false)
    var initial: Dictionary = board.state.duplicate(true)
    var actions: Array = []
    board.tactical_action_committed.connect(func(facts: Dictionary): actions.append(facts.duplicate(true)))
    var origin := Vector2(120,200)
    var target := Vector2(200,200)
    # Cancel a press on a friendly unit without selecting it.
    _send_touch(board,3,origin,true)
    _send_touch(board,3,origin,false,true)
    _assert_touch_idle(board)
    assert(board.selected_id.is_empty() and board.state == initial)
    # A late release after cancel is not a fresh tap.
    _send_touch(board,3,origin,false)
    assert(board.selected_id.is_empty())
    _send_touch(board,3,origin,true)
    _send_touch(board,3,origin,false)
    assert(board.selected_id == "A")
    # Cancel before a movement preview.
    _send_touch(board,3,target,true)
    _send_touch(board,3,target,false,true)
    _assert_touch_idle(board)
    assert(board.selected_id == "A" and board.pending_order.is_empty())
    assert(board.state == initial and actions.is_empty())
    _send_touch(board,3,target,true)
    _send_touch(board,3,target,false)
    assert(board.pending_order.get("kind","") == "move")
    assert(board.pending_order.get("cell") == Vector2i(2,2))
    var ticket: Dictionary = board.pending_order
    var ticket_snapshot: Dictionary = ticket.duplicate(true)
    # Cancel the SAME target that would otherwise commit the pending move.
    _send_touch(board,3,target,true)
    _send_touch(board,3,target,false,true)
    _assert_touch_idle(board)
    assert(is_same(ticket,board.pending_order) and board.pending_order == ticket_snapshot)
    assert(board.state == initial and actions.is_empty())
    # Cancel either finger of a pinch. The surviving finger must never tap.
    for cancelled_index in [3,7]:
        _send_touch(board,3,target,true)
        _send_touch(board,7,Vector2(400,320),true)
        _send_touch(board,cancelled_index,target if cancelled_index == 3 else Vector2(400,320),false,true)
        var remaining: int = 7 if cancelled_index == 3 else 3
        assert(board.touch_active and board.touch_cancelled and board._touch_points.size() == 1)
        _send_touch(board,remaining,target if remaining == 3 else Vector2(400,320),false)
        _assert_touch_idle(board)
        assert(is_same(ticket,board.pending_order) and board.pending_order == ticket_snapshot)
        assert(board.state == initial and actions.is_empty())
    # Fresh intentional confirmation works exactly once after cancellations.
    _send_touch(board,3,target,true)
    _send_touch(board,3,target,false)
    _assert_touch_idle(board)
    assert(board.pending_order.is_empty() and board.state["units"][0]["pos"] == Vector2i(2,2))
    assert(actions.size() == 1)
    var committed: Dictionary = board.state.duplicate(true)
    _send_touch(board,3,target,false)
    _send_touch(board,3,target,false,true)
    assert(board.state == committed and actions.size() == 1)
    board.free()
    print("PASS canceled tactical touch: selection, preview, confirmation, two pinch cancellations and single legal commit")
