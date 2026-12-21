extends SceneTree

const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Client = preload("res://scripts/online/OnlineMatchStateV1.gd")
const Intent = preload("res://scripts/online/OnlineTacticalIntentV1.gd")
const Maps = preload("res://scripts/community/CommunityMapV1.gd")
const Editor = preload("res://scripts/community/CommunityMapEditorV1.gd")
const Gateway = preload("res://scripts/online/LocalMatchGatewayV1.gd")
const Server = preload("res://scripts/online/LoopbackMatchServerV1.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Durable = preload("res://scripts/online/DurableLocalMatchV1.gd")
const Journal = preload("res://scripts/online/LocalMatchJournalV1.gd")

func _order(revision: int, kind: String, args: Dictionary = {}) -> Dictionary:
    return {"version":1,"revision":revision,"kind":kind,"args":args}

func _submit(token: String, id: String, revision: int, kind: String, args: Dictionary = {}) -> String:
    return JSON.stringify({"op":"submit","token":token,"id":id,"order":_order(revision,kind,args)})

func _view(token: String) -> String:
    return JSON.stringify({"op":"view","token":token})

# Two independently opened TCP clients exercise the actual socket path,
# not direct calls to the gateway. Bound connection and response wait.
func _exchange(server, port: int, raw: String, split: bool = false) -> Dictionary:
    var client := StreamPeerTCP.new()
    if client.connect_to_host("127.0.0.1",port) != OK:
        return {}
    var deadline := Time.get_ticks_msec()+3000
    var sent := false
    var remainder := PackedByteArray()
    var received := PackedByteArray()
    while Time.get_ticks_msec() < deadline:
        client.poll()
        if client.get_status() == StreamPeerTCP.STATUS_CONNECTED and not sent:
            var packet := (raw+"\n").to_utf8_buffer()
            if split:
                var middle := int(packet.size()/2.0)
                if client.put_data(packet.slice(0,middle)) != OK:
                    break
                remainder = packet.slice(middle)
            else:
                if client.put_data(packet) != OK:
                    break
            sent = true
        server.tick()
        if not remainder.is_empty():
            if client.put_data(remainder) != OK:
                break
            remainder.clear()
        client.poll()
        var available := client.get_available_bytes()
        if available > 0:
            var chunk := client.get_data(available)
            if chunk[0] != OK:
                break
            received.append_array(chunk[1])
            var end := received.find(10)
            if end >= 0:
                var parser := JSON.new()
                client.disconnect_from_host()
                if parser.parse(received.slice(0,end).get_string_from_utf8()) == OK and parser.data is Dictionary:
                    return parser.data
                return {}
        if sent and client.get_status() != StreamPeerTCP.STATUS_CONNECTED:
            break
        OS.delay_msec(1)
    client.disconnect_from_host()
    return {}

func _initialize() -> void:
    var map := Maps.blank(Vector2i(10,8))
    var editor = Editor.new()
    assert(editor.load_document(Maps.encode(map)))
    assert(editor.paint(Vector2i(2,2),"forest"))
    assert(editor.rename("Valle"))
    assert(editor.add_unit(0,"line",Vector2i(1,0)))
    assert(not editor.add_unit(1,"line",Vector2i(1,0)))
    assert(not editor.remove_unit(1))
    assert(editor.replace_unit(2,0,"scout",Vector2i(2,0)))
    assert(editor.set_fog(false))
    assert(editor.undo() and editor.document()["fog"])
    assert(editor.redo() and not editor.document()["fog"])
    assert(editor.undo())
    assert(editor.paint(Vector2i(3,3),"road"))
    assert(not editor.redo())
    var copy: Dictionary = editor.document()
    copy["terrain"][0][0] = "water"
    assert(editor.document()["terrain"][0][0] == "plain")
    assert(not editor.preview().is_empty())
    assert(not editor.load_document("{}"))
    assert(editor.document()["title"] == "Valle")

    var tokens := [Gateway.new_token(),Gateway.new_token()]
    assert(tokens[0].length()==64 and tokens[1].length()==64 and tokens[0]!=tokens[1])
    var gateway = Gateway.new()
    var snapshot := Codec.encode(Maps.start_battle(map))
    assert(not gateway.provision(snapshot,[tokens[0],tokens[0]]))
    assert(gateway.provision(snapshot,tokens))
    var server = Server.new()
    var port := 0
    for candidate in range(29781,29791):
        if server.start(gateway,candidate):
            port = candidate
            break
    assert(port != 0)
    var before: Dictionary = gateway.checkpoint()
    var unauthorized := _exchange(server,port,_view("a".repeat(64)))
    assert(unauthorized.get("code") == "unauthorized")
    assert(gateway.checkpoint() == before)
    var a := _exchange(server,port,_view(tokens[0]),true)
    var b := _exchange(server,port,_view(tokens[1]))
    assert(a.get("ok") and b.get("ok"))
    assert(a["view"]["units"].size()==1 and a["view"]["units"][0]["id"]=="map_0")
    assert(b["view"]["units"].size()==1 and b["view"]["units"][0]["id"]=="map_1")
    assert(not a["view"].has("snapshot") and not b["view"].has("contacts"))
    assert(a["view"]["terrain"][7][9]=="unknown" and b["view"]["terrain"][0][0]=="unknown")
    assert(a["view"]["fog"][0][0]=="visible" and b["view"]["fog"][7][9]=="visible")
    var wrong := _exchange(server,port,_submit(tokens[1],"turn",0,"end_turn"))
    assert(not wrong.get("ok"))
    var move := _submit(tokens[0],"move",0,"move",{"unit":"map_0","x":1,"y":0})
    var accepted := _exchange(server,port,move,true)
    assert(accepted.get("ok") and accepted["revision"]==1)
    var checkpoint: Dictionary = gateway.checkpoint()
    assert(_exchange(server,port,move)==accepted)
    assert(gateway.checkpoint()==checkpoint)
    assert(_exchange(server,port,_submit(tokens[0],"move",1,"end_turn")).get("code")=="request_id_conflict")
    assert(_exchange(server,port,_submit(tokens[0],"end",1,"end_turn")).get("ok"))
    server.stop()

    # Trusted restart with exact checkpoint and separately provisioned tokens.
    var resumed = Gateway.new()
    assert(resumed.recover(gateway.checkpoint(),tokens))
    assert(resumed.checkpoint()==gateway.checkpoint())
    assert(server.start(resumed,port))
    assert(_exchange(server,port,move)==accepted)
    assert(_exchange(server,port,_submit(tokens[1],"next",2,"end_turn")).get("ok"))
    assert(not _exchange(server,port,_submit(tokens[1],"again",3,"end_turn")).get("ok"))
    assert(_exchange(server,port,_view(tokens[0]))["view"]["revision"]==3)
    server.stop()
    if not _fog_orders(server,port,tokens) or not _check_journal(snapshot,tokens):
        quit(1)
        return
    print("PASS online loopback: two seats, split frames, replay, reconnect and editor")
    quit(0)

func _check_journal(snapshot: String, tokens: Array) -> bool:
    # Random isolated files; never touch the game or existing player saves.
    var prefix := "user://online_qa_" + Gateway.new_token()
    var host = Durable.new()
    assert(host.create(prefix,snapshot,tokens))
    var journal = Journal.new(prefix)
    assert(journal.load_latest()["generation"]==0)
    var move := _submit(tokens[0],"disk-move",0,"move",{"unit":"map_0","x":1,"y":0})
    var accepted: Dictionary = host.request(move)
    assert(accepted.get("ok") and journal.load_latest()["generation"]==1)
    assert(host.request(move)==accepted and journal.load_latest()["generation"]==1)
    assert(not journal.commit(host.checkpoint(),0))
    var resumed = Durable.new()
    assert(resumed.recover(prefix,tokens))
    var replay: Dictionary = resumed.request(move)
    assert(replay.get("ok") and replay["revision"] is int)
    assert(replay==accepted)
    assert(journal.load_latest()["generation"]==1)
    assert(resumed.request(_submit(tokens[0],"disk-end",1,"end_turn")).get("ok"))
    assert(journal.load_latest()["generation"]==2)
    # Simulate an interrupted write to the newest slot; previous complete
    # generation must be readable. This is not a guarantee against bit rot.
    var file := FileAccess.open(prefix+".0.json",FileAccess.WRITE)
    assert(file!=null)
    file.store_string("{truncated")
    file.close()
    assert(journal.load_latest()["generation"]==1)
    var recovery = Durable.new()
    assert(recovery.recover(prefix,tokens))
    assert(recovery.request(move)==accepted)
    assert(journal.load_latest()["generation"]==1)
    for slot in range(2):
        assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(prefix+"."+str(slot)+".json"))==OK)
    return true

