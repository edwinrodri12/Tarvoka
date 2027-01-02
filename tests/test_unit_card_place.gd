extends SceneTree

# In full screen the board reaches every corner, and the card of the chosen
# unit stood always at the bottom left: with the army there it hid the unit,
# its neighbours and the tiles it could go to. Now it takes the place where it
# hides least, and stays at the usual one when it is not in the way.
const Mode = preload("res://scripts/ui/BattleViewMode.gd")
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")

var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("unit card: " + label)

func _run() -> void:
	Mode.reload()
	for extent in [Vector2i(1544, 720), Vector2i(1280, 720), Vector2i(960, 540)]:
		for letters in [0, 2]:
			Mode.set_interface_size(letters)
			root.content_scale_factor = 1.0
			root.content_scale_size = extent
			root.size = extent
			var main: Control = load("res://scenes/Main.tscn").instantiate()
			root.add_child(main)
			current_scene = main
			await process_frame
			var board = main.board
			board.autosave_enabled = false
			main.home_menu.hide()
			board.new_game(0, true, false, false, true, true, true, 0, 0, Vector2i(24, 18))
			main._open_battle_3d()
			for i in 6:
				await process_frame
			var view = main.battle_3d_view
			var hud = view.immersive_hud
			Mode.set_full_screen(true)
			view.apply_view_options()
			await process_frame
			var screen := Rect2(Vector2.ZERO, root.get_visible_rect().size)
			var unit: Dictionary = board.state["units"].filter(func(u): return u["faction"] == 0)[0]
			var mates: Array = board.state["units"].filter(func(u): return u["faction"] == 0 and u != unit)
			var seats := {}
			# The first choice of a battle, when its text was never drawn.
			view._select_3d_unit(str(unit["id"]))
			for i in 4:
				await process_frame
			_check(hud.unit_panel.is_visible_in_tree() and hud.unit_panel.size.y < 150.0, "%s: first card of its size, %d" % [extent, hud.unit_panel.size.y])
			# The same unit in the four corners and in the middle.
			for cell in [Vector2i(1, 16), Vector2i(1, 1), Vector2i(22, 1), Vector2i(22, 16), Vector2i(12, 9), Vector2i(2, 14)]:
				var label := "%s letters %d at %s" % [extent, letters, cell]
				unit["pos"] = cell
				board.selected_id = str(unit["id"])
				view._sync_immersive_hud()
				await process_frame
				await process_frame
				var card: Rect2 = hud.unit_panel.get_global_rect()
				_check(hud.unit_panel.is_visible_in_tree(), label + ": the card is there")
				if DisplayServer.get_name() != "headless":
					_check(view.pick_from_preview(view.tile_on_screen(cell) - view.holder.position) == cell, label + ": its tile is where it is said to be")
				_check(screen.grow(0.5).encloses(card), label + ": inside the screen")
				_check(card.size.y < 150.0, label + ": not stretched by a text without width, %d" % card.size.y)
				_check(not card.has_point(view.get_global_rect().position + view.tile_on_screen(cell)), label + ": does not hide the unit")
				for other in [view.full_screen_capsule, hud.end_turn_button, hud.undo_button, hud.supply_button, hud.cargo_button, hud.order_panel, view._three_d_shortcuts]:
					if screen.size.x < 800.0 and other == hud.cargo_button:
						continue # No phone is that narrow with the largest letters.
					_check(not card.intersects(other.get_global_rect()), label + ": leaves %s clear" % other.name)
				# Dragging the map does not move it.
				view._look_at += Vector3(2.0, 0.0, 1.0)
				view._sync_immersive_hud()
				await process_frame
				_check(hud.unit_panel.get_global_rect().is_equal_approx(card), label + ": stays while the map is dragged")
				view._frame_full_board()
				seats[cell] = card.position
			var low: float = screen.size.y * 0.5
			_check(seats[Vector2i(12, 9)].x < 20.0 and seats[Vector2i(12, 9)].y > low, "%s: usual place when it is free" % extent)
			_check(seats[Vector2i(22, 1)].x < 20.0 and seats[Vector2i(22, 1)].y > low, "%s: usual place with the army far" % extent)
			_check(seats[Vector2i(1, 16)] != seats[Vector2i(12, 9)], "%s: another place in that corner" % extent)
			# With the panels it is where it always was.
			Mode.set_full_screen(false)
			view.apply_view_options()
			await process_frame
			_check(hud.unit_panel.position.x < 20.0 and hud.unit_panel.get_rect().end.y > hud.size.y - 20.0, "%s: usual place with the panels" % extent)
			current_scene = null
			main.queue_free()
			await process_frame
			await process_frame
	Mode.set_interface_size(0)
	if failures == 0:
		print("PASS unit card place: %d checks" % checks)
	quit(1 if failures > 0 else 0)