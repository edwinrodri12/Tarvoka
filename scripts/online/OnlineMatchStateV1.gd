extends RefCounted
# Client state is a read-only projection; the server remains authoritative.
# A pending order retains its exact request UUID and revision for retries.
const Protocol = preload("res://scripts/online/OnlineClientProtocolV1.gd")
var _match_id := ""
var _seat := -1
var _view: Dictionary = {}
var _pending: Dictionary = {}
var _ack_revision := -1
var _refresh_required := true
var _uncertain := false

func reset() -> void:
    _match_id=""
    _seat=-1
    _view={}
    _pending={}
    _ack_revision=-1
    _refresh_required=true
    _uncertain=false

func select_match(id: String, seat: int) -> bool:
    if not Protocol.valid_uuid(id) or seat not in [0,1] or not _pending.is_empty():
        return false
    reset()
    _match_id=id
    _seat=seat
    return true

func view_request() -> Dictionary:
    return {"id":_match_id} if not _match_id.is_empty() else {}

func current_view() -> Dictionary:
    return _view.duplicate(true)

func pending_order() -> Dictionary:
    return _pending.duplicate(true)

func needs_refresh() -> bool:
    return _refresh_required

func uncertain() -> bool:
    return _uncertain

func can_order() -> bool:
    return can_surrender() and _view["active_seat"]==_seat

func can_surrender() -> bool:
    return not _match_id.is_empty() and not _refresh_required and _pending.is_empty() and not _view.is_empty() and _view["winner"]==-1 and _view["revision"]<Protocol.MAX_REVISION

func can_claim_timeout() -> bool:
    return can_surrender() and _view.get("timeout_claimable",false)==true and _view["active_seat"]!=_seat

func accept_view(context: Dictionary, reply: Dictionary) -> bool:
    if context!=view_request() or _match_id.is_empty() or not Protocol.exact(reply,["ok","view"]) or not (reply.get("ok") is bool and reply["ok"]) or not reply["view"] is Dictionary:
        return false
    var next: Dictionary=reply["view"]
    if not validate_view(next,_seat):
        return false
    var revision := int(next["revision"])
    if revision<_ack_revision or (not _view.is_empty() and revision<int(_view["revision"])):
        return false
    # JSON numbers arrive as floats in Godot 4.3. Only convert after strict
    # validation; canonical integer arrays keep native and HTTP projections equal.
    var canonical:Dictionary=next.duplicate(true)
    for key in ["version","revision","active_seat","winner","own_credits","deadline_epoch"]:
        if canonical.has(key):
            canonical[key]=int(canonical[key])
    for unit in canonical["units"]:
        unit["faction"]=int(unit["faction"])
        unit["hp"]=int(unit["hp"])
        unit["pos"]=[int(unit["pos"][0]),int(unit["pos"][1])]
    # Clocks can change without a new revision, troop data and fog cannot.
    # A reply racing an old fetch must not rewrite a confirmed position.
    if not _view.is_empty() and revision==_view["revision"]:
        for field in ["active_seat","winner","units","terrain","fog"]:
            if canonical[field]!=_view[field]:
                return false
        if canonical.has("own_credits") and _view.has("own_credits") and canonical.own_credits!=_view.own_credits:
            return false
    _view=canonical
    # A view alone cannot resolve an ambiguous write: the same order receipt
    # must be recovered or explicitly abandoned before another mutation.
    _refresh_required=not _pending.is_empty()
    return true

# Recover only a validated local request; the server rechecks the seat,
# revision and legality. No cached tactical state is restored.
func restore_pending(request: Dictionary, seat: int) -> bool:
    if seat not in [0,1] or Protocol.build("submit",request).is_empty():
        return false
    reset()
    _match_id=request["id"]
    _seat=seat
    _pending=request.duplicate(true)
    _ack_revision=int(request["order"]["revision"])
    _uncertain=true
    return true

func selected_seat() -> int:
    return _seat

func queue_order(kind: String, args: Dictionary) -> Dictionary:
    if not (can_claim_timeout() if kind=="claim_timeout" else (can_surrender() if kind=="surrender" else can_order())):
        return {}
    var checked := Protocol.normalize_args(kind,args)
    if not checked["valid"]:
        return {}
    var request_id := Protocol.new_uuid()
    if request_id.is_empty():
        return {}
    var request := {"id":_match_id,"request_id":request_id,
        "order":{"version":1,"revision":int(_view["revision"]),"kind":kind,"args":checked["args"]}}
    if Protocol.build("submit",request).is_empty():
        return {}
    _pending=request
    _uncertain=false
    return pending_order()

