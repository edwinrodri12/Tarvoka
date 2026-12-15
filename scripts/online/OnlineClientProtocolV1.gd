extends RefCounted
# Public HTTP protocol only: never decode or persist a server-side SaveCodec.
const MAX_BODY := 4096
const MAX_MAP_BODY := 65536
const MAX_RESPONSE := 262144
const MAX_REVISION := 2147483647

static func _matches(pattern: String, value: String) -> bool:
    var expression := RegEx.new()
    if expression.compile(pattern)!=OK:
        return false
    var found := expression.search(value)
    return found!=null and found.get_start()==0 and found.get_end()==value.length()

static func valid_uuid(value: Variant) -> bool:
    return value is String and _matches("^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$",value)

static func new_uuid() -> String:
    var bytes := Crypto.new().generate_random_bytes(16)
    if bytes.size()!=16:
        return ""
    bytes[6]=(bytes[6]&15)|64
    bytes[8]=(bytes[8]&63)|128
    var hex := bytes.hex_encode()
    return "%s-%s-%s-%s-%s" % [hex.substr(0,8),hex.substr(8,4),hex.substr(12,4),hex.substr(16,4),hex.substr(20,12)]

static func valid_origin(value: String, local_qa: bool = false) -> bool:
    if value.length()>253:
        return false
    if local_qa and OS.is_debug_build() and _matches("^http://127\\.0\\.0\\.1:[0-9]{1,5}$",value):
        var port := int(value.get_slice(":",2))
        return port>=1024 and port<=65535
    # Explicit HTTPS DNS origin only. No path, query, userinfo or redirects.
    return not _matches("^https://[0-9.]+$",value) and _matches("^https://[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?(?:\\.[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?)+$",value)

static func valid_token(value: String) -> bool:
    return value.length()<=8192 and _matches("^[A-Za-z0-9_-]+\\.[A-Za-z0-9_-]+\\.[A-Za-z0-9_-]+$",value)

static func whole(value: Variant, minimum: int, maximum: int) -> bool:
    return (value is int or value is float) and value>=minimum and value<=maximum and value==floor(value)

static func exact(data: Dictionary, keys: Array) -> bool:
    if data.size()!=keys.size():
        return false
    for key in keys:
        if not data.has(key):
            return false
    return true

static func handle_valid(value: Variant) -> bool:
    return value is String and _matches("^[a-z][a-z0-9_]{2,23}$",value)

# Wire-shape checks only. Board bounds, ownership and legality remain server-side.
static func unit_token(value: Variant) -> bool:
    return value is String and not value.is_empty() and value.length()<=64

static func normalize_args(kind: String, args: Dictionary) -> Dictionary:
    var keys: Array=[]
    var token_fields: Array=[]
    match kind:
        "move":
            keys=["unit","x","y"]
            token_fields=["unit"]
        "attack":
            keys=["attacker","defender"]
            token_fields=keys
        "purchase":
            keys=["role","x","y"]
            token_fields=["role"]
        "resupply":
            keys=["unit"]
            token_fields=keys
        "deploy_camp":
            keys=["unit","kind"]
            token_fields=["unit"]
        "attack_camp":
            keys=["attacker","x","y"]
            token_fields=["attacker"]
        "end_turn", "surrender", "claim_timeout":
            pass
        _:
            return {"valid":false}
    if not exact(args,keys):
        return {"valid":false}
    for field in token_fields:
        if not unit_token(args[field]):
            return {"valid":false}
    if kind=="deploy_camp" and args["kind"] not in ["suministros","reconocimiento","defensivo","medico"]:
        return {"valid":false}
    var normalized:=args.duplicate(true)
    if keys.has("x"):
        if not whole(args["x"],0,39) or not whole(args["y"],0,29):
            return {"valid":false}
        normalized["x"]=int(args["x"])
        normalized["y"]=int(args["y"])
    return {"valid":true,"args":normalized}

