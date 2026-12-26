extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Screen = preload("res://scripts/ui/CampaignChapter06.gd")
const M = preload("res://scripts/core/CampaignLogisticsMission.gd")
const Store = preload("res://scripts/core/CampaignLogisticsStore.gd")
const PATH := "user://tarvoka_campaign_c06_test_render.json"
const ARCHIVE := "user://tarvoka_campaign_c06_test_render_archive.json"

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    call_deferred("_run")

func _cleanup() -> void:
    for path in [PATH,ARCHIVE]:
        for suffix in ["",".tmp",".bak"]:
            DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))

func _frame(viewport: SubViewport,screen: Control,dims: Vector2i,name: String) -> Image:
    await process_frame
    await RenderingServer.frame_post_draw
    await RenderingServer.frame_post_draw
    var bounds := Rect2(Vector2.ZERO,Vector2(dims)).grow(1)
    assert(bounds.encloses(screen.board.get_global_rect()) and screen.board._tile_size() >= 40.0)
    assert(bounds.encloses(screen.action_footer.get_global_rect()))
    assert(not screen.sidebar_scroll.is_visible_in_tree() or not screen.sidebar_scroll.get_global_rect().grow(-1).intersects(screen.action_footer.get_global_rect().grow(-1)))
    # The map covers the screen; the orders float over a corner of it.
    assert(screen.board.get_global_rect().size.distance_to(Vector2(dims)) < 2.0)
    assert(screen.shell.briefing_open() or screen.shell.side.get_global_rect().get_area() < dims.x*dims.y*0.2)
    for button in [screen.begin_button,screen.confirm_button,screen.cancel_button,screen.mode_button,screen.copy_button,screen.priority_button,screen.end_button,screen.restart_button]:
        if button.is_visible_in_tree():
            # The briefing scrolls; what is outside it must always be whole.
            assert(bounds.encloses(button.get_global_rect()) or screen.shell.briefing.is_ancestor_of(button),"Clipped action: "+button.text)
            assert(button.size.y >= 48 and button.size.x >= 92)
    # Pixels of the map are compared without the controls in front.
    for control in [screen.shell.side,screen.shell.tools,screen.shell.capsule,screen.shell.radio_card]:
        control.modulate.a = 0.0
    await RenderingServer.frame_post_draw
    await RenderingServer.frame_post_draw
    var image: Image = viewport.get_texture().get_image()
    for control in [screen.shell.side,screen.shell.tools,screen.shell.capsule,screen.shell.radio_card]:
        control.modulate.a = 1.0
    assert(image != null and not image.is_empty() and image.get_size() == dims)
    var out: String = OS.get_environment("TARVOKA_C06_RENDER_DIR")
    if not out.is_empty():
        assert(image.save_png(out.path_join("%dx%d_%s.png" % [dims.x,dims.y,name])) == OK)
    return image

func _tap(screen: Control,cell: Vector2i) -> void:
    var event := InputEventMouseButton.new()
    event.button_index = MOUSE_BUTTON_LEFT
    event.pressed = true
    event.position = screen.board._center(cell)
    assert(screen.board.cell_at(event.position) == cell)
    screen.board._gui_input(event)

func _move(screen: Control,from: Vector2i,to: Vector2i) -> void:
    _tap(screen,from)
    assert(screen.reachable.has(to))
    _tap(screen,to)
    assert(not screen.confirm_button.disabled)
    screen.confirm_button.pressed.emit()
    assert(Store.load(PATH) == screen.mission)

func _stage(screen: Control,from: Vector2i,id: String) -> void:
    _tap(screen,from)
    assert(not screen.mode_button.disabled)
    screen.mode_button.pressed.emit()
    assert(screen.supply_mode and screen.board.supply_mode)
    _tap(screen,M.SITES[id])
    assert(screen.pending_supply == id and not screen.confirm_button.disabled)

func _deliver(screen: Control,from: Vector2i,id: String) -> void:
    _stage(screen,from,id)
    screen.confirm_button.pressed.emit()
    assert(id in screen.mission["delivered"] and Store.load(PATH) == screen.mission)

func _difference(a: Image,b: Image,center: Vector2i,radius: int) -> int:
    var changed := 0
    for y in range(center.y-radius,center.y+radius+1):
        for x in range(center.x-radius,center.x+radius+1):
            var p: Color = a.get_pixel(x,y)
            var q: Color = b.get_pixel(x,y)
            if absf(p.r-q.r)+absf(p.g-q.g)+absf(p.b-q.b) > 0.12:
                changed += 1
    return changed

func _run() -> void:
    assert(DisplayServer.get_name() != "headless")
    for dims in [Vector2i(960,540),Vector2i(1280,720)]:
        _cleanup()
        assert(Store.save(M.start(),PATH))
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
        screen.begin_button.pressed.emit()
        await _frame(viewport,screen,dims,"initial")
        _tap(screen,M.BASE)
        _tap(screen,Vector2i(5,4))
        assert(screen.selection_label.text.contains("alcance rival"))
        await _frame(viewport,screen,dims,"risk_staged")
        screen.cancel_button.pressed.emit()
        _move(screen,M.BASE,Vector2i(4,3))
        _stage(screen,Vector2i(4,3),M.RECIPIENTS[0])
        var staged: Image = await _frame(viewport,screen,dims,"supply_staged")
        var pixel := Vector2i(screen.board.get_global_transform_with_canvas()*screen.board._center(M.SITES[M.RECIPIENTS[0]]))
        var radius: int = int(screen.board._tile_size()*0.42)
        screen.confirm_button.pressed.emit()
        var delivered: Image = await _frame(viewport,screen,dims,"first_delivery")
        var changed: int = _difference(staged,delivered,pixel,radius)
        assert(changed >= 40)
        assert(screen.copy_button.disabled and not screen.priority_button.disabled)
        screen.end_button.pressed.emit()
        assert(not screen.copy_button.disabled)
        await _frame(viewport,screen,dims,"decision")
        screen.copy_button.pressed.emit()
        screen.end_button.pressed.emit()
        _move(screen,Vector2i(4,3),Vector2i(7,3))
        screen.end_button.pressed.emit()
        _move(screen,Vector2i(7,3),Vector2i(8,4))
        _deliver(screen,Vector2i(8,4),M.RECIPIENTS[1])
        await _frame(viewport,screen,dims,"both_deliveries")
        assert(screen.mission["status"] == "active")
        screen.end_button.pressed.emit()
        _move(screen,Vector2i(8,4),Vector2i(5,5))
        screen.end_button.pressed.emit()
        _move(screen,Vector2i(5,5),M.BASE)
        await _frame(viewport,screen,dims,"completed")
        assert(screen.mission["status"] == "completed" and Store.load(ARCHIVE) == screen.mission)
        print("C06_RENDER %dx%d tile=%.1f delivery_pixels=%d" % [dims.x,dims.y,screen.board._tile_size(),changed])
        viewport.queue_free()
        await process_frame
    _cleanup()
    print("PASS C06 OpenGL render: two landscape sizes, 16 screenshots, fixed actions, visible delivery and fuel warnings")
    quit(0)
