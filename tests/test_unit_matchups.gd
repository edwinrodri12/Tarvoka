extends SceneTree
# The "strong / weak against" lists of the purchase sheet must be what the
# battle does, for all roles, and never an opinion.
const T = preload("res://scripts/core/UnitTacticalProfile.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Actions = preload("res://scripts/core/BattleActions.gd")
const Domains = preload("res://scripts/core/Domains.gd")

func _initialize() -> void:
	var pairs := 0
	for role in T.all_roles():
		var lists: Dictionary = T.matchups(role,true)
		for side in ["strong","weak"]:
			for row in lists[side]:
				pairs += 1
				var other: String = row["role"]
				var key: String = "dealt" if side == "strong" else "taken"
				var hitter: String = role if side == "strong" else other
				var victim: String = other if side == "strong" else role
				var a: Dictionary = Roles.make_unit("A",0,Vector2i.ZERO,hitter)
				var b: Dictionary = Roles.make_unit("B",1,Vector2i(int(a["attack_range"]),0),victim)
				assert(Domains.can_attack(a,b))
				var real: Dictionary = Actions.preview_exchange(a,b,false)
				assert(real["valid"] and is_equal_approx(float(row[key]),float(real["damage"])/float(b["hp"])))
				assert(float(row["dealt"]) > float(row["taken"]) if side == "strong" else float(row["taken"]) > float(row["dealt"]))
		if int(Roles.make_unit("A",0,Vector2i.ZERO,role)["attack"]) <= 0:
			assert(lists["strong"].is_empty())
		var shown: Array = T.spread(lists["weak"],4)
		assert(shown.size() == mini(4,lists["weak"].size()))
		for row in shown:
			assert(row in lists["weak"])
		# Both sheets tell the same story.
		for row in lists["strong"]:
			var back: Array = T.matchups(row["role"],true)["weak"]
			assert(row["role"] not in Roles.RETIRED,"retired units are nobody's match")
			assert(role in Roles.RETIRED or back.any(func(x: Dictionary) -> bool: return x["role"] == role))
	assert(pairs > 200)
	print("PASS unit matchups: %d pairs equal the battle rule, reciprocal and without unarmed winners" % pairs)
	quit()
