extends SceneTree

const Board = preload("res://scripts/ui/TouchBoard.gd")
const Iso = preload("res://scripts/ui/IsoProjection.gd")
const Renderer = preload("res://scripts/ui/IsoRenderer.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")

# Isolate the actual production painter, not a recreation of its shapes.
# A static background makes raster comparisons deterministic.
class MarkerFixture extends Node2D:
    const Painter = preload("res://scripts/ui/SiteOverlayPainter.gd")
    var marker: Dictionary={}
    var isometric: bool=false
    var selected: bool=false

    func _draw() -> void:
        draw_rect(Rect2(0,0,256,192),Color("#17212C"))
        if isometric:
            Painter.draw_iso(self,marker,Vector2(128,105),72.0,selected,false)
        else:
            Painter.draw_classic(self,marker,Vector2(60,60),96.0,selected)

func _initialize() -> void:
    call_deferred("_run")

func _frame(viewport: SubViewport, board: Board, state: Dictionary) -> Image:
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
    await _check_marker_raster(out)
    print("PASS postgame OpenGL render: both real board views reveal terminal scene and restore active privacy")
    quit(0)

func _marker_frame(viewport: SubViewport,fixture: MarkerFixture,marker: Dictionary,selected: bool=false) -> Image:
    var frozen: Dictionary=marker.duplicate(true)
    fixture.marker=marker
    fixture.selected=selected
    fixture.queue_redraw()
    await process_frame
    await RenderingServer.frame_post_draw
    await RenderingServer.frame_post_draw
    var image: Image=viewport.get_texture().get_image()
    assert(image!=null and image.get_size()==Vector2i(256,192))
    assert(fixture.marker==frozen and marker==frozen)
    return image

func _check_marker_raster(out: String) -> void:
    var viewport:=SubViewport.new()
    viewport.size=Vector2i(256,192)
    viewport.disable_3d=true
    viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    root.add_child(viewport)
    var fixture:=MarkerFixture.new()
    viewport.add_child(fixture)
    var removed:int=0
    var denied:int=0
    var neutralized:int=0
    var labels:int=0
    for isometric in [false,true]:
        fixture.isometric=isometric
        var label:String="iso" if isometric else "classic"
        var badge:=Vector2i(159,86) if isometric else Vector2i(139,77)
        var flag:=Vector2i(116,88) if isometric else Vector2i(76,72)
        for side in [0,1]:
            var ready:Dictionary={"kind":"factory","owner":side,"owner_known":true,"status":"ready","capture_pending":false,"action_phase":"active","caption":"Producción disponible","visual_level":2}
            var closed:Dictionary=ready.duplicate(true)
            closed["action_phase"]="review"
            var live:Image=await _marker_frame(viewport,fixture,ready)
            var safe:Image=await _marker_frame(viewport,fixture,closed)
            # Positive raster control: the badge really was drawn, and
            # removing it leaves the owner flag untouched.
            assert(_patch_difference(live,safe,badge)>=20)
            assert(_patch_difference(live,safe,flag)==0)
            removed+=1
            for patch in [{"action_phase":null},{"action_phase":false},{"action_phase":"unavailable"},{"capture_pending":true},{"status":"unknown"}]:
                var bad:Dictionary=ready.duplicate(true)
                bad.merge(patch,true)
                var image:Image=await _marker_frame(viewport,fixture,bad)
                assert(image.get_data()==safe.get_data())
                denied+=1
            var missing:Dictionary=ready.duplicate(true)
            missing.erase("action_phase")
            var missing_frame:Image=await _marker_frame(viewport,fixture,missing)
            assert(missing_frame.get_data()==safe.get_data())
            denied+=1
            var unknown:Dictionary=ready.duplicate(true)
            unknown["owner"]=-2
            unknown["owner_known"]=false
            unknown["status"]="unknown"
            var unknown_frame:Image=await _marker_frame(viewport,fixture,unknown)
            assert(_patch_difference(safe,unknown_frame,flag)>=4)
            for patch in [{"owner":str(side)},{"owner":float(side)},{"owner_known":false},{"owner_known":"true"}]:
                var bad:Dictionary=ready.duplicate(true)
                bad.merge(patch,true)
                var image:Image=await _marker_frame(viewport,fixture,bad)
                assert(image.get_data()==unknown_frame.get_data())
                neutralized+=1
            var canonical:Image=await _marker_frame(viewport,fixture,ready,true)
            var stale:Dictionary=ready.duplicate(true)
            stale["caption"]="Captura al finalizar turno"
            var stale_frame:Image=await _marker_frame(viewport,fixture,stale,true)
            assert(canonical.get_data()==stale_frame.get_data())
            labels+=1
            if not out.is_empty():
                var prefix:String="marker_%s_%d"%[label,side]
                assert(live.save_png(out.path_join(prefix+"_active.png"))==OK)
                assert(safe.save_png(out.path_join(prefix+"_closed.png"))==OK)
                assert(unknown_frame.save_png(out.path_join(prefix+"_unknown.png"))==OK)
                assert(canonical.save_png(out.path_join(prefix+"_caption.png"))==OK)
    assert(removed==4 and denied==24 and neutralized==16 and labels==4)
    viewport.queue_free()
    await process_frame
    print("PASS site marker OpenGL raster: 4 live badges removed, 24 invalid frames identical, 16 owner flags neutralized, 4 canonical captions")
