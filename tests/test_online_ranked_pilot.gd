extends SceneTree
const Ranked=preload("res://scripts/online/OnlineRankedStateV1.gd")
const Protocol=preload("res://scripts/online/OnlineClientProtocolV1.gd")
const Host=preload("res://scenes/OnlineNavigation.tscn")
const Controller=preload("res://scripts/online/OnlineSessionControllerV1.gd")
const Provider=preload("res://scripts/online/SupabaseSessionProviderV1.gd")
const A="95000000-0000-0000-0000-000000000001"
const B="95000000-0000-0000-0000-000000000002"

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var state=Ranked.new()
    var request: Dictionary={"season":"pilot_1","opted_in":true}
    var reply: Dictionary={"ok":true,"season":"pilot_1","own":{"opted_in":true,"rating":1216,"games":1,"wins":1},"leaders":[{"handle":"alpha","rating":1400,"games":6,"wins":4}]}
    assert(Protocol.build("ranked_view")["path"]=="/v1/ranked")
    assert(Protocol.build("ranked_consent",request)["path"]=="/v1/ranked/consent")
    assert(Protocol.build("ranked_consent",{"season":"../bad","opted_in":true}).is_empty())
    assert(state.accept_view(reply))
    var malformed: Dictionary=reply.duplicate(true)
    malformed["leaders"][0]["actor"]=B
    assert(not state.accept_view(malformed))
    assert(state.view()==reply)
    assert(not state.accept_consent(request,{"ok":true,"season":"pilot_1","opted_in":false}))
    assert(state.accept_consent(request,{"ok":true,"season":"pilot_1","opted_in":true}))
    assert(state.view().is_empty())
    var session=Controller.new()
    root.add_child(session)
    assert(session.configure_test_journal("user://ranked_qa_"+Protocol.new_uuid()))
    var provider=Provider.new()
    root.add_child(provider)
    assert(provider.configure(session,"https://auth.example.invalid","https://game.example.invalid","sb_publishable_qa_test_only_123"))
    var host=Host.instantiate()
    assert(host.bind_runtime(session,provider,[{"id":"valley","title":"Valle"}],true,true))
    root.add_child(host)
    assert(host._lobby._tabs.tab_count==5)
    assert(session.attach_session("https://game.example.invalid",A,"qa.token.one"))
    provider._actor=A
    provider._generation=session.session_generation()
    provider._expires_at=Time.get_ticks_msec()+60000
    provider.changed.emit()
    host._lobby._tabs.current_tab=4
    session._completed("ranked_view",{},reply)
    assert(host._lobby._ranked_bar.visible and host._lobby._list.item_count==1 and not host._lobby._act.visible)
    assert("alpha" in host._lobby._list.get_item_text(0))
    assert("1216" in host._lobby._summary.text and "Provisional" in host._lobby._summary.text)
    assert(session.attach_session("https://game.example.invalid",B,"qa.token.two"))
    assert(session.ranked_view().is_empty())
    session.logout()
    host.queue_free()
    provider.queue_free()
    session.queue_free()
    await process_frame
    print("PASS ranked pilot client: opt-in UI, private score, response validation and account isolation")
    quit(0)
