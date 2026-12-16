extends RefCounted
# Downloaded authored maps, not authoritative battle snapshots. Public content
# survives logout; offline availability is not proof of current server approval.
const Maps = preload("res://scripts/community/CommunityMapV1.gd")
const Drafts = preload("res://scripts/community/CommunityMapDraftStoreV1.gd")
const Protocol = preload("res://scripts/online/OnlineClientProtocolV1.gd")
const MAX_MAPS := 128
var _root: String

func _init(root: String = "user://tarvoka_workshop_downloads_v1") -> void:
    _root=root

func _path(id: String) -> String:
    return _root.path_join(id+".json")

func _read(path: String, id: String) -> String:
    if not Drafts.valid_id(id):
        return ""
    var file := FileAccess.open(path,FileAccess.READ)
    if file==null:
        return ""
    var length := file.get_length()
    if length<2 or length>Maps.MAX_BYTES:
        file.close()
        return ""
    var bytes := file.get_buffer(length)
    file.close()
    var raw := bytes.get_string_from_utf8()
    if bytes.size()!=length or raw.to_utf8_buffer()!=bytes or raw.sha256_text()!=id or Maps.decode(raw).is_empty():
        return ""
    return raw

func load_document(id: String) -> Dictionary:
    if _root.is_empty() or not Drafts.valid_id(id):
        return {}
    var raw := _read(_path(id),id)
    return Maps.decode(raw) if not raw.is_empty() else {}

func list_documents() -> Array:
    if _root.is_empty() or not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(_root)):
        return []
    var result: Array=[]
    var names := DirAccess.get_files_at(_root)
    names.sort()
    for name in names:
        if not name.ends_with(".json"):
            continue
        var id := name.trim_suffix(".json")
        var document := load_document(id)
        if not document.is_empty():
            result.append({"map_id":id,"title":document["title"],"width":document["terrain"][0].size(),"height":document["terrain"].size()})
        if result.size()>=MAX_MAPS:
            break
    return result

func import_download(expected_id: String, reply: Dictionary) -> String:
    if not Protocol.valid_uuid(expected_id) or not Protocol.exact(reply,["ok","id","map_id","document"]) or not reply["ok"] is bool or not reply["ok"] or reply["id"]!=expected_id:
        return ""
    if not reply["map_id"] is String or not Drafts.valid_id(reply["map_id"]) or not reply["document"] is String:
        return ""
    var id: String=reply["map_id"]
    var raw: String=reply["document"]
    if _root.is_empty() or raw.to_utf8_buffer().size()>Maps.MAX_BYTES or raw.sha256_text()!=id or Maps.decode(raw).is_empty():
        return ""
    var absolute := ProjectSettings.globalize_path(_root)
    if DirAccess.make_dir_recursive_absolute(absolute)!=OK and not DirAccess.dir_exists_absolute(absolute):
        return ""
    var path := _path(id)
    var stage := path+".tmp"
    if FileAccess.file_exists(path):
        return id if _read(path,id)==raw else ""
    # Count unique content names including partial/corrupt files. A retry may
    # finish its existing stage, but cannot reserve another slot at capacity.
    var ids: Dictionary={}
    for name in DirAccess.get_files_at(_root):
        var key := name.trim_suffix(".tmp").trim_suffix(".json")
        if (name.ends_with(".json") or name.ends_with(".json.tmp")) and Drafts.valid_id(key):
            ids[key]=true
    if not ids.has(id) and ids.size()>=MAX_MAPS:
        return ""
    if FileAccess.file_exists(stage) and _read(stage,id)!=raw:
        if DirAccess.remove_absolute(ProjectSettings.globalize_path(stage))!=OK:
            return ""
    if not FileAccess.file_exists(stage):
        var file := FileAccess.open(stage,FileAccess.WRITE)
        if file==null:
            return ""
        file.store_string(raw)
        file.flush()
        var err := file.get_error()
        file.close()
        if err!=OK or _read(stage,id)!=raw:
            DirAccess.remove_absolute(ProjectSettings.globalize_path(stage))
            return ""
    if DirAccess.rename_absolute(ProjectSettings.globalize_path(stage),ProjectSettings.globalize_path(path))!=OK:
        return ""
    return id if _read(path,id)==raw else ""

func remove_document(id: String) -> bool:
    if _root.is_empty() or not Drafts.valid_id(id):
        return false
    var path := _path(id)
    for candidate in [path+".tmp",path]:
        if FileAccess.file_exists(candidate) and DirAccess.remove_absolute(ProjectSettings.globalize_path(candidate))!=OK:
            return false
    return true

func copy_to_drafts(id: String, drafts: Variant) -> String:
    var document := load_document(id)
    if document.is_empty() or not drafts is Drafts:
        return ""
    return drafts.save_document(document)

func start_offline(id: String, starter: int = 0) -> Dictionary:
    return Maps.start_battle(load_document(id),starter)
