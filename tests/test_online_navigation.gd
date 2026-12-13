extends SceneTree
const Host = preload("res://scenes/OnlineNavigation.tscn")
const Controller = preload("res://scripts/online/OnlineSessionControllerV1.gd")
const Provider = preload("res://scripts/online/SupabaseSessionProviderV1.gd")
const Protocol = preload("res://scripts/online/OnlineClientProtocolV1.gd")
const A := "00000000-0000-0000-0000-000000000001"
const B := "00000000-0000-0000-0000-000000000002"
const M := "00000000-0000-0000-0000-000000000003"

func _initialize() -> void:
    create_timer(70.0).timeout.connect(_watchdog)
    call_deferred("_run")

func _watchdog() -> void:
    push_error("Native QA watchdog: script did not complete")
    quit(2)

func _run() -> void:
    var fallback=Host.instantiate()
    root.add_child(fallback)
    assert(fallback._lobby._login.disabled)
    fallback._lobby.workshop_requested.emit()
    assert(fallback._workshop.visible and not fallback._lobby.visible)
    assert(fallback._workshop._session==fallback._session)
    fallback._workshop.back_requested.emit()
    await process_frame
    assert(fallback._lobby.visible and not fallback._workshop.visible)
    fallback.queue_free()
    await process_frame
    var session=Controller.new()
    root.add_child(session)
    assert(session.configure_test_journal("user://host_qa_"+Protocol.new_uuid()))
    var provider=Provider.new()
    root.add_child(provider)
    assert(provider.configure(session,"https://auth.example.invalid","https://game.example.invalid","sb_publishable_qa_test_only_123"))
    var host=Host.instantiate()
    assert(host.bind_runtime(session,provider,[{"id":"valley","title":"Valle"}]))
    root.add_child(host)
    # Controlled session and receipt injection only to test host navigation.
    # Actual provider and tactical HTTP exchanges have separate native tests.
    assert(session.attach_session("https://game.example.invalid",A,"qa.token.one"))
    provider._actor=A
    provider._generation=session.session_generation()
    provider._expires_at=Time.get_ticks_msec()+60000
    provider.changed.emit()
    assert(host._lobby._online.visible)
    host._lobby.workshop_requested.emit()
    assert(host._workshop._session==session and host._workshop.visible)
    assert(host._workshop._workshop._session==session)
    host._workshop.back_requested.emit()
    await process_frame
    assert(host._lobby.visible and provider.has_session())
    var entry: Dictionary={"id":M,"opponent":B,"ruleset":"v1","seat":0,"revision":0,"active_seat":0,"winner":-1}
    assert(session._lobby.accept_page({"kind":"matches","after":null},{"ok":true,"items":[entry],"next":null},A))
    assert(session._match.select_match(M,0))
    var terrain: Array=[]
    var fog: Array=[]
    for y in range(8):
        var row: Array=[]
        row.resize(10)
        row.fill("plain")
        terrain.append(row)
        var mask: Array=[]
        mask.resize(10)
        mask.fill("visible")
        fog.append(mask)
    var view: Dictionary={"version":1,"revision":0,"active_seat":0,"winner":-1,"terrain":terrain,"fog":fog,"units":[{"id":"map_0","faction":0,"hp":10,"pos":[0,0],"role":"line"}]}
    session._completed("view",{"id":M},{"ok":true,"view":view})
    assert(is_instance_valid(host._battle) and host._battle.visible and not host._lobby.visible)
    var board=host._battle
    assert(board._session==session and board._canvas._view==view)
    # Refresh notification while the lobby is hidden cannot create a second
    # tactical screen or replace the active scene.
    session._completed("view",{"id":M},{"ok":true,"view":view})
    assert(host._battle==board)
    board.back_requested.emit()
    await process_frame
    assert(not is_instance_valid(host._battle) and host._lobby.visible)
    assert(provider.has_session() and session.current_view()==view)
    host._lobby.match_ready.emit(M)
    assert(is_instance_valid(host._battle))
    provider.logout_local()
    assert(host._battle._canvas._view.is_empty() and host._battle._submit.disabled)
    host._battle.back_requested.emit()
    await process_frame
    assert(host._lobby.visible and not host._lobby._online.visible)
    host.queue_free()
    provider.queue_free()
    session.queue_free()
    await process_frame
    print("PASS Online host: shared session, local Workshop fallback, tactical navigation and private logout")
    quit(0)
