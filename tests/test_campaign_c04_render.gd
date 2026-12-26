extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Screen = preload("res://scripts/ui/CampaignChapter04.gd")
const M = preload("res://scripts/core/CampaignConvoyMission.gd")
const Store = preload("res://scripts/core/CampaignConvoyStore.gd")
const PATH := "user://tarvoka_campaign_c04_test_render.json"
const ARCHIVE := "user://tarvoka_campaign_c04_test_render_archive.json"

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
    for button in [screen.begin_button,screen.confirm_button,screen.cancel_button,screen.mode_button,screen.inspect_button,screen.end_button,screen.restart_button]:
        if button.is_visible_in_tree():
            # The briefing scrolls; what is outside it must always be whole.
            assert(bounds.encloses(button.get_global_rect()) or screen.shell.briefing.is_ancestor_of(button),"Clipped action: "+button.text)
            assert(button.size.y >= 48 and button.size.x >= 90)
    # Pixels of the map are compared without the controls in front.
    for control in [screen.shell.side,screen.shell.tools,screen.shell.capsule,screen.shell.radio_card]:
        control.modulate.a = 0.0
    await RenderingServer.frame_post_draw
    await RenderingServer.frame_post_draw
    var image: Image = viewport.get_texture().get_image()
    for control in [screen.shell.side,screen.shell.tools,screen.shell.capsule,screen.shell.radio_card]:
        control.modulate.a = 1.0
    assert(image != null and not image.is_empty() and image.get_size() == dims)
    var out: String = OS.get_environment("TARVOKA_C04_RENDER_DIR")
    if not out.is_empty():
        assert(image.save_png(out.path_join("%dx%d_%s.png" % [dims.x,dims.y,name])) == OK)
    return image

func _tap(screen: Control,cell: Vector2i) -> void:
    var event := InputEventMouseButton.new()
    event.button_index = MOUSE_BUTTON_LEFT
    event.pressed = true
    event.position = screen.board._center(cell)
    screen.board._gui_input(event)

func _move(screen: Control,from: Vector2i,to: Vector2i) -> void:
    _tap(screen,from)
    assert(screen.reachable.has(to))
    _tap(screen,to)
    assert(not screen.confirm_button.disabled)
    screen.confirm_button.pressed.emit()
    assert(Store.load(PATH) == screen.mission)

func _inspect(screen: Control,cell: Vector2i) -> void:
    _tap(screen,cell)
    assert(not screen.inspect_button.disabled)
    screen.inspect_button.pressed.emit()
    assert(Store.load(PATH) == screen.mission)

func _difference(a: Image,b: Image,center: Vector2i) -> int:
    var changed := 0
    for y in range(center.y-8,center.y+9):
        for x in range(center.x-8,center.x+9):
            var p: Color = a.get_pixel(x,y)
            var q: Color = b.get_pixel(x,y)
            if absf(p.r-q.r)+absf(p.g-q.g)+absf(p.b-q.b) > 0.12:
                changed += 1
    return changed

