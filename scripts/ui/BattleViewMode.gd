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
# Size of every text and button, menus included (24-dic, accessibility).
const SIZES := [1.0,1.15,1.3]
const SIZE_NAMES := ["NORMAL","GRANDE","MUY GRANDE"]
static var _size := 0
# The story tells its beginning once by itself; later, when it is asked for.
static var _prologue_seen := false

# The emulator tests tap their way through the same small battle every time;
# only a build made for them carries the mark.
static var plain_battle := OS.has_feature("qa_plain_battle")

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
	_size = 0
	_prologue_seen = false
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
	stored = config.get_value("view","interface_size",0)
	_size = clampi(stored,0,SIZES.size()-1) if stored is int else 0
	stored = config.get_value("view","prologue_seen",false)
	_prologue_seen = stored if stored is bool else false

static func _save() -> bool:
	var config := ConfigFile.new()
	config.set_value("view",FULL_KEY,_full)
	config.set_value("view","story_full_screen",_story_full)
	config.set_value("view","ranges",_ranges)
	config.set_value("view","fps",_fps)
	config.set_value("view","interface_size",_size)
	config.set_value("view","prologue_seen",_prologue_seen)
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

static func prologue_pending() -> bool:
	_load()
	return always_3d() and not _prologue_seen

static func set_prologue_seen() -> bool:
	_load()
	_prologue_seen = true
	return _save()

static func interface_size() -> int:
	_load()
	return _size

static func set_interface_size(index: int) -> bool:
	_load()
	_size = clampi(index,0,SIZES.size()-1)
	return _save()

# Menus with little height draw smaller letters so that all fits. When the
# height is little because the player asked for bigger letters, shrinking them
# undid what was asked: "Muy grande" looked like "Normal". Then they keep
# their size and the lists move.
static func small_letters(low: bool) -> bool:
	return low and interface_size() == 0

# The whole window at once: every screen already adapts to its extent.
static func apply_interface_size(window: Window) -> void:
	window.content_scale_factor = SIZES[interface_size()]

static func reload() -> void:
	_loaded = false
