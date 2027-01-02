extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Screen = preload("res://scripts/ui/CampaignChapter03.gd")
const Mission = preload("res://scripts/core/CampaignRescueMission.gd")
const Store = preload("res://scripts/core/CampaignRescueStore.gd")
const PATH := "user://tarvoka_campaign_c03_test_render.json"
const ARCHIVE := "user://tarvoka_campaign_c03_test_render_archive.json"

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
    assert(screen.board._tile_size() >= 40.0)
    assert(bounds.encloses(screen.action_footer.get_global_rect()))
    assert(not screen.sidebar_scroll.is_visible_in_tree() or not screen.sidebar_scroll.get_global_rect().grow(-1).intersects(screen.action_footer.get_global_rect().grow(-1)))
    # The map covers the screen; the orders float over a corner of it.
    assert(screen.board.get_global_rect().size.distance_to(Vector2(dims)) < 2.0)
    assert(screen.shell.briefing_open() or screen.shell.side.get_global_rect().get_area() < dims.x*dims.y*0.2)
    for button in [screen.begin_button,screen.confirm_button,screen.cancel_button,screen.end_button,screen.site_button,screen.restart_button]:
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
    var out: String = OS.get_environment("TARVOKA_C03_RENDER_DIR")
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
    assert(Store.load(PATH) == screen.mission)

func _site(screen: Control, cell: Vector2i, caption: String) -> void:
    _tap(screen,cell)
    assert(not screen.site_button.disabled and screen.site_button.text.contains(caption))
    screen.site_button.pressed.emit()
    assert(Store.load(PATH) == screen.mission)

func _rubble_pixels(image: Image, point: Vector2i) -> int:
    var count := 0
    for y in range(point.y-8,point.y+9):
        for x in range(point.x-8,point.x+9):
            var pixel: Color = image.get_pixel(x,y)
            if pixel.r > 0.72 and pixel.g > 0.43 and pixel.g < 0.85 and pixel.b < 0.68:
                count += 1
    return count

func _run() -> void:
    assert(DisplayServer.get_name() != "headless")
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
        var active: Image = await _frame(viewport,screen,dims,"initial")
        # Exercise the same native mission presentation, retaining the 2D
        # screenshot and original checkpoint as independent regressions.
        var frozen: Dictionary = screen.mission.duplicate(true)
        screen.board.use_native_3d = true
        screen.board._sync_native()
        var native: Control = screen.board.native_board
        assert(native.visible and native.mission_props.get_meta("mission_prop_count")==Mission.observed(initial)["rubble"].size())
        for prop in native.mission_props.get_children():
            if prop.has_meta("mission_prop_kind"):
                assert(prop.get_meta("visual_only") and not prop.has_meta("faction"))
                assert(not prop.find_children("*","MeshInstance3D",true,false).is_empty())
        assert(screen.mission==frozen and Store.load(PATH)==frozen)
        screen.board.use_native_3d = false
        screen.board._sync_native()
        var rubble := Vector2i(5,3)
        var center := Vector2i(screen.board.get_global_transform_with_canvas()*screen.board._center(rubble))
        var orange_pixels: int = _rubble_pixels(active,center)
        assert(orange_pixels >= 30,"Rubble must be visible as an obstruction")
        _tap(screen,Vector2i(1,3))
        _tap(screen,rubble)
        assert(not screen.reachable.has(rubble) and screen.pending.x < 0)
        _tap(screen,Vector2i(3,3))
        await _frame(viewport,screen,dims,"staged")
        assert(screen.mission == initial and Store.load(PATH) == initial)
        screen.confirm_button.pressed.emit()
        _move(screen,Vector2i(2,5),Vector2i(4,5))
        _move(screen,Vector2i(1,5),Vector2i(3,5))
        _move(screen,Vector2i(2,2),Vector2i(5,2))
        screen.end_button.pressed.emit()
        _move(screen,Vector2i(3,3),Mission.SUBSTATION)
        assert(screen.site_button.text.contains("SUBESTACIÓN"))
        await _frame(viewport,screen,dims,"repair")
        _site(screen,Mission.SUBSTATION,"SUBESTACIÓN")
        _move(screen,Vector2i(4,5),Mission.HOSPITAL)
        _site(screen,Mission.HOSPITAL,"HOSPITAL")
        _move(screen,Vector2i(3,5),Vector2i(5,5))
        _move(screen,Vector2i(5,2),Mission.ARCHIVE)
        _site(screen,Mission.ARCHIVE,"ARCHIVO")
        screen.end_button.pressed.emit()
        _move(screen,Vector2i(5,5),Mission.EVACUATION)
        await _frame(viewport,screen,dims,"evacuation")
        _site(screen,Mission.EVACUATION,"EVACUACIÓN")
        await _frame(viewport,screen,dims,"completed")
        assert(screen.mission["status"] == "completed" and Store.load(ARCHIVE) == screen.mission)
        print("C03_RENDER %dx%d tile=%.1f rubble_pixels=%d fixed_actions=true" % [dims.x,dims.y,screen.board._tile_size(),orange_pixels])
        viewport.queue_free()
        await process_frame
    _cleanup()
    print("PASS C03 OpenGL render: two landscape sizes, 12 screenshots, fixed controls, visible rubble and verified evacuation")
    quit(0)
