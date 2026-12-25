extends "res://tests/test_campaign_new_maps.gd"

# The power of the leader in the story, on the same routes that win every
# mission: once per mission, from the second round, saved with the orders.
const Power = preload("res://scripts/core/CampaignPower.gd")
const Powers = preload("res://scripts/core/CommanderPowers.gd")

var useful := []

func _rules(number: int) -> Variant:
	return Catalog.mission(number) if number >= 14 else [
		load("res://scripts/core/CampaignPassMission.gd"),load("res://scripts/core/CampaignDepotMission.gd"),
		load("res://scripts/core/CampaignCrossingMission.gd"),load("res://scripts/core/CampaignBridgeMission.gd"),
		load("res://scripts/core/CampaignValleyMission.gd"),load("res://scripts/core/CampaignRefineryMission.gd")][number-8]

func _changed(before: Dictionary, after: Dictionary) -> Array:
	var list: Array = []
	for i in range(before["field"]["units"].size()):
		if before["field"]["units"][i] != after["field"]["units"][i]:
			list.append([before["field"]["units"][i],after["field"]["units"][i]])
	return list

func _effect(chapter: String, leader: String, before: Dictionary, after: Dictionary) -> void:
	var touched: Array = _changed(before,after)
	_check(not touched.is_empty(),chapter+" the power does something")
	for pair in touched:
		var was: Dictionary = pair[0]
		var now: Dictionary = pair[1]
		var hostile: bool = leader in ["legion_ambar","orden_onix","sindicato_violeta"]
		_check(was["faction"] == int(hostile) and was["hp"] > 0 and now["hp"] > 0,chapter+" the power reaches the right side and kills nobody")
		match leader:
			"legion_ambar":
				_check(was["hp"]-now["hp"] in [1,2,3],chapter+" rain of fire")
			"orden_onix":
				_check(was["hp"] > now["hp"] and was["hp"]-now["hp"] <= 8 and touched.size() == 1,chapter+" wing of shadow")
			"union_verde":
				_check(now["hp"] > was["hp"],chapter+" repairs")
			"pacto_escarlata":
				_check(now["hp"] > was["hp"] or (was["acted"] and not now["acted"] and now["moved"]),chapter+" second roar")
			"dominio_turquesa":
				_check(now["hp"] > was["hp"] or (was["moved"] and not now["moved"] and not now["acted"]),chapter+" second tide")
			"sindicato_violeta":
				_check(now["reacted"],chapter+" silence")
	if after["field"].get("fog_enabled",false) and leader in ["legion_ambar","orden_onix","sindicato_violeta"]:
		var sight: Dictionary = preload("res://scripts/core/Visibility.gd").visible_cells(before["field"],0)
		for pair in touched:
			_check(sight.has(pair[0]["pos"]),chapter+" the power only reaches what is seen")

func _initialize() -> void:
	var records := {}
	var paths: Dictionary = _routes()
	Maps.edition = Maps.LATEST
	_check(not Power.available(7) and not Power.available(1),"the first chapters have no power")
	for number in range(8,51):
		if number in [26,41]:
			_check(not Power.available(number),"a truce has no power")
			continue
		var rules: Variant = _rules(number)
		var chapter := "C%02d" % number
		var leader: String = Power.key(number)
		var path: Array = REINFORCED.get(number,Routes.ROUTES[number] if number >= 30 else paths.get(number,[]))
		if path.is_empty():
			path = ["end","end","end"]
		var screen: String = FileAccess.get_file_as_string("res://scripts/ui/CampaignChapter%02d.gd" % number) if number < 30 else ""
		var faction: int = rules.spec["faction"] if number >= 30 else screen.get_slice("\"faction\":",1).to_int()
		_check(Power.LEADERS[number] == faction,chapter+" is led by whoever its screen shows")
		_check(not Power.title(number).is_empty() and not Power.description(number).is_empty(),chapter+" explains its power")
		var state: Dictionary = _open(rules,number,records)
		var early_try: Dictionary = Power.activate(number,state)
		_check(not early_try["valid"] and early_try["state"] == state and not str(early_try["summary"]).is_empty(),chapter+" not in the first round")
		var used := {}
		var plain: Dictionary = state
		for order in path:
			var step: Dictionary = rules.act(plain,_shift(order,Maps.origin(plain)))
			if not step["valid"] or step["state"]["status"] != "active":
				if step["valid"]:
					plain = step["state"]
				break
			plain = step["state"]
			var offer: Dictionary = Power.quote(number,plain)
			var given: Dictionary = Power.activate(number,plain)
			_check(offer["ready"] == given["valid"] and given["valid"] == (plain["turn"] >= 2 and not str(offer["summary"]).is_empty()),chapter+" says before what happens after")
			if not given["valid"]:
				_check(not str(offer["reason"]).is_empty(),chapter+" says why not")
				continue
			if number in Power.TARGETS:
				for pair in _changed(plain,given["state"]):
					_check(pair[0]["id"] in Power.TARGETS[number],chapter+" spares those nobody may fire at")
			if used.is_empty():
				used = given["state"]
				_effect(chapter,leader,plain,used)
				_check(not Power.activate(number,used)["valid"],chapter+" once per mission")
				var wire: String = rules.encode(used)
				_check(not wire.is_empty() and rules.decode(wire) == used,chapter+" the power is saved and played again")
				_check(rules.decode(wire.replace("\"%s\"" % Power.ORDER,"\"%s\",\"power\"" % Power.ORDER)).is_empty(),chapter+" a second one in the save is refused")
				for old in [Power.FIRST_ORDER,Power.SECOND_ORDER]:
					var before: Dictionary = Power.activate(number,plain,old)
					_check(before["valid"] == false or rules.decode(rules.encode(before["state"])) == before["state"],chapter+" a mission saved with older figures opens as it was "+old)
					if leader == "dominio_turquesa" and before["valid"]:
						for pair in _changed(plain,before["state"]):
							_check(pair[0]["moved"] and not pair[1]["moved"],chapter+" the older tide only reached whoever could move again")
				var on: Dictionary = rules.act(used,"end")
				if on["valid"]:
					_check(rules.decode(rules.encode(on["state"])) == on["state"],chapter+" the mission goes on")
		if not used.is_empty():
			useful.append(number)
		if number >= 14:
			var record: Dictionary = rules.narrative_record(plain) if plain["status"] == "won" else {}
			if not record.is_empty():
				records[number] = record
		print("%s %s: %s" % [chapter,Power.title(number),"useful in round %d" % used["turn"] if not used.is_empty() else "not on this route: "+Power.quote(number,plain)["reason"]])
	print("useful in ",useful.size()," of 41")
	print("%s campaign power: %d checks, %d failures" % ["PASS" if failures == 0 else "FAILED",checks,failures])
	quit(1 if failures > 0 else 0)