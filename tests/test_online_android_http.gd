extends SceneTree
# Two independent Godot processes use the same isolated pending journal.
const Controller = preload("res://scripts/online/OnlineSessionControllerV1.gd")
const A := "00000000-0000-0000-0000-000000000001"
const M := "00000000-0000-0000-0000-000000000003"

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var args := OS.get_cmdline_user_args()
    assert(args.size()==3 and args[2] in ["first","recover"])
    var controller = Controller.new()
    root.add_child(controller)
    assert(controller.configure_test_journal(args[1]))
    if args[2]=="first":
        assert(controller.attach_session(args[0],A,"qa.token.one",true))
        assert(controller.refresh_profile())
        var reply: Array=await controller.operation_result
        assert(reply[0]=="profile" and reply[1]["ok"])
        assert(controller.refresh_inbox("matches"))
        reply=await controller.operation_result
        assert(reply[0]=="inbox" and reply[1]["ok"])
        assert(controller.open_match(M))
        reply=await controller.operation_result
        assert(reply[0]=="view" and reply[1]["ok"] and controller.can_order())
        assert(controller.send_order("end_turn"))
        reply=await controller.operation_result
        assert(reply[0]=="submit" and not reply[1]["ok"])
        assert(not controller.pending_order().is_empty() and not controller.can_order())
        # Exit without resolving the order; a new process must recover it.
        controller.queue_free()
        await process_frame
        print("PASS Android journal phase one: ambiguous order persisted")
        quit(0)
        return
    assert(controller.attach_session(args[0],A,"qa.token.two",true))
    assert(not controller.pending_order().is_empty() and controller.current_view().is_empty())
    assert(not controller.can_order() and not controller.journal_blocked())
    assert(controller.retry_order())
    var reply: Array=await controller.operation_result
    assert(reply[0]=="submit" and reply[1]["ok"])
    assert(controller.pending_order().is_empty() and not controller.can_order())
    assert(controller.refresh_match())
    reply=await controller.operation_result
    assert(reply[0]=="view" and reply[1]["ok"])
    assert(controller.current_view()["revision"]==1)
    assert(controller.current_view()["active_seat"]==1 and not controller.can_order())
    assert(controller.refresh_profile())
    reply=await controller.operation_result
    assert(reply[0]=="profile" and not reply[1]["ok"])
    assert(controller.has_session())
    assert(controller.refresh_profile())
    reply=await controller.operation_result
    assert(reply[0]=="profile" and reply[1]["code"]=="unauthorized")
    assert(not controller.has_session() and not controller.refresh_inbox("matches"))
    assert(controller.current_view().is_empty())
    controller.logout()
    assert(controller.profile().is_empty() and controller.inbox("matches").is_empty())
    controller.queue_free()
    await process_frame
    print("PASS Android journal phase two: restart recovery, redirect rejection and expiry")
    quit(0)