static func build(operation: String, data: Dictionary = {}) -> Dictionary:
    var path := ""
    var method := "GET"
    var body: Dictionary = {}
    var authored_map := ""
    match operation:
        "ranked_queue_context":
            if not data.is_empty(): return {}
            path="/v1/ranked/queue"
        "ranked_enqueue":
            if not exact(data,["id","season","template","policy"]) or not valid_uuid(data["id"]) or not data["season"] is String or not _matches("^[a-z0-9_-]{1,32}$",data["season"]) or not data["template"] is String or not _matches("^[a-z0-9._-]{1,64}$",data["template"]) or data["policy"]!="48h_v1": return {}
            path="/v1/ranked/queue"
            method="POST"
            body={"id":data["id"],"season":data["season"],"template":data["template"],"turn_seconds":172800}
        "ranked_queue_cancel":
            if not exact(data,["id"]) or not valid_uuid(data["id"]): return {}
            path="/v1/ranked/queue/cancel"
            method="POST"
            body=data
        "ranked_view":
            if not data.is_empty(): return {}
            path="/v1/ranked"
        "ranked_consent":
            if not exact(data,["season","opted_in"]) or not data["season"] is String or not _matches("^[a-z0-9_-]{1,32}$",data["season"]) or not data["opted_in"] is bool: return {}
            path="/v1/ranked/consent"
            method="POST"
            body=data
        "profile":
            if not data.is_empty(): return {}
            path="/v1/profile"
        "register":
            if not exact(data,["handle","discoverable"]) or not handle_valid(data["handle"]) or not data["discoverable"] is bool: return {}
            path="/v1/profile"
            method="POST"
            body=data
        "lookup":
            if not exact(data,["handle"]) or not handle_valid(data["handle"]): return {}
            path="/v1/players/lookup"
            method="POST"
            body=data
        "inbox":
            if not exact(data,["kind","after"]) or data["kind"] not in ["matches","invitations","history"]: return {}
            if data["after"]!=null and not valid_uuid(data["after"]): return {}
            path="/v1/inbox/"+data["kind"]
            if data["after"]!=null: path+="/after/"+data["after"]
        "invite":
            if not exact(data,["invitation_id","invitee_id","template"]) or not valid_uuid(data["invitation_id"]) or not valid_uuid(data["invitee_id"]): return {}
            if not data["template"] is String or not _matches("^[a-z0-9._-]{1,64}$",data["template"]): return {}
            path="/v1/invitations"
            method="POST"
            body=data
        "join", "cancel", "view":
            if not exact(data,["id"]) or not valid_uuid(data["id"]): return {}
            if operation=="view":
                path="/v1/matches/"+data["id"]
            else:
                path="/v1/invitations/"+data["id"]+"/"+operation
                method="POST"
        "rooms_recover":
            if not data.is_empty(): return {}
            path="/v1/rooms/active"
        "rooms_list":
            if not exact(data,["after"]) or (data["after"]!=null and not valid_uuid(data["after"])): return {}
            path="/v1/rooms"
            if data["after"]!=null: path+="/after/"+data["after"]
        "rooms_create":
            if not exact(data,["id","template","mode"]) or not valid_uuid(data["id"]) or data["mode"] not in ["room","quick"]: return {}
            if not data["template"] is String or not _matches("^[a-z0-9._-]{1,64}$",data["template"]): return {}
            path="/v1/rooms"
            method="POST"
            body=data
        "rooms_status", "rooms_join", "rooms_cancel":
            if not exact(data,["id"]) or not valid_uuid(data["id"]): return {}
            path="/v1/rooms/"+data["id"]
            if operation!="rooms_status":
                path+="/"+("join" if operation=="rooms_join" else "cancel")
                method="POST"
        "workshop_search":
            if not exact(data,["query","width","after"]) or not data["query"] is String: return {}
            var query: String=data["query"]
            if query.length()==1 or query.length()>80 or query!=query.strip_edges() or query.to_utf8_buffer().size()>320: return {}
            for i in range(query.length()):
                var ch:=query.unicode_at(i)
                if ch<32 or (ch>=127 and ch<=159): return {}
            if not data["width"] is int or data["width"] not in [0,10,24,40]: return {}
            if data["after"]!=null and not valid_uuid(data["after"]): return {}
            path="/v1/workshop/search"
            method="POST"
            body=data
        "workshop_catalogue", "workshop_own":
            if not exact(data,["after"]) or (data["after"]!=null and not valid_uuid(data["after"])): return {}
            path="/v1/workshop/maps" if operation=="workshop_catalogue" else "/v1/workshop/submissions"
            if data["after"]!=null: path+="/after/"+data["after"]
        "workshop_status", "workshop_withdraw", "workshop_download":
            if not exact(data,["id"]) or not valid_uuid(data["id"]): return {}
            path=("/v1/workshop/maps/" if operation=="workshop_download" else "/v1/workshop/submissions/")+data["id"]
            if operation=="workshop_withdraw":
                path+="/withdraw"
                method="POST"
        "workshop_rating":
            if not exact(data,["id"]) or not valid_uuid(data["id"]): return {}
            path="/v1/workshop/maps/"+data["id"]+"/rating"
        "workshop_rate":
            if not exact(data,["id","rating"]) or not valid_uuid(data["id"]) or not data["rating"] is int or not whole(data["rating"],1,5): return {}
            path="/v1/workshop/maps/"+data["id"]+"/rating"
            method="POST"
            body={"rating":data["rating"]}
        "workshop_report":
            if not exact(data,["id","reason"]) or not valid_uuid(data["id"]) or data["reason"] not in ["inappropriate_title","copied_content","unplayable","other"]: return {}
            path="/v1/workshop/maps/"+data["id"]+"/report"
            method="POST"
            body={"reason":data["reason"]}
        "workshop_submit":
            if not exact(data,["id","document"]) or not valid_uuid(data["id"]) or not data["document"] is String: return {}
            authored_map=data["document"]
            if authored_map.is_empty() or authored_map.to_utf8_buffer().size()>MAX_MAP_BODY: return {}
            path="/v1/workshop/submissions/"+data["id"]
            method="POST"
        "submit":
            if not exact(data,["id","request_id","order"]) or not valid_uuid(data["id"]) or not valid_uuid(data["request_id"]) or not data["order"] is Dictionary: return {}
            var order: Dictionary=data["order"]
            if not exact(order,["version","revision","kind","args"]) or not whole(order["version"],1,1) or not whole(order["revision"],0,MAX_REVISION) or not order["args"] is Dictionary: return {}
            if not order["kind"] is String: return {}
            var checked := normalize_args(order["kind"],order["args"])
            if not checked["valid"]: return {}
            order=order.duplicate(true)
            order["args"]=checked["args"]
            order["version"]=1
            order["revision"]=int(order["revision"])
            if JSON.stringify(order).to_utf8_buffer().size()>2048: return {}
            path="/v1/matches/"+data["id"]+"/orders"
            method="POST"
            body={"request_id":data["request_id"],"order":order}
        _:
            return {}
    var raw := authored_map if operation=="workshop_submit" else (JSON.stringify(body,"",true) if method=="POST" else "")
    if raw.to_utf8_buffer().size()>(MAX_MAP_BODY if operation=="workshop_submit" else MAX_BODY):
        return {}
    return {"path":path,"method":method,"body":raw}

