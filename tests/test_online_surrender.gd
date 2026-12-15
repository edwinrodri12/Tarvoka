extends SceneTree
const State=preload("res://scripts/online/OnlineMatchStateV1.gd")
const Journal=preload("res://scripts/online/OnlinePendingOrderJournalV1.gd")
const Protocol=preload("res://scripts/online/OnlineClientProtocolV1.gd")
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
        var mask: Array=[]
        for x in range(10):
            row.append("unknown")
            mask.append("unknown")
        terrain.append(row)
        fog.append(mask)
    var view: Dictionary={"version":1,"revision":0,"active_seat":0,"winner":-1,"terrain":terrain,"fog":fog,"units":[]}
    assert(s.accept_view({"id":I},{"ok":true,"view":view}))
    assert(not s.can_order() and s.can_surrender())
    assert(s.queue_order("move",{"unit":"map_0","x":0,"y":0}).is_empty())
    assert(s.queue_order("surrender",{"seat":0}).is_empty())
    var order: Dictionary=s.queue_order("surrender",{})
    assert(not order.is_empty() and not s.can_surrender())
    var entry:=Journal.record(order,1)
    assert(Journal.request_from(entry)==order)
    var restored=State.new()
    assert(restored.restore_pending(Journal.request_from(entry),1))
    assert(restored.pending_order()==order)
    assert(restored.accept_receipt(order,{"ok":true,"code":"accepted","revision":1}))
    view["revision"]=1
    view["winner"]=0
    assert(restored.accept_view({"id":I},{"ok":true,"view":view}))
    assert(not restored.can_order() and not restored.can_surrender())
    assert(restored.current_view()["winner"]==0)
    print("PASS surrender client: off-turn command, exact journal recovery and terminal result")
    quit(0)
