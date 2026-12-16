extends SceneTree
const State=preload("res://scripts/online/OnlineRoomsStateV1.gd")
const Protocol=preload("res://scripts/online/OnlineClientProtocolV1.gd")
const Controller=preload("res://scripts/online/OnlineSessionControllerV1.gd")
const A="00000000-0000-0000-0000-000000000001"
const B="00000000-0000-0000-0000-000000000002"
const I="00000000-0000-0000-0000-000000000003"

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    assert(Protocol.build("rooms_recover")["path"]=="/v1/rooms/active")
    assert(Protocol.build("rooms_recover",{"actor":B}).is_empty())
    var s=State.new()
    var ticket: Dictionary={"id":I,"template":"plain","mode":"quick"}
    assert(s.accept_recovery({"ok":true,"ticket":ticket}))
    assert(s.pending() and s.create_request("plain","quick")==ticket)
    assert(s.accept_recovery({"ok":true,"ticket":null}) and s.ticket()==ticket)
    var forged:=ticket.duplicate(true)
    forged["actor"]=B
    assert(not s.accept_recovery({"ok":true,"ticket":forged}))
    assert(s.ticket()==ticket)
    var session=Controller.new()
    root.add_child(session)
    assert(session.configure_test_journal("user://recovery_qa_"+Protocol.new_uuid()))
    assert(session.attach_session("https://online.example.invalid",A,"qa.token.one"))
    session._completed("rooms_recover",{},{"ok":true,"ticket":ticket})
    assert(session.rooms_ticket()==ticket)
    session.logout()
    assert(session.rooms_ticket().is_empty())
    assert(session.attach_session("https://online.example.invalid",B,"qa.token.two"))
    session._completed("rooms_recover",{},{"ok":true,"ticket":null})
    assert(session.rooms_ticket().is_empty())
    session.queue_free()
    await process_frame
    print("PASS room recovery client: authoritative ticket, retry identity and account isolation")
    quit(0)
