extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Screen = preload("res://scripts/ui/CampaignChapter02.gd")
const Mission = preload("res://scripts/core/CampaignReconMission.gd")
const Store = preload("res://scripts/core/CampaignReconStore.gd")
const PATH := "user://tarvoka_campaign_c02_test_render.json"
const ARCHIVE := "user://tarvoka_campaign_c02_test_render_archive.json"
const NativeBoard = preload("res://scripts/ui/CampaignNativeBoard3D.gd")
const NativeTerrain = preload("res://scripts/ui/BattleTerrain3D.gd")

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    call_deferred("_run")

func _cleanup() -> void:
    for path in [PATH,ARCHIVE]:
        for suffix in ["",".tmp",".bak"]:
            DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))

func _check_layout(screen: Control, dims: Vector2i) -> void:
    var bounds := Rect2(Vector2.ZERO,Vector2(dims)).grow(1)
    assert(bounds.encloses(screen.board.get_global_rect()))
    assert(screen.board._tile_size() >= 40.0,"Board touch cells too small")
    assert(bounds.encloses(screen.action_footer.get_global_rect()))
    assert(not screen.sidebar_scroll.is_visible_in_tree() or not screen.sidebar_scroll.get_global_rect().grow(-1).intersects(screen.action_footer.get_global_rect().grow(-1)))
    # The map covers the screen; the orders float over a corner of it.
    assert(screen.board.get_global_rect().size.distance_to(Vector2(dims)) < 2.0)
    assert(screen.shell.briefing_open() or screen.shell.side.get_global_rect().get_area() < dims.x*dims.y*0.2)
    for button in [screen.begin_button,screen.confirm_button,screen.cancel_button,screen.end_button,screen.extract_button,screen.restart_button]:
        if button.is_visible_in_tree():
            # The briefing scrolls; what is outside it must always be whole.
            assert(bounds.encloses(button.get_global_rect()) or screen.shell.briefing.is_ancestor_of(button),"Clipped action: "+button.text)
            assert(button.size.y >= 48 and button.size.x >= 96)

func _frame(viewport: SubViewport, screen: Control, dims: Vector2i, name: String) -> Image:
    await process_frame
    await RenderingServer.frame_post_draw
    await RenderingServer.frame_post_draw
    _check_layout(screen,dims)
    # Pixels of the map are compared without the controls in front.
    for control in [screen.shell.side,screen.shell.tools,screen.shell.capsule,screen.shell.radio_card]:
        control.modulate.a = 0.0
    await RenderingServer.frame_post_draw
    await RenderingServer.frame_post_draw
    var image: Image = viewport.get_texture().get_image()
    for control in [screen.shell.side,screen.shell.tools,screen.shell.capsule,screen.shell.radio_card]:
        control.modulate.a = 1.0
    assert(image != null and not image.is_empty() and image.get_size() == dims)
    var out: String = OS.get_environment("TARVOKA_C02_RENDER_DIR")
    if not out.is_empty():
        assert(image.save_png(out.path_join("%dx%d_%s.png" % [dims.x,dims.y,name])) == OK)
    return image

func _tap(screen: Control, cell: Vector2i) -> void:
    var event := InputEventMouseButton.new()
    event.button_index = MOUSE_BUTTON_LEFT
    event.pressed = true
    event.position = screen.board._center(cell)
    assert(screen.board.cell_at(event.position) == cell)
    screen.board._gui_input(event)

func _move(screen: Control, from: Vector2i, to: Vector2i) -> void:
    _tap(screen,from)
    assert(screen.reachable.has(to))
    _tap(screen,to)
    assert(screen.pending == to and not screen.confirm_button.disabled)
    screen.confirm_button.pressed.emit()
    assert(screen.pending.x < 0 and Store.load(PATH) == screen.mission)

func _difference(a: Image, b: Image, center: Vector2i) -> int:
    var count := 0
    for y in range(center.y-7,center.y+8):
        for x in range(center.x-7,center.x+8):
            var p: Color = a.get_pixel(x,y)
            var q: Color = b.get_pixel(x,y)
            if absf(p.r-q.r)+absf(p.g-q.g)+absf(p.b-q.b) > 0.12:
                count += 1
    return count

