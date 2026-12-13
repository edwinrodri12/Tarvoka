extends RefCounted
# Private app-local, single-writer pending request journal. No credentials,
# tactical projection or authoritative state. Checksums detect corruption,
# not malicious local tampering. No power-loss/fsync guarantee.
const Protocol = preload("res://scripts/online/OnlineClientProtocolV1.gd")
const MAX_BYTES := 16384
var _root: String

func _init(directory: String = "user://online_pending_v1") -> void:
    _root=directory

func _scope(origin: String, actor: String) -> String:
    return (origin+"\n"+actor).sha256_text()

func _path(origin: String, actor: String) -> String:
    return _root.path_join(_scope(origin,actor)+".json")

static func record(request: Dictionary, seat: int) -> Dictionary:
    if seat not in [0,1]:
        return {}
    var built := Protocol.build("submit",request)
    if built.is_empty():
        return {}
    # Use normalized JSON wire body, not arbitrary caller-provided objects.
    return {"match_id":request["id"],"seat":seat,"body":built["body"]}

static func request_from(record_: Dictionary) -> Dictionary:
    if not Protocol.exact(record_,["match_id","seat","body"]) or not Protocol.valid_uuid(record_["match_id"]) or not Protocol.whole(record_["seat"],0,1) or not record_["body"] is String:
        return {}
    if record_["body"].to_utf8_buffer().size()>Protocol.MAX_BODY:
        return {}
    var parser:=JSON.new()
    if parser.parse(record_["body"])!=OK or not parser.data is Dictionary or not Protocol.exact(parser.data,["request_id","order"]):
        return {}
    var request: Dictionary=parser.data
    request["id"]=record_["match_id"]
    var built:=Protocol.build("submit",request)
    if built.is_empty() or built["body"]!=record_["body"]:
        return {}
    # Restore normalized numeric fields rather than relying on JSON float types.
    request["order"]["version"]=1
    request["order"]["revision"]=int(request["order"]["revision"])
    var checked:=Protocol.normalize_args(request["order"]["kind"],request["order"]["args"])
    request["order"]["args"]=checked["args"]
    return request

func _decode(path: String, scope: String) -> Dictionary:
    var file:=FileAccess.open(path,FileAccess.READ)
    if file==null or file.get_length()>MAX_BYTES:
        return {}
    var raw:=file.get_as_text()
    file.close()
    var parser:=JSON.new()
    if parser.parse(raw)!=OK or not parser.data is Dictionary:
        return {}
    var envelope: Dictionary=parser.data
    if not Protocol.exact(envelope,["version","scope","payload","sha256"]) or not Protocol.whole(envelope["version"],1,1) or envelope["scope"]!=scope or not envelope["payload"] is String or not envelope["sha256"] is String:
        return {}
    var payload: String=envelope["payload"]
    if (scope+":"+payload).sha256_text()!=envelope["sha256"]:
        return {}
    if parser.parse(payload)!=OK or not parser.data is Dictionary or request_from(parser.data).is_empty():
        return {}
    var decoded: Dictionary=parser.data
    decoded["seat"]=int(decoded["seat"])
    return decoded

func load_pending(origin: String, actor: String) -> Dictionary:
    if not Protocol.valid_uuid(actor) or not Protocol.valid_origin(origin,true):
        return {"status":"blocked"}
    var path:=_path(origin,actor)
    var temp:=path+".tmp"
    if FileAccess.file_exists(path):
        if FileAccess.file_exists(temp):
            return {"status":"blocked"}
        var saved:=_decode(path,_scope(origin,actor))
        return {"status":"ready","record":saved} if not saved.is_empty() else {"status":"blocked"}
    if FileAccess.file_exists(temp):
        # Crash before publication: recover a valid staged request, never
        # transmit it automatically. Invalid staged data fails closed.
        var staged:=_decode(temp,_scope(origin,actor))
        if staged.is_empty() or DirAccess.rename_absolute(ProjectSettings.globalize_path(temp),ProjectSettings.globalize_path(path))!=OK:
            return {"status":"blocked"}
        var verified:=_decode(path,_scope(origin,actor))
        return {"status":"ready","record":verified} if verified==staged else {"status":"blocked"}
    return {"status":"empty"}

func save_pending(origin: String, actor: String, entry: Dictionary) -> bool:
    if request_from(entry).is_empty():
        return false
    var loaded:=load_pending(origin,actor)
    if loaded["status"]=="ready":
        return loaded["record"]==entry
    if loaded["status"]!="empty":
        return false
    if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_root))!=OK:
        return false
    var path:=_path(origin,actor)
    var temp:=path+".tmp"
    if FileAccess.file_exists(path) or FileAccess.file_exists(temp):
        return false
    var scope:=_scope(origin,actor)
    var payload:=JSON.stringify(entry,"",true)
    var raw:=JSON.stringify({"version":1,"scope":scope,"payload":payload,"sha256":(scope+":"+payload).sha256_text()},"",true)
    if raw.to_utf8_buffer().size()>MAX_BYTES:
        return false
    var file:=FileAccess.open(temp,FileAccess.WRITE)
    if file==null:
        return false
    file.store_string(raw)
    file.flush()
    var err:=file.get_error()
    file.close()
    if err!=OK or _decode(temp,scope)!=entry:
        return false
    if DirAccess.rename_absolute(ProjectSettings.globalize_path(temp),ProjectSettings.globalize_path(path))!=OK:
        return false
    return _decode(path,scope)==entry

func clear_pending(origin: String, actor: String, entry: Dictionary) -> bool:
    var loaded:=load_pending(origin,actor)
    if loaded["status"]!="ready" or loaded["record"]!=entry:
        return false
    return DirAccess.remove_absolute(ProjectSettings.globalize_path(_path(origin,actor)))==OK and load_pending(origin,actor)["status"]=="empty"
