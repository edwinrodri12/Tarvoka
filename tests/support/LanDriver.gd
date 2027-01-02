extends RefCounted

const AI = preload("res://scripts/core/BasicAI.gd")

# Each side is played by the computer's decisions, but every order travels
# through the board of its own phone, as if a finger had given it.
static func decide(board: Control) -> bool:
	var choice := AI.step(board.state)
	if not choice.get("valid",false):
		return false
	var before: Dictionary = board.state
	match choice["action"]:
		"move":
			board.selected_id = choice["unit_id"]
			var place := Vector2i.ZERO
			for unit in choice["state"]["units"]:
				if unit["id"] == choice["unit_id"]:
					place = unit["pos"]
			board._commit_order({"kind":"move","unit_id":choice["unit_id"],"cell":place})
		"attack":
			board.selected_id = choice["attacker_id"]
			var target := Vector2i.ZERO
			for unit in before["units"]:
				if unit["id"] == choice["defender_id"]:
					target = unit["pos"]
			board._commit_order({"kind":"attack","unit_id":choice["attacker_id"],"cell":target,"target_id":choice["defender_id"]})
		"produce":
			board.selected_factory_pos = choice["factory"]
			board.buy_selected(choice["role"])
		"resupply":
			board.selected_id = choice["unit_id"]
			board.resupply_selected()
		"upgrade":
			board.develop({"action":"upgrade","cell":choice["cell"]})
		"power":
			board.develop({"action":"power"})
		"refit":
			var kit: String = choice["state"]["units"].filter(func(u): return u["id"] == choice["unit_id"])[0]["kit"]
			board.develop({"action":"refit","id":choice["unit_id"],"kit":kit})
		"deploy_camp","attack_camp":
			var uid: String = choice.get("unit_id",choice.get("attacker_id",""))
			board.selected_id = uid
			board._commit_order({"kind":choice["action"],"unit_id":uid,"cell":choice["camp_pos"],"target_id":choice["camp_kind"]})
	return board.state != before
