extends RefCounted

# The finished models of the units, ready-made. Building one means hundreds of
# pieces, joining them and drawing textures point by point: from a tenth of a
# second to two and a half the first time each kind of unit is seen in each
# colour, and the battle stood still meanwhile; and then each piece is one more
# order for the graphics chip in every frame. Here the engine reads them from
# the disk finished, nearly always in the background while people play, and each
# unit is a single mesh (UnitBody3D.gd) in the colours of its nation.
#
# tools/bake_unit_art.gd makes the files with the very same factories, and
# tests/test_finished_units.gd builds every model again and compares. After a change
# in the look of a unit, bake again. A kind without a file is built as always.
const Cache = preload("res://scripts/ui/UnitModelTemplateCache.gd")
const Body = preload("res://scripts/ui/UnitBody3D.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Arsenal = preload("res://scripts/core/ModernArsenal.gd")
const FOLDER := "res://assets/units/finished/"
const NATIONS := 8
# On the root of a model that came from here: its kind, and the paints of its
# own, those that the code paints again.
const MARK := &"unit_art"
const PAINTS := &"unit_art_paints"

# In the order in which they are read ahead: always the same, whatever there is
# in the battle, seen or not.
static var KINDS: Array = Roles.ORDER+Arsenal.ORDER
# The camps that soldiers put up are kept in the same way, a file for each kind
# and state: whole, hit and half ruined. The last two are read once there is a
# camp of that kind on the map.
static var CAMPS: Array = range(12).map(func(i): return camp(["defensivo","reconocimiento","suministros","medico"][i/3],i%3))
static var folder := FOLDER
# How many files have been read, for the tests.
static var reads := 0
static var _read: Dictionary = {}
static var _queue: Array[String] = []
static var _reading := ""
# "role|nation" -> material of the body in those colours.
static var _paints: Dictionary = {}

static func camp(kind: String, stage: int) -> String:
	return "camp_%s_%d" % [kind,stage]

static func path_of(role: String) -> String:
	return folder+role+".res"

static func has(role: String) -> bool:
	# One that could not be read counts as missing: nobody waits for it again.
	return at_hand(role) if _read.has(path_of(role)) else ResourceLoader.exists(path_of(role))

# Read already: another one of this kind, of any nation, costs next to nothing.
static func at_hand(role: String) -> bool:
	return _read.get(path_of(role)) != null

# Reads it now, for whoever can wait (the screen before a battle).
static func fetch(role: String) -> void:
	_open(path_of(role))

# A model of this kind in the colours of that nation, or null when there is no
# file for it. Every one has its own nodes; meshes and materials are shared.
static func take(role: String, nation: int) -> Node3D:
	if nation < 0 or nation >= NATIONS:
		return null
	var art: Resource = _open(path_of(role))
	if art == null:
		return null
	var model: Node3D = art.get_meta("model").instantiate()
	var own := {}
	for row in art.get_meta("coats")[nation]:
		var value: Variant = row[2]
		if value is Material and value.resource_local_to_scene:
			# The code paints this one again: each unit has its own.
			if not own.has(value):
				own[value] = value.duplicate()
			value = own[value]
		model.get_node(row[0]).set(row[1],value)
	Cache._own_containers(model,art.get_meta("containers"))
	Cache._restore_node_refs(model,art.get_meta("refs"))
	Cache._own_multimeshes(model)
	model.set_meta(MARK,role)
	var paints := []
	for row in art.get_meta("worn"):
		paints.append(model.get_node(row[0]).get(row[1]))
	if not paints.is_empty():
		# The root is the last to go: the engine complains about a piece that
		# takes the paint of its surface along with it.
		model.set_meta(PAINTS,paints)
	var key := "%s|%d" % [role,nation]
	if not _paints.has(key):
		var paint: ShaderMaterial = art.get_meta("material").duplicate()
		paint.set_shader_parameter("paints",art.get_meta("paints")[nation])
		_paints[key] = paint
	var body := Body.new()
	body.wear(art,_paints[key])
	model.get_node(art.get_meta("anchor")).add_child(body)
	return model

# Leaves the files of these units on their way, one after another.
static func ask(roles: Array) -> void:
	for role in roles:
		var path := path_of(role)
		if not _read.has(path) and path != _reading and path not in _queue and ResourceLoader.exists(path):
			_queue.append(path)

# Once a frame while a battle is on. True while there is something left to read.
static func tick() -> bool:
	if _reading != "":
		if ResourceLoader.load_threaded_get_status(_reading) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return true
		_keep()
	while not _queue.is_empty():
		var next: String = _queue.pop_front()
		if _read.has(next):
			continue
		if ResourceLoader.load_threaded_request(next) == OK:
			_reading = next
			return true
	return false

# Nobody is waiting for them any more.
static func forget_the_rest() -> void:
	_queue.clear()

static func clear() -> void:
	_queue.clear()
	if _reading != "":
		_keep()
	_read.clear()
	_paints.clear()

static func _keep() -> void:
	# The reader hands its pictures and meshes to the drawing of this thread.
	while ResourceLoader.load_threaded_get_status(_reading) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		RenderingServer.force_sync()
		OS.delay_msec(1)
	_read[_reading] = ResourceLoader.load_threaded_get(_reading)
	_reading = ""
	reads += 1

static func _open(path: String) -> Resource:
	if path == _reading:
		_keep()
	if not _read.has(path):
		_read[path] = load(path) if ResourceLoader.exists(path) else null
		if _read[path] != null:
			reads += 1
	return _read[path]