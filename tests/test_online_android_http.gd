extends SceneTree
# Real HTTPRequest client against an isolated Python loopback QA fixture.
# No external services, provider tokens or actual database.
const Controller = preload("res://scripts/online/OnlineSessionControllerV1.gd")
const A := "00000000-0000-0000-0000-000000000001"
const M := "00000000-0000-0000-0000-000000000003"

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var args := OS.get_cmdline_user_args()
    assert(args.size()==1)
    var controller = Controller.new()
    root.add_child(controller)
    assert(controller.attach_session(args[0],A,"qa.token.one",true))
    assert(controller.refresh_profile())
    var reply: Array=await controller.operation_result
    assert(reply[0]=="profile" and reply[1]["ok"])
    assert(controller.profile()["handle"]=="player_a")
    assert(controller.refresh_inbox("matches"))
    reply=await controller.operation_result
    assert(reply[0]=="inbox" and reply[1]["ok"])
    assert(controller.inbox("matches").size()==1)
    assert(controller.open_match(M))
    reply=await controller.operation_result
    assert(reply[0]=="view" and reply[1]["ok"] and controller.can_order())
    assert(controller.current_view()["revision"]==0)

    # The fixture records a committed turn but deliberately returns HTTP 503.
    assert(controller.send_order("end_turn"))
    reply=await controller.operation_result
    assert(reply[0]=="submit" and not reply[1]["ok"])
    var pending: Dictionary=controller.pending_order()
    assert(not pending.is_empty() and not controller.can_order())

    # Same authenticated actor and origin, renewed token; exact pending
    # request must survive. No new request ID or optimistic state mutation.
    assert(controller.attach_session(args[0],A,"qa.token.two",true))
    assert(controller.pending_order()==pending)
    assert(controller.retry_order())
    reply=await controller.operation_result
    assert(reply[0]=="submit" and reply[1]["ok"])
    assert(controller.pending_order().is_empty() and not controller.can_order())
    assert(controller.refresh_match())
    reply=await controller.operation_result
    assert(reply[0]=="view" and reply[1]["ok"])
    assert(controller.current_view()["revision"]==1)
    assert(controller.current_view()["active_seat"]==1 and not controller.can_order())

    # Redirect must not forward Authorization to any other path or origin.
    assert(controller.refresh_profile())
    reply=await controller.operation_result
    assert(reply[0]=="profile" and not reply[1]["ok"])
    assert(controller.has_session())
    assert(controller.refresh_profile())
    reply=await controller.operation_result
    assert(reply[0]=="profile" and reply[1]["code"]=="unauthorized")
    assert(not controller.has_session() and not controller.refresh_inbox("matches"))
    controller.logout()
    assert(controller.profile().is_empty() and controller.inbox("matches").is_empty() and controller.current_view().is_empty())
    controller.queue_free()
    await process_frame
    print("PASS Android online HTTP: session renewal, exact retry, redirect rejection and expiry")
    quit(0)