func _check_native_public_fog() -> void:
    var snapshot: Dictionary = Mission.observed(Mission.start())
    var sight: Dictionary = NativeBoard.public_sight(snapshot)
    var scene: Node3D = NativeTerrain.build(snapshot["field"],"",0,false,false,false,false,false,true,sight)
    assert(scene!=null)
    var cells: Dictionary = scene.get_meta("public_cells")
    for cell in cells:
        if not sight["explored"].has(cell):
            assert(cells[cell]["kind"]=="unknown")
            assert(not cells[cell]["seen"])
    for unit in snapshot["field"]["units"]:
        if unit["faction"]!=0 and not sight["visible"].has(unit["pos"]):
            assert(scene.find_child("Unidad3D_"+str(unit["id"]),true,false)==null)
    scene.free()

func _run() -> void:
    _check_native_public_fog()
    assert(DisplayServer.get_name() != "headless","Use actual OpenGL/Xvfb renderer")
    for dims in [Vector2i(960,540),Vector2i(1280,720)]:
        _cleanup()
        var initial: Dictionary = Mission.start()
        assert(Store.save(initial,PATH))
        var viewport := SubViewport.new()
        viewport.size = dims
        viewport.disable_3d = true
        viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
        root.add_child(viewport)
        var screen := Screen.new()
        screen.checkpoint_path = PATH
        screen.completion_path = ARCHIVE
        viewport.add_child(screen)
        await _frame(viewport,screen,dims,"briefing")
        assert(screen.mission.is_empty() and Store.load(PATH) == initial)
        screen.begin_button.pressed.emit()
        var before: Image = await _frame(viewport,screen,dims,"initial")
        var hidden := Vector2i(9,5)
        assert(not hidden in screen.view["explored"] and screen.view["neutral"].is_empty())
        var hidden_pixel := Vector2i(screen.board.get_global_transform_with_canvas()*screen.board._center(hidden))
        # The unobserved cell is drawn as the uniform unknown shade, not water
        # from the planner sentinel and not the actual hidden terrain.
        var p: Color = before.get_pixelv(hidden_pixel)
        var unknown := Color("#152330")
        assert(absf(p.r-unknown.r)+absf(p.g-unknown.g)+absf(p.b-unknown.b) < 0.08)
        _tap(screen,Vector2i(1,3))
        _tap(screen,Vector2i(4,3))
        var staged: Image = await _frame(viewport,screen,dims,"staged")
        assert(screen.mission == initial and Store.load(PATH) == initial and not screen.confirm_button.disabled)
        assert(_difference(before,staged,hidden_pixel) == 0)
        screen.confirm_button.pressed.emit()
        _move(screen,Vector2i(1,5),Vector2i(4,4))
        screen.end_button.pressed.emit()
        _move(screen,Vector2i(4,3),Vector2i(5,2))
        _move(screen,Vector2i(4,4),Vector2i(7,4))
        var observed: Image = await _frame(viewport,screen,dims,"contacts")
        assert(screen.view["neutral"].size() == 2 and hidden in screen.view["visible"])
        var revealed: int = _difference(before,observed,hidden_pixel)
        assert(revealed >= 40,"Actual render must reveal discovered neutral cell")
        screen.end_button.pressed.emit()
        _move(screen,Vector2i(5,2),Vector2i(3,3))
        screen.end_button.pressed.emit()
        _move(screen,Vector2i(3,3),Vector2i(1,4))
        await _frame(viewport,screen,dims,"extraction")
        assert(not screen.extract_button.disabled)
        screen.extract_button.pressed.emit()
        await _frame(viewport,screen,dims,"completed")
        assert(screen.mission["status"] == "completed" and Store.load(ARCHIVE) == screen.mission)
        print("C02_RENDER %dx%d tile=%.1f revealed_pixels=%d fixed_actions=true" % [dims.x,dims.y,screen.board._tile_size(),revealed])
        viewport.queue_free()
        await process_frame
    _cleanup()
    print("PASS C02 OpenGL render: two landscape sizes, 12 screenshots, fixed controls, unknown-cell privacy and real extraction")
    quit(0)
