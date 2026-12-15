extends RefCounted
# Actor-local lobby cache. Never stores tokens or private snapshots.
const Protocol = preload("res://scripts/online/OnlineClientProtocolV1.gd")
const PAGE_SIZE := 32
const MAX_ITEMS := 256
var _profile: Dictionary={}
var _lists: Dictionary={"matches":[],"invitations":[],"history":[]}
var _next: Dictionary={"matches":null,"invitations":null,"history":null}
var _loaded: Dictionary={"matches":false,"invitations":false,"history":false}

func reset() -> void:
    _profile={}
    for kind in ["matches","invitations","history"]:
        _lists[kind]=[]
        _next[kind]=null
        _loaded[kind]=false

func profile() -> Dictionary:
    return _profile.duplicate(true)

func items(kind: String) -> Array:
    return _lists.get(kind,[]).duplicate(true)

func next_request(kind: String) -> Dictionary:
    if not _lists.has(kind) or not _loaded[kind] or _next[kind]==null or _lists[kind].size()+PAGE_SIZE>MAX_ITEMS:
        return {}
    return {"kind":kind,"after":_next[kind]}

func refresh_request(kind: String) -> Dictionary:
    return {"kind":kind,"after":null} if _lists.has(kind) else {}

func accept_profile(reply: Dictionary) -> bool:
    if not Protocol.exact(reply,["ok","handle","discoverable"]) or not reply["ok"] is bool or not reply["ok"] or not Protocol.handle_valid(reply["handle"]) or not reply["discoverable"] is bool:
        return false
    _profile=reply.duplicate(true)
    return true

func accept_page(context: Dictionary, reply: Dictionary, actor: String) -> bool:
    if not Protocol.valid_uuid(actor) or not Protocol.exact(context,["kind","after"]) or not _lists.has(context["kind"]):
        return false
    var kind: String=context["kind"]
    var after: Variant=context["after"]
    if after!=null and context!=next_request(kind):
        return false
    if not Protocol.exact(reply,["ok","items","next"]) or not reply["ok"] is bool or not reply["ok"] or not reply["items"] is Array or reply["items"].size()>PAGE_SIZE:
        return false
    var page: Array=reply["items"]
    var previous: String=after if after!=null else ""
    var prior_epoch: int=-1
    var seen: Dictionary={}
    if kind=="history" and after!=null:
        prior_epoch=int(_lists[kind].back()["ended_epoch"])
        for old in _lists[kind]:
            seen[old["id"]]=true
    for entry in page:
        if not entry is Dictionary or not _valid_item(entry,kind,actor):
            return false
        if kind=="history":
            var epoch:=int(entry["ended_epoch"])
            if seen.has(entry["id"]) or (prior_epoch>=0 and (epoch>prior_epoch or (epoch==prior_epoch and entry["id"]>=previous))):
                return false
            seen[entry["id"]]=true
            prior_epoch=epoch
        elif entry["id"]<=previous:
            return false
        previous=entry["id"]
    var cursor: Variant=reply["next"]
    if cursor!=null and (page.size()!=PAGE_SIZE or cursor!=previous):
        return false
    var next: Array=[] if after==null else _lists[kind].duplicate(true)
    next.append_array(page.duplicate(true))
    if next.size()>MAX_ITEMS:
        return false
    _lists[kind]=next
    _next[kind]=cursor
    _loaded[kind]=true
    return true

func match_seat(id: String) -> int:
    for item in _lists["matches"]:
        if item["id"]==id:
            return int(item["seat"])
    return -1

static func _valid_item(item: Dictionary, kind: String, actor: String) -> bool:
    var keys:=["id","opponent","ruleset"]
    keys.append_array(["seat","revision","active_seat","winner"] if kind=="matches" else ["direction","template","expires_epoch"])
    if kind=="history":
        keys=["id","opponent","ruleset","seat","revision","winner","reason","ended_epoch"]
    if not Protocol.exact(item,keys) or not Protocol.valid_uuid(item["id"]) or not Protocol.valid_uuid(item["opponent"]) or item["opponent"]==actor or not item["ruleset"] is String or not Protocol._matches("^[a-z0-9._-]{1,80}$",item["ruleset"]):
        return false
    if kind=="history":
        return Protocol.whole(item["seat"],0,1) and Protocol.whole(item["revision"],0,Protocol.MAX_REVISION) and Protocol.whole(item["winner"],0,1) and item["reason"] in ["battle","surrender","timeout"] and Protocol.whole(item["ended_epoch"],1,253402300799)
    if kind=="matches":
        return Protocol.whole(item["seat"],0,1) and Protocol.whole(item["revision"],0,Protocol.MAX_REVISION) and Protocol.whole(item["active_seat"],0,1) and Protocol.whole(item["winner"],-1,1)
    return item["direction"] in ["incoming","outgoing"] and item["template"] is String and Protocol._matches("^[a-z0-9._-]{1,64}$",item["template"]) and Protocol.whole(item["expires_epoch"],0,253402300799)
