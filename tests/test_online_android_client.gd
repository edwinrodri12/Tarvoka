extends SceneTree

const Protocol = preload("res://scripts/online/OnlineClientProtocolV1.gd")
const MatchState = preload("res://scripts/online/OnlineMatchStateV1.gd")
const Lobby = preload("res://scripts/online/OnlineLobbyStateV1.gd")
const Controller = preload("res://scripts/online/OnlineSessionControllerV1.gd")
const A := "00000000-0000-0000-0000-000000000001"
const B := "00000000-0000-0000-0000-000000000002"
const M := "00000000-0000-0000-0000-000000000003"

func view(revision: int, active: int = 0) -> Dictionary:
    var terrain: Array=[]
    var fog: Array=[]
    for y in range(8):
        var row: Array=[]
        var mask: Array=[]
        row.resize(10)
        mask.resize(10)
        row.fill("unknown")
        mask.fill("unknown")
        terrain.append(row)
        fog.append(mask)
    terrain[0][0]="plain"
    fog[0][0]="visible"
    return {"version":1,"revision":revision,"active_seat":active,"winner":-1,
        "terrain":terrain,"fog":fog,"units":[{"id":"map_0","role":"line","faction":0,"hp":10,"pos":[0,0]}]}

func summary(id: String) -> Dictionary:
    return {"id":id,"opponent":B,"ruleset":"v1","seat":0,"revision":0,"active_seat":0,"winner":-1}

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    assert(Protocol.valid_origin("https://online.example.invalid"))
    for bad in ["http://online.example.invalid","https://example.invalid/path","https://a@evil.invalid","https://example.invalid?x=1","https://example.invalid\n","https://127.0.0.1"]:
        assert(not Protocol.valid_origin(bad))
    assert(not Protocol.valid_token("a.b.c\n"))
    assert(Protocol.valid_token("a.b.c"))
    var ids: Dictionary={}
    for i in range(100):
        var id := Protocol.new_uuid()
        assert(Protocol.valid_uuid(id) and id[14]=="4" and id[19] in "89ab" and not ids.has(id))
        ids[id]=true
    assert(Protocol.build("view",{"id":M})["path"]=="/v1/matches/"+M)
    assert(Protocol.build("join",{"id":M})["body"]=="{}")
    assert(Protocol.build("view",{"id":M+"/orders"}).is_empty())
    assert(Protocol.build("register",{"handle":"valid_name","discoverable":false,"actor":B}).is_empty())
    assert(Protocol.build("inbox",{"kind":"matches","after":M})["path"]=="/v1/inbox/matches/after/"+M)
    var valid_args := {"move":{"unit":"map_0","x":1,"y":0},"attack":{"attacker":"map_0","defender":"map_1"},
        "end_turn":{},"purchase":{"role":"line","x":0,"y":3},"resupply":{"unit":"map_0"},
        "deploy_camp":{"unit":"map_0","kind":"medico"},"attack_camp":{"attacker":"map_0","x":1,"y":1}}
    for kind in valid_args:
        var request := {"id":M,"request_id":A,"order":{"version":1,"revision":0,"kind":kind,"args":valid_args[kind]}}
        assert(not Protocol.build("submit",request).is_empty())
        request["order"]["args"]["seat"]=0
        assert(Protocol.build("submit",request).is_empty())
    assert(not Protocol.normalize_args("move",{"unit":"map_0","x":0.5,"y":1})["valid"])
    assert(not Protocol.normalize_args("move",{"unit":"map_0","x":40,"y":1})["valid"])
    assert(not Protocol.normalize_args("deploy_camp",{"unit":"map_0","kind":"unknown"})["valid"])
    assert(Protocol.normalize_args("move",{"unit":"map_0","x":1.0,"y":2.0})["args"]=={"unit":"map_0","x":1,"y":2})
    assert(Protocol.parse_response(200,'{"ok":1}'.to_utf8_buffer())["code"]=="invalid_response")
    assert(Protocol.parse_response(409,'{"ok":false,"code":"stale_revision","revision":2,"snapshot":"private"}'.to_utf8_buffer())=={"ok":false,"code":"stale_revision","revision":2})
    assert(Protocol.parse_response(503,'{"ok":false,"code":"illegal_order","revision":0}'.to_utf8_buffer())["code"]=="invalid_response")
    assert(Protocol.parse_response(422,'{"ok":false,"code":"illegal_order","revision":0}'.to_utf8_buffer())["code"]=="illegal_order")
    assert(Protocol.parse_response(302,'{"ok":true}'.to_utf8_buffer())["code"]=="invalid_response")

    var lobby = Lobby.new()
    var first := {"kind":"matches","after":null}
    var items: Array=[]
    for i in range(1,33):
        items.append(summary("10000000-0000-0000-0000-%012d"%i))
    var page := {"ok":true,"items":items,"next":items[-1]["id"]}
    assert(lobby.accept_page(first,page,A))
    var next: Dictionary=lobby.next_request("matches")
    assert(next["after"]==items[-1]["id"])
    var tail := summary("10000000-0000-0000-0000-000000000033")
    assert(lobby.accept_page(next,{"ok":true,"items":[tail],"next":null},A))
    assert(lobby.items("matches").size()==33 and lobby.next_request("matches").is_empty())
    assert(not lobby.accept_page(next,{"ok":true,"items":[tail],"next":null},A))
    var forged := summary(M)
    forged["snapshot"]="private"
    assert(not lobby.accept_page(first,{"ok":true,"items":[forged],"next":null},A))
    assert(lobby.items("matches").size()==33)
    lobby.reset()
    assert(lobby.items("matches").is_empty())

    var state = MatchState.new()
    assert(state.select_match(M,0))
    assert(not state.can_order())
    var initial := view(0)
    # Real JSON parsing, not a native integer-only fixture.
    var wire: Dictionary=JSON.parse_string(JSON.stringify(initial))
    wire["own_credits"]=1200.0
    assert(state.accept_view({"id":M},{"ok":true,"view":wire}))
    var normalized: Dictionary=state.current_view()
    for key in ["version","revision","active_seat","winner","own_credits"]:
        assert(typeof(normalized[key])==TYPE_INT)
    var own: Dictionary=normalized["units"][0]
    assert(typeof(own["hp"])==TYPE_INT and typeof(own["faction"])==TYPE_INT)
    assert(typeof(own["pos"][0])==TYPE_INT and typeof(own["pos"][1])==TYPE_INT)
    assert(own["pos"]==[0,0] and normalized["own_credits"]==1200)
    var invalid: Dictionary=wire.duplicate(true)
    invalid["units"][0]["pos"][0]=0.5
    assert(not state.accept_view({"id":M},{"ok":true,"view":invalid}))
    assert(state.current_view()==normalized)
    for key in ["units","fog","active_seat","winner","terrain","own_credits"]:
        var conflict:Dictionary=normalized.duplicate(true)
        match key:
            "units": conflict.units[0].hp-=1
            "fog": conflict.fog[0][0]="explored"
            "active_seat": conflict.active_seat=1
            "winner": conflict.winner=1
            "terrain": conflict.terrain[0][0]="forest"
            "own_credits": conflict.own_credits+=1
        assert(MatchState.validate_view(conflict,0))
        assert(not state.accept_view({"id":M},{"ok":true,"view":conflict}))
        assert(state.current_view()==normalized)
    assert(state.accept_view({"id":M},{"ok":true,"view":initial}))
    initial["units"][0]["hp"]=0
    assert(state.current_view()["units"][0]["hp"]==10)
    assert(state.can_order())
    var order: Dictionary=state.queue_order("end_turn",{})
    assert(not order.is_empty() and not state.can_order())
    assert(not state.select_match(B,1))
    assert(not state.accept_receipt(order,{"ok":false,"code":"transport_error"}))
    assert(state.uncertain() and state.pending_order()==order)
    assert(state.accept_view({"id":M},{"ok":true,"view":view(1,1)}))
    assert(not state.can_order())
    assert(not state.accept_receipt(order,{"ok":false,"code":"stale_revision","revision":1}))
    assert(state.pending_order()==order)
    assert(state.accept_receipt(order,{"ok":true,"code":"accepted","revision":1}))
    assert(state.needs_refresh() and not state.can_order())
    assert(not state.accept_view({"id":M},{"ok":true,"view":view(0)}))
    assert(state.accept_view({"id":M},{"ok":true,"view":view(1,1)}))
    assert(not state.can_order())
    var leak := view(2)
    leak["units"].append({"id":"enemy","role":"line","faction":1,"hp":10,"pos":[9,7]})
    assert(not state.accept_view({"id":M},{"ok":true,"view":leak}))
    assert(state.accept_view({"id":M},{"ok":true,"view":view(2)}))
    var second: Dictionary=state.queue_order("end_turn",{})
    assert(not second.is_empty() and second["request_id"]!=order["request_id"])
    state.mark_interrupted()
    state.abandon_pending()
    assert(state.pending_order().is_empty() and not state.can_order())
    assert(state.accept_view({"id":M},{"ok":true,"view":view(2)}))
    assert(state.can_order())

    var controller = Controller.new()
    root.add_child(controller)
    assert(controller.configure_test_journal("user://protocol_qa_"+str(OS.get_process_id())+"_"+str(Time.get_ticks_usec())))
    assert(controller.attach_session("https://online.example.invalid",A,"a.b.c"))
    assert(controller.has_session())
    assert(controller._lobby.accept_profile({"ok":true,"handle":"player_a","discoverable":false}))
    assert(controller.attach_session("https://online.example.invalid",B,"d.e.f"))
    assert(controller.profile().is_empty())
    controller.logout()
    assert(not controller.has_session() and controller.current_view().is_empty())
    controller.queue_free()
    await process_frame
    print("PASS Android online client: routes, privacy, pagination, revision, retry and session isolation")
    quit(0)
