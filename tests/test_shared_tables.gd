extends SceneTree
# The computer thinks on another thread while the screen reads the same rules.
# In Godot 4.3 a "const" list is read through one shared slot: two threads
# reading it at once get each other's values, or the game closes. A list the
# computer can reach has to be a "static var".
var checks := 0
var failures := 0
var seen := {}

func _check(good: bool, what: String) -> void:
	checks += 1
	if not good:
		failures += 1
		print("FAIL ",what)

func _has_list(value: Variant) -> bool:
	if value is Array:
		return true
	if value is Dictionary:
		for key in value:
			if key is Array or _has_list(value[key]):
				return true
	return false

func _locked(value: Variant) -> bool:
	if value is Array:
		return value.is_read_only() or value.any(_locked)
	if value is Dictionary:
		return value.values().any(_locked)
	return false

func _walk(script: Script) -> void:
	if script == null or seen.has(script.resource_path):
		return
	seen[script.resource_path] = script
	_walk(script.get_base_script())
	# Static variables: a read-only list is just as unsafe there.
	for item in script.get_property_list():
		if item["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			_check(not _locked(script.get(item["name"])),"%s %s is read-only" % [script.resource_path.get_file(),item["name"]])
	var map: Dictionary = script.get_script_constant_map()
	for name in map:
		if map[name] is Script:
			_walk(map[name])
		else:
			_check(not _has_list(map[name]),"%s %s is a const list the computer's thread can reach" % [script.resource_path.get_file(),name])

func _read(rounds: int) -> int:
	var rules: Script = load("res://scripts/core/Rules.gd")
	var arsenal: Script = load("res://scripts/core/ModernArsenal.gd")
	var steps := [Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]
	var sight: Array = load("res://scripts/core/Visibility.gd").DIAMONDS
	var order: Array = arsenal.ORDER.duplicate()
	var wrong := 0
	for n in range(rounds/200):
		for radius in range(4):
			var places := 0
			for entry in sight[radius]:
				places += int(absi(entry[0].x)+absi(entry[0].y) <= radius)
			wrong += int(places != 2*radius*(radius+1)+1)
	for n in range(rounds):
		var at := 0
		for step in rules.DIRECTIONS:
			wrong += int(step != steps[at])
			at += 1
		wrong += int(arsenal.ORDER[n%order.size()] != order[n%order.size()])
	return wrong

func _initialize() -> void:
	_walk(load("res://scripts/core/AIThinking.gd"))
	_check(seen.size() > 35,"the walk reaches the rules")
	_check(not _locked(load("res://scripts/core/Visibility.gd").DIAMONDS),"the rays of sight")
	# Tables taken from another script keep its content.
	var Roles = load("res://scripts/core/UnitRoles.gd")
	var Economy = load("res://scripts/core/UrbanEconomy.gd")
	var Rules = load("res://scripts/core/Rules.gd")
	_check(load("res://scripts/ui/BattleUnitTransfer3D.gd").INFANTRY == Roles.INFANTRY and Roles.INFANTRY.size() >= 5,"infantry of the model transfer")
	_check(load("res://scripts/ui/BattleHitFeedback3D.gd").INFANTRY == Roles.INFANTRY,"infantry of the hit feedback")
	_check(load("res://scripts/ui/BattlefieldPreview.gd").SIZES == Rules.SIZES and Rules.SIZES.size() == 6,"sizes of the preview")
	_check(Economy.MODERN_CITY_INCOME == Economy.Progression.CITY_INCOME[0],"first income of a city")
	_check(load("res://scripts/ui/ModelCatalog3D.gd").IDS.size() == Roles.ORDER.size()+Roles.Arsenal.ORDER.size()+7,"models of the catalogue")
	_check(load("res://scripts/community/CommunityMapEditorScreenV1.gd").ROLE_OPTIONS == Roles.ORDER+Roles.Arsenal.ORDER,"units of the map editor")
	var threads := []
	for i in range(4):
		var thread := Thread.new()
		thread.start(_read.bind(200000))
		threads.append(thread)
	for thread in threads:
		_check(thread.wait_to_finish() == 0,"four threads read the same tables")
	print("%s shared tables: %d checks, %d failures" % ["PASS" if failures == 0 else "FAILED",checks,failures])
	quit(1 if failures > 0 else 0)