static func parse_response(status: int, raw: PackedByteArray) -> Dictionary:
    if raw.size()>MAX_RESPONSE:
        return {"ok":false,"code":"invalid_response"}
    var text := raw.get_string_from_utf8()
    if text.to_utf8_buffer()!=raw:
        return {"ok":false,"code":"invalid_response"}
    var parser := JSON.new()
    if parser.parse(text)!=OK or not parser.data is Dictionary:
        return {"ok":false,"code":"invalid_response"}
    var data: Dictionary=parser.data
    if status==200 and data.get("ok") is bool and data["ok"]:
        return data
    # Do not relay unexpected response fields or any server diagnostics.
    if status>=400 and status<=599 and data.get("ok") is bool and not data["ok"] and data.get("code") is String:
        var code: String=data["code"]
        # A proxy/server 5xx must never masquerade as a definitive rejection
        # and cause deletion of the durable pending request.
        var statuses := {"unauthorized":[401],"unavailable":[404,503],"busy":[503],"rate_limited":[429],
            "not_found":[404],"invalid_request":[400,413],"invalid_order":[400],"illegal_order":[422],
            "stale_revision":[409],"not_available":[409],"request_id_conflict":[409],"ruleset_mismatch":[409],
            "invalid_transition":[503],"template_unavailable":[404],"invitation_conflict":[409],
            "invitation_limit":[429],"handle_taken":[409],"handle_immutable":[409],
            "invalid_map":[422],"submission_conflict":[409],"submission_limit":[429],"feedback_limit":[429],"room_conflict":[409],"room_limit":[429],"consent_required":[409]}
        if statuses.has(code) and status in statuses[code]:
            var result := {"ok":false,"code":code}
            if whole(data.get("revision"),0,MAX_REVISION):
                result["revision"]=int(data["revision"])
            return result
    return {"ok":false,"code":"invalid_response"}
