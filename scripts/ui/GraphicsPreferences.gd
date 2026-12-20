extends RefCounted
class_name TarvokaGraphicsPreferences

# Individual graphics options (R1 #1857, requested by Edwin 19-dic): each
# costly effect that is not essential to read the battle can be switched off.
# Defaults reproduce the previous behaviour exactly; the RENDIMIENTO preset
# (battery_saver, DisplayPreferences) still switches all of them off at once.
# Kept in its own versioned file, separate from DisplayPreferences (whose
# four-field contract other screens rely on) and from SaveStore/SaveCodec:
# a visual option can never change rules, AI, fog, economy or saved battles.
#
# Measured on GL Compatibility (the Android renderer), 10x8 battle:
# - shadows: the shadowed sun draws every object in an extra additive pass
#   (colour pass 895 vs 453 draws) plus the shadow map;
# - native_resolution: the high-quality profile renders the 3D map at the
#   phone's physical pixels (up to 2560x1440) instead of 1280x800;
# - antialiasing: MSAA 2x on the 3D map;
# - weather_effects: animated rain and snow particles.
const FILE_PATH := "user://tarvoka_graphics_preferences_v1.cfg"
const VERSION := 1
const FIELDS: Array[String] = ["shadows", "native_resolution", "antialiasing", "weather_effects"]

static var _active: Dictionary = {}
static var _loaded := false

static func defaults() -> Dictionary:
	return {"shadows": true, "native_resolution": true, "antialiasing": true, "weather_effects": true}

static func load_config(path: String = FILE_PATH) -> Dictionary:
	var values: Dictionary = defaults()
	if not path.begins_with("user://") or not FileAccess.file_exists(path):
		return values
	var config := ConfigFile.new()
	if config.load(path) != OK:
		return values
	var version: Variant = config.get_value("graphics", "version", -1)
	if not (version is int) or version != VERSION:
		return values
	for key in FIELDS:
		if config.has_section_key("graphics", key):
			var content: Variant = config.get_value("graphics", key)
			if content is bool:
				values[key] = content
	return values

static func save_config(values: Dictionary, path: String = FILE_PATH) -> bool:
	if not path.begins_with("user://"):
		return false
	for key in FIELDS:
		if not values.has(key) or not values[key] is bool:
			return false
	var config := ConfigFile.new()
	config.set_value("graphics", "version", VERSION)
	for key in FIELDS:
		config.set_value("graphics", key, values[key])
	return config.save(path) == OK

# Session values, loaded once. Rendering code reads these every frame.
static func current() -> Dictionary:
	if not _loaded:
		_active = load_config()
		_loaded = true
	return _active.duplicate()

static func enabled(key: String) -> bool:
	if not _loaded:
		current()
	return bool(_active.get(key, true))

# Applies the value for this session even if the file cannot be written;
# returns whether it was saved.
static func set_enabled(key: String, value: bool) -> bool:
	if not key in FIELDS:
		return false
	current()
	_active[key] = value
	return save_config(_active)

# Tests and profile switches: forget the session values and reload lazily.
static func reload() -> void:
	_loaded = false
	_active = {}
