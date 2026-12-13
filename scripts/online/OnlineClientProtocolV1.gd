extends RefCounted
# Public HTTP protocol only: never decode or persist a server-side SaveCodec.
const MAX_BODY := 4096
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

static func build(operation: String, data: Dictionary = {}) -> Dictionary:
    var path := ""
    var method := "GET"
    var body: Dictionary = {}
    match operation:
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
            if not exact(data,["kind","after"]) or data["kind"] not in ["matches","invitations"]: return {}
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
        "submit":
            if not exact(data,["id","request_id","order"]) or not valid_uuid(data["id"]) or not valid_uuid(data["request_id"]) or not data["order"] is Dictionary: return {}
            var order: Dictionary=data["order"]
            if not exact(order,["version","revision","kind","args"]) or not whole(order["version"],1,1) or not whole(order["revision"],0,MAX_REVISION) or not order["args"] is Dictionary: return {}
            if order["kind"] not in ["move","attack","end_turn","purchase","resupply","deploy_camp","attack_camp"]: return {}
            order=order.duplicate(true)
            order["version"]=1
            order["revision"]=int(order["revision"])
            if JSON.stringify(order).to_utf8_buffer().size()>2048: return {}
            path="/v1/matches/"+data["id"]+"/orders"
            method="POST"
            body={"request_id":data["request_id"],"order":order}
        _:
            return {}
    var raw := JSON.stringify(body,"",true) if method=="POST" else ""
    if raw.to_utf8_buffer().size()>MAX_BODY:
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
        if code in ["unauthorized","unavailable","busy","rate_limited","not_found","invalid_request","invalid_order","illegal_order","stale_revision","not_available","request_id_conflict","ruleset_mismatch","invalid_transition","template_unavailable","invitation_conflict","invitation_limit","handle_taken","handle_immutable"]:
            var result := {"ok":false,"code":code}
            if whole(data.get("revision"),0,MAX_REVISION):
                result["revision"]=int(data["revision"])
            return result
    return {"ok":false,"code":"invalid_response"}
