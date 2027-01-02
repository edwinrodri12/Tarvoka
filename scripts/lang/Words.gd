extends Translation
# Finds the translation of what is on screen: the same text, the text in
# capitals, the pattern it was made with, or its longest known pieces.
const PLACE := "%[+\\-0]*\\d*(?:\\.\\d+)?[sdfcx]|%%"
# What the game puts between texts that were written apart.
const JOINTS := "\\s*\\n\\s*|\\s+[·|—/▸→+]\\s+|\\s{2,}|[.:;,!?] +|\\s*\\(|\\)|^[·•●|✓★✔⚑⚠◈▶✦‹+\\-] *| *[✓★»›]$| / "
# Those of them that can be left at an end of a text written to be joined.
const MARKS := " ·|—/▸→"
# A piece is looked for over this many joints at most.
const REACH := 14
const KEPT := 6000

var exact := {}
var capitals := {}
# Each one: {"from", "regex" (made when first needed), "to", "fixed", "word"}.
var patterns: Array[Dictionary] = []
# The patterns by a word that they always have; the rest, in `loose`.
var by_word := {}
var loose: Array[int] = []
var known := {}
# With a list here every text without translation is noted (tests).
var missing: Variant = null
var _places := RegEx.create_from_string(PLACE)
var _joints := RegEx.create_from_string(JOINTS)
var _counted := RegEx.create_from_string("^([+\\-|<>≤≥×]?[\\d.,/–%-]* ?)(\\p{L}.*?)((?: [+\\-|<>≤≥×]?[\\d.,/–%+-]+)?(?: [A-Z]\\d{0,3})?)$")
var _words := RegEx.create_from_string("\\p{L}{3,}")
var _target_places := RegEx.create_from_string(PLACE+"|\\{\\d\\}")

func learn(texts: Dictionary) -> void:
	# Written as one text first; what is only a part of another one never
	# replaces them.
	var parts := {}
	for source: String in texts:
		var target: String = texts[source]
		_keep(source,target)
		_learn_joined(source,target)
		var bare := source.strip_edges()
		if bare != source and not texts.has(bare):
			_keep(bare,target.strip_edges())
			source = bare
			target = target.strip_edges()
		if source.begins_with("(") and source.ends_with(")") and target.begins_with("(") and source.count("(") == 1:
			source = source.substr(1,source.length()-2)
			target = target.substr(1,target.length()-2)
			if not texts.has(source):
				_keep(source,target)
		if source.contains("%"):
			_learn_pattern(source,target)
		# " · RONDA %d": the mark only joins it to the text beside it.
		var alone := _unjoined(source)
		var said := _unjoined(target)
		if alone != source and alone.length() > 2 and not said.is_empty() and alone.count("%") == said.count("%"):
			parts[alone] = said
		for cut: String in [". ","; ",": "," · ","\n"]:
			_cut(source,target,cut,parts)
	for source: String in parts:
		if exact.has(source):
			continue
		_keep(source,parts[source])
		if source.contains("%"):
			_learn_pattern(source,parts[source],true)
	patterns.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["fixed"] > b["fixed"])
	for i in patterns.size():
		var key: String = patterns[i]["word"]
		if key.is_empty():
			loose.append(i)
		elif by_word.has(key):
			by_word[key].append(i)
		else:
			by_word[key] = [i]

# "Nivel máximo · " and whatever follows: longer than "Nivel %s", so it wins.
# Not with gaps of its own: it would take texts that are known as one.
func _learn_joined(source: String, target: String) -> void:
	if source.contains("%"):
		return
	if source.ends_with(" ") and source.strip_edges().right(1) in MARKS and target.ends_with(" "):
		_learn_pattern(source+"%s",target+"%s",true)

static func _unjoined(text: String) -> String:
	return text.lstrip(MARKS).rstrip(MARKS)

# The game also shows one sentence of a text, or puts others between them.
func _cut(source: String, target: String, cut: String, parts: Dictionary) -> void:
	if not source.contains(cut) or target.contains("{"):
		return
	var from := source.split(cut)
	var to := target.split(cut)
	if from.size() != to.size():
		return
	for i in from.size():
		var left := from[i].strip_edges().lstrip("·|( ")
		var right := to[i].strip_edges().lstrip("·|( ")
		if left.length() < 3 or right.is_empty() or parts.has(left) or left.count("%") != right.count("%"):
			continue
		parts[left] = right
		if left.ends_with(".") and right.ends_with("."):
			parts[left.left(-1)] = right.left(-1)
func _keep(source: String, target: String) -> void:
	exact[source] = target
	var loud := source.to_upper()
	if loud == source or not capitals.has(loud):
		capitals[loud] = target.to_upper()

func _learn_pattern(source: String, target: String, part: bool = false) -> void:
	# The gaps as a mark, to choose a word that is whole in every text.
	var plain := _places.sub(source,"\u0001",true)
	# "%s %d" would catch anything.
	if plain == source or not _has_letters(plain):
		return
	var word := ""
	for piece in _words.search_all(plain):
		var open := piece.get_start() > 0 and plain[piece.get_start()-1] == "\u0001"
		var shut := piece.get_end() < plain.length() and plain[piece.get_end()] == "\u0001"
		if not open and not shut and piece.get_string().length() > word.length():
			word = piece.get_string()
	if part and word.is_empty():
		return
	patterns.append({"from":source,"regex":null,"to":target,"fixed":plain.replace("\u0001","").length(),"word":word})

