extends RefCounted
# The language of the game. Every text stays in Spanish in the code, in the
# saved battles and in `Label.text`; the engine asks this layer for the words
# to draw each time it shows one. A text with numbers or names in it is found
# by the pattern it was written with ("%d unidades"), so the screens need no
# change. Only what is drawn by hand has to ask with `say`.
const FILE_PATH := "user://tarvoka_language_v1.cfg"
const AUTOMATIC := ""
const SPANISH := "es"
const ENGLISH := "en"
const CHOICES := [AUTOMATIC,SPANISH,ENGLISH]
const NAMES := {AUTOMATIC:"AUTOMÁTICO",SPANISH:"ESPAÑOL",ENGLISH:"ENGLISH"}
# Phones in these languages start in Spanish.
const NEAR_SPANISH := ["es","ca","gl","eu","ast"]
const TEXTS := {ENGLISH:"res://scripts/lang/English.gd"}

static var _choice := AUTOMATIC
static var _loaded := false
static var _layer: Translation
static var _keeper: Node

# The engine keeps the layer until after scripts are gone, which ends in a
# crash on closing: whoever leaves last takes it away.
class Keeper extends Node:
	signal leaving
	func _exit_tree() -> void:
		leaving.emit()

static func choice() -> String:
	_load()
	return _choice

static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	_choice = AUTOMATIC
	var config := ConfigFile.new()
	if FileAccess.file_exists(FILE_PATH) and config.load(FILE_PATH) == OK:
		var stored: Variant = config.get_value("language","choice",AUTOMATIC)
		if stored is String and stored in CHOICES:
			_choice = stored

# What is shown with the present choice. Tests and captures drive the game
# with their own script: for them automatic means Spanish.
static func current() -> String:
	_load()
	if _choice != AUTOMATIC:
		return _choice
	var loop := Engine.get_main_loop()
	if loop != null and loop.get_script() != null:
		return SPANISH
	return SPANISH if OS.get_locale_language() in NEAR_SPANISH else ENGLISH

static func choose(wanted: String) -> bool:
	if not wanted in CHOICES:
		return false
	_load()
	_choice = wanted
	apply()
	var config := ConfigFile.new()
	config.set_value("language","choice",_choice)
	return config.save(FILE_PATH) == OK

static func apply() -> void:
	var wanted := current()
	if _layer != null and _layer.locale == wanted:
		return
	remove()
	if TEXTS.has(wanted):
		_layer = load("res://scripts/lang/Words.gd").new()
		_layer.locale = wanted
		_layer.learn(load(TEXTS[wanted]).texts())
		TranslationServer.add_translation(_layer)
		_keep()
	TranslationServer.set_locale(wanted)

static func remove() -> void:
	if _layer != null:
		TranslationServer.remove_translation(_layer)
		_layer = null

static func _keep() -> void:
	if is_instance_valid(_keeper):
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	_keeper = Keeper.new()
	_keeper.name = "IdiomaDelJuego"
	_keeper.leaving.connect(func() -> void:
		_keeper = null
		remove())
	tree.root.add_child.call_deferred(_keeper)

# For the words that the game paints by hand.
static func say(text: String) -> String:
	return text if _layer == null else _layer.say(text)