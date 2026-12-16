extends RefCounted
# Offline draft library. Content IDs identify immutable validated documents.
# Root is trusted application configuration, never a value from imported maps.
const Maps = preload("res://scripts/online/CommunityMapV1.gd")
const Gateway = preload("res://scripts/online/LocalMatchGatewayV1.gd")
const MAX_DRAFTS := 128
var _root: String

func _init(root: String = "user://tarvoka_workshop_drafts_v1") -> void:
    _root = root

static func valid_id(id: String) -> bool:
    if id.length()!=64:
        return false
    for i in range(64):
        if not id.substr(i,1) in "0123456789abcdef":
            return false
    return true

func _path(id: String) -> String:
    return _root.path_join(id+".json")

func load_document(id: String) -> Dictionary:
    if not valid_id(id) or _root.is_empty() or not FileAccess.file_exists(_path(id)):
        return {}
    var file := FileAccess.open(_path(id),FileAccess.READ)
    if file == null or file.get_length()>Maps.MAX_BYTES:
        return {}
    var raw := file.get_as_text()
    file.close()
    if raw.sha256_text()!=id:
        return {}
    return Maps.decode(raw)

func list_documents() -> Array:
    if _root.is_empty() or not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(_root)):
        return []
    var result: Array = []
    var files := DirAccess.get_files_at(_root)
    files.sort()
    for name in files:
        if not name.ends_with(".json"):
            continue
        var id := name.trim_suffix(".json")
        if not valid_id(id):
            continue
        var map := load_document(id)
        if not map.is_empty():
            result.append({"id":id,"title":map["title"]})
        if result.size() >= MAX_DRAFTS:
            break
    return result

func save_document(data: Dictionary) -> String:
    if _root.is_empty():
        return ""
    var normalized := Maps.decode(Maps.encode(data))
    if normalized.is_empty():
        return ""
    var raw := Maps.encode(normalized)
    if raw.is_empty():
        return ""
    var id := raw.sha256_text()
    var absolute_root := ProjectSettings.globalize_path(_root)
    if DirAccess.make_dir_recursive_absolute(absolute_root)!=OK and not DirAccess.dir_exists_absolute(absolute_root):
        return ""
    if FileAccess.file_exists(_path(id)):
        return id if load_document(id)==normalized else ""
    # Count all well-shaped filenames, including damaged ones, to bound disk use.
    var count := 0
    for name in DirAccess.get_files_at(_root):
        if name.ends_with(".json") and valid_id(name.trim_suffix(".json")):
            count += 1
    if count >= MAX_DRAFTS:
        return ""
    var temporary := _root.path_join(".pending_"+Gateway.new_token())
    var file := FileAccess.open(temporary,FileAccess.WRITE)
    if file == null:
        return ""
    file.store_string(raw)
    file.flush()
    var err := file.get_error()
    file.close()
    if err != OK or FileAccess.get_file_as_string(temporary)!=raw:
        DirAccess.remove_absolute(ProjectSettings.globalize_path(temporary))
        return ""
    if DirAccess.rename_absolute(ProjectSettings.globalize_path(temporary),ProjectSettings.globalize_path(_path(id)))!=OK:
        DirAccess.remove_absolute(ProjectSettings.globalize_path(temporary))
        return ""
    return id if load_document(id)==normalized else ""
