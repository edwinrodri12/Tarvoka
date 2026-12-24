extends RefCounted
class_name TarvokaBattleViewMode

# How the 3D battle is shown: with its panels, or the board on the whole
# screen with floating controls (Edwin, 23-dic: "un modo más de visualización
# [...] que se pueda jugar completamente normal"). One device setting shared by
# the battle button and both settings menus. Never part of a battle save.
const FILE_PATH := "user://tarvoka_battle_view_v1.cfg"

# Full screen is how every game starts (Edwin, 24-dic: "como default en todas
# las partidas"). The key is new on purpose: a phone that kept the panels from
# when they were the default starts full screen too; choosing panels in the
# settings from now on is remembered.
const FULL_KEY := "whole_board"

static var _loaded := false
static var _full := false
# Story missions cover the screen unless the player asks for the tilted view.
static var _story_full := true
# What is drawn over the map (Edwin, 24-dic: only in the settings).
static var _ranges := true
static var _fps := false

# A test that checks what the player gets calls this before opening the game.
static var _as_player := false

static func play_as_player() -> void:
	_as_player = true
	_loaded = false

# The player never sees the flat board: every battle and mission is 3D. Only
# scripts that drive the game themselves (tests, captures) still open it.
static func always_3d() -> bool:
	return _as_player or OS.has_feature("mobile") or Engine.get_main_loop().get_script() == null

static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	_full = always_3d()
	_story_full = true
	_ranges = true
	_fps = false
	var config := ConfigFile.new()
	if not FileAccess.file_exists(FILE_PATH) or config.load(FILE_PATH) != OK:
		return
	var stored: Variant = config.get_value("view",FULL_KEY,_full)
	_full = stored if stored is bool else _full
	stored = config.get_value("view","story_full_screen",true)
	_story_full = stored if stored is bool else true
	stored = config.get_value("view","ranges",true)
	_ranges = stored if stored is bool else true
	stored = config.get_value("view","fps",false)
	_fps = stored if stored is bool else false

static func _save() -> bool:
	var config := ConfigFile.new()
	config.set_value("view",FULL_KEY,_full)
	config.set_value("view","story_full_screen",_story_full)
	config.set_value("view","ranges",_ranges)
	config.set_value("view","fps",_fps)
	return config.save(FILE_PATH) == OK

static func full_screen() -> bool:
	_load()
	return _full

static func set_full_screen(enabled: bool) -> bool:
	_load()
	_full = enabled
	return _save()

static func story_full_screen() -> bool:
	_load()
	return _story_full

static func set_story_full_screen(enabled: bool) -> bool:
	_load()
	_story_full = enabled
	return _save()

static func ranges() -> bool:
	_load()
	return _ranges

static func set_ranges(enabled: bool) -> bool:
	_load()
	_ranges = enabled
	return _save()

static func fps() -> bool:
	_load()
	return _fps

static func set_fps(enabled: bool) -> bool:
	_load()
	_fps = enabled
	return _save()

static func reload() -> void:
	_loaded = false
