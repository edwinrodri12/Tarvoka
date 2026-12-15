extends RefCounted
const Protocol = preload("res://scripts/online/OnlineClientProtocolV1.gd")
var _items: Array=[]
var _next: Variant=null
var _request: Dictionary={}
var _receipt: Dictionary={}

func reset() -> void:
    _items=[]
    _next=null
    _request={}
    _receipt={}

func items() -> Array:
    return _items.duplicate(true)

func page(more: bool=false) -> Dictionary:
    if more and _next==null: return {}
    return {"after":_next if more else null}

func ticket() -> Dictionary:
    return _request.duplicate(true)

func receipt() -> Dictionary:
    return _receipt.duplicate(true)

func pending() -> bool:
    return not _request.is_empty() and (_receipt.is_empty() or _receipt.get("code")=="waiting")

func create_request(template: String, mode: String) -> Dictionary:
    if pending():
        if _request.get("template")==template and _request.get("mode")==mode:
            return _request.duplicate(true)
        return {}
    var request := {"id":Protocol.new_uuid(),"template":template,"mode":mode}
    if Protocol.build("rooms_create",request).is_empty(): return {}
    _request=request
    _receipt={}
    return _request.duplicate(true)

func accept_page(context: Dictionary, reply: Dictionary) -> bool:
    if reply.get("ok")!=true or not Protocol.exact(reply,["ok","items","next"]) or not reply["items"] is Array or reply["items"].size()>32: return false
    var after: Variant=context.get("after")
    if after!=null and after!=_next: return false
    var previous: String=str(after) if after!=null else ""
    var checked: Array=[]
    for row in reply["items"]:
        if not row is Dictionary or not Protocol.exact(row,["id","template","expires"]): return false
        if not Protocol.valid_uuid(row["id"]) or row["id"]<=previous: return false
        if not row["template"] is String or not Protocol._matches("^[a-z0-9._-]{1,64}$",row["template"]): return false
        if not Protocol.whole(row["expires"],1,253402300799): return false
        previous=row["id"]
        checked.append({"id":previous,"template":row["template"],"expires":int(row["expires"])})
    var cursor: Variant=reply["next"]
    if cursor!=null and (checked.size()!=32 or cursor!=previous): return false
    if after!=null and _items.size()+checked.size()>1024: return false
    if after==null: _items=[]
    _items.append_array(checked)
    _next=cursor
    return true

func accept_receipt(operation: String, context: Dictionary, reply: Dictionary) -> bool:
    var code: Variant=reply.get("code")
    var id: Variant=context.get("id")
    if reply.get("ok")!=true or not Protocol.valid_uuid(id) or reply.get("id")!=id or code not in ["waiting","matched","cancelled","expired"]: return false
    if code=="matched":
        if not Protocol.exact(reply,["ok","code","id","match_id"]) or not Protocol.valid_uuid(reply["match_id"]): return false
    elif not Protocol.exact(reply,["ok","code","id"]): return false
    if operation=="rooms_join":
        if code!="matched" or reply["match_id"]!=id: return false
        if pending(): return false
        _request={"id":id}
    elif _request.get("id")!=id: return false
    if operation=="rooms_cancel" and code=="waiting": return false
    _receipt=reply.duplicate(true)
    return true

# Recover authoritative waiting state after a restart. An empty result alone
# cannot prove that an interrupted create request was never committed.
func accept_recovery(reply: Dictionary) -> bool:
    if not Protocol.exact(reply,["ok","ticket"]) or not reply["ok"] is bool or not reply["ok"]: return false
    var ticket: Variant=reply["ticket"]
    if ticket==null: return true
    if not ticket is Dictionary or Protocol.build("rooms_create",ticket).is_empty(): return false
    _request=ticket.duplicate(true)
    _receipt={"ok":true,"code":"waiting","id":ticket["id"]}
    return true

# A recovered mutation has no trusted receipt yet. Preserve the original
# identity, and never synthesize an accepted or matched state.
func restore_mutation(operation: String,data: Dictionary) -> bool:
    if operation not in ["rooms_create","rooms_join","rooms_cancel"] or Protocol.build(operation,data).is_empty(): return false
    if operation=="rooms_join":
        _request={}
    elif operation=="rooms_create":
        _request=data.duplicate(true)
    elif _request.get("id")!=data["id"]:
        _request={"id":data["id"]}
    _receipt={}
    return true
