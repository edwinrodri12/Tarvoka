extends RefCounted
# Account-scoped online metadata; offline documents live in a separate library.
const Protocol = preload("res://scripts/online/OnlineClientProtocolV1.gd")
const Maps = preload("res://scripts/online/CommunityMapV1.gd")
const Drafts = preload("res://scripts/online/CommunityMapDraftStoreV1.gd")
const STATES := ["pending","approved","rejected","withdrawn","revoked"]
const PAGE := 16
const MAX_ITEMS := 256
var _pages: Dictionary={"catalogue":[],"own":[]}
var _cursors: Dictionary={"catalogue":null,"own":null}
var _loaded: Dictionary={"catalogue":false,"own":false}

func reset() -> void:
    for kind in ["catalogue","own"]:
        _pages[kind]=[]
        _cursors[kind]=null
        _loaded[kind]=false

func items(kind: String) -> Array:
    return _pages.get(kind,[]).duplicate(true)

func request_page(kind: String, more: bool = false) -> Dictionary:
    if not _pages.has(kind):
        return {}
    if more and (not _loaded[kind] or _cursors[kind]==null or _pages[kind].size()+PAGE>MAX_ITEMS):
        return {}
    return {"after":_cursors[kind] if more else null}

static func valid_item(item: Dictionary, own: bool) -> bool:
    var keys := ["id","map_id","title","width","height"]
    if own:
        keys.append("status")
    return Protocol.exact(item,keys) and Protocol.valid_uuid(item["id"]) and item["map_id"] is String and Drafts.valid_id(item["map_id"]) and item["title"] is String and not item["title"].strip_edges().is_empty() and item["title"].length()<=80 and Protocol.whole(item["width"],10,40) and Protocol.whole(item["height"],8,30) and Vector2i(int(item["width"]),int(item["height"])) in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)] and (not own or item["status"] in STATES)

func accept_page(kind: String, context: Dictionary, reply: Dictionary) -> bool:
    if not _pages.has(kind) or not Protocol.exact(context,["after"]):
        return false
    var after: Variant=context["after"]
    if after!=null and (not Protocol.valid_uuid(after) or context!=request_page(kind,true)):
        return false
    if not Protocol.exact(reply,["ok","items","next"]) or not reply["ok"] is bool or not reply["ok"] or not reply["items"] is Array or reply["items"].size()>PAGE:
        return false
    var previous: String=after if after!=null else ""
    for item in reply["items"]:
        if not item is Dictionary or not valid_item(item,kind=="own") or item["id"]<=previous:
            return false
        previous=item["id"]
    var cursor: Variant=reply["next"]
    if cursor!=null and (reply["items"].size()!=PAGE or cursor!=previous):
        return false
    var merged: Array=[] if after==null else _pages[kind].duplicate(true)
    merged.append_array(reply["items"].duplicate(true))
    if merged.size()>MAX_ITEMS:
        return false
    _pages[kind]=merged
    _cursors[kind]=cursor
    _loaded[kind]=true
    return true

static func valid_receipt(operation: String, context: Dictionary, reply: Dictionary) -> bool:
    if not Protocol.exact(reply,["ok","id","map_id","status"]) or not reply["ok"] is bool or not reply["ok"] or not Protocol.valid_uuid(reply["id"]) or not reply["map_id"] is String or not Drafts.valid_id(reply["map_id"]) or reply["status"] not in STATES:
        return false
    # Deduplicated upload may return the original submission UUID.
    if operation=="workshop_submit":
        return true
    return reply["id"]==context.get("id") and (operation!="workshop_withdraw" or reply["status"]=="withdrawn")
