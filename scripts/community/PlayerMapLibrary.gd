extends RefCounted

# Maps the player keeps on the device. Saving again replaces the same map;
# a copy is a new one. Nothing leaves the phone.
const Map = preload("res://scripts/community/PlayerMap.gd")
const Drafts = preload("res://scripts/community/CommunityMapDraftStoreV1.gd")
const ROOT := "user://tarvoka_player_maps_v2"
const LAST := "last.txt"
const MAX_MAPS := 100

var _root: String
var _drafts

func _init(root: String = ROOT, drafts: Variant = null) -> void:
	_root = root
	_drafts = drafts if drafts is Drafts else Drafts.new()

static func valid_id(id: String) -> bool:
	if id.length() != 24:
		return false
	for letter in id:
		if letter not in "0123456789abcdef":
			return false
	return true

func _path(id: String) -> String:
	return _root.path_join(id+".json")

func ids() -> Array:
	if not DirAccess.dir_exists_absolute(_root):
		return []
	return Array(DirAccess.get_files_at(_root)).filter(func(name): return name.ends_with(".json") and valid_id(name.trim_suffix(".json"))).map(func(name): return name.trim_suffix(".json"))

func read(id: String) -> Dictionary:
	if not valid_id(id) or not FileAccess.file_exists(_path(id)):
		return {}
	var file := FileAccess.open(_path(id),FileAccess.READ)
	if file == null or file.get_length() > Map.MAX_BYTES:
		return {}
	return Map.decode(file.get_as_text())

# Most recent first.
func list() -> Array:
	var result: Array = []
	for id in ids():
		var data := read(id)
		if not data.is_empty():
			var dims: Vector2i = Map.Rules.map_size(data["terrain"])
			result.append({"id":id,"title":data["title"],"size":dims,"commands":Map.sides(data).size(),
				"biome":data["biome"],"saved":FileAccess.get_modified_time(_path(id))})
	result.sort_custom(func(a,b): return a["saved"] > b["saved"] if a["saved"] != b["saved"] else a["title"] < b["title"])
	return result

# Returns the id of the saved map, or "" when nothing was written.
func save(data: Dictionary, id: String = "") -> String:
	var raw := Map.encode(data)
	if raw.is_empty() or (not id.is_empty() and not valid_id(id)):
		return ""
	if DirAccess.make_dir_recursive_absolute(_root) != OK and not DirAccess.dir_exists_absolute(_root):
		return ""
	if id.is_empty():
		if ids().size() >= MAX_MAPS:
			return ""
		id = Crypto.new().generate_random_bytes(12).hex_encode()
	# Written aside first: a full disk never damages the map already saved.
	var aside := _root.path_join(".writing")
	if not _write(aside,raw) or DirAccess.rename_absolute(aside,_path(id)) != OK or read(id).is_empty():
		return ""
	_write(_root.path_join(LAST),id)
	return id

func _write(path: String, text: String) -> bool:
	var file := FileAccess.open(path,FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(text)
	file.close()
	return FileAccess.get_file_as_string(path) == text

func remove(id: String) -> bool:
	return valid_id(id) and FileAccess.file_exists(_path(id)) and DirAccess.remove_absolute(_path(id)) == OK

# The map the player was working on.
func last() -> String:
	var path := _root.path_join(LAST)
	if not FileAccess.file_exists(path):
		return ""
	var id := FileAccess.get_file_as_string(path).strip_edges()
	return id if valid_id(id) and FileAccess.file_exists(_path(id)) else ""

# Maps of the first editor, which kept every revision apart.
func classic_maps() -> Array:
	return _drafts.list_documents()

func read_classic(id: String) -> Dictionary:
	return Map.from_classic(_drafts.load_document(id))
