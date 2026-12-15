extends RefCounted
const Protocol=preload("res://scripts/online/OnlineClientProtocolV1.gd")
var _context: Dictionary={}

func reset() -> void:
    _context={}

func current() -> Dictionary:
    return _context.duplicate(true)

static func template_valid(value: Variant) -> bool:
    return value is String and Protocol._matches("^[a-z0-9._-]{1,64}$",value)

static func season_valid(value: Variant) -> bool:
    return value is String and Protocol._matches("^[a-z0-9_-]{1,32}$",value)

static func valid_ticket(value: Variant) -> bool:
    if not value is Dictionary or not Protocol.exact(value,["id","season","template","status","match_id"]): return false
    if not Protocol.valid_uuid(value["id"]) or not season_valid(value["season"]) or not template_valid(value["template"]) or value["status"] not in ["waiting","matched","cancelled","expired"]: return false
    return Protocol.valid_uuid(value["match_id"]) if value["status"]=="matched" else value["match_id"]==null

func accept_context(reply: Dictionary) -> bool:
    if not Protocol.exact(reply,["ok","season","templates","turn_seconds","ticket","can_enqueue"]) or not reply["ok"] is bool or not reply["ok"] or not Protocol.whole(reply["turn_seconds"],172800,172800) or not reply["can_enqueue"] is bool or not reply["templates"] is Array or reply["templates"].size()>8: return false
    if reply["season"]==null:
        if not reply["templates"].is_empty() or reply["can_enqueue"]: return false
    elif not season_valid(reply["season"]): return false
    var previous: String=""
    for value in reply["templates"]:
        if not template_valid(value) or value<=previous: return false
        previous=value
    if reply["ticket"]!=null and not valid_ticket(reply["ticket"]): return false
    _context=reply.duplicate(true)
    _context["turn_seconds"]=172800
    return true

func create_request(template: String) -> Dictionary:
    var ticket: Variant=_context.get("ticket")
    if not _context.get("can_enqueue",false) or _context.get("season")==null or template not in _context.get("templates",[]) or (ticket is Dictionary and ticket["status"]=="waiting"):
        return {}
    return {"id":Protocol.new_uuid(),"season":_context["season"],"template":template,"policy":"48h_v1"}

func accept_receipt(operation: String,request: Dictionary,reply: Dictionary) -> bool:
    if operation not in ["ranked_enqueue","ranked_queue_cancel"] or Protocol.build(operation,request).is_empty() or not Protocol.exact(reply,["ok","ticket"]) or not reply["ok"] is bool or not reply["ok"] or not valid_ticket(reply["ticket"]): return false
    var ticket: Dictionary=reply["ticket"]
    if ticket["id"]!=request["id"]: return false
    if operation=="ranked_enqueue" and (ticket["season"]!=request["season"] or ticket["template"]!=request["template"]): return false
    if operation=="ranked_queue_cancel" and ticket["status"]=="waiting": return false
    if _context.is_empty():
        _context={"ok":true,"season":null,"templates":[],"turn_seconds":172800,"ticket":null,"can_enqueue":false}
    _context["ticket"]=ticket.duplicate(true)
    # Every mutation invalidates admission eligibility until the next query.
    _context["can_enqueue"]=false
    return true