func _run() -> void:
    assert(DisplayServer.get_name() != "headless")
    for dims in [Vector2i(960,540),Vector2i(1280,720)]:
        _cleanup()
        var initial: Dictionary = M.start()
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
        assert(screen.mission.is_empty())
        screen.begin_button.pressed.emit()
        var unknown: Image = await _frame(viewport,screen,dims,"unknown")
        # Exercise the same native mission presentation, retaining the 2D
        # screenshot and original checkpoint as independent regressions.
        var frozen: Dictionary = screen.mission.duplicate(true)
        screen.board.use_native_3d = true
        screen.board._sync_native()
        var native: Control = screen.board.native_board
        assert(native.visible and native.mission_props.get_meta("mission_prop_count")==screen.view["obstructions"].size()+1)
        for prop in native.mission_props.get_children():
            if prop.has_meta("mission_prop_kind"):
                assert(prop.get_meta("visual_only") and not prop.has_meta("faction"))
                assert(not prop.find_children("*","MeshInstance3D",true,false).is_empty())
        assert(screen.mission==frozen and Store.load(PATH)==frozen)
        var same_props: Node3D = native.mission_props
        var previous_selected: String = screen.board.selected
        screen.board.selected = str(screen.view["field"]["units"][0]["id"])
        screen.board._sync_native()
        assert(native.mission_props==same_props and is_instance_valid(same_props))
        screen.board.selected = previous_selected
        screen.board.use_native_3d = false
        screen.board._sync_native()
        assert(screen.view["contacts"].size() == 2)
        var hostile_pixel := Vector2i(screen.board.get_global_transform_with_canvas()*screen.board._center(Vector2i(6,5)))
        _move(screen,Vector2i(1,3),Vector2i(3,3))
        _inspect(screen,Vector2i(3,3))
        _move(screen,Vector2i(2,2),Vector2i(5,2))
        _move(screen,Vector2i(1,5),Vector2i(3,5))
        _inspect(screen,Vector2i(3,5))
        screen.end_button.pressed.emit()
        _move(screen,Vector2i(3,3),Vector2i(6,3))
        _move(screen,Vector2i(5,2),Vector2i(7,3))
        _inspect(screen,Vector2i(6,3))
        var identified: Image = await _frame(viewport,screen,dims,"identified")
        assert(screen.view["contacts"].size() == 1 and screen.view["field"]["units"].size() == 4)
        var changed: int = _difference(unknown,identified,hostile_pixel)
        assert(changed >= 20,"The unknown marker must visibly become identified armor")
        _inspect(screen,Vector2i(7,3))
        screen.end_button.pressed.emit()
        _move(screen,Vector2i(6,3),Vector2i(6,2))
        var route: Array = [
            [Vector2i(6,4),Vector2i(6,3)],[Vector2i(6,4),Vector2i(5,3)],
            [Vector2i(6,3),Vector2i(4,3)],[Vector2i(4,2),Vector2i(3,2)],
            [Vector2i(3,3),Vector2i(2,3)],[Vector2i(2,4),Vector2i(1,4)]
        ]
        for i in range(route.size()):
            if i > 0:
                screen.end_button.pressed.emit()
            var current: Vector2i = screen.mission["field"]["units"][2]["pos"]
            if current != route[i][0]:
                _move(screen,current,route[i][0])
            _tap(screen,route[i][0])
            assert(not screen.mode_button.disabled)
            screen.mode_button.pressed.emit()
            assert(screen.escort_mode and screen.board.escort_mode)
            _tap(screen,route[i][1])
            assert(screen.pending == route[i][1] and not screen.confirm_button.disabled)
            if i == 0:
                await _frame(viewport,screen,dims,"escort_staged")
            # The first order covers two tiles; the board animates only a step whose
            # way is known, like the second one.
            if i == 1:
                screen.board.use_native_3d = true
                screen.board._sync_native()
            if i == route.size()-1:
                await _frame(viewport,screen,dims,"extraction")
            screen.confirm_button.pressed.emit()
            assert(screen.mission["convoy"]["pos"] == route[i][1])
            if i == 1:
                var convoy: Node3D = null
                for prop in screen.board.native_board.mission_props.get_children():
                    if prop.get_meta("mission_prop_kind","")=="convoy":
                        convoy = prop as Node3D
                assert(convoy!=null and convoy.get_meta("mission_prop_cell")==route[i][1])
                assert(convoy.get_meta("mission_motion_active",false))
                await create_timer(0.45).timeout
                # Timers fire before the tweens of the same frame, which may be long.
                await process_frame
                assert(not convoy.get_meta("mission_motion_active",true))
                assert(Store.load(PATH)==screen.mission)
                screen.board.use_native_3d = false
                screen.board._sync_native()
        await _frame(viewport,screen,dims,"completed")
        assert(screen.mission["status"] == "completed" and Store.load(ARCHIVE) == screen.mission)
        print("C04_RENDER %dx%d tile=%.1f identification_pixels=%d" % [dims.x,dims.y,screen.board._tile_size(),changed])
        viewport.queue_free()
        await process_frame
    _cleanup()
    print("PASS C04 OpenGL render: two landscape sizes, 12 screenshots, fixed actions, contact identification and escort staging")
    quit(0)
