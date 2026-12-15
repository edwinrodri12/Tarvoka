extends SceneTree
const Lobby=preload("res://scripts/online/OnlineLobbyStateV1.gd")
const Protocol=preload("res://scripts/online/OnlineClientProtocolV1.gd")
const A="00000000-0000-0000-0000-000000000100"
const B="00000000-0000-0000-0000-000000000101"

func _initialize() -> void:
    call_deferred("_run")

func ident(n: int) -> String:
    return "00000000-0000-0000-0000-%012d"%n

func row(n: int, epoch: int=1700000000) -> Dictionary:
    return {"id":ident(n),"opponent":B,"ruleset":"v1","seat":0,"revision":1,"winner":0,"reason":"surrender","ended_epoch":epoch}

func _run() -> void:
    var state=Lobby.new()
    var context: Dictionary=state.refresh_request("history")
    assert(Protocol.build("inbox",context)["path"]=="/v1/inbox/history")
    var items: Array=[]
    for n in range(33,1,-1):
        items.append(row(n))
    assert(state.accept_page(context,{"ok":true,"items":items,"next":ident(2)},A))
    var next: Dictionary=state.next_request("history")
    assert(not state.accept_page(next,{"ok":true,"items":[row(2)],"next":null},A))
    assert(not state.accept_page(next,{"ok":true,"items":[row(1,1700000001)],"next":null},A))
    var forged:=row(1)
    forged["snapshot"]={}
    assert(not state.accept_page(next,{"ok":true,"items":[forged],"next":null},A))
    assert(state.accept_page(next,{"ok":true,"items":[row(1)],"next":null},A))
    assert(state.items("history").size()==33 and state.next_request("history").is_empty())
    state.reset()
    assert(state.items("history").is_empty())
    print("PASS history client: private result validation, chronological pagination and reset")
    quit(0)
