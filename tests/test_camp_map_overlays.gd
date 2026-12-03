extends SceneTree

const Board=preload("res://scripts/ui/TouchBoard.gd")
const Radar=preload("res://scripts/ui/BattleMinimap.gd")
const Overlay=preload("res://scripts/ui/CampMapOverlay.gd")
const Session=preload("res://scripts/core/BattleSession.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Scenarios=preload("res://scripts/core/Scenarios.gd")
const Visibility=preload("res://scripts/core/Visibility.gd")
const Camps=preload("res://scripts/core/CampTactics.gd")
const Iso=preload("res://scripts/ui/IsoProjection.gd")

func _initialize()->void:
    call_deferred("_run")

func _camp(kind:String,cell:Vector2i,side:int)->Dictionary:
    return {"kind":kind,"pos":cell,"owner":side,"hp":5,"max_hp":5,"vision":2 if kind=="reconocimiento" else 0}

func _positions(markers:Array)->Dictionary:
    var found:Dictionary={}
    for marker in markers:
        assert(marker.size()==3)
        assert(not marker.has("hp") and not marker.has("vision"))
        found[marker["pos"]]=marker["owner"]
    return found

func _capture(view:SubViewport)->Image:
    for _frame in range(4):
        await process_frame
    await RenderingServer.frame_post_draw
    return view.get_texture().get_image()

func _changed_pixels(before:Image,after:Image,center:Vector2,radius:int)->int:
    var changed:int=0
    for y in range(maxi(0,int(center.y)-radius),mini(before.get_height(),int(center.y)+radius+1)):
        for x in range(maxi(0,int(center.x)-radius),mini(before.get_width(),int(center.x)+radius+1)):
            var a:Color=before.get_pixel(x,y)
            var b:Color=after.get_pixel(x,y)
            if absf(a.r-b.r)+absf(a.g-b.g)+absf(a.b-b.b)>0.15:
                changed+=1
    return changed

func _marker_center(board:Control,cell:Vector2i,is_iso:bool)->Vector2:
    if is_iso:
        var half:float=Iso.half_width(board.size,board.iso_zoom,Vector2i(10,8))
        return Iso.center(cell,board.size,board.iso_zoom,board.iso_pan,Vector2i(10,8))+Vector2(half*0.62,0)
    return board._board_origin()+(Vector2(cell)+Vector2(0.8,0.8))*board._cell_size()

func _run()->void:
    var state:Dictionary=Session.start([
        Roles.make_unit("guard",0,Vector2i(3,2),"line"),
        Roles.make_unit("foe",1,Vector2i(8,6),"tank")
    ],Scenarios.terrain(0),0,false,false,true,true)
    state["camps"]=[
        _camp("suministros",Vector2i(3,2),0),
        _camp("medico",Vector2i(4,2),0),
        _camp("defensivo",Vector2i(4,3),1),
        _camp("reconocimiento",Vector2i(8,6),1)]
    assert(Camps.valid(state))
    var original:Dictionary=state.duplicate(true)
    assert(Overlay.snapshots(state,0).size()==4)
    assert(Radar.safe_snapshot(state,0)["camps"]==Overlay.snapshots(state,0))
    assert(Overlay.snapshots(state,-1).is_empty())
    var fog:Dictionary=state.duplicate(true)
    fog["fog_enabled"]=true
    fog=Visibility.update_exploration(fog)
    fog["explored"]["0"].append(Vector2i(8,6))
    var hidden:Dictionary=_positions(Overlay.snapshots(fog,0))
    assert(hidden.has(Vector2i(3,2)) and hidden.has(Vector2i(4,2)))
    assert(hidden.has(Vector2i(4,3)) and not hidden.has(Vector2i(8,6)))
    assert(Radar.safe_snapshot(fog,0)["camps"]==Overlay.snapshots(fog,0))
    var side_one:Dictionary=_positions(Overlay.snapshots(fog,1))
    assert(side_one.has(Vector2i(8,6)) and side_one.has(Vector2i(4,3)))
    assert(Radar.safe_snapshot(fog,1)["camps"]==Overlay.snapshots(fog,1))
    var no_camps:Dictionary=state.duplicate(true)
    no_camps.erase("camps")
    assert(Overlay.snapshots(no_camps,0).is_empty())
    assert(not Radar.safe_snapshot(no_camps,0).has("camps"))
    var removed:Dictionary=state.duplicate(true)
    removed["camps"].remove_at(1)
    assert(not _positions(Overlay.snapshots(removed,0)).has(Vector2i(4,2)))
    var ended:Dictionary=fog.duplicate(true)
    ended["winner"]=0
    assert(Overlay.snapshots(ended,0).size()==4)
    assert(state==original)
    if DisplayServer.get_name()!="headless":
        var view:=SubViewport.new()
        view.size=Vector2i(1024,640)
        view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
        root.add_child(view)
        var board:Control=Board.new()
        board.ai_enabled=false
        board.battery_saver=true
        board.autosave_enabled=false
        board.size=Vector2(760,620)
        view.add_child(board)
        board.state=no_camps.duplicate(true)
        board.selected_id=""
        board.set_isometric(false)
        var radar:Control=Radar.new()
        radar.position=Vector2(770,15)
        radar.size=Vector2(240,180)
        view.add_child(radar)
        radar.set_board(board)
        board.queue_redraw()
        var bare:Image=await _capture(view)
        board.state=state.duplicate(true)
        board.queue_redraw()
        radar.queue_redraw()
        var rendered:Image=await _capture(view)
        assert(not bare.is_empty() and not rendered.is_empty())
        var tile:float=board._cell_size()
        var center:Vector2=board._board_origin()+Vector2(4.8,2.8)*tile
        assert(_changed_pixels(bare,rendered,center,10)>3,"Classic camp badge missing")
        var bounds:Rect2=Radar.local_bounds(radar.size,Vector2i(10,8))
        var radar_cell:Vector2=radar.position+bounds.position+Vector2(4.5,2.5)*bounds.size/Vector2(10,8)
        assert(_changed_pixels(bare,rendered,radar_cell,10)>2,"Radar camp diamond missing")
        assert(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://artifacts"))==OK)
        assert(rendered.save_png("res://artifacts/tarvoka_camps_classic_radar.png")==OK)
        board.set_isometric(true)
        board.state=no_camps.duplicate(true)
        board.queue_redraw()
        radar.queue_redraw()
        var iso_bare:Image=await _capture(view)
        board.state=state.duplicate(true)
        board.queue_redraw()
        radar.queue_redraw()
        var iso_rendered:Image=await _capture(view)
        var hw:float=Iso.half_width(board.size,board.iso_zoom,Vector2i(10,8))
        var iso_center:Vector2=Iso.center(Vector2i(4,2),board.size,board.iso_zoom,board.iso_pan,Vector2i(10,8))+Vector2(hw*0.62,0)
        assert(_changed_pixels(iso_bare,iso_rendered,iso_center,10)>3,"Isometric camp badge missing")
        assert(iso_rendered.save_png("res://artifacts/tarvoka_camps_iso_radar.png")==OK)
        assert(board.state==original)
        # Real rendering regression for the merged hotseat viewer. A marker
        # must use the same viewer as terrain, units and the radar. Flat
        # terrain plus non-recon camps keeps sight unchanged by the fixture.
        var plain_map:Array=[]
        for y in range(8):
            var row:Array=[]
            row.resize(10)
            row.fill("plain")
            plain_map.append(row)
        var blue_cell:=Vector2i(2,2)
        var red_cell:=Vector2i(7,5)
        var hotseat:Dictionary=Session.start([
            Roles.make_unit("blue",0,Vector2i(1,1),"line"),
            Roles.make_unit("red",1,Vector2i(8,6),"line")
        ],plain_map,1,true)
        hotseat["camps"]=[_camp("suministros",blue_cell,0),_camp("medico",red_cell,1)]
        assert(Camps.valid(hotseat))
        hotseat=Visibility.update_exploration(hotseat)
        for viewer in [0,1]:
            var own:Vector2i=blue_cell if viewer==0 else red_cell
            var hostile:Vector2i=red_cell if viewer==0 else blue_cell
            var sight:Dictionary=Visibility.visible_cells(hotseat,viewer)
            assert(sight.has(own) and not sight.has(hostile))
            var public_markers:Dictionary=_positions(Overlay.snapshots(hotseat,viewer,sight))
            assert(public_markers.size()==1 and public_markers.get(own,-1)==viewer)
        for is_iso in [false,true]:
            board.set_isometric(is_iso)
            for mode in [{"ai":false,"turn":0,"viewer":0},{"ai":false,"turn":1,"viewer":1},{"ai":true,"turn":1,"viewer":0}]:
                var scene:Dictionary=hotseat.duplicate(true)
                scene["faction"]=mode["turn"]
                board.ai_enabled=mode["ai"]
                var expected:int=int(mode["viewer"])
                var own:Vector2i=blue_cell if expected==0 else red_cell
                var hostile:Vector2i=red_cell if expected==0 else blue_cell
                var without:Dictionary=scene.duplicate(true)
                without.erase("camps")
                board.state=without
                board.queue_redraw()
                radar.queue_redraw()
                var no_markers:Image=await _capture(view)
                board.state=scene
                board.queue_redraw()
                radar.queue_redraw()
                var markers:Image=await _capture(view)
                var own_center:Vector2=_marker_center(board,own,is_iso)
                var hidden_center:Vector2=_marker_center(board,hostile,is_iso)
                assert(_changed_pixels(no_markers,markers,own_center,10)>3,"Active viewer's camp missing")
                assert(_changed_pixels(no_markers,markers,hidden_center,10)<=2,"Hidden opposing camp rendered")
                assert(board.state==scene)
        view.queue_free()
        await process_frame
    print("PASS camp map overlays: public snapshot, no stale enemy, classic/iso/radar, no gameplay changes")
    quit(0)
