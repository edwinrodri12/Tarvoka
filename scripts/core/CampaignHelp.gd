extends RefCounted

# Nobody stays stuck in the story. After two defeats in the same mission the
# player may go on with the next chapter. The mission stays pending: it earns
# nothing, later chapters read it as not played, and it can be won any day.
const DEFEATS := 2
const DEFAULT_PATH := "user://tarvoka_story_help_v1.json"
const LAST := 50

static var path := DEFAULT_PATH
static var _seen_path := ""
static var _defeats := {}
static var _passed := {}

static func _read() -> void:
	if _seen_path == path:
		return
	_seen_path = path
	_defeats = {}
	_passed = {}
	if not FileAccess.file_exists(path):
		return
	var reader := JSON.new()
	if reader.parse(FileAccess.get_file_as_string(path)) == OK and reader.data is Dictionary:
		_add(reader.data)

# Numbers as JSON gives them.
static func _add(data: Dictionary) -> void:
	var defeats: Variant = data.get("defeats")
	if defeats is Dictionary:
		for key in defeats:
			var chapter: int = str(key).to_int()
			if _valid(chapter) and defeats[key] is float:
				_defeats[chapter] = maxi(clampi(int(defeats[key]),0,99),int(_defeats.get(chapter,0)))
	var passed: Variant = data.get("passed")
	if passed is Array:
		for value in passed:
			# A chapter is only passed with its defeats, never by a stray number.
			if value is float and _valid(int(value)) and int(_defeats.get(int(value),0)) >= DEFEATS:
				_passed[int(value)] = true

static func _valid(chapter: int) -> bool:
	return chapter >= 1 and chapter < LAST

# To go to another phone, and to add what comes from it: nothing is taken away.
static func record() -> Dictionary:
	_read()
	var defeats := {}
	for chapter in _defeats:
		defeats[str(chapter)] = _defeats[chapter]
	return {"version":1,"defeats":defeats,"passed":_passed.keys()}

static func absorb(other: Dictionary) -> bool:
	var before := record()
	_add(other)
	return record() == before or _write()

static func _write() -> bool:
	var file := FileAccess.open(path,FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(record()))
	file.flush()
	return file.get_error() == OK

static func reload() -> void:
	_seen_path = ""

static func defeats(chapter: int) -> int:
	_read()
	return int(_defeats.get(chapter,0))

static func defeat(chapter: int) -> void:
	_read()
	if _valid(chapter):
		_defeats[chapter] = mini(99,int(_defeats.get(chapter,0))+1)
		_write()

static func offers(chapter: int) -> bool:
	return _valid(chapter) and defeats(chapter) >= DEFEATS

static func pass_over(chapter: int) -> bool:
	if not offers(chapter):
		return false
	_passed[chapter] = true
	return _write()

static func passed(chapter: int) -> bool:
	_read()
	return _passed.has(chapter)