func accept_receipt(context: Dictionary, reply: Dictionary) -> bool:
    if _pending.is_empty() or context!=_pending:
        return false
    var expected := int(_pending["order"]["revision"])+1
    if Protocol.exact(reply,["ok","code","revision"]) and reply.get("ok") is bool and reply["ok"] and reply.get("code")=="accepted" and Protocol.whole(reply.get("revision"),expected,expected):
        _ack_revision=expected
        _pending={}
        _uncertain=false
        _refresh_required=true
        return true
    # A stale or rejected order after an ambiguous prior attempt does NOT
    # prove the original write failed. Never silently generate a new UUID.
    # Retry exact request after authentication/network recovery; the server
    # can return its durable accepted receipt.
    var code: Variant=reply.get("code")
    if not _uncertain and reply.get("ok") is bool and not reply["ok"] and code in ["invalid_order","illegal_order","invalid_request","stale_revision","not_available"]:
        _pending={}
        _refresh_required=true
        return true
    _uncertain=true
    _refresh_required=true
    return false

func require_refresh() -> void:
    _refresh_required=true

func mark_interrupted() -> void:
    if not _pending.is_empty():
        _uncertain=true
        _refresh_required=true

# Explicit operator action only. Never assume that abandoning a retry
# undoes a server-side mutation. Must fetch a fresh view before new orders.
func abandon_pending() -> void:
    _pending={}
    _uncertain=false
    _refresh_required=true

static func validate_view(view: Dictionary, seat: int) -> bool:
    var keys := ["version","revision","active_seat","winner","units","terrain","fog"]
    if view.has("own_credits"):
        keys.append("own_credits")
        if not Protocol.whole(view["own_credits"],0,100000):
            return false
    if view.has("deadline_epoch") or view.has("timeout_claimable"):
        keys.append_array(["deadline_epoch","timeout_claimable"])
        if not Protocol.whole(view.get("deadline_epoch"),1,253402300799) or not view.get("timeout_claimable") is bool or view.get("winner")!=-1 or (view["timeout_claimable"] and view.get("active_seat")==seat):
            return false
    if seat not in [0,1] or not Protocol.exact(view,keys) or not Protocol.whole(view["version"],1,1) or not Protocol.whole(view["revision"],0,Protocol.MAX_REVISION) or not Protocol.whole(view["active_seat"],0,1) or not Protocol.whole(view["winner"],-1,1):
        return false
    if not view["terrain"] is Array or view["terrain"].is_empty() or not view["terrain"][0] is Array or not view["fog"] is Array or not view["units"] is Array:
        return false
    var height: int=view["terrain"].size()
    var width: int=view["terrain"][0].size()
    if Vector2i(width,height) not in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)] or view["fog"].size()!=height or view["units"].size()>256:
        return false
    for y in range(height):
        var row: Variant=view["terrain"][y]
        var mask: Variant=view["fog"][y]
        if not row is Array or not mask is Array or row.size()!=width or mask.size()!=width:
            return false
        for x in range(width):
            if mask[x]=="unknown":
                if row[x]!="unknown": return false
            elif mask[x] in ["visible","explored"]:
                if row[x] not in ["plain","forest","road","mountain","water"]: return false
            else:
                return false
    var seen: Dictionary={}
    for unit in view["units"]:
        if not unit is Dictionary or not Protocol.exact(unit,["id","faction","hp","pos","role"]):
            return false
        if not unit["id"] is String or unit["id"].is_empty() or unit["id"].length()>64 or seen.has(unit["id"]) or not unit["role"] is String or unit["role"].is_empty() or unit["role"].length()>64:
            return false
        if not Protocol.whole(unit["faction"],0,1) or not Protocol.whole(unit["hp"],0,100000) or not unit["pos"] is Array or unit["pos"].size()!=2:
            return false
        if not Protocol.whole(unit["pos"][0],0,width-1) or not Protocol.whole(unit["pos"][1],0,height-1):
            return false
        if int(unit["faction"])!=seat and view["fog"][int(unit["pos"][1])][int(unit["pos"][0])]!="visible":
            return false
        seen[unit["id"]]=true
    return true
