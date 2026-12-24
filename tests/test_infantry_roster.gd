extends SceneTree
# Edwin, 24-dic: the infantry is the Guard, the Baluarte and the approved
# specialists, all from the barracks. The supply truck comes from the
# workshop of the land vehicles, and the specialists raise their camps in
# ordinary matches.
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Arsenal = preload("res://scripts/core/ModernArsenal.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Progress = preload("res://scripts/core/FacilityProgression.gd")
const Camps = preload("res://scripts/core/CampTactics.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const Board = preload("res://scripts/ui/TouchBoard.gd")
const BARRACKS := ["line","bulwark","engineer","infantry_commando","infantry_sniper","infantry_logistic","infantry_medic"]
const WORKSHOP := ["logistics","apc","ifv","tank"]
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(good: bool, what: String) -> void:
	checks += 1
	if not good:
		failures += 1
		push_error("FAIL "+what)

func _products(kind: String) -> Array:
	return Roles.catalog().filter(func(role): return Economy.producer_for(role,true) == kind)

func _same(a: Array, b: Array) -> bool:
	return a.size() == b.size() and a.all(func(item): return item in b)

func _run() -> void:
	check(_same(_products("factory"),BARRACKS),"the barracks trains the whole infantry and nothing else: %s" % [_products("factory")])
	check(_same(_products("armor_plant"),WORKSHOP),"supply truck with the land vehicles: %s" % [_products("armor_plant")])
	for role in Roles.RETIRED:
		check(role not in Roles.catalog(),role+" is not offered")
		check(not Roles.make_unit("OLD",0,Vector2i.ZERO,role).is_empty(),role+" still exists for saved matches")
	# Every offered unit can be reached by improving its installation.
	for role in Roles.catalog():
		var level: int = Progress.minimum(role)
		check(level >= 0,role+" has a level")
		check(role in Progress.UNLOCKS[Economy.producer_for(role,true)][level],role+" unlocks where it is built")
	for kind in Progress.UNLOCKS:
		for level in range(3):
			check(not Progress.UNLOCKS[kind][level].is_empty(),"%s %d gives something" % [kind,level])
			for role in Progress.UNLOCKS[kind][level]:
				check(role in Roles.catalog(),"%s offers only current units" % kind)
	# The rifle of the sniper is for soldiers.
	var sniper: Dictionary = Roles.make_unit("S",0,Vector2i(0,0),"infantry_sniper")
	var guard: Dictionary = Roles.make_unit("G",1,Vector2i(2,0),"line")
	var tank: Dictionary = Roles.make_unit("T",1,Vector2i(2,0),"tank")
	check(Roles.resolve(sniper,guard)["damage"] >= 4,"sniper hurts infantry")
	check(Roles.resolve(sniper,tank)["damage"] <= 1,"sniper barely scratches a tank")

	var board := Board.new()
	board.ai_enabled = false
	root.add_child(board)
	await process_frame
	# Evolution, conquest and a plain modern match: camps in all of them.
	for conquest in [false,true]:
		board.new_game(0,true,false,false,true,true,true,0,0,Vector2i(16,12),{},"clear",false,"temperate",conquest,true)
		check(board.state.get(Camps.RULES_FIELD,{}) == Camps.SKIRMISH_RULES,"camps are open, conquest %s" % conquest)
		check(not Codec.encode(board.state).is_empty() and Codec.decode(Codec.encode(board.state)) == board.state,"the match can be saved, conquest %s" % conquest)
		var state: Dictionary = board.state.duplicate(true)
		state["economy"]["credits"] = [5000,5000]
		var site: Dictionary = {}
		for own in state["economy"]["sites"]:
			if own["kind"] == "factory" and own["owner"] == 0:
				site = own
				break
		state["units"] = state["units"].filter(func(unit): return unit["pos"] != site["pos"])
		site[Progress.TIER] = "III"
		for role in BARRACKS:
			check(Economy.can_purchase(state,site["pos"],role),"buys %s, conquest %s" % [role,conquest])
		for role in Roles.RETIRED+["logistics"]:
			check(not Economy.can_purchase(state,site["pos"],role),"does not sell %s, conquest %s" % [role,conquest])
	# Each specialist raises its own camp, once the turn after it is trained.
	board.new_game(0,true,false,false,true,true,true,0,0,Vector2i(16,12),{},"clear",false,"temperate",true,true)
	for role in Camps.BUILDERS:
		if role not in Roles.catalog():
			continue
		var state: Dictionary = board.state.duplicate(true)
		state["economy"]["credits"] = [5000,5000]
		var builder: Dictionary = state["units"].filter(func(unit): return unit["faction"] == 0)[0]
		var spot := Vector2i(-1,-1)
		for y in range(12):
			for x in range(16):
				var cell := Vector2i(x,y)
				if state["terrain"][y][x] == "plain" and Economy.site_at(state["economy"],cell).is_empty() and not state["units"].any(func(unit): return unit["pos"] == cell):
					spot = cell
		var soldier: Dictionary = Roles.make_unit(builder["id"],0,spot,role)
		Session.Logistics.equip(soldier)
		state["units"][state["units"].find(builder)] = soldier
		var kind: String = Camps.kind_for(role)
		var built: Dictionary = Session.deploy_camp(state,soldier["id"],kind)
		check(built.get("valid",false),"%s raises %s" % [role,kind])
		if built.get("valid",false):
			check(built["state"]["economy"]["credits"][0] == 5000-Camps.SKIRMISH_RULES["construction"][kind]["cost"],kind+" costs its price")
			check(Codec.decode(Codec.encode(built["state"])) == built["state"],kind+" survives a save")
	# Everybody against everybody: no camps, and the match still saves.
	board.new_game(0,true,false,false,true,true,true,0,0,Vector2i(24,18),{},"clear",false,"temperate",true,true,false,3,"ffa")
	check(board.state["economy"].has("commands") and not board.state.has(Camps.RULES_FIELD),"no camps in a free match")
	# In battle every one of them stands as its own finished soldier.
	for role in Roles.INFANTRY:
		check(Terrain.tactical_art_role(role).begins_with("infantry_") or role in ["line","scout"],role+" is drawn as infantry")
	board.queue_free()
	await process_frame
	print("%s infantry roster: %d checks" % ["PASS" if failures == 0 else "FAIL",checks])
	quit(int(failures > 0))