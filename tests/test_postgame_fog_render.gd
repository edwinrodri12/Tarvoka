extends SceneTree

const Board = preload("res://scripts/ui/TouchBoard.gd")
const Iso = preload("res://scripts/ui/IsoProjection.gd")
const Renderer = preload("res://scripts/ui/IsoRenderer.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")

func _initialize() -> void:
    call_deferred("_run")

func _frame(viewport: SubViewport, board: Control, state: Dictionary) -> Image:
    board.state = state.duplicate(true)
    board.queue_redraw()
    await process_frame
    await RenderingServer.frame_post_draw
    await RenderingServer.frame_post_draw
    var image: Image = viewport.get_texture().get_image()
    assert(image != null and image.get_width() == 960 and image.get_height() == 540)
    assert(board.state == state)
    return image

func _patch_difference(a: Image,b: Image,center: Vector2i) -> int:
    var different := 0
    for y in range(center.y-8,center.y+9):
        for x in range(center.x-8,center.x+9):
            assert(x >= 0 and x < a.get_width() and y >= 0 and y < a.get_height())
            var p: Color = a.get_pixel(x,y)
            var q: Color = b.get_pixel(x,y)
            if absf(p.r-q.r)+absf(p.g-q.g)+absf(p.b-q.b) > 0.15:
                different += 1
    return different

func _run() -> void:
    assert(DisplayServer.get_name() != "headless","This is a real-render test; use Xvfb/OpenGL")
    var viewport := SubViewport.new()
    viewport.size = Vector2i(960,540)
    viewport.disable_3d = true
    viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
    root.add_child(viewport)
    var board = Board.new()
    board.autosave_enabled = false
    board.ai_enabled = true
    viewport.add_child(board)
    board.size = Vector2(960,540)
    board.set_process(false)
    board.battery_saver = true
    board.view_zoom = 1.0
    board.view_pan = Vector2.ZERO
    board.iso_zoom = 1.0
    board.iso_pan = Vector2.ZERO
    var remote := Vector2i(8,6)
    var army: Array = [Roles.make_unit("A",0,Vector2i(1,2),"line"),
        Roles.make_unit("X",1,remote,"line")]
    var active: Dictionary = Session.start(army,Scenarios.terrain(0),1,true,true,true)
    active["control"]["scores"][1] = active["control"]["target"]-1
    active["control"]["nodes"][0]["owner"] = 1
    assert(not Visibility.visible_cells(active,0).has(remote))
    assert(not Visibility.explored_cells(active,0).has(remote))
    var saved: String = Codec.encode(active)
    var terminal: Dictionary = Session.end_turn(active)["state"]
    assert(terminal["winner"] == 1 and Visibility.enabled(terminal))
    var out: String = OS.get_environment("TARVOKA_POSTGAME_RENDER_DIR")
    for isometric in [false,true]:
        board.set_isometric(isometric)
        var label: String = "iso" if isometric else "classic"
        var point: Vector2 = Iso.center(remote,board.size,board.iso_zoom,board.iso_pan,board.map_dimensions()) if isometric else board._board_origin()+(Vector2(remote)+Vector2(0.5,0.5))*board._cell_size()
        var cell := Vector2i(point)
        var before: Image = await _frame(viewport,board,active)
        if isometric:
            assert(Renderer.last_frame_stats["unknown_tiles"] > 0)
            assert(Renderer.last_frame_stats["units_drawn"] == 1)
        var after: Image = await _frame(viewport,board,terminal)
        if isometric:
            assert(Renderer.last_frame_stats["unknown_tiles"] == 0)
            assert(Renderer.last_frame_stats["units_drawn"] == 2)
        var restored: Image = await _frame(viewport,board,Codec.decode(saved))
        if isometric:
            assert(Renderer.last_frame_stats["unknown_tiles"] > 0)
            assert(Renderer.last_frame_stats["units_drawn"] == 1)
        var revealed: int = _patch_difference(before,after,cell)
        var leaked: int = _patch_difference(before,restored,cell)
        assert(revealed >= 40 and leaked == 0)
        assert(Codec.encode(active) == saved)
        if not out.is_empty():
            assert(before.save_png(out.path_join(label+"_active.png")) == OK)
            assert(after.save_png(out.path_join(label+"_terminal.png")) == OK)
            assert(restored.save_png(out.path_join(label+"_restored.png")) == OK)
        print("POSTGAME_RENDER view=%s revealed_pixels=%d restored_changed_pixels=%d" % [label,revealed,leaked])
    viewport.queue_free()
    await process_frame
    print("PASS postgame OpenGL render: both real board views reveal terminal scene and restore active privacy")
    quit(0)
