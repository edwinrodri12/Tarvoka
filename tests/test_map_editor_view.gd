extends SceneTree
# The map editor opens with the whole map in sight and its tiles marked, and
# both stay that way while the map is drawn, on a wide phone and on a 16:9 one
# with very large letters.
const Screen = preload("res://scripts/community/PlayerMapEditorScreen.gd")
const Library = preload("res://scripts/community/PlayerMapLibrary.gd")
const Look = preload("res://scripts/ui/GameUiTheme.gd")
const Mode = preload("res://scripts/ui/BattleViewMode.gd")
const FOLDER := "user://test_editor_view"
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("EDITOR VIEW: "+what)

func _frames(count: int) -> void:
	for i in range(count):
		await process_frame

# The four corner tiles, whole, inside the view.
func _whole(board: Control) -> bool:
	var room := Rect2(Vector2.ZERO,board.holder.size)
	var scale: Vector2 = board.holder.size/Vector2(board.preview.size)
	for corner in [Vector2(-0.5,-0.5),Vector2(board.dimensions.x-0.5,-0.5),Vector2(-0.5,board.dimensions.y-0.5),Vector2(board.dimensions)-Vector2(0.5,0.5)]:
		var place: Vector3 = board.scene.transform*Vector3(corner.x*board.Terrain.CELL,0.0,corner.y*board.Terrain.CELL)
		if not room.grow(1.0).has_point(board.camera.unproject_position(place)*scale):
			return false
	return true

func _squares(board: Control) -> int:
	if not is_instance_valid(board._grid_node) or board._grid_node.get_parent() != board.scene:
		return 0
	return board._grid_node.mesh.surface_get_array_len(0)/6

func _run() -> void:
	root.theme = Look.create_theme()
	for view: Array in [[Vector2i(1544,720),0],[Vector2i(1280,720),2]]:
		root.size = view[0]
		Mode.set_interface_size(view[1])
		Mode.apply_interface_size(root)
		await _frames(4)
		var screen := Screen.new()
		screen.library = Library.new(FOLDER)
		root.add_child(screen)
		await _frames(20)
		var board: Control = screen.board
		var where: String = "%s letters %d" % [view[0],view[1]]
		_check(board.dimensions == Vector2i(16,12) and _whole(board),"the whole map on opening, "+where)
		_check(_squares(board) == 96,"half of its tiles marked, %d" % _squares(board))
		for label: Label in [screen._title,screen._match]:
			_check(label.get_theme_font("font").get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,label.get_theme_font_size("font_size")).x <= label.size.x,"'%s' fits, %s" % [label.text,where])
		# A stroke builds the map again: the marks come back with it.
		screen.ground = "mountain"
		screen._stroke_began(Vector2i(3,3))
		screen._stroke_moved(Vector2i(6,3))
		screen._stroke_ended()
		screen.show_map()
		await _frames(4)
		_check(screen.editor.data["terrain"][3][5] == "mountain" and _squares(board) == 96,"marked after drawing, "+where)
		_check(_whole(board),"still whole after drawing, "+where)
		board.show_grid(false)
		_check(_squares(board) == 0,"they can be taken off")
		screen.show_map()
		_check(_squares(board) == 0,"and stay off")
		board.show_grid(true)
		# Whoever comes closer is not sent back by a change of the screen.
		board.set_zoom_factor(2.4)
		board._resize_target()
		_check(is_equal_approx(board.zoom_factor,2.4) and not _whole(board),"closer, "+where)
		board.set_zoom_factor(0.01)
		_check(_whole(board),"and back, "+where)
		# What is drawn is always one of the units in sight.
		screen.choose_tool(screen.Tool.UNITS)
		await _frames(2)
		for turn: Array in [["Aire","air"],["Mar","naval"],["Tierra","ground"]]:
			for button: Button in screen.find_children("*","Button",true,false):
				if button.text == turn[0]:
					button.pressed.emit()
			await _frames(3)
			_check(screen.Map.domain_of(screen.role) == turn[1],"%s chooses one of its units, not %s" % [turn[0],screen.role])
		for size: Vector2i in [Vector2i(10,8),Vector2i(48,36)]:
			screen.start_random(size,"temperate")
			await _frames(4)
			_check(board.dimensions == size and _whole(board) and _squares(board) == size.x*size.y/2,"%s whole and marked, %s" % [size,where])
		screen.queue_free()
		await _frames(2)
	DirAccess.remove_absolute(Mode.FILE_PATH)
	for file in DirAccess.get_files_at(FOLDER):
		DirAccess.remove_absolute(FOLDER+"/"+file)
	print("PASS map editor view: %d checks" % checks if failures == 0 and checks == 30 else "FAIL map editor view: %d of %d" % [failures,checks])
	quit(1 if failures > 0 else 0)