func _rule(source: String) -> RegEx:
	var rule := "(?s)^"
	var at := 0
	for hole in _places.search_all(source):
		rule += _quoted(source.substr(at,hole.get_start()-at))+_hole(hole.get_string())
		at = hole.get_end()
	return RegEx.create_from_string(rule+_quoted(source.substr(at))+"$")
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
	if known.size() >= KEPT:
		known.clear()
	known[text] = out
	return out

# null when nothing of the text is known.
func _find(text: String) -> Variant:
	if not _has_letters(text):
		return text
	var bare := text.strip_edges()
	if bare != text:
		if exact.has(text):
			return exact[text]
		var inside: Variant = _find(bare)
		return null if inside == null else text.replace(bare,inside)
	var whole: Variant = _sentence(text)
	if whole != null:
		return whole
	var joints := _joints.search_all(text)
	if joints.is_empty():
		var near: Variant = _nearly(text)
		if near == null and missing is Array:
			missing.append(text)
		return near
	return _by_pieces(text,joints)

# The whole text, as it was written or as the pattern that made it.
func _whole(text: String) -> Variant:
	if exact.has(text):
		return exact[text]
	if capitals.has(text):
		return capitals[text]
	var tries: Array[int] = loose.duplicate()
	for word in _words.search_all(text):
		tries.append_array(by_word.get(word.get_string(),[]))
	tries.sort()
	var last := -1
	for i in tries:
		if i == last:
			continue
		last = i
		var pattern: Dictionary = patterns[i]
		if pattern["regex"] == null:
			pattern["regex"] = _rule(pattern["from"])
		var hit: RegExMatch = pattern["regex"].search(text)
		if hit != null:
			return _filled(pattern["to"],hit)
	return null

# Also without the full stop that the game put somewhere else.
func _sentence(text: String) -> Variant:
	var found: Variant = _whole(text)
	if found == null and exact.has(text+"."):
		return exact[text+"."].trim_suffix(".")
	return found

# The same words with another end or another first letter.
func _nearly(text: String) -> Variant:
	var closed := text.right(1) in ".:,;!?" and text.length() > 1
	var body := text.left(-1) if closed else text
	var end := text.right(1) if closed else ""
	var first := body.left(1)
	for start: String in [first,first.to_upper(),first.to_lower()]:
		var same := start+body.substr(1)
		var found: Variant = _whole(same)
		if found == null and exact.has(same+"."):
			found = exact[same+"."].trim_suffix(".")
		if found != null:
			if start != first:
				found = (found.left(1).to_lower() if start == first.to_upper() else found.left(1).to_upper())+found.substr(1)
			return found+end
	# "Forest 2", "HP 10/10", "Guard A": the name, and what goes with it.
	var hit := _counted.search(text)
	if hit != null and hit.get_string(2) != text:
		var name: Variant = _sentence(hit.get_string(2))
		if name == null:
			name = _nearly(hit.get_string(2))
		if name != null:
			return hit.get_string(1)+name+hit.get_string(3)
	return null
# From the left, the longest run of pieces that is known as one text.
func _by_pieces(text: String, joints: Array[RegExMatch]) -> Variant:
	var starts: Array[int] = [0]
	var ends: Array[int] = []
	for joint in joints:
		ends.append(joint.get_start())
		starts.append(joint.get_end())
	ends.append(text.length())
	var out := ""
	var any := false
	var i := 0
	while i < starts.size():
		var found: Variant = null
		var last := i
		for j in range(mini(starts.size()-1,i+REACH),i,-1):
			# With or without the mark that closes the sentence.
			for end: int in [ends[j],ends[j]+1]:
				if end > text.length() or (i == 0 and end >= text.length()):
					continue
				found = _sentence(text.substr(starts[i],end-starts[i]))
				if found != null:
					out += found+(text.substr(end,(starts[j+1] if j+1 < starts.size() else text.length())-end))
					break
			if found != null:
				last = j
				break
		if found == null:
			var piece := text.substr(starts[i],ends[i]-starts[i])
			found = piece if piece.is_empty() else _find(piece)
			out += (piece if found == null else found)+(text.substr(ends[i],starts[i+1]-ends[i]) if i+1 < starts.size() else "")
			any = any or (found != null and found != piece)
		else:
			any = true
		i = last+1
	return out if any else null

# The gaps in their order, or "{2}" where English needs another one.
func _filled(target: String, hit: RegExMatch) -> String:
	var values: Array[String] = []
	for i in range(1,hit.get_group_count()+1):
		var value: Variant = _find(hit.get_string(i))
		values.append(hit.get_string(i) if value == null else value)
	var out := ""
	var at := 0
	var next := 0
	for hole in _target_places.search_all(target):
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