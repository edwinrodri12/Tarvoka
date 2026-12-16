extends SceneTree
const Protocol=preload("res://scripts/online/OnlineClientProtocolV1.gd")
const Rooms=preload("res://scripts/online/OnlineRoomsStateV1.gd")
const Host=preload("res://scenes/OnlineNavigation.tscn")
const Controller=preload("res://scripts/online/OnlineSessionControllerV1.gd")
const Provider=preload("res://scripts/online/SupabaseSessionProviderV1.gd")
const A="00000000-0000-0000-0000-000000000001"
const B="00000000-0000-0000-0000-000000000002"
const M="00000000-0000-0000-0000-000000000003"

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var s=Rooms.new()
    assert(Protocol.build("rooms_list",{"after":null})["path"]=="/v1/rooms")
    assert(Protocol.build("rooms_list",{"after":M})["path"]=="/v1/rooms/after/"+M)
    assert(Protocol.build("rooms_join",{"id":M})["body"]=="{}")
    assert(Protocol.build("rooms_join",{"id":M,"actor":B}).is_empty())
    assert(Protocol.build("rooms_create",{"id":M,"template":"../bad","mode":"room"}).is_empty())
    var request: Dictionary=s.create_request("valley","quick")
    assert(not request.is_empty() and s.pending())
    assert(s.create_request("valley","quick")==request)
    assert(s.create_request("valley","room").is_empty())
    assert(not s.accept_receipt("rooms_create",request,{"ok":true,"code":"matched","id":M,"match_id":B}))
    assert(s.accept_receipt("rooms_create",request,{"ok":true,"code":"waiting","id":request["id"]}))
    assert(not s.accept_receipt("rooms_cancel",request,{"ok":true,"code":"waiting","id":request["id"]}))
    assert(s.accept_receipt("rooms_status",request,{"ok":true,"code":"matched","id":request["id"],"match_id":M}))
    assert(not s.pending())
    assert(s.create_request("valley","quick")!=request)
    s.reset()
    var page: Dictionary={"ok":true,"items":[{"id":M,"template":"valley","expires":1799999999.0}],"next":null}
    assert(s.accept_page({"after":null},page))
    assert(typeof(s.items()[0]["expires"])==TYPE_INT)
    page["items"][0]["snapshot"]={}
    assert(not s.accept_page({"after":null},page))
    assert(s.items().size()==1)
    assert(not s.accept_receipt("rooms_join",{"id":M},{"ok":true,"code":"matched","id":M,"match_id":B}))
    assert(s.accept_receipt("rooms_join",{"id":M},{"ok":true,"code":"matched","id":M,"match_id":M}))
    var session=Controller.new()
    root.add_child(session)
    assert(session.configure_test_journal("user://rooms_qa_"+Protocol.new_uuid()))
    var provider=Provider.new()
    root.add_child(provider)
    assert(provider.configure(session,"https://auth.example.invalid","https://game.example.invalid","sb_publishable_qa_test_only_123"))
    var host=Host.instantiate()
    assert(host.bind_runtime(session,provider,[{"id":"valley","title":"Valle"}],true))
    root.add_child(host)
    assert(host._lobby._tabs.tab_count==4)
    assert(session.attach_session("https://game.example.invalid",A,"qa.token.one"))
    provider._actor=A
    provider._generation=session.session_generation()
    provider._expires_at=Time.get_ticks_msec()+60000
    provider.changed.emit()
    host._lobby._tabs.current_tab=3
    session._completed("inbox",{"kind":"history","after":null},{"ok":true,"items":[{"id":M,"opponent":B,"ruleset":"v1","seat":0,"revision":1,"winner":0,"reason":"surrender","ended_epoch":1700000000}],"next":null})
    assert(host._lobby._list.item_count==1 and not host._lobby._act.visible)
    assert("Victoria" in host._lobby._list.get_item_text(0))
    host._lobby._tabs.current_tab=2
    session._completed("rooms_list",{"after":null},{"ok":true,"items":[{"id":M,"template":"valley","expires":1799999999}],"next":null})
    assert(host._lobby._room_bar.visible and host._lobby._list.item_count==1)
    host._lobby._select(0)
    assert(not host._lobby._act.disabled)
    var created: Dictionary=session._rooms.create_request("valley","room")
    session._completed("rooms_create",created,{"ok":true,"code":"waiting","id":created["id"]})
    assert(host._lobby._room_new.disabled and host._lobby._act.disabled and not host._lobby._room_cancel.disabled)
    assert(session.attach_session("https://game.example.invalid",A,"qa.token.two"))
    assert(session.rooms_ticket()==created)
    assert(session.attach_session("https://game.example.invalid",B,"qa.token.two"))
    assert(session.rooms_ticket().is_empty() and session.rooms_items().is_empty())
    session.logout()
    assert(session.rooms_receipt().is_empty())
    host.queue_free()
    provider.queue_free()
    session.queue_free()
    await process_frame
    print("PASS public room client: contract, exact retry, privacy, account isolation and opt-in UI")
    quit(0)
