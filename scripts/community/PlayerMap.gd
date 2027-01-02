extends RefCounted

# A map made by a player (Edwin, 24-dic: "un editor completo con todas las
# herramientas necesarias"): ground, biome, weather, buildings, armies, teams
# and rules. Content only: no scripts, paths, unit statistics or identity.
# CommunityMapV1 stays as it is, it is the format of the online workshop.
#
# "match" is a format of MatchCommands ("" is the duel); owners and armies
# are its commands, -1 is neutral. A document may be unfinished: valid() is
# about its shape, problems() about whether it can be played.
const Rules = preload("res://scripts/core/Rules.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Weather = preload("res://scripts/core/Weather.gd")
const Fields = preload("res://scripts/core/DocumentFields.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Commands = preload("res://scripts/core/MatchCommands.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Relays = preload("res://scripts/core/RelayControl.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Biomes = preload("res://scripts/ui/WinterBattleBiome.gd")
const Victory = preload("res://scripts/community/CommunityMapVictory.gd")
const Classic = preload("res://scripts/community/CommunityMapV1.gd")

const FORMAT := "tarvoka_map"
const VERSION := 2
const MAX_BYTES := 98304
const MAX_UNITS := 160
const MAX_SITES := 120
const MAX_TITLE := 48
const MAX_MONEY := 9900
const HEADQUARTERS := "headquarters"
const SITES := ["headquarters","city","factory","armor_plant","artillery_depot","drone_center","airbase","shipyard"]
const KINDS := ["plain","forest","road","mountain","water"]
const LETTERS := "pfrmw"
const KEYS := ["format","schema_version","title","terrain","biome","weather","changing_weather",
	"fog","match","starter","credits","signal_target","signals","sites","units"]
const CODE := "TARVOKA2"

static func blank(size: Vector2i, biome: String = Biomes.TEMPERATE) -> Dictionary:
	if not Rules.supported_size(size):
		return {}
	var terrain: Array = []
	for y in range(size.y):
		var row: Array = []
		row.resize(size.x)
		row.fill("plain")
		terrain.append(row)
	return {"format":FORMAT, "schema_version":VERSION, "title":"Mi mapa", "terrain":terrain,
		"biome":biome if Biomes.valid(biome) else Biomes.TEMPERATE, "weather":Weather.CLEAR,
		"changing_weather":false, "fog":true, "match":"", "starter":0, "credits":[600,600],
		"signal_target":5, "signals":[], "sites":[], "units":[]}

# Side of every command, in turn order.
static func sides(data: Dictionary) -> Array:
	return Commands.FORMATS[data["match"]]["sides"] if Commands.FORMATS.has(data["match"]) else [0,1]

static func free_for_all(data: Dictionary) -> bool:
	return Commands.FORMATS.get(data["match"],{}).get("free",false)

# The command in the same place of the other team, or -1.
static func partner(data: Dictionary, command: int) -> int:
	var order: Array = sides(data)
	if command < 0 or command >= order.size():
		return -1
	var place: int = order.slice(0,command).count(order[command])
	for other in range(order.size()):
		if order[other] != order[command]:
			if place == 0:
				return other
			place -= 1
	return -1

static func cell_of(item: Dictionary) -> Vector2i:
	return Vector2i(int(item["x"]),int(item["y"]))

static func fits_site(kind: String, tile: String) -> bool:
	return tile == "water" if kind == "shipyard" else Rules.movement_cost(tile) > 0

static func domain_of(role: String) -> String:
	return Domains.domain(Roles.make_unit("check",0,Vector2i.ZERO,role))

static func fits_unit(role: String, tile: String) -> bool:
	return Rules.movement_cost_for(tile,domain_of(role)) > 0

static func valid(data: Variant) -> bool:
	if not data is Dictionary or not Fields.exact_keys(data,KEYS) or not data["format"] is String or data["format"] != FORMAT:
		return false
	if not Fields.whole(data["schema_version"],VERSION,VERSION) or not data["title"] is String or data["title"].strip_edges().is_empty() or data["title"].length() > MAX_TITLE:
		return false
	if not data["terrain"] is Array or not Rules.valid_terrain(data["terrain"]) or not Biomes.valid(data["biome"]) or not Weather.valid(data["weather"]):
		return false
	if not data["changing_weather"] is bool or not data["fog"] is bool or not Fields.whole(data["starter"],0,1):
		return false
	if not data["match"] is String or (data["match"] != "" and not Commands.FORMATS.has(data["match"])):
		return false
	var total: int = sides(data).size()
	if not data["credits"] is Array or data["credits"].size() != total or not data["credits"].all(func(sum): return Fields.whole(sum,0,MAX_MONEY)):
		return false
	if not Fields.whole(data["signal_target"],2,Relays.MAX_TARGET) or not data["signals"] is Array or data["signals"].size() > Relays.MAX_NODES:
		return false
	if not data["sites"] is Array or data["sites"].size() > MAX_SITES or not data["units"] is Array or data["units"].size() > MAX_UNITS:
		return false
	var size: Vector2i = Rules.map_size(data["terrain"])
	var built: Dictionary = {}
	for signal_mast in data["signals"]:
		if not _placed(signal_mast,["x","y"],size) or built.has(cell_of(signal_mast)) or not fits_site("city",_tile(data,signal_mast)):
			return false
		built[cell_of(signal_mast)] = true
	var led: Dictionary = {}
	for site in data["sites"]:
		if not _placed(site,["kind","owner","x","y"],size) or not site["kind"] is String or site["kind"] not in SITES or not Fields.whole(site["owner"],-1,total-1):
			return false
		if built.has(cell_of(site)) or not fits_site(site["kind"],_tile(data,site)):
			return false
		if site["kind"] == HEADQUARTERS:
			if int(site["owner"]) < 0 or led.has(int(site["owner"])):
				return false
			led[int(site["owner"])] = true
		built[cell_of(site)] = true
	var taken: Dictionary = {}
	for unit in data["units"]:
		if not _placed(unit,["command","role","x","y"],size) or not Fields.token(unit["role"]) or not Roles.valid(unit["role"]) or not Fields.whole(unit["command"],0,total-1):
			return false
		var post: Array = [cell_of(unit),domain_of(unit["role"]) == Domains.AIR]
		if taken.has(post) or not fits_unit(unit["role"],_tile(data,unit)):
			return false
		taken[post] = true
	return true

static func _placed(item: Variant, keys: Array, size: Vector2i) -> bool:
	return item is Dictionary and Fields.exact_keys(item,keys) and Fields.whole(item["x"],0,size.x-1) and Fields.whole(item["y"],0,size.y-1)

static func _tile(data: Dictionary, item: Dictionary) -> String:
	return str(data["terrain"][int(item["y"])][int(item["x"])])

# One letter per tile keeps the file and the shared code short.
static func encode(data: Dictionary) -> String:
	if not valid(data):
		return ""
	var packed: Dictionary = data.duplicate(true)
	packed["terrain"] = data["terrain"].map(func(row): return "".join(row.map(func(kind): return LETTERS[KINDS.find(kind)])))
	var raw := JSON.stringify(packed,"",true)
	return raw if raw.to_utf8_buffer().size() <= MAX_BYTES else ""

static func decode(raw: String) -> Dictionary:
	if raw.length() > MAX_BYTES:
		return {}
	var parser := JSON.new()
	if parser.parse(raw) != OK or not parser.data is Dictionary:
		return {}
	var data: Dictionary = parser.data
	if not data.get("terrain") is Array or data["terrain"].size() > 64:
		return {}
	var terrain: Array = []
	for line in data["terrain"]:
		if not line is String or line.length() > 64:
			return {}
		var row: Array = []
		for letter in line:
			if LETTERS.find(letter) < 0:
				return {}
			row.append(KINDS[LETTERS.find(letter)])
		terrain.append(row)
	data["terrain"] = terrain
	if not valid(data):
		return {}
	# JSON brings every number back as a float.
	for key in ["schema_version","starter","signal_target"]:
		data[key] = int(data[key])
	data["credits"] = data["credits"].map(func(sum): return int(sum))
	for list in ["signals","sites","units"]:
		for item in data[list]:
			for key in ["x","y","owner","command"]:
				if item.has(key):
					item[key] = int(item[key])
	return data

# Text to send a map to somebody else. The start of the digest finds typing
# errors; it does not prove who made the map.
static func share_code(data: Dictionary) -> String:
	var raw := encode(data)
	if raw.is_empty():
		return ""
	var packed := raw.to_utf8_buffer().compress(FileAccess.COMPRESSION_DEFLATE)
	return "%s-%s-%s" % [CODE,raw.sha256_text().left(8),Marshalls.raw_to_base64(packed).replace("+","_").replace("/",".").trim_suffix("=").trim_suffix("=")]

# Also inside a message, with other words before or after.
static func from_code(text: String) -> Dictionary:
	var at := text.rfind(CODE+"-")
	if at < 0 or text.length() > MAX_BYTES:
		return {}
	var rest := text.substr(at).strip_edges()
	var data := _open_code(rest)
	var first := rest.replace("\n"," ").get_slice(" ",0)
	return data if not data.is_empty() or first == rest else _open_code(first)

static func _open_code(text: String) -> Dictionary:
	var clean := text.replace("\n","").replace("\r","").replace(" ","")
	var parts := clean.split("-")
	if clean.length() > MAX_BYTES or parts.size() != 3 or parts[0] != CODE or parts[2].is_empty() or parts[2].length()%4 == 1:
		return {}
	for letter in parts[2]:
		if not (letter >= "a" and letter <= "z") and not (letter >= "A" and letter <= "Z") and not (letter >= "0" and letter <= "9") and letter not in ["_","."]:
			return {}
	var body := parts[2].replace("_","+").replace(".","/")
	while body.length()%4 != 0:
		body += "="
	var raw := Marshalls.base64_to_raw(body).decompress_dynamic(MAX_BYTES,FileAccess.COMPRESSION_DEFLATE).get_string_from_utf8()
	return decode(raw) if raw.sha256_text().left(8) == parts[1] else {}

# Maps drawn with the first editor open in this one.
static func from_classic(old: Dictionary) -> Dictionary:
	if not Classic.validate(old):
		return {}
	var data := blank(Rules.map_size(old["terrain"]))
	data["title"] = str(old["title"]).left(MAX_TITLE)
	data["terrain"] = old["terrain"].duplicate(true)
	data["fog"] = old["fog"]
	for unit in old["units"]:
		data["units"].append({"command":int(unit["seat"]),"role":unit["role"],"x":int(unit["x"]),"y":int(unit["y"])})
	return data if valid(data) else {}

static func command_name(data: Dictionary, command: int) -> String:
	if command <= 0:
		return "Neutral" if command < 0 else "Tú"
	var order: Array = sides(data)
	if order.size() == 2:
		return "Rival"
	if free_for_all(data):
		return "Mando %d" % (command+1)
	return ("Aliado %d" if order[command] == 0 else "Rival %d") % (order.slice(0,command+1).count(order[command])-int(order[command] == 0))

static func _army(data: Dictionary, command: int) -> String:
	return "Tu ejército" if command == 0 else command_name(data,command)

# What keeps the map from being played, in the words of the player.
static func problems(data: Dictionary) -> Array[String]:
	var found: Array[String] = []
	if not valid(data):
		found.append("El mapa está dañado.")
		return found
	for command in range(sides(data).size()):
		if not data["units"].any(func(unit): return unit["command"] == command):
			found.append("%s no tiene ninguna unidad." % _army(data,command))
	if data["match"] != "" and data["sites"].is_empty():
		found.append("Con más de dos mandos hace falta al menos un edificio.")
	if data["match"] != "" and not data["signals"].is_empty():
		found.append("Las antenas de señal solo sirven en un duelo de dos mandos.")
	if not found.is_empty():
		return found
	if start_battle(data).is_empty():
		found.append("El mapa no produce una partida válida.")
	return found

# Without buildings nobody recruits: the armies must be able to meet. It is
# said, before starting too, but whoever wants to play it can.
static func hopeless(data: Dictionary) -> String:
	return Victory.warning(start_battle(data))

# Things worth knowing that do not prevent playing.
static func advice(data: Dictionary) -> Array[String]:
	var found: Array[String] = []
	if data["sites"].is_empty():
		found.append("Sin edificios nadie gana dinero ni recluta: vence quien elimine al rival.")
		var warning: String = hopeless(data)
		if not warning.is_empty():
			found.append(warning)
		return found
	for command in range(sides(data).size()):
		var own: Array = data["sites"].filter(func(site): return site["owner"] == command)
		if not own.any(func(site): return site["kind"] in ["city",HEADQUARTERS]):
			found.append("%s no tiene ciudades: no ganará dinero al empezar." % _army(data,command))
		if not own.any(func(site): return site["kind"] not in ["city",HEADQUARTERS]):
			found.append("%s no tiene dónde reclutar al empezar." % _army(data,command))
	var counts: Array = range(sides(data).size()).map(func(command): return data["sites"].filter(func(site): return site["owner"] == command).size())
	if counts.max()-counts.min() >= 3:
		found.append("El reparto de edificios es desigual: %s." % ", ".join(counts.map(func(n): return str(n))))
	return found

# The battle of this map, with the rules and records of any other match.
static func start_battle(data: Dictionary, all_human: bool = false, evolution: bool = true) -> Dictionary:
	if not valid(data):
		return {}
	var order: Array = sides(data)
	var several: bool = data["match"] != ""
	var army: Array = []
	for i in range(data["units"].size()):
		var item: Dictionary = data["units"][i]
		var unit: Dictionary = Roles.make_unit("map_%d" % i,order[item["command"]],cell_of(item),item["role"])
		if several:
			unit[Commands.TAG] = int(item["command"])
		army.append(unit)
	var ledger: Dictionary = {}
	if not data["sites"].is_empty():
		ledger = {"credits":data["credits"].slice(0,2),"turn":0,"next_unit":1,"sites":_ledger_sites(data),"modern":true,
			Economy.CONQUEST_FIELD:true,Economy.PROFILE_FIELD:Economy.TOWNS_PROFILE}
		army = Logistics.equip_army(army)
	if several:
		if ledger.is_empty() or range(order.size()).any(func(command): return not Commands.fighting(army,command)):
			return {}
		Commands.enroll(ledger,data["match"],data["credits"],all_human)
		if Commands.everyone_alone(ledger):
			Commands.look_owned({"units":army,"economy":ledger,"terrain":data["terrain"],"winner":-1},0)
	if evolution and not ledger.is_empty():
		Session.Progression.enable(ledger)
	if not ledger.is_empty() and not Economy.valid(ledger,data["terrain"]):
		return {}
	var state: Dictionary = Session.start(army,data["terrain"],int(data["starter"]),data["fog"],false,false,false,true,
		data["weather"],data["changing_weather"])
	if int(state.get("winner",0)) != -1:
		return {}
	if not ledger.is_empty():
		Session.adopt_economy(state,ledger)
	if not data["signals"].is_empty():
		if several:
			return {}
		state["control"] = {"nodes":data["signals"].map(func(mast): return {"pos":cell_of(mast),"owner":-1}),
			"scores":[0,0],"target":int(data["signal_target"]),"turns":0,"fair_round":true,
			"first_faction":int(data["starter"]),"round_scoring":true}
	if data["biome"] != Biomes.TEMPERATE:
		state[Biomes.FIELD] = data["biome"]
	state = Session.open_camps(state)
	return state if not Codec.encode(state).is_empty() else {}

static func _ledger_sites(data: Dictionary) -> Array:
	var order: Array = sides(data)
	var result: Array = []
	for site in data["sites"]:
		var owner: int = int(site["owner"])
		var own: Dictionary = {"kind":"city" if site["kind"] == HEADQUARTERS else str(site["kind"]),"pos":cell_of(site),"owner":-1 if owner < 0 else order[owner]}
		if site["kind"] == HEADQUARTERS:
			own["capital"] = true
		if own["kind"] != "city":
			own["produced_turn"] = -1
		if data["match"] != "" and owner >= 0:
			own[Commands.TAG] = owner
		result.append(own)
	return result

# What the 3D view of the editor draws: everything in sight, also while the
# map is unfinished and could not be played yet.
static func picture(data: Dictionary) -> Dictionary:
	var order: Array = sides(data)
	var several: bool = data["match"] != ""
	var units: Array = []
	for i in range(data["units"].size()):
		var item: Dictionary = data["units"][i]
		var unit: Dictionary = Roles.make_unit("map_%d" % i,order[item["command"]],cell_of(item),item["role"])
		if several:
			unit[Commands.TAG] = int(item["command"])
		units.append(unit)
	var ledger := {"credits":data["credits"].slice(0,2),"turn":0,"next_unit":1,"sites":_ledger_sites(data),"modern":true}
	if several:
		Commands.enroll(ledger,data["match"],data["credits"])
	var state := {"units":units,"terrain":data["terrain"],"faction":0,"winner":-1,"economy":ledger}
	if not data["signals"].is_empty():
		state["control"] = {"nodes":data["signals"].map(func(mast): return {"pos":cell_of(mast),"owner":-1}),
			"scores":[0,0],"target":int(data["signal_target"]),"turns":0}
	if data["weather"] != Weather.CLEAR:
		state["weather"] = data["weather"]
	if data["biome"] != Biomes.TEMPERATE:
		state[Biomes.FIELD] = data["biome"]
	return state
