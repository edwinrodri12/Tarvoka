extends SceneTree
# Evolution and leader powers outside the classic duel (24-dic): Conquest,
# teams, everybody against everybody and maps drawn by the player.
#   --compare   also plays every start without evolution and prints both.
const Session = preload("res://scripts/core/BattleSession.gd")
const AI = preload("res://scripts/core/BasicAI.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Conquest = preload("res://scripts/core/ConquestOpening.gd")
const Commands = preload("res://scripts/core/MatchCommands.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Identity = preload("res://scripts/ui/FactionIdentity.gd")
const Progression = Session.Progression
const Powers = Session.Powers
const Evolution = Session.Evolution
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		push_error("EVOLUTION: "+what)

func _start(format: String, dims: Vector2i, fog: bool, evolution := true) -> Dictionary:
	var terrain: Array = Scenarios.selected_terrain(0,dims,0,"temperate")
	var opening: Dictionary = Conquest.deploy(0,terrain,3) if format.is_empty() else Conquest.deploy_format(format,terrain,false,3)
	if evolution:
		Progression.enable(opening["economy"])
	var state: Dictionary = Session.start(opening["units"],terrain,0,fog,false,true,true,true)
	Session.adopt_economy(state,opening["economy"])
	return state

func _next(state: Dictionary) -> Dictionary:
	var ended: Dictionary = Session.end_turn(state)
	_check(ended["valid"],"end of turn")
	return ended["state"]

# Every command waits for its own third turn, and four of its own afterwards.
func _meters() -> void:
	for format in ["","2v2","1v2","ffa"]:
		var state: Dictionary = _start(format,Vector2i(24,18),true)
		var total: int = Commands.count(state["economy"])
		var spent: Dictionary = {}
		for phase in range(total*7):
			var mine: Dictionary = Commands.look(state,Commands.active(state["economy"])) if Commands.everyone_alone(state["economy"]) else state
			var power: Dictionary = Powers.describe(mine)
			var own: int = int(phase/total)
			_check(not power.is_empty(),"%s phase %d has no power" % [format,phase])
			_check(power["ready"] == (own >= 2 and own < 3 or own >= 6) or not power["reason"].is_empty(),"%s phase %d %s" % [format,phase,power])
			_check((power["remaining"] == 0) == (own == 2 or own == 6),"%s turn %d waits %d" % [format,own,power["remaining"]])
			if power["remaining"] == 0:
				spent[phase%total] = power["key"]
				if power["ready"]:
					var fired: Dictionary = Session.activate_power(mine)
					_check(fired["valid"],"%s phase %d fires" % [format,phase])
					_check(Powers.describe(fired["state"])["remaining"] == 4,"%s recharge" % format)
					state = fired["state"]
					if Commands.everyone_alone(state["economy"]):
						Session.come_home_owned(state)
				else: # Nothing to heal or refuel yet: count from here all the same.
					if Commands.present(state["economy"]):
						state["economy"][Commands.FIELD][Commands.CHARGE][Commands.active(state["economy"])] = Commands.RECHARGE
					else:
						state["economy"]["command_ready"] = state["economy"].get("command_ready",Powers.INITIAL).duplicate()
						state["economy"]["command_ready"][state["faction"]] = state["economy"]["turn"]+Powers.COOLDOWN
			var saved: Dictionary = Codec.decode(Codec.encode(state))
			_check(saved == state and not saved.is_empty(),"%s phase %d save" % [format,phase])
			state = _next(state)
		var different: Dictionary = {}
		for key in spent.values():
			different[key] = true
		_check(different.size() == total,"%s: every command uses the power of its own nation %s" % [format,spent])

# A leader heals its own army, never that of an ally.
func _reach() -> void:
	var state: Dictionary = _start("2v2",Vector2i(24,18),false)
	state.erase("opening")
	state[Identity.STATE_FIELD] = {"0":"union_verde","1":"pacto_escarlata"}
	state["economy"][Commands.FIELD][Commands.CHARGE] = [0,0,0,0]
	for unit in state["units"]:
		unit["hp"] = 4
	var fired: Dictionary = Session.activate_power(state)
	_check(fired["valid"],"healing power")
	for unit in fired["state"]["units"]:
		_check((unit["hp"] > 4) == (Commands.of(unit) == 0),"healing reached %s of command %d" % [unit["id"],Commands.of(unit)])

func _money() -> void:
	var state: Dictionary = _start("2v2",Vector2i(24,18),false)
	state.erase("opening")
	state["economy"]["credits"][0] = 5000
	var income := []
	for site in state["economy"]["sites"]:
		if site["kind"] != "city" or site["owner"] != 0:
			continue
		var offer: Dictionary = Progression.next_upgrade(state["economy"],site,0)
		_check(offer.is_empty() == (Commands.of(site) != 0),"city of command %d" % Commands.of(site))
		if offer.is_empty():
			_check(not Session.upgrade_facility(state,site["pos"])["valid"],"upgraded the city of an ally")
			continue
		income.append(Session.Economy.city_income(state["economy"],site))
		_check(offer["cost"] == Progression.TOWN_PRICES[0],"city price")
		var better: Dictionary = Session.upgrade_facility(state,site["pos"])
		_check(better["valid"],"city upgraded")
		income.append(Session.Economy.city_income(better["state"]["economy"],Session.Economy.site_at(better["state"]["economy"],site["pos"])))
		_check(Codec.decode(Codec.encode(better["state"])) == better["state"],"save of an upgraded city")
		break
	_check(income == [80,120],"city income %s" % [income])
	# Older Conquest saves have none of this and keep loading.
	var plain: Dictionary = _start("2v2",Vector2i(24,18),true,false)
	_check(not plain["economy"].has(Progression.ENABLED) and Codec.decode(Codec.encode(plain)) == plain and Powers.describe(plain).get("ready",false) == false,"match without evolution")
	# A meter nobody could have reached is not a save.
	var forged: Dictionary = _start("2v2",Vector2i(24,18),true)
	forged["economy"][Commands.FIELD][Commands.CHARGE][1] = 9
	_check(not Session.Economy.valid(forged["economy"],forged["terrain"]),"forged meter")

func _play(format: String, dims: Vector2i, fog: bool, evolution: bool, rounds: int) -> Dictionary:
	var state: Dictionary = _start(format,dims,fog,evolution)
	var total: int = Commands.count(state["economy"])
	var tally := {"upgrade":0,"refit":0,"power":0,"produce":0,"attack":0,"idle":0}
	var roles: Dictionary = {}
	for phase in range(total*rounds):
		var limit: int = state["units"].size()*2+state["economy"]["sites"].size()+8
		for step in range(limit):
			var order: Dictionary = AI.step(state)
			if not order.get("valid",false):
				break
			_check(step < limit-1,"%s phase %d never ends" % [format,phase])
			tally[order["action"]] = tally.get(order["action"],0)+1
			if order["action"] == "produce":
				roles[order.get("role","?")] = roles.get(order.get("role","?"),0)+1
			state = order["state"]
			if state["winner"] != -1:
				break
		if state["winner"] != -1:
			break
		state = _next(state)
		if phase%total == 0:
			var saved: Dictionary = Codec.decode(Codec.encode(state))
			_check(not saved.is_empty() and saved == state,"%s phase %d save during play" % [format,phase])
			if saved.is_empty():
				break
	tally["winner"] = state["winner"]
	tally["phases"] = state["economy"]["turn"]
	tally["roles"] = roles
	tally["alive"] = state["units"].filter(func(unit): return unit["hp"] > 0).size()
	tally["purse"] = state["economy"]["credits"]
	return tally

func _run() -> void:
	_meters()
	_reach()
	_money()
	var compare: bool = "--compare" in OS.get_cmdline_user_args()
	var used := {"upgrade":0,"refit":0,"power":0}
	for start in [["",Vector2i(16,12),true],["",Vector2i(24,18),false],["2v2",Vector2i(24,18),true],["ffa",Vector2i(24,18),true],["1v2",Vector2i(24,18),false]]:
		for evolution in ([true,false] if compare else [true]):
			var began: int = Time.get_ticks_msec()
			var result: Dictionary = _play(start[0],start[1],start[2],evolution,40 if compare else 14)
			print("PLAY ",start," evolution=",evolution," ",result," ms=",Time.get_ticks_msec()-began)
			for key in used:
				used[key] += result[key] if evolution else 0
			_check(evolution or (result["upgrade"] == 0 and result["power"] == 0),"evolution without being asked")
	_check(used["upgrade"] > 0 and used["power"] > 0,"the computer uses it %s" % [used])
	if failures == 0:
		print("PASS evolution everywhere: meters, own army, city prices, old saves and whole matches %s" % [used])
	quit(1 if failures else 0)