extends RefCounted
class_name TarvokaBattleViewMode

# How the 3D battle is shown: with its panels, or the board on the whole
# screen with floating controls (Edwin, 23-dic: "un modo más de visualización
# [...] que se pueda jugar completamente normal"). One device setting shared by
# the battle button and both settings menus. Never part of a battle save.
const FILE_PATH := "user://tarvoka_battle_view_v1.cfg"

static var _loaded := false
static var _full := false

static func full_screen() -> bool:
	if not _loaded:
		_loaded = true
		var config := ConfigFile.new()
		var stored: Variant = config.get_value("view","full_screen",false) if FileAccess.file_exists(FILE_PATH) and config.load(FILE_PATH) == OK else false
		_full = stored if stored is bool else false
	return _full

static func set_full_screen(enabled: bool) -> bool:
	_loaded = true
	_full = enabled
	var config := ConfigFile.new()
	config.set_value("view","full_screen",enabled)
	return config.save(FILE_PATH) == OK

static func reload() -> void:
	_loaded = false
