extends SceneTree
const State=preload("res://scripts/online/WorkshopClientStateV1.gd")
const Protocol=preload("res://scripts/online/OnlineClientProtocolV1.gd")
func _initialize() -> void:
    call_deferred("_run")
func ident(n: int) -> String:
    return "00000000-0000-0000-0000-%012d"%n
func item(n: int,width: int=10,height: int=8) -> Dictionary:
    return {"id":ident(n),"map_id":"a".repeat(64),"title":"Campo","width":width,"height":height}
func _run() -> void:
    var s=State.new()
    var req: Dictionary=s.request_search("campo",10)
    assert(Protocol.build("workshop_search",req)["path"]=="/v1/workshop/search")
    assert(s.request_search("x",10).is_empty() and s.request_search("campo",11).is_empty())
    var items: Array=[]
    for n in range(1,17): items.append(item(n))
    assert(s.accept_search(req,{"ok":true,"items":items,"next":ident(16)}))
    assert(s.search_context()=={"query":"campo","width":10})
    assert(s.request_search("other",10,true).is_empty())
    var more: Dictionary=s.request_search("campo",10,true)
    assert(more["after"]==ident(16))
    assert(not s.accept_search(more,{"ok":true,"items":[item(17,24,18)],"next":null}))
    assert(s.accept_search(more,{"ok":true,"items":[item(17)],"next":null}))
    assert(s.items("search").size()==17)
    assert(s.accept_page("catalogue",{"after":null},{"ok":true,"items":[item(1)],"next":null}))
    assert(s.search_context().is_empty())
    s.reset()
    assert(s.items("search").is_empty())
    print("PASS workshop search client: filter validation, independent paging and cache reset")
    quit(0)
