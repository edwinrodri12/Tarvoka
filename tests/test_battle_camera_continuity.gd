extends SceneTree

const Storage = preload("res://tests/helpers/ExternalQaProfile.gd")
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const MapView = preload("res://scripts/ui/Battle3DMapView.gd")

func _initialize() -> void:
    call_deferred("_run")

func _capture(key: String) -> void:
    if DisplayServer.get_name() == "headless":
        return
    await RenderingServer.frame_post_draw
    var folder := ProjectSettings.globalize_path("res://build/qa")
    DirAccess.make_dir_recursive_absolute(folder)
    assert(root.get_texture().get_image().save_png(folder.path_join("camera-"+key+".png"))==OK)

func _check_diamond(view: Control) -> void:
    var camera: Camera3D = view.camera
    var point: Vector3 = view._look_at
    var origin := camera.unproject_position(point)
    var right := camera.unproject_position(point+Vector3.RIGHT*Terrain.CELL)-origin
    var down := camera.unproject_position(point+Vector3.BACK*Terrain.CELL)-origin
    assert(camera.projection==Camera3D.PROJECTION_ORTHOGONAL)
    assert(absf(right.length()-down.length())<0.01)
    assert(absf(absf(right.x/right.y)-2.0)<0.001)
    assert(absf(camera.global_basis.z.y-0.5)<0.0001)

func _check_frame(view: Control) -> void:
    var camera: Camera3D = view.camera
    var extent := Vector2(view.preview.size)
    var center: Vector3 = Terrain.world_at(view._dims-Vector2i.ONE)*0.5+Vector3.UP*MapView.GROUND_Y
    assert(camera.unproject_position(center).distance_to(extent*0.5)<0.01)
    for x in [0,view._dims.x-1]:
        for y in [0,view._dims.y-1]:
            var cell := Vector2i(x,y)
            var world := Terrain.world_at(cell)+Vector3.UP*Terrain.height_at(view._cells,cell)
            var pixel := camera.unproject_position(world)
            assert(Rect2(Vector2.ZERO,extent).has_point(pixel))
            assert(view.pick_from_preview(pixel/extent*view.holder.size)==cell)
    var polygon: PackedVector2Array = view.immersive_hud.radar._projected_viewport
    assert(polygon.size()==4)
    var target := (polygon[0]+polygon[2])*0.5
    assert(target.distance_to(Vector2(view._dims)*0.5)<0.01)

func _run() -> void:
    if not Storage.begin(["user://tarvoka_autosave_v1.json","user://tarvoka_battle_v1.json","user://tarvoka_display_preferences_v1.cfg"]):
        quit(2)
        return
    var main: Control = load("res://scenes/Main.tscn").instantiate()
    root.add_child(main)
    await process_frame
    main.home_menu.hide()
    var board: Control = main.board
    board.autosave_enabled = false
    board.ai_enabled = false
    board.new_game(0,false,false,false,false,false,false,0,0,Vector2i(10,8))
    main._open_battle_3d()
    var view: Control = main.battle_3d_view
    var state: Dictionary = board.state.duplicate(true)
    for dims in [Vector2i(960,720),Vector2i(1600,720),Vector2i(1280,720)]:
        root.content_scale_size=dims
        root.size=dims
        for i in range(4):
            await process_frame
        _check_diamond(view)
        _check_frame(view)
    await _capture("overview")
    var pointer: Vector2 = Vector2(0.58,0.42)*view.holder.size
    var ground: Vector3 = view._plane_point(pointer)
    view._zoom_anchored(0.6,pointer)
    assert(ground.distance_to(view._plane_point(pointer))<0.001)
    view._rotate_camera()
    _check_diamond(view)
    var focus: Vector3 = view._look_at
    var yaw: float = view._yaw
    var zoom: float = view._camera_size
    view.inspect_cell(Vector2i(1,2),false)
    board.view_pan = Vector2(12,-8)
    board.iso_pan = Vector2(11,17)
    view.close_view()
    assert(board.view_pan==Vector2(12,-8) and board.iso_pan==Vector2(11,17))
    main._open_battle_3d()
    assert(view._look_at==focus and view._yaw==yaw and view._camera_size==zoom)
    assert(board.state==state)
    await _capture("rotated")
    view._pan_between(Vector2.ZERO,Vector2(9000,9000))
    var target: Vector3 = view._look_at
    var last := Terrain.world_at(view._dims-Vector2i.ONE)
    assert(target.x>=0 and target.z>=0 and target.x<=last.x and target.z<=last.z)
    view.close_view()
    main.battle_session_replaced.emit()
    main._open_battle_3d()
    assert(is_equal_approx(view._yaw,MapView.DEFAULT_YAW))
    _check_frame(view)
    print("PASS camera continuity: 2:1, 4:3 through 20:9, corner hits, radar, anchor, rotation, edges, 2D and 3D return, session reset")
    view.close_view(false)
    main.queue_free()
    await process_frame
    quit(0 if Storage.finish() else 1)
