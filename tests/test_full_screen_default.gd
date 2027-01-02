extends SceneTree

# Edwin (24-dic): "poner el modo de vista en pantalla completa del territorio
# como default en todas las partidas de historia escaramuza o cualquier tipo".
const Mode = preload("res://scripts/ui/BattleViewMode.gd")

var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("full screen default: "+label)

func _run() -> void:
	# A phone that saved its settings when the panels were the default.
	var old := ConfigFile.new()
	old.set_value("view","full_screen",false)
	old.set_value("view","ranges",false)
	_check(old.save(Mode.FILE_PATH) == OK,"old settings written")
	Mode.play_as_player()
	_check(Mode.full_screen(),"the old default does not hold the panels")
	_check(Mode.story_full_screen(),"story missions too")
	_check(not Mode.ranges(),"the other settings of that phone are kept")
	root.size = Vector2i(1544,720)
	var main: Control = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var board = main.board
	board.autosave_enabled = false
	for setup in [[true,Vector2i(16,12)],[false,Vector2i(24,18)]]:
		var label := "against the AI" if setup[0] else "two players on one phone"
		board.ai_enabled = setup[0]
		board.new_game(0,false,true,false,false,true,true,0,7,setup[1])
		main._open_battle_3d()
		for i in 6:
			await process_frame
		_check(main.battle_3d_view.visible and main.battle_3d_view.map_only(),label+": starts on the whole screen")
		main.battle_3d_view.close_view()
	# The player may still prefer the panels, and that is remembered.
	_check(Mode.set_full_screen(false),"choosing panels is saved")
	Mode.reload()
	_check(not Mode.full_screen(),"and kept the next time")
	main._open_battle_3d()
	for i in 4:
		await process_frame
	_check(not main.battle_3d_view.map_only(),"the battle obeys")
	main.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Mode.FILE_PATH))
	print("%s full screen default: %d checks, %d failures" % ["PASS" if failures == 0 else "FAIL",checks,failures])
	quit(1 if failures else 0)