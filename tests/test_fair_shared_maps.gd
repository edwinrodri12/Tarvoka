extends SceneTree

# Edwin (24-dic): "una distribución más justa en mapas con más jugadores, o sea
# si elijo por ejemplo un 4 contra 4 [...] un poco más equitativo para todos".
# Every command of a side must have the same neutral buildings within its
# reach, at a similar march, on every kind of map and size.
const Conquest = preload("res://scripts/core/ConquestOpening.gd")
const Commands = preload("res://scripts/core/MatchCommands.gd")
const Layout = preload("res://scripts/core/ConquestLayout.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Session = preload("res://scripts/core/BattleSession.gd")

var failures := 0
var maps := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		if failures < 15:
			push_error("fair maps: "+what)

func _match(format: String, dims: Vector2i, id: int, seed: int, biome: String) -> Array:
	var name := "%s %s %d %d %s" % [format,dims,id,seed,biome]
	var terrain: Array = Scenarios.selected_terrain(id,dims,seed,biome)
	var start: Dictionary = Conquest.deploy_format(format,terrain,false,seed)
	maps += 1
	_check(not start["economy"].is_empty(),"no match "+name)
	if start["economy"].is_empty():
		return []
	_check(start == Conquest.deploy_format(format,terrain,false,seed),"not repeatable "+name)
	var sites: Array = start["economy"]["sites"]
	var cells: Dictionary = {}
	for site in sites:
		_check(not cells.has(site["pos"]),"two buildings on %s in %s" % [site["pos"],name])
		_check(str(terrain[site["pos"].y][site["pos"].x]) in (["water"] if site["kind"] == "shipyard" else ["plain","road","forest"]),"%s on %s in %s" % [site["kind"],site["pos"],name])
		cells[site["pos"]] = true
	var total: int = Commands.count(start["economy"])
	var marches: Array = []
	var homes: Array = []
	var own: Array = []
	for command in range(total):
		var mine: Array = sites.filter(func(site): return Commands.of(site) == command)
		own.append(mine.size())
		var capital: Array = mine.filter(func(site): return site.get("capital",false))
		_check(capital.size() == 1,"command %d without a home in %s" % [command,name])
		if capital.size() != 1:
			return []
		marches.append(Layout.march(terrain,capital[0]["pos"]))
		homes.append(capital[0]["pos"])
		for unit in start["units"]:
			if Commands.of(unit) == command:
				_check(int(marches[command].get(unit["pos"],99)) <= 14,"army of %d away from home in %s" % [command,name])
	# What is closest to each one, and the march to its nearest five.
	var closest: Array = []
	var near: Array = []
	for command in range(total):
		var far: Array = []
		var count := 0
		for site in sites:
			if site["owner"] != -1 or site["kind"] == "shipyard" or Commands.of(site) != -1:
				continue
			var own_march: int = int(marches[command].get(site["pos"],999))
			_check(own_march < 999,"%s out of reach of %d in %s" % [site["kind"],command,name])
			far.append(own_march)
			if range(total).all(func(other): return own_march <= int(marches[other].get(site["pos"],999))):
				count += 1
		far.sort()
		closest.append(count)
		near.append((far[0]+far[1]+far[2]+far[3]+far[4])/5.0)
	var state: Dictionary = Session.start(start["units"],terrain,0,false,false,true,true,true)
	state["economy"] = start["economy"]
	_check(Codec.decode(Codec.encode(state)) == state,"save "+name)
	var rivals: Array = []
	for command in range(total):
		var nearest := 999
		for other in range(total):
			if other != command:
				nearest = mini(nearest,int(marches[command].get(homes[other],999)))
		rivals.append(nearest)
	return [closest,near,own,name,rivals]

func _run() -> void:
	for spec in [["2v2",Vector2i(24,18)],["ffa",Vector2i(24,18)],["3v3",Vector2i(32,24)],["ffa6",Vector2i(40,30)],["4v4",Vector2i(40,30)],["4v4",Vector2i(48,36)],["ffa8",Vector2i(48,36)]]:
		var gap := 0.0
		var march := 0.0
		var played := 0
		var crowd := 0.0
		for id in [0,1,2,3,Scenarios.GEOGRAPHIC_SCENARIO_ID]:
			for biome in (["temperate"] if id != Scenarios.GEOGRAPHIC_SCENARIO_ID else Scenarios.GEOGRAPHY_BIOMES):
				for seed in ([0] if id != Scenarios.GEOGRAPHIC_SCENARIO_ID else [7,5000]):
					var result: Array = _match(spec[0],spec[1],id,seed,biome)
					if result.is_empty():
						continue
					played += 1
					_check(result[2].max() == result[2].min(),"homes %s in %s" % [result[2],result[3]])
					_check(result[0].min() >= 2,"a command with nothing near: %s in %s" % [result[0],result[3]])
					_check(result[0].max()-result[0].min() <= 5,"towns %s in %s" % [result[0],result[3]])
					_check(result[1].max()-result[1].min() <= 5.0,"march %s in %s" % [result[1],result[3]])
					gap += result[0].max()-result[0].min()
					march += result[1].max()-result[1].min()
					crowd += float(result[4].max())/result[4].min()
		_check(gap/played <= 1.0 and march/played <= 1.6,"%s on average: towns %.2f, march %.2f" % [spec,gap/played,march/played])
		if spec[0] in ["ffa6","ffa8"]:
			# Everybody against everybody in a ring: nobody squeezed between two.
			_check(crowd/played <= 1.3,"%s: the nearest rival of one is %.2f times nearer than that of another" % [spec,crowd/played])
			print("RING %s: nearest rival, the luckiest against the unluckiest %.2f" % [spec,crowd/played])
		print("FAIR %s: %d maps, average difference of %.2f buildings and %.2f of march" % [spec,played,gap/played,march/played])
	# Fewer against more still opens, with the buildings of both sides mirrored.
	for spec in [["1v2",Vector2i(24,18)],["1v3",Vector2i(40,30)],["2v3",Vector2i(40,30)],["3v4",Vector2i(48,36)]]:
		for biome in Scenarios.GEOGRAPHY_BIOMES:
			_match(spec[0],spec[1],Scenarios.GEOGRAPHIC_SCENARIO_ID,42,biome)
	print("%s fair shared maps: %d matches, %d failures" % ["PASS" if failures == 0 else "FAIL",maps,failures])
	quit(1 if failures else 0)