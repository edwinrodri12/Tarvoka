extends SceneTree
const State=preload("res://scripts/online/OnlineMatchStateV1.gd")
const Protocol=preload("res://scripts/online/OnlineClientProtocolV1.gd")
const Journal=preload("res://scripts/online/OnlinePendingOrderJournalV1.gd")
const I="00000000-0000-0000-0000-000000000003"

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var s=State.new()
    assert(s.select_match(I,1))
    var terrain: Array=[]
    var fog: Array=[]
    for y in range(8):
        var row: Array=[]
        for x in range(10):
            row.append("unknown")
        terrain.append(row)
        fog.append(row.duplicate())
    var view: Dictionary={"version":1,"revision":0,"active_seat":0,"winner":-1,"terrain":terrain,"fog":fog,"units":[]}
    assert(s.accept_view({"id":I},{"ok":true,"view":view}))
    assert(not s.can_claim_timeout())
    assert(s.queue_order("claim_timeout",{}).is_empty())
    view["deadline_epoch"]=1800000000.0
    view["timeout_claimable"]=false
    assert(s.accept_view({"id":I},{"ok":true,"view":view}))
    assert(not s.can_claim_timeout())
    view["timeout_claimable"]=true
    assert(s.accept_view({"id":I},{"ok":true,"view":view}))
    assert(s.can_claim_timeout() and typeof(s.current_view()["deadline_epoch"])==TYPE_INT)
    assert(s.queue_order("claim_timeout",{"deadline_epoch":0}).is_empty())
    var request: Dictionary=s.queue_order("claim_timeout",{})
    assert(not request.is_empty())
    assert(not s.can_claim_timeout())
    var entry:=Journal.record(request,1)
    assert(Journal.request_from(entry)==request)
    var restored=State.new()
    assert(restored.restore_pending(Journal.request_from(entry),1))
    assert(restored.accept_receipt(request,{"ok":true,"code":"accepted","revision":1}))
    view.erase("deadline_epoch")
    view.erase("timeout_claimable")
    view["revision"]=1
    view["winner"]=1
    assert(restored.accept_view({"id":I},{"ok":true,"view":view}))
    assert(not restored.can_claim_timeout() and not restored.can_order())
    view["deadline_epoch"]=1800000000
    view["timeout_claimable"]=true
    assert(not restored.accept_view({"id":I},{"ok":true,"view":view}))
    print("PASS timeout pilot client: server clock, explicit claim and journal recovery")
    quit(0)
