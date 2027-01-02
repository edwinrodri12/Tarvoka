extends Translation
# Finds the translation of what is on screen: the same text, the text in
# capitals, the pattern it was made with, or its parts one by one.
const PLACE := "%[+\\- 0]*\\d*(?:\\.\\d+)?[sdfcx]|%%"
# Where the game joins texts that were written apart, from the widest down.
const JOINS := ["\n","   ·   ","  ·  "," · ","  |  "," | ","   ","  "," — ",". ",": ","; "," + "," / ",", "," ("]
const KEPT := 6000

var exact := {}
var capitals := {}
# Each one: {"piece": longest fixed part, "regex", "to"}; the most specific first.
var patterns: Array[Dictionary] = []
var known := {}
# With a list here every text without translation is noted (tests).
var missing: Variant = null

func learn(texts: Dictionary) -> void:
	var place := RegEx.create_from_string(PLACE)
	for source: String in texts:
		var target: String = texts[source]
		exact[source] = target
		capitals[source.to_upper()] = target.to_upper()
		var found := place.search_all(source)
		if found.is_empty():
			continue
		var rule := "(?s)^"
		var at := 0
		var piece := ""
		var fixed := 0
		for hole in found:
			var before := source.substr(at,hole.get_start()-at)
			rule += _quoted(before)
			fixed += before.length()
			if before.length() > piece.length():
				piece = before
			rule += _hole(hole.get_string())
			at = hole.get_end()
		var rest := source.substr(at)
		rule += _quoted(rest)+"$"
		fixed += rest.length()
		if rest.length() > piece.length():
			piece = rest
		# "%s %d" would catch anything.
		if not _has_letters(piece):
			continue
		patterns.append({"piece":piece,"regex":RegEx.create_from_string(rule),"to":target,"fixed":fixed})
	patterns.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["fixed"] > b["fixed"])

static func _quoted(text: String) -> String:
	var out := ""
	for letter in text:
		out += ("\\"+letter) if letter in "\\^$.|?*+()[]{}" else letter
	return out

static func _hole(mark: String) -> String:
	if mark == "%%":
		return "%"
	match mark.right(1):
		"d":
			return "([+\\- ]?\\d+)"
		"f":
			return "([+\\- ]?\\d+(?:[.,]\\d+)?)"
	return "(.*?)"

static func _has_letters(text: String) -> bool:
	return text.to_upper() != text.to_lower()

func _get_message(source: StringName, _context: StringName) -> StringName:
	return StringName(say(source))

func say(text: String) -> String:
	if known.has(text):
		return known[text]
	var found: Variant = _find(text)
	var out: String = text if found == null else found
	if found == null and missing is Array and _has_letters(text):
		missing.append(text)
	if known.size() >= KEPT:
		known.clear()
	known[text] = out
	return out

# null when nothing of the text is known.
func _find(text: String) -> Variant:
	if exact.has(text):
		return exact[text]
	if capitals.has(text):
		return capitals[text]
	if not _has_letters(text):
		return text
	var bare := text.strip_edges()
	if bare != text:
		var inside: Variant = _find(bare)
		return null if inside == null else text.replace(bare,inside)
	for pattern in patterns:
		if text.contains(pattern["piece"]):
			var hit: RegExMatch = pattern["regex"].search(text)
			if hit != null:
				return _filled(pattern["to"],hit)
	for join: String in JOINS:
		if text.contains(join):
			return _by_parts(text,join)
	return null

func _by_parts(text: String, join: String) -> Variant:
	var parts := text.split(join)
	var any := false
	for i in parts.size():
		var part: Variant = _find(parts[i])
		if part != null:
			any = any or part != parts[i]
			parts[i] = part
		elif missing is Array:
			missing.append(parts[i])
	return join.join(parts) if any or missing is Array else null

# The gaps in their order, or "{2}" where English needs another one.
func _filled(target: String, hit: RegExMatch) -> String:
	var values: Array[String] = []
	for i in range(1,hit.get_group_count()+1):
		var value: Variant = _find(hit.get_string(i))
		values.append(hit.get_string(i) if value == null else value)
	var out := ""
	var at := 0
	var next := 0
	for hole in _places().search_all(target):
		out += target.substr(at,hole.get_start()-at)
		at = hole.get_end()
		var mark := hole.get_string()
		if mark == "%%":
			out += "%"
		elif mark.begins_with("{"):
			var n := mark.to_int()-1
			out += values[n] if n >= 0 and n < values.size() else ""
		elif next < values.size():
			out += values[next]
			next += 1
	return out+target.substr(at)

var _target_places: RegEx
func _places() -> RegEx:
	if _target_places == null:
		_target_places = RegEx.create_from_string(PLACE+"|\\{\\d\\}")
	return _target_places