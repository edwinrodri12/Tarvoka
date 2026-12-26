extends RefCounted

# Where the battles outside the story are kept: the automatic one and five that
# the player fills by hand. The first of these is the file the game always had,
# so nobody loses the battle saved before there were more.
const Store = preload("res://scripts/core/SaveStore.gd")
const AUTO := "auto"
const HAND := ["manual","slot2","slot3","slot4","slot5"]
const PATHS := {
	"auto":"user://tarvoka_autosave_v1.json","manual":Store.DEFAULT_PATH,
	"slot2":"user://tarvoka_battle_slot2_v1.json","slot3":"user://tarvoka_battle_slot3_v1.json",
	"slot4":"user://tarvoka_battle_slot4_v1.json","slot5":"user://tarvoka_battle_slot5_v1.json"}
# Slot of the battle in the automatic save. It is remembered after closing the
# game, so saving the same battle again does not fill another slot.
const MEMO := "user://tarvoka_battle_slot_v1.json"
const MONTHS := ["ene","feb","mar","abr","may","jun","jul","ago","sep","oct","nov","dic"]

static func keys() -> Array:
	return [AUTO]+HAND

# "" when the path is not one of ours.
static func key_of(path: String) -> String:
	var found: Variant = PATHS.find_key(path)
	return found if found is String else ""

static func title(key: String) -> String:
	return "AUTOMÁTICO" if key == AUTO else "RANURA %d" % (HAND.find(key)+1)

# For the middle of a sentence.
static func called(key: String) -> String:
	return "el guardado automático" if key == AUTO else "la ranura %d" % (HAND.find(key)+1)

# A file that cannot be read still counts: it is not ours to throw away.
static func used(key: String) -> bool:
	return FileAccess.file_exists(PATHS[key]) or FileAccess.file_exists(PATHS[key]+".bak")

static func first_free() -> String:
	for key in HAND:
		if not used(key):
			return key
	return ""

static func current() -> String:
	if not FileAccess.file_exists(MEMO):
		return ""
	var reader := JSON.new()
	if reader.parse(FileAccess.get_file_as_string(MEMO)) != OK or not reader.data is Dictionary:
		return ""
	var key: Variant = reader.data.get("slot")
	return key if key is String and key in HAND and used(key) else ""

# "" when another battle begins.
static func remember(key: String) -> void:
	if key not in HAND:
		if FileAccess.file_exists(MEMO):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(MEMO))
		return
	var file := FileAccess.open(MEMO,FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"version":1,"slot":key}))

static func saved_at(key: String) -> String:
	var path: String = PATHS[key]
	if not FileAccess.file_exists(path):
		path += ".bak"
	if not FileAccess.file_exists(path):
		return ""
	return when(int(FileAccess.get_modified_time(path)),int(Time.get_unix_time_from_system()),int(Time.get_time_zone_from_system()["bias"]))

# The date of the file, in the time of the device. Only to be read.
static func when(saved: int, now: int, minutes_from_utc: int) -> String:
	if saved <= 0:
		return ""
	saved += minutes_from_utc*60
	now += minutes_from_utc*60
	var date: Dictionary = Time.get_datetime_dict_from_unix_time(saved)
	var hour := "%d:%02d" % [date["hour"],date["minute"]]
	match now/86400-saved/86400:
		0:
			return "Hoy · "+hour
		1:
			return "Ayer · "+hour
	var day := "%d %s" % [date["day"],MONTHS[date["month"]-1]]
	return day+" · "+hour if date["year"] == Time.get_datetime_dict_from_unix_time(now)["year"] else "%s %d" % [day,date["year"]]
