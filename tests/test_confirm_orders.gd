extends SceneTree

const Board = preload("res://scripts/ui/TouchBoard.gd")
const Session = preload("res://scripts/core/BattleSession.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var board = Board.new()
    board.size = Vector2(800, 640)
    board.ai_enabled = false
    board.require_order_confirmation = true
    root.add_child(board)
    var original: Dictionary = board.state.duplicate(true)

    board._tap(Vector2(120, 200)) # Friendly A
    assert(board.selected_id == "A")
    board._tap(Vector2(200, 200)) # Legal movement to (2,2) previews only
    assert(board.state == original)
    assert(board.pending_order["kind"] == "move")
    assert(board.pending_order["cell"] == Vector2i(2, 2))
    assert(board.message.contains("Confirmar orden"))
    var pending_ref:Dictionary=board.pending_order
    var pending_snapshot:Dictionary=pending_ref.duplicate(true)
    var state_ref:Dictionary=board.state
    var denied:=0
    for mode in ["campaign","ai","compare"]:
        board.campaign_locked=mode=="campaign"
        board._ai_running=mode=="ai"
        board.compare_mode=mode=="compare"
        assert(not board.confirm_pending_order())
        assert(is_same(board.state,state_ref) and board.state==original)
        assert(is_same(board.pending_order,pending_ref) and board.pending_order==pending_snapshot)
        assert(board.selected_id=="A")
        denied+=1
    board.campaign_locked=false
    board._ai_running=false
    board.compare_mode=false
    assert(denied==3 and board.confirm_pending_order())
    print("PASS direct confirmation context: campaign, AI and comparison retain exact pending order until recovery")
    assert(board.state["units"][0]["pos"] == Vector2i(2, 2))
    assert(board.selected_id == "")
    assert(board.pending_order.is_empty())
    assert(not board.confirm_pending_order())

    # A different tap updates the preview, never executes the first target.
    board.new_game()
    var initial: Dictionary = board.state.duplicate(true)
    board._tap(Vector2(120, 200))
    board._tap(Vector2(200, 200))
    board._tap(Vector2(280, 200)) # New destination (3,2)
    assert(board.state == initial)
    assert(board.pending_order["cell"] == Vector2i(3, 2))
    board.cancel_selection()
    assert(board.pending_order.is_empty())
    assert(board.state == initial)

    # Tap the same valid destination twice: confirm without sidebar button.
    board._tap(Vector2(120, 200))
    board._tap(Vector2(200, 200))
    board._tap(Vector2(200, 200))
    assert(board.state["units"][0]["pos"] == Vector2i(2, 2))

    # Enemy target also requires a preview, and uses the authoritative combat.
    board.new_game()
    var near_units: Array = board.state["units"].duplicate(true)
    near_units[2]["pos"] = Vector2i(2, 2)
    board.state = Session.start(near_units, board.state["terrain"])
    var near_snapshot: Dictionary = board.state.duplicate(true)
    board._tap(Vector2(120, 200))
    board._tap(Vector2(200, 200))
    assert(board.pending_order["kind"] == "attack")
    assert(board.message.contains("-5"))
    assert(board.state == near_snapshot)
    board._tap(Vector2(200, 200))
    assert(board.state["units"][2]["hp"] == 3)
    assert(board.pending_order.is_empty())

    # Stale targets are revalidated at confirmation, never an implicit attack.
    board.new_game()
    near_units = board.state["units"].duplicate(true)
    near_units[2]["pos"] = Vector2i(2, 2)
    board.state = Session.start(near_units, board.state["terrain"])
    board._tap(Vector2(120, 200))
    board._tap(Vector2(200, 200))
    board.state["units"][2]["pos"] = Vector2i(8, 2) # Enemy moved by another action
    var before_reject: Dictionary = board.state.duplicate(true)
    assert(not board.confirm_pending_order())
    assert(board.state == before_reject)
    assert(board.pending_order.is_empty())

    # Turn transition is denied until the player explicitly resolves the
    # prepared order. Retain the exact reference, not just equal contents.
    board.new_game()
    board._tap(Vector2(120, 200))
    board._tap(Vector2(200, 200))
    assert(not board.pending_order.is_empty())
    var staged_ref:Dictionary=board.pending_order
    var staged_snapshot:Dictionary=staged_ref.duplicate(true)
    var turn_ref:Dictionary=board.state
    var turn_snapshot:Dictionary=turn_ref.duplicate(true)
    var actor:String=board.selected_id
    var inspected:Vector2i=board.inspected_cell
    board.finish_turn()
    assert(is_same(board.state,turn_ref) and board.state==turn_snapshot)
    assert(is_same(board.pending_order,staged_ref) and board.pending_order==staged_snapshot)
    assert(board.selected_id==actor and board.inspected_cell==inspected)
    assert(board.message.contains("Confirma o cancela"))
    board.cancel_prepared_order()
    assert(board.pending_order.is_empty() and board.state==turn_snapshot)
    var expected:Dictionary=Session.end_turn(turn_snapshot)
    assert(expected.get("valid",false))
    board.finish_turn()
    assert(board.pending_order.is_empty() and board.state==expected["state"])
    assert(board.selected_id.is_empty())
    print("PASS staged order turn boundary: exact pending identity, explicit cancellation and legal turn")

    board.queue_free()
    print("PASS staged orders: movement, same-target confirm, attack, cancel, stale target and turn reset")
    quit(0)
