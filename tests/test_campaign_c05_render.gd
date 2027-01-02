extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Screen = preload("res://scripts/ui/CampaignChapter05.gd")
const M = preload("res://scripts/core/CampaignEvacuationMission.gd")
const Civil = preload("res://scripts/core/CampaignCivilianEscort.gd")
const Store = preload("res://scripts/core/CampaignEvacuationStore.gd")
const PATH := "user://tarvoka_campaign_c05_test_render.json"
const ARCHIVE := "user://tarvoka_campaign_c05_test_render_archive.json"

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
    for button in [screen.begin_button,screen.confirm_button,screen.cancel_button,screen.group1_button,screen.group2_button,screen.site_button,screen.end_button,screen.restart_button]:
        if button.is_visible_in_tree():
            # The briefing scrolls; what is outside it must always be whole.
            assert(bounds.encloses(button.get_global_rect()) or screen.shell.briefing.is_ancestor_of(button),"Clipped action: "+button.text)
            assert(button.size.y >= 48 and button.size.x >= 94)
    # Pixels of the map are compared without the controls in front.
    for control in [screen.shell.side,screen.shell.tools,screen.shell.capsule,screen.shell.radio_card]:
        control.modulate.a = 0.0
    await RenderingServer.frame_post_draw
    await RenderingServer.frame_post_draw
    var image: Image = viewport.get_texture().get_image()
    for control in [screen.shell.side,screen.shell.tools,screen.shell.capsule,screen.shell.radio_card]:
        control.modulate.a = 1.0
    assert(image != null and not image.is_empty() and image.get_size() == dims)
    var out: String = OS.get_environment("TARVOKA_C05_RENDER_DIR")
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

func _capture(screen: Control,cell: Vector2i) -> void:
    _tap(screen,cell)
    assert(not screen.site_button.disabled)
    screen.site_button.pressed.emit()
    assert(Store.load(PATH) == screen.mission)

func _stage_escort(screen: Control,index: int,from: Vector2i,to: Vector2i) -> void:
    _tap(screen,from)
    var button: Button = screen.group1_button if index == 0 else screen.group2_button
    assert(not button.disabled)
    button.pressed.emit()
    assert(screen.escort_group == Civil.IDS[index] and screen.board.escort_group == Civil.IDS[index])
    _tap(screen,to)
    assert(screen.pending == to and not screen.confirm_button.disabled)

func _escort(screen: Control,index: int,from: Vector2i,to: Vector2i) -> void:
    _stage_escort(screen,index,from,to)
    screen.confirm_button.pressed.emit()
    assert(screen.mission["groups"][index]["pos"] == to and Store.load(PATH) == screen.mission)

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
        # Exercise the same native mission presentation, retaining the 2D
        # screenshot and original checkpoint as independent regressions.
        var frozen: Dictionary = screen.mission.duplicate(true)
        screen.board.use_native_3d = true
        screen.board._sync_native()
        var native: Control = screen.board.native_board
        assert(native.visible and native.mission_props.get_meta("mission_prop_count")==screen.view["obstructions"].size()+2)
        for prop in native.mission_props.get_children():
            if prop.has_meta("mission_prop_kind"):
                assert(prop.get_meta("visual_only") and not prop.has_meta("faction"))
                assert(not prop.find_children("*","MeshInstance3D",true,false).is_empty())
        assert(screen.mission==frozen and Store.load(PATH)==frozen)
        screen.board.use_native_3d = false
        screen.board._sync_native()
        _move(screen,Vector2i(5,2),M.POSTS["north"])
        _capture(screen,M.POSTS["north"])
        _move(screen,Vector2i(5,6),M.POSTS["south"])
        _capture(screen,M.POSTS["south"])
        var opened: Image = await _frame(viewport,screen,dims,"choice")
        assert(not screen.group1_button.disabled and not screen.group2_button.disabled)
        var pixel := Vector2i(screen.board.get_global_transform_with_canvas()*screen.board._center(Vector2i(2,4)))
        screen.group2_button.pressed.emit()
        var closed: Image = await _frame(viewport,screen,dims,"forest")
        var changed: int = _difference(opened,closed,pixel)
        assert(changed >= 40 and Vector2i(2,4) in screen.view["obstructions"])
        _move(screen,Vector2i(2,3),Vector2i(3,2))
        _move(screen,Vector2i(2,5),Vector2i(3,6))
        _stage_escort(screen,0,Vector2i(3,2),Vector2i(2,3))
        await _frame(viewport,screen,dims,"escort_staged")
        screen.board.use_native_3d = true
        screen.board._sync_native()
        screen.confirm_button.pressed.emit()
        var escorted: Node3D = null
        for prop in screen.board.native_board.mission_props.get_children():
            if prop.get_meta("mission_prop_id","")==Civil.IDS[0]:
                escorted = prop as Node3D
        assert(escorted!=null and escorted.get_meta("mission_prop_cell")==screen.mission["groups"][0]["pos"])
        assert(escorted.get_meta("mission_motion_active",false))
        # Its clock is moved by hand: this computer may draw slowly.
        for step in range(40):
            screen.board.native_board._present(0.05)
        assert(not escorted.get_meta("mission_motion_active",true))
        assert(Store.load(PATH)==screen.mission)
        screen.board.use_native_3d = false
        screen.board._sync_native()
        _escort(screen,1,Vector2i(3,6),Vector2i(2,5))
        screen.end_button.pressed.emit()
        _move(screen,Vector2i(3,2),Vector2i(2,2))
        _move(screen,Vector2i(3,6),Vector2i(2,6))
        _escort(screen,0,Vector2i(2,2),Vector2i(1,3))
        _escort(screen,1,Vector2i(2,6),Vector2i(1,5))
        screen.end_button.pressed.emit()
        _move(screen,Vector2i(2,2),Vector2i(1,2))
        _move(screen,Vector2i(2,6),Vector2i(1,6))
        _escort(screen,0,Vector2i(1,2),M.EXIT)
        await _frame(viewport,screen,dims,"one_evacuated")
        assert(screen.mission["status"] == "active" and screen.progress_label.text.contains("1/2"))
        _escort(screen,1,Vector2i(1,6),M.EXIT)
        await _frame(viewport,screen,dims,"completed")
        assert(screen.mission["status"] == "completed" and Store.load(ARCHIVE) == screen.mission)
        print("C05_RENDER %dx%d tile=%.1f closure_pixels=%d" % [dims.x,dims.y,screen.board._tile_size(),changed])
        viewport.queue_free()
        await process_frame
    _cleanup()
    print("PASS C05 OpenGL render: two landscape sizes, 14 screenshots, fixed controls, visible road closure and two-group evacuation")
    quit(0)
