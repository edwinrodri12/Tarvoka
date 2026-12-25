extends RefCounted

# The four levels of play (GAME_DESIGN, "Dificultad"). They change how well the
# rival plays, never its money, its units, the rules or what it can see.
# "" is Soldado, the usual one: it is not written anywhere, so whatever was
# saved before there were levels keeps the level it always had.
const USUAL := ""
static var ALL: Array = ["recluta","","veterano","estratega"]
static var NAMES := {"recluta":"Recluta","":"Soldado","veterano":"Veterano","estratega":"Estratega"}
static var ABOUT := {
	"recluta":"Para aprender: dispara a lo primero que ve, gasta sin plan y no retira a sus heridos.",
	"":"Equilibrada: remata, retira a sus heridos y ahorra para los blindados.",
	"veterano":"Exigente: refuerza sin parar y elige unidades y blancos contra tu ejército.",
	"estratega":"La más dura: expande su economía, coordina los ataques y protege sus mejores unidades."}
# Said wherever the level is chosen.
const FAIR := "El rival nunca tiene más dinero ni ve más que tú."

# The one the player chose last, for every mode of the game.
const DEFAULT_PATH := "user://tarvoka_difficulty_v1.json"
static var path := DEFAULT_PATH
static var _read_from := ""
static var _chosen := USUAL

# As stored in a battle or a mission, where the usual one is left out.
static func stored(level: Variant) -> bool:
	return level is String and level != USUAL and level in ALL

static func title(level: Variant) -> String:
	return NAMES.get(level,NAMES[USUAL])

static func about(level: Variant) -> String:
	return ABOUT.get(level,ABOUT[USUAL])

static func index(level: Variant) -> int:
	return maxi(0,ALL.find(level)) if level in ALL else 1

static func preferred() -> String:
	if _read_from != path:
		_read_from = path
		_chosen = USUAL
		if FileAccess.file_exists(path):
			var reader := JSON.new()
			if reader.parse(FileAccess.get_file_as_string(path)) == OK and reader.data is Dictionary and stored(reader.data.get("level")):
				_chosen = reader.data["level"]
	return _chosen

# After its file has been written from outside.
static func reload() -> void:
	_read_from = ""

static func prefer(level: String) -> bool:
	if level not in ALL:
		return false
	if level == preferred():
		return true
	_chosen = level
	var file := FileAccess.open(path,FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify({"version":1,"level":level}))
	file.flush()
	return file.get_error() == OK