# Two initially indistinguishable boards. TCP clients see only the confirmed
# relocation after an authoritative request, including after a reconnect.
func _fog_orders(server, port:int, tokens:Array)->bool:
    var terrain:Array=[]
    for y in range(8):
        var row:Array=[]
        row.resize(10)
        row.fill("plain")
        terrain.append(row)
    var control:Dictionary={}
    for occupied in [false,true]:
        var units:Array=[Roles.make_unit("pilot",0,Vector2i(1,3),"fighter"),
            Roles.make_unit("rival",1,Vector2i(7,3) if occupied else Vector2i(9,7),"fighter")]
        var initial:Dictionary=Session.start(units,terrain,0,true,false,true,true)
        var host=Gateway.new()
        assert(host.provision(Codec.encode(initial),tokens))
        assert(server.start(host,port))
        var view:Dictionary=_exchange(server,port,_view(tokens[0])).view
        assert(Client.validate_view(view,0) and view.fog[3][7]=="unknown")
        assert(view.units.size()==1 and view.units[0].id=="pilot")
        if not control.is_empty():
            assert(control==view)
        control=view
        var intent:Dictionary=Intent.build(view,0,"move","pilot","",Vector2i(7,3))
        var raw:String=_submit(tokens[0],"fog",0,intent.kind,intent.args)
        var receipt:Dictionary=_exchange(server,port,raw,true)
        assert(receipt.ok and receipt.revision==1 and not receipt.has("snapshot"))
        var checkpoint:Dictionary=host.checkpoint()
        server.stop()
        var resumed=Gateway.new()
        assert(resumed.recover(checkpoint,tokens))
        assert(server.start(resumed,port))
        assert(_exchange(server,port,raw)==receipt and resumed.checkpoint()==checkpoint)
        var next:Dictionary=_exchange(server,port,_view(tokens[0])).view
        assert(next.revision==1 and Client.validate_view(next,0))
        assert(int(next.units[0].pos[0])==(6 if occupied else 7) and int(next.units[0].pos[1])==3)
        var rejected:Dictionary=_exchange(server,port,_submit(tokens[0],"again",1,"move",{"unit":"pilot","x":5,"y":3}))
        assert(not rejected.ok and rejected.code=="illegal_order")
        server.stop()
    var garrison:Array=[Roles.make_unit("blue",0,Vector2i(0,7),"line"),Roles.make_unit("red",1,Vector2i(9,7),"line")]
    var host=Gateway.new()
    assert(host.provision(Codec.encode(Session.start(garrison,terrain,0,true,false,true,false)),tokens))
    assert(server.start(host,port))
    for side in [0,1]:
        var view:Dictionary=_exchange(server,port,_view(tokens[side])).view
        assert(Client.validate_view(view,side))
        assert(view.fog[1][3 if side==0 else 6]=="visible")
        assert(view.fog[1][6 if side==0 else 3]=="unknown")
    server.stop()
    print("PASS online fog TCP: scoped building sight, hidden contact, partial movement, replay and no second move")
    return true
