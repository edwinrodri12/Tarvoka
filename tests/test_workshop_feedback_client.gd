extends SceneTree
const Scene = preload("res://scenes/WorkshopPrototype.tscn")
const Controller = preload("res://scripts/online/OnlineSessionControllerV1.gd")
const Protocol = preload("res://scripts/online/OnlineClientProtocolV1.gd")
const Feedback = preload("res://scripts/online/WorkshopFeedbackV1.gd")
const A := "00000000-0000-0000-0000-000000000001"
const B := "00000000-0000-0000-0000-000000000002"
const M := "00000000-0000-0000-0000-000000000003"
const N := "00000000-0000-0000-0000-000000000004"
const DIGEST := "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var context := {"id":M}
    var reply := {"ok":true,"id":M,"count":2.0,"total":9.0,"own_rating":4.0,"can_rate":true}
    var valid := Feedback.summary(context,reply)
    assert(valid["count"] is int and valid["total"] is int and valid["own_rating"] is int)
    assert(Feedback.summary({"id":M,"rating":3},reply).is_empty())
    assert(Feedback.summary({"id":N},reply).is_empty())
    for patch in [{"count":0},{"total":11},{"own_rating":true},{"can_rate":false},{"total":4},{"reporter":A}]:
        var bad := reply.duplicate(true)
        bad.merge(patch,true)
        assert(Feedback.summary(context,bad).is_empty())
    assert(Feedback.reported(context,{"ok":true,"id":M,"code":"reported"}))
    assert(not Feedback.reported(context,{"ok":true,"id":M,"code":"reported","reason":"other"}))
    assert(Protocol.build("workshop_rating",context)["path"]=="/v1/workshop/maps/"+M+"/rating")
    assert(Protocol.build("workshop_rate",{"id":M,"rating":4})["body"]=='{"rating":4}')
    assert(Protocol.build("workshop_rate",{"id":M,"rating":4.0}).is_empty())
    assert(Protocol.build("workshop_rate",{"id":M,"rating":true}).is_empty())
    assert(Protocol.build("workshop_rate",{"id":M,"rating":6}).is_empty())
    assert(Protocol.build("workshop_report",{"id":M,"reason":"other"})["body"]=='{"reason":"other"}')
    assert(Protocol.build("workshop_report",{"id":M,"reason":"text"}).is_empty())
    assert(Protocol.parse_response(429,'{"ok":false,"code":"feedback_limit"}'.to_utf8_buffer())["code"]=="feedback_limit")
    assert(Protocol.parse_response(503,'{"ok":false,"code":"feedback_limit"}'.to_utf8_buffer())["code"]=="invalid_response")

    var session = Controller.new()
    root.add_child(session)
    assert(session.configure_test_journal("user://feedback_qa_"+Protocol.new_uuid()))
    assert(session.attach_session("https://online.example.invalid",A,"a.b.c"))
    var first := {"id":M,"map_id":DIGEST,"title":"Mapa uno","width":10,"height":8}
    var second := first.duplicate(true)
    second["id"]=N
    second["title"]="Mapa dos"
    assert(session._workshop.accept_page("catalogue",{"after":null},{"ok":true,"items":[first,second],"next":null}))
    var screen = Scene.instantiate()
    assert(screen.bind_session(session))
    root.add_child(screen)
    await process_frame
    screen._select(0)
    assert(screen._rate.disabled and screen._report.disabled and not screen._rating_refresh.disabled)
    # Controlled receipt injection at the existing controller completion boundary;
    # no live authentication or remote mutation is simulated as success.
    session._completed("workshop_rating",context,reply)
    assert(not screen._rate.disabled and not screen._report.disabled)
    assert(screen._rating_choice.get_selected_id()==4)
    assert(screen._rating_label.text.begins_with("4.5 / 5"))
    screen._rate.pressed.emit()
    assert(screen._pending["rating"]==4)
    screen._select(1)
    assert(screen._pending.is_empty() and screen._feedback.is_empty() and screen._rate.disabled)
    screen._confirm.confirmed.emit()
    assert(not session.busy())
    session._completed("workshop_rating",context,reply)
    assert(screen._feedback.is_empty())
    screen._select(0)
    session._completed("workshop_rating",context,reply)
    screen._reason_choice.select(2)
    screen._report.pressed.emit()
    assert(screen._pending["reason"]=="unplayable")
    assert(session.attach_session("https://online.example.invalid",B,"d.e.f"))
    assert(screen._pending.is_empty() and screen._feedback.is_empty())
    screen._confirm.confirmed.emit()
    assert(not session.busy() and screen._report.disabled)
    session.logout()
    assert(screen._rate.disabled and screen._rating_refresh.disabled)
    screen.queue_free()
    session.queue_free()
    await process_frame
    print("PASS Workshop feedback client: strict receipts, score display and map/session confirmation isolation")
    quit(0)
