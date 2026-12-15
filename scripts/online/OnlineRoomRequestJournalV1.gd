extends RefCounted
# One pending room mutation per verified origin/account. Credentials, tactical
# snapshots and server responses are never persisted. Single writer; atomic
# rename and checksum protect ordinary restart/corruption, not power loss.
const Protocol=preload("res://scripts/online/OnlineClientProtocolV1.gd")
const MAX_BYTES:=8192
var _root: String

func _init(directory: String="user://online_room_pending_v1") -> void:
    _root=directory

static func record(operation: String, data: Dictionary) -> Dictionary:
    if operation not in ["rooms_create","rooms_join","rooms_cancel","ranked_enqueue","ranked_queue_cancel"] or Protocol.build(operation,data).is_empty():
        return {}
    return {"operation":operation,"data":data.duplicate(true)}

static func valid(entry: Dictionary) -> bool:
    return Protocol.exact(entry,["operation","data"]) and entry["operation"] is String and entry["data"] is Dictionary and not record(entry["operation"],entry["data"]).is_empty()

func _scope(origin: String,actor: String) -> String:
    return ("rooms-v1\n"+origin+"\n"+actor).sha256_text()

func _path(origin: String,actor: String) -> String:
    return _root.path_join(_scope(origin,actor)+".json")

func _decode(path: String,scope: String) -> Dictionary:
    var file:=FileAccess.open(path,FileAccess.READ)
    if file==null: return {}
    if file.get_length()>MAX_BYTES:
        file.close()
        return {}
    var raw:=file.get_as_text()
    file.close()
    var parser:=JSON.new()
    if parser.parse(raw)!=OK: return {}
    var envelope: Variant=parser.data
    if not envelope is Dictionary or not Protocol.exact(envelope,["scope","payload","sha256"]): return {}
    if envelope["scope"]!=scope or not envelope["payload"] is String or not envelope["sha256"] is String: return {}
    var payload: String=envelope["payload"]
    if (scope+":"+payload).sha256_text()!=envelope["sha256"]: return {}
    if parser.parse(payload)!=OK: return {}
    var entry: Variant=parser.data
    if not entry is Dictionary or not valid(entry): return {}
    return entry

func load_pending(origin: String,actor: String) -> Dictionary:
    if not Protocol.valid_uuid(actor) or not Protocol.valid_origin(origin,true): return {"status":"blocked"}
    var path:=_path(origin,actor)
    var temp:=path+".tmp"
    var scope:=_scope(origin,actor)
    if FileAccess.file_exists(path):
        if FileAccess.file_exists(temp): return {"status":"blocked"}
        var entry:=_decode(path,scope)
        return {"status":"ready","record":entry} if not entry.is_empty() else {"status":"blocked"}
    if FileAccess.file_exists(temp):
        var staged:=_decode(temp,scope)
        if staged.is_empty() or DirAccess.rename_absolute(ProjectSettings.globalize_path(temp),ProjectSettings.globalize_path(path))!=OK: return {"status":"blocked"}
        return {"status":"ready","record":staged} if _decode(path,scope)==staged else {"status":"blocked"}
    return {"status":"empty"}

func save_pending(origin: String,actor: String,entry: Dictionary) -> bool:
    if not valid(entry): return false
    var loaded:=load_pending(origin,actor)
    if loaded["status"]=="ready": return loaded["record"]==entry
    if loaded["status"]!="empty": return false
    if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_root))!=OK: return false
    var scope:=_scope(origin,actor)
    var path:=_path(origin,actor)
    var temp:=path+".tmp"
    if FileAccess.file_exists(path) or FileAccess.file_exists(temp): return false
    var payload:=JSON.stringify(entry,"",true)
    var raw:=JSON.stringify({"scope":scope,"payload":payload,"sha256":(scope+":"+payload).sha256_text()},"",true)
    if raw.to_utf8_buffer().size()>MAX_BYTES: return false
    var file:=FileAccess.open(temp,FileAccess.WRITE)
    if file==null: return false
    file.store_string(raw)
    file.flush()
    var err:=file.get_error()
    file.close()
    if err!=OK or _decode(temp,scope)!=entry: return false
    if DirAccess.rename_absolute(ProjectSettings.globalize_path(temp),ProjectSettings.globalize_path(path))!=OK: return false
    return _decode(path,scope)==entry

func clear_pending(origin: String,actor: String,entry: Dictionary) -> bool:
    var loaded:=load_pending(origin,actor)
    if loaded["status"]!="ready" or loaded["record"]!=entry: return false
    return DirAccess.remove_absolute(ProjectSettings.globalize_path(_path(origin,actor)))==OK and load_pending(origin,actor)["status"]=="empty"
