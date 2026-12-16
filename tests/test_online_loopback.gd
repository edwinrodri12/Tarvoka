extends SceneTree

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
    if not _check_journal(snapshot,tokens):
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
