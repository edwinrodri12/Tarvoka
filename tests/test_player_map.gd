extends SceneTree

# Edwin (24-dic): "un editor completo con todas las herramientas necesarias
# para crear su propio mapa con todas las características que deseen".
# The document, its tools, the library, the shared code and the real battle.
const Map = preload("res://scripts/community/PlayerMap.gd")
const Editor = preload("res://scripts/community/PlayerMapEditor.gd")
const Library = preload("res://scripts/community/PlayerMapLibrary.gd")
const Drafts = preload("res://scripts/community/CommunityMapDraftStoreV1.gd")
const Classic = preload("res://scripts/community/CommunityMapV1.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Commands = preload("res://scripts/core/MatchCommands.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const AI = preload("res://scripts/core/BasicAI.gd")
const Screen = preload("res://scripts/community/CommunityMapEditorScreenV1.gd")

var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("player map: "+what)

func _editor(size: Vector2i = Vector2i(24,18)) -> Editor:
	var tool := Editor.new()
	_check(tool.open(Map.blank(size)),"blank %s" % size)
	return tool

func _tools() -> void:
	var tool := _editor()
	tool.begin()
	tool.paint(tool.brush(Vector2i(0,0),3),"forest")
	_check(tool.finish() and tool.data["terrain"][1][1] == "forest" and tool.data["terrain"][2][2] == "plain","brush at the corner")
	tool.begin()
	tool.paint(tool.line(Vector2i(2,2),Vector2i(9,6)),"road")
	tool.finish()
	var road := tool.area(Vector2i(2,2))
	_check(Vector2i(9,6) in road and road.size() == 12,"a road has no gaps: %d" % road.size())
	tool.begin()
	tool.paint(tool.rectangle(Vector2i(12,3),Vector2i(15,5)),"water")
	tool.finish()
	_check(tool.area(Vector2i(13,4)).size() == 12,"rectangle and area")
	tool.begin()
	tool.paint(tool.area(Vector2i(13,4)),"mountain")
	_check(tool.finish() and tool.data["terrain"][5][15] == "mountain","fill")
	_check(tool.undo() and tool.data["terrain"][5][15] == "water" and tool.redo() and tool.data["terrain"][5][15] == "mountain","undo and redo")
	tool.begin()
	_check(not tool.finish(),"an empty step is not a step")
	# Buildings and armies.
	tool = _editor()
	tool.mirror = Editor.Mirror.SIDES
	tool.begin()
	tool.build(Vector2i(2,5),"headquarters",0)
	tool.build(Vector2i(4,5),"factory",0)
	tool.build(Vector2i(10,8),"city",-1)
	tool.deploy(Vector2i(3,6),"tank",0)
	tool.deploy(Vector2i(3,6),"fighter",0)
	_check(tool.finish(),"mirrored content")
	_check(tool.site_at(Vector2i(21,5)).get("owner") == 1 and tool.site_at(Vector2i(13,8)).get("owner") == -1,"mirrored owners")
	_check(tool.units_at(Vector2i(20,6)).size() == 2 and tool.units_at(Vector2i(20,6)).all(func(u): return u["command"] == 1),"aircraft over a tank, mirrored")
	tool.begin()
	tool.build(Vector2i(2,9),"headquarters",0)
	tool.finish()
	_check(tool.data["sites"].filter(func(site): return site["kind"] == "headquarters").size() == 2,"one headquarters per command")
	tool.begin()
	tool.deploy(Vector2i(5,5),"destroyer",0)
	_check(not tool.finish() and not tool.remark.is_empty(),"no ships on land")
	tool.begin()
	tool.paint([Vector2i(3,6)],"water")
	tool.finish()
	_check(tool.units_at(Vector2i(3,6)).size() == 1 and tool.units_at(Vector2i(20,6))[0]["role"] == "fighter" and not tool.remark.is_empty(),"water takes the tank away, not the aircraft")
	tool.mirror = Editor.Mirror.NONE
	tool.begin()
	tool.carry(Vector2i(4,5),Vector2i(6,6))
	_check(tool.finish() and tool.site_at(Vector2i(6,6)).get("kind") == "factory" and tool.site_at(Vector2i(4,5)).is_empty(),"move a building")
	tool.begin()
	tool.erase([Vector2i(6,6)])
	_check(tool.finish() and tool.site_at(Vector2i(6,6)).is_empty(),"erase")
	# Halves, sizes, teams.
	for way in [Editor.Mirror.SIDES,Editor.Mirror.ENDS,Editor.Mirror.TURN]:
		tool.begin()
		tool.paint([Vector2i(1,1),Vector2i(5,3)],"forest")
		tool.finish()
		tool.copy_half(way)
		tool.mirror = way
		_check(Map.valid(tool.data) and range(18).all(func(y): return range(24).all(func(x): return tool.data["terrain"][y][x] == tool.data["terrain"][tool.across(Vector2i(x,y)).y][tool.across(Vector2i(x,y)).x])),"copied half %d" % way)
		tool.mirror = Editor.Mirror.NONE
	for size in Rules.SIZES:
		tool.resize(size)
		_check(tool.size() == size and Map.valid(tool.data),"resize %s" % size)
	_check(tool.set_match("2v2") and tool.data["credits"].size() == 4 and tool.set_match("") and tool.data["credits"].size() == 2,"teams")

func _battles() -> void:
	for spec in [["",Vector2i(10,8)],["",Vector2i(24,18)],["2v2",Vector2i(24,18)],["1v3",Vector2i(40,30)],["ffa",Vector2i(24,18)],["4v4",Vector2i(48,36)],["ffa8",Vector2i(48,36)],["coop",Vector2i(32,24)]]:
		var tool := _editor(spec[1])
		var name := "%s %s" % spec
		tool.set_match(spec[0])
		for biome in ["temperate","desert","archipelago"]:
			_check(tool.random_ground(4242,biome),"ground "+name)
			_check(tool.automatic_bases(),"bases %s %s: %s" % [name,biome,tool.remark])
			_check(Map.problems(tool.data).is_empty(),"%s %s: %s" % [name,biome,Map.problems(tool.data)])
			var again: Dictionary = Map.decode(Map.encode(tool.data))
			_check(again == tool.data,"file "+name)
			var code := Map.share_code(tool.data)
			_check(Map.from_code(code) == tool.data and Map.from_code("  "+code.insert(20,"\n")+" ") == tool.data,"code "+name)
			_check(Map.from_code("Mira mi mapa: "+code+"\nUn saludo - Yo") == tool.data and Map.from_code("Mi mapa:\n"+code.insert(40,"\n")) == tool.data,"code inside a message "+name)
			_check(Map.from_code(code.left(-3)).is_empty() and Map.from_code(code.replace(code.substr(30,4),"AAAA")).is_empty(),"damaged code "+name)
			var battle: Dictionary = Map.start_battle(tool.data)
			_check(not battle.is_empty() and Codec.decode(Codec.encode(battle)) == battle,"battle "+name)
			if battle.is_empty():
				continue
			_check(Commands.count(battle["economy"]) == Map.sides(tool.data).size() and battle["terrain"] == tool.data["terrain"],"commands "+name)
			_check(Economy.income_for(battle["economy"],battle["faction"]) > 0,"income "+name)
			# A complete round, played by the computer.
			for turn in range(Map.sides(tool.data).size()):
				for step in range(40):
					var action: Dictionary = AI.step(battle)
					if not action.get("valid",false):
						break
					battle = action["state"]
				var ended: Dictionary = Session.end_turn(battle)
				_check(ended["valid"],"turn "+name)
				battle = ended["state"]
			_check(Codec.decode(Codec.encode(battle)) == battle,"save after a round "+name)

func _rules() -> void:
	var tool := _editor(Vector2i(16,12))
	_check(Map.problems(tool.data).size() == 2,"nobody to fight")
	tool.begin()
	tool.deploy(Vector2i(2,2),"line",0)
	tool.deploy(Vector2i(13,9),"line",1)
	tool.raise_signal(Vector2i(8,6))
	tool.finish()
	tool.change("weather","snow")
	tool.change("changing_weather",true)
	tool.change("fog",false)
	tool.change("starter",1)
	tool.change("signal_target",7)
	tool.change("biome","winter")
	_check(Map.problems(tool.data).is_empty() and Map.advice(tool.data).size() == 1,"signals without buildings")
	var battle: Dictionary = Map.start_battle(tool.data)
	_check(battle["weather"] == "snow" and battle.has("weather_cycle") and not battle.get("fog_enabled",false) and battle["faction"] == 1 and battle["control"]["target"] == 7 and battle["visual_biome"] == "winter","rules reach the battle")
	_check(not tool.change("title","") and not tool.change("credits",[99999,0]) and not tool.change("match","9v9"),"impossible values")
	tool.set_match("2v2")
	_check(not Map.problems(tool.data).is_empty(),"signals are for duels")
	# Two armies that can never meet, without anybody recruiting.
	tool = _editor(Vector2i(10,8))
	tool.begin()
	tool.paint(tool.rectangle(Vector2i(4,0),Vector2i(5,7)),"water")
	tool.deploy(Vector2i(1,1),"line",0)
	tool.deploy(Vector2i(8,1),"line",1)
	tool.finish()
	_check(Map.problems(tool.data).is_empty() and Map.hopeless(tool.data) in Map.advice(tool.data) and not Map.hopeless(tool.data).is_empty(),"armies that never meet")
	for role in Screen.ROLE_OPTIONS:
		tool.begin()
		tool.deploy(Vector2i(4,4) if Map.domain_of(role) == "naval" else Vector2i(2,4),role,0)
		_check(tool.finish() and Map.valid(tool.data),"unit "+role)
	for bad in ["","{}","[]","{\"format\":\"tarvoka_map\"}","x".repeat(200000)]:
		_check(Map.decode(bad).is_empty() and Map.from_code(bad).is_empty(),"garbage")

func _library() -> void:
	var folder := "user://player_maps_qa_%d" % Time.get_ticks_usec()
	var drafts := Drafts.new(folder+"_old")
	var store := Library.new(folder,drafts)
	_check(store.list().is_empty() and store.last().is_empty(),"empty library")
	var first := Map.blank(Vector2i(10,8))
	first["title"] = "Paso del lago"
	var id: String = store.save(first)
	_check(Library.valid_id(id) and store.read(id) == first and store.last() == id,"saved")
	first["title"] = "Paso del río"
	_check(store.save(first,id) == id and store.list().size() == 1 and store.read(id)["title"] == "Paso del río","saved over itself")
	var copy: String = store.save(first)
	_check(copy != id and store.list().size() == 2 and store.last() == copy,"a copy")
	_check(store.read("../secret").is_empty() and store.save(first,"../secret").is_empty() and not store.remove("../secret"),"paths")
	_check(store.remove(copy) and store.last().is_empty() and store.list().size() == 1,"removed")
	var old: String = drafts.save_document(Classic.blank(Vector2i(10,8)))
	var brought: Dictionary = store.read_classic(old)
	_check(store.classic_maps().size() == 1 and Map.valid(brought) and brought["units"].size() == 2 and Map.problems(brought).is_empty(),"maps of the first editor")
	store.remove(id)
	for name in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder+"_old/"+old+".json")
	DirAccess.remove_absolute(folder)
	DirAccess.remove_absolute(folder+"_old")

func _run() -> void:
	_tools()
	_rules()
	_library()
	_battles()
	if failures == 0:
		print("PASS player map: %d checks of tools, symmetry, teams, rules, files, codes and played rounds" % checks)
	quit(1 if failures else 0)