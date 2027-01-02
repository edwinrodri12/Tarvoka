extends RefCounted

# The player's progress as a text to send in a message and bring to another
# phone, or to another installation of the game: no account and no server.
# Every file is read with its own rules before it leaves and before it is kept.
# Bringing a copy deletes nothing: what the code does not have stays.
#
# An object of this script is one copy being read, of this phone or of a code.
# A whole story means replaying fifty missions, so it goes file by file: step()
# until nothing is left.
const Catalog = preload("res://scripts/core/CampaignScenarioCatalog.gd")
const Help = preload("res://scripts/core/CampaignHelp.gd")
const Difficulty = preload("res://scripts/core/Difficulty.gd")
const Slots = preload("res://scripts/core/SaveSlots.gd")
const Store = preload("res://scripts/core/SaveStore.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Library = preload("res://scripts/community/PlayerMapLibrary.gd")
const PlayerMap = preload("res://scripts/community/PlayerMap.gd")
# The chapters before the common store, each with its own rules.
const EARLY := [preload("res://scripts/core/CampaignStore.gd"),preload("res://scripts/core/CampaignReconStore.gd"),
	preload("res://scripts/core/CampaignRescueStore.gd"),preload("res://scripts/core/CampaignConvoyStore.gd"),
	preload("res://scripts/core/CampaignEvacuationStore.gd"),preload("res://scripts/core/CampaignLogisticsStore.gd"),
	preload("res://scripts/core/CampaignHarborStore.gd"),preload("res://scripts/core/CampaignPassStore.gd"),
	preload("res://scripts/core/CampaignDepotStore.gd"),preload("res://scripts/core/CampaignCrossingStore.gd"),
	preload("res://scripts/core/CampaignBridgeStore.gd"),preload("res://scripts/core/CampaignValleyStore.gd"),
	preload("res://scripts/core/CampaignRefineryStore.gd")]
const CHAPTERS := 50
const NAME := "TARVOKACOPIA"
const VERSION := 1
const MAX_LETTERS := 60000 # Chat programs cut a message at 65536.
const MAX_TEXT := 1000000
const MAX_BYTES := 8388608
const UNDO := "user://tarvoka_copy_undo_v1.json"

var data := {"story":{},"help":{},"level":Difficulty.USUAL,"battles":{},"slot":"","maps":{},"unknown":0}
# What is wrong with the text of a code: "" or "none", there is no code in it;
# "map", it is the code of a map; "cut", with the letters that came; "changed",
# some letter is not the one that was sent; "newer", of a later version.
var error := ""
var came := 0
var of := 0
var total := 0
var _left: Array = []
var _seen := {}

static func of_this_phone() -> RefCounted:
	var copy = new()
	# "c07" is the mission as it is now and "c07w" the first time it was won,
	# which later chapters remember.
	for chapter in range(1,CHAPTERS+1):
		for won in [false,true]:
			copy._add("story","c%02d%s" % [chapter,"w" if won else ""],story_path(chapter,won))
	for key in Slots.keys():
		copy._add("battles",key,Slots.PATHS[key])
	for id in Library.new().ids():
		copy._add("maps",id,_map_path(id))
	copy.data["help"] = Help.record()
	copy.data["level"] = Difficulty.preferred()
	copy.data["slot"] = Slots.current()
	copy.total = copy._left.size()
	return copy

func _add(part: String, key: String, path: String) -> void:
	# The copy of the day before stands in for a file that cannot be read.
	var texts: Array = [path,path+".bak"].filter(func(place): return FileAccess.file_exists(place)).map(func(place): return FileAccess.get_file_as_string(place))
	if not texts.is_empty():
		_left.append([part,key,int(FileAccess.get_modified_time(path)) if FileAccess.file_exists(path) else 0,texts])

static func of_code(text: String) -> RefCounted:
	var copy = new()
	var found: Dictionary = copy._open(text)
	for part in ["story","battles","maps"]:
		var files := _part(found,part)
		for key in files:
			var pair: Variant = [0.0,files[key]] if part == "story" else files[key]
			if pair is Array and pair.size() == 2 and pair[0] is float and pair[1] is String:
				copy._left.append([part,str(key),int(pair[0]),[pair[1]]])
			else:
				copy.data["unknown"] += 1
	copy.data["help"] = _part(found,"help")
	if found.get("level") is String and found["level"] in Difficulty.ALL:
		copy.data["level"] = found["level"]
	if found.get("slot") is String and found["slot"] in Slots.HAND and _part(found,"battles").has(found["slot"]):
		copy.data["slot"] = found["slot"]
	copy.total = copy._left.size()
	return copy

func _open(text: String) -> Dictionary:
	error = "none"
	if text.length() > MAX_TEXT:
		return {}
	# Mail programs cut long lines, and some people copy the signature too.
	for blank in [" ","\n","\r","\t","\u00a0","\u200b"]:
		text = text.replace(blank,"")
	var at := text.rfind(NAME)
	if at < 0:
		error = "map" if text.contains(PlayerMap.CODE+"-") else "none"
		return {}
	var parts := text.substr(at+NAME.length()).split(".",true,3)
	if parts[0].is_valid_int() and parts[0].to_int() > VERSION:
		error = "newer"
		return {}
	error = "cut"
	if parts.size() < 4 or not parts[1].is_valid_int():
		return {}
	of = parts[1].to_int()
	came = parts[3].length()
	if came < of:
		return {}
	error = "changed"
	var body := parts[3].left(of)
	if of <= 0 or body.sha256_text().left(8) != parts[2]:
		return {}
	var reader := JSON.new()
	if reader.parse(Marshalls.base64_to_raw(body).decompress_dynamic(MAX_BYTES,FileAccess.COMPRESSION_DEFLATE).get_string_from_utf8()) != OK or not reader.data is Dictionary:
		return {}
	error = ""
	return reader.data

# Reads the next file. False when there are no more.
func step() -> bool:
	if _left.is_empty():
		return false
	var item: Array = _left.pop_front()
	for raw in item[3]:
		var state := _read(item[0],item[1],raw)
		if not state.is_empty():
			data[item[0]][item[1]] = {"raw":raw,"state":state,"at":item[2]}
			return not _left.is_empty()
	data["unknown"] += 1
	return not _left.is_empty()

func finish() -> Dictionary:
	while step():
		pass
	return data

func left() -> int:
	return _left.size()

# {} for whatever this version of the game would not open.
func _read(part: String, key: String, raw: String) -> Dictionary:
	if raw.length() > Store.MAX_BYTES:
		return {}
	match part:
		"battles":
			return Codec.decode(raw) if Slots.PATHS.has(key) else {}
		"maps":
			return PlayerMap.decode(raw) if Library.valid_id(key) else {}
	var chapter := key.substr(1,2).to_int()
	var won := key.ends_with("w")
	if chapter < 1 or chapter > CHAPTERS or key != "c%02d%s" % [chapter,"w" if won else ""]:
		return {}
	# A mission just won is usually in both files.
	if _seen.get("key") != chapter or _seen["raw"] != raw:
		_seen = {"key":chapter,"raw":raw,"state":(EARLY[chapter-1].Mission if chapter <= EARLY.size() else Catalog.mission(chapter)).decode(raw)}
	return {} if won and not _won(_seen["state"]) else _seen["state"]

static func _part(found: Dictionary, name: String) -> Dictionary:
	return found[name] if found.get(name) is Dictionary else {}

static func _won(state: Dictionary) -> bool:
	return state.get("status") in ["won","completed"]

static func story_path(chapter: int, won: bool) -> String:
	return "user://tarvoka_campaign_c%02d%s_v1.json" % [chapter,"_completed" if won else ""]

static func _map_path(id: String) -> String:
	return Library.ROOT.path_join(id+".json")

static func _path(part: String, key: String) -> String:
	match part:
		"battles":
			return Slots.PATHS[key]
		"maps":
			return _map_path(key)
	return story_path(key.substr(1,2).to_int(),key.ends_with("w"))

static func nothing(data: Dictionary) -> bool:
	return data["story"].is_empty() and data["battles"].is_empty() and data["maps"].is_empty()

# How many missions are won, for the player to tell one copy from another.
static func missions_won(data: Dictionary) -> int:
	var chapters := {}
	for key in data["story"]:
		if _won(data["story"][key]["state"]):
			chapters[key.left(3)] = true
	return chapters.size()

# Only the texts travel.
static func _code(data: Dictionary) -> String:
	var sent := {"help":data["help"],"level":data["level"],"slot":data["slot"],"story":{},"battles":{},"maps":{}}
	for key in data["story"]:
		sent["story"][key] = data["story"][key]["raw"]
	for part in ["battles","maps"]:
		for key in data[part]:
			sent[part][key] = [data[part][key]["at"],data[part][key]["raw"]]
	var body := Marshalls.raw_to_base64(JSON.stringify(sent).to_utf8_buffer().compress(FileAccess.COMPRESSION_DEFLATE))
	return "%s%d.%d.%s.%s" % [NAME,VERSION,body.length(),body.sha256_text().left(8),body]

# The story always goes. When all the rest does not fit in a message, battles
# go before maps, the last ones first, and what is left out is told.
static func pack(data: Dictionary) -> Dictionary:
	var code := _code(data)
	if code.length() <= MAX_LETTERS:
		return {"code":code,"left":{"battles":[],"maps":[]}}
	var some: Dictionary = data.duplicate()
	some["battles"] = {}
	some["maps"] = {}
	var waiting: Array = []
	for part in ["battles","maps"]:
		var keys: Array = data[part].keys()
		keys.sort_custom(func(a,b): return data[part][a]["at"] > data[part][b]["at"])
		for key in keys:
			var alone: PackedByteArray = JSON.stringify(data[part][key]["raw"]).to_utf8_buffer().compress(FileAccess.COMPRESSION_DEFLATE)
			waiting.append([part,key,alone.size()*4/3+80])
	# Together they take less than one by one, so there is room for more later.
	code = _code(some)
	while true:
		var more := {"battles":some["battles"].duplicate(),"maps":some["maps"].duplicate()}
		var room := MAX_LETTERS-code.length()
		var rest: Array = []
		for item in waiting:
			if item[2] <= room:
				room -= item[2]
				more[item[0]][item[1]] = data[item[0]][item[1]]
			else:
				rest.append(item)
		more = some.merged(more,true)
		var longer := _code(more)
		if rest.size() == waiting.size() or longer.length() > MAX_LETTERS:
			break
		some = more
		code = longer
		waiting = rest
	var left := {"battles":[],"maps":[]}
	for item in waiting:
		left[item[0]].append(item[1])
	return {"code":code,"left":left}
# What bringing each part would do here: "changes" are the files that are new
# or different, "replaced" those of them that this phone already has. "on" is
# whether it is wise: never by default when this phone has gone further.
static func compare(code: Dictionary, here: Dictionary) -> Dictionary:
	var result := {}
	for part in ["story","battles","maps"]:
		var changes: Array = code[part].keys().filter(func(key): return not here[part].has(key) or here[part][key]["raw"] != code[part][key]["raw"])
		if part == "maps":
			# The same map, changed in both: the last one is the good one.
			changes = changes.filter(func(id): return not here[part].has(id) or code[part][id]["at"] > here[part][id]["at"])
			var room: int = Library.MAX_MAPS-here[part].size()
			changes = changes.filter(func(id): return here[part].has(id))+changes.filter(func(id): return not here[part].has(id)).slice(0,maxi(0,room))
		var replaced: Array = changes.filter(func(key): return here[part].has(key))
		result[part] = {"changes":changes,"replaced":replaced,"on":not changes.is_empty()}
	result["story"]["on"] = result["story"]["on"] and missions_won(code) >= missions_won(here)
	result["battles"]["on"] = result["battles"]["on"] and result["battles"]["replaced"].all(func(key): return code["battles"][key]["at"] >= here["battles"][key]["at"])
	return result

# Brings the chosen parts ("story", "battles", "maps"). All or nothing: if one
# file cannot be written, everything goes back to how it was.
static func bring(code: Dictionary, plan: Dictionary, chosen: Array) -> bool:
	var texts := {}
	for part in chosen:
		for key in plan[part]["changes"]:
			texts[_path(part,key)] = code[part][key]["raw"]
	if texts.is_empty():
		return false
	# Saving again moves a file to its copy of the day before: both go back.
	var before := {}
	for path in texts.keys()+texts.keys().map(func(place): return place+".bak")+[Slots.MEMO,Help.path,Difficulty.path]:
		before[path] = FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else null
	if "maps" in chosen:
		DirAccess.make_dir_recursive_absolute(Library.ROOT)
	var done := _write(UNDO,JSON.stringify({"version":1,"at":int(Time.get_unix_time_from_system()),"files":before}))
	for path in texts:
		done = done and _write(path,texts[path])
	if done and "story" in chosen:
		done = Help.absorb(code["help"]) and Difficulty.prefer(code["level"])
	if not done:
		undo()
		return false
	if "battles" in chosen:
		# The battle that goes on and the slot it is saved in go together.
		if code["battles"].has(Slots.AUTO):
			Slots.remember(code["slot"])
		elif Slots.current() in plan["battles"]["replaced"]:
			Slots.remember("")
	return true

# Aside first: a full disk never damages what was already there.
static func _write(path: String, text: String) -> bool:
	var aside := path+".tmp"
	var file := FileAccess.open(aside,FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(text)
	file.close()
	if FileAccess.get_file_as_string(aside) != text or DirAccess.rename_absolute(aside,path) != OK:
		DirAccess.remove_absolute(aside)
		return false
	return true

static func _known(path: String) -> bool:
	path = path.trim_suffix(".bak")
	if path in Slots.PATHS.values() or path in [Slots.MEMO,Help.path,Difficulty.path]:
		return true
	if path.get_base_dir() == Library.ROOT:
		return Library.valid_id(path.get_file().trim_suffix(".json")) and path.ends_with(".json")
	return range(1,CHAPTERS+1).any(func(chapter): return path in [story_path(chapter,false),story_path(chapter,true)])

# The files as they were before the last copy: {} when there was none.
static func last_copy() -> Dictionary:
	if not FileAccess.file_exists(UNDO):
		return {}
	var reader := JSON.new()
	if reader.parse(FileAccess.get_file_as_string(UNDO)) != OK or not reader.data is Dictionary or not reader.data.get("at") is float:
		return {}
	var files := _part(reader.data,"files")
	for path in files:
		if not _known(str(path)) or not (files[path] == null or files[path] is String):
			return {}
	return {} if files.is_empty() else {"at":int(reader.data["at"]),"files":files}

# Also what was played since then goes back, so it is asked first.
static func undo() -> bool:
	var files: Dictionary = last_copy().get("files",{})
	var done := not files.is_empty()
	for path in files:
		if files[path] is String:
			done = _write(path,files[path]) and done
		elif FileAccess.file_exists(path):
			done = DirAccess.remove_absolute(path) == OK and done
	Help.reload()
	Difficulty.reload()
	if done:
		DirAccess.remove_absolute(UNDO)
	return done