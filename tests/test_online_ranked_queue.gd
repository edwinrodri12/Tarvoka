extends SceneTree
const Queue=preload("res://scripts/online/OnlineRankedQueueStateV1.gd")
const Protocol=preload("res://scripts/online/OnlineClientProtocolV1.gd")
const Journal=preload("res://scripts/online/OnlineRoomRequestJournalV1.gd")
const A="97000000-0000-0000-0000-000000000001"
const B="97000000-0000-0000-0000-000000000002"
const M="97000000-0000-0000-0000-000000000003"
const ORIGIN="https://game.example.invalid"

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var q=Queue.new()
    assert(q.create_request("plain").is_empty())
    var options: Dictionary={"ok":true,"season":"pilot","templates":["plain"],"turn_seconds":172800.0,"ticket":null,"can_enqueue":true}
    assert(q.accept_context(options))
    var req: Dictionary=q.create_request("plain")
    assert(not req.is_empty() and req["policy"]=="48h_v1")
    assert(Protocol.build("ranked_enqueue",req)["path"]=="/v1/ranked/queue")
    assert(JSON.parse_string(Protocol.build("ranked_enqueue",req)["body"])["turn_seconds"]==172800)
    var ticket: Dictionary={"id":req["id"],"season":"pilot","template":"plain","status":"waiting","match_id":null}
    assert(q.accept_receipt("ranked_enqueue",req,{"ok":true,"ticket":ticket}))
    assert(q.create_request("plain").is_empty())
    ticket["status"]="matched"
    ticket["match_id"]=M
    assert(q.accept_receipt("ranked_enqueue",req,{"ok":true,"ticket":ticket}))
    assert(q.current()["ticket"]["match_id"]==M)
    assert(q.create_request("plain").is_empty())
    var folder: String="user://ranked_queue_qa_"+Protocol.new_uuid()
    var journal=Journal.new(folder)
    var entry: Dictionary=Journal.record("ranked_enqueue",req)
    assert(journal.save_pending(ORIGIN,A,entry))
    assert(Journal.new(folder).load_pending(ORIGIN,A)["record"]==entry)
    assert(journal.load_pending(ORIGIN,B)["status"]=="empty")
    assert(journal.clear_pending(ORIGIN,A,entry))
    assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(folder))==OK)
    ticket["snapshot"]={}
    assert(not q.accept_receipt("ranked_enqueue",req,{"ok":true,"ticket":ticket}))
    q.reset()
    assert(q.current().is_empty())
    print("PASS ranked queue client: approved options, explicit policy, private receipts and exact restart journal")
    quit(0)
