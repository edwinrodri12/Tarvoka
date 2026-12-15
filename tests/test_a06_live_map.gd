extends SceneTree
const Board=preload("res://scripts/ui/TouchBoard.gd")
const View=preload("res://scripts/ui/Battle3DMapView.gd")
const Terrain=preload("res://scripts/ui/BattleTerrain3D.gd")
const Session=preload("res://scripts/core/BattleSession.gd")
const AI=preload("res://scripts/core/BasicAI.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Bridge=preload("res://scripts/ui/A06BattleReceipts.gd")
const Motion=preload("res://scripts/ui/A06BattleMotion.gd")
const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
const Retirement=preload("res://tests/helpers/NativePlaybackRetirement.gd")
var retirement:=Retirement.new()
var failures:int=0
func _initialize()->void:
    _run.call_deferred()
func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("A06 live map: "+label)
func plain()->Array:
    var rows:Array=[]
    for y in range(8):
        var row:Array=[]
        for x in range(10):row.append("plain")
        rows.append(row)
    return rows
func scene(view:Control)->Node3D:
    return view.get("_scene") as Node3D
func driver(view:Control)->Motion:
    var d:=scene(view).get_node_or_null(Bridge.DRIVER) as Motion
    if d!=null:d.set_process(false)
    return d
func capture(view:Control,board:Control,label:String,focus:Vector3)->Image:
    var frozen:Dictionary=board.state.duplicate(true)
    var d:=driver(view)
    var viewport:=view.get("preview") as SubViewport
    var holder:=view.get("holder") as SubViewportContainer
    var cam:=view.get("camera") as Camera3D
    var rest_transform:Transform3D=cam.transform
    var rest_size:float=cam.size
    var rest_stretch:bool=holder.stretch
    var rest_viewport:Vector2i=viewport.size
    var rest_update:int=viewport.render_target_update_mode
    holder.stretch=false
    await process_frame
    await process_frame
    viewport.size=Vector2i(900,650)
    viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    cam.size=5.5
    cam.position=focus+Vector3(4.0,5.0,4.0)
    cam.look_at(focus)
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var img:Image=viewport.get_texture().get_image()
    var folder:String=ProjectSettings.globalize_path("res://build/qa/a06-live")
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"capture directory")
    check(img!=null and not img.is_empty() and img.get_size()==Vector2i(900,650),"actual framebuffer "+label)
    if img!=null and not img.is_empty():check(img.save_png(folder+"/"+label+".png")==OK,"saved "+label)
    cam.transform=rest_transform
    cam.size=rest_size
    viewport.render_target_update_mode=rest_update
    holder.stretch=rest_stretch
    if rest_stretch:view.call_deferred("_sync_viewport_size")
    else:viewport.size=rest_viewport
    check(board.state==frozen,"capture is read-only")
    return img
func changes(a:Image,b:Image)->int:
    if a==null or b==null or a.is_empty() or b.is_empty() or a.get_size()!=b.get_size():return 0
    var count:int=0
    for y in range(0,a.get_height(),3):
        for x in range(0,a.get_width(),3):
            var p:Color=a.get_pixel(x,y)
            var q:Color=b.get_pixel(x,y)
            if absf(p.r-q.r)+absf(p.g-q.g)+absf(p.b-q.b)>0.05:count+=1
    return count
func _remember_board_playbacks(board:Control)->void:
    var player:Node=board.get("_sfx") as Node
    check(is_instance_valid(player),"board owns native audio")
    if not is_instance_valid(player):return
    retirement.remember(player._weather,"weather")
    for voice in player._voices:
        if is_instance_valid(voice):retirement.remember(voice,str(voice.get_meta("cue","effect")))

func _close_and_track(board:Control,view:Control)->void:
    _remember_board_playbacks(board)
    view.close_view(false)
    var player:Node=board.get("_sfx") as Node
    if is_instance_valid(player):
        check(not player._weather.playing and player._weather.stream==null,"weather stream retired on view close")
    check(Mixer.managed_voice_count()==0,"view close releases reservations synchronously")

func _settle_board_audio(label:String)->void:
    var pending:Array[String]=await retirement.drain(self)
    check(pending.is_empty(),"native board playback retirement "+label+": "+str(pending))

func player_move(board:Control,view:Control)->void:
    board.ai_enabled=false
    board.require_order_confirmation=true
    var prior:Dictionary=Session.start([Roles.make_unit("fly",0,Vector2i(2,2),"transport_heli"),Roles.make_unit("reserve",1,Vector2i(8,6),"line")],plain())
    board.state=prior.duplicate(true)
    board.selected_id=""
    check(view.open_from_board(board),"actual player map")
    var d:=driver(view)
    if d==null:
        check(false,"player driver")
        return
    check(view.tap_battle_cell(Vector2i(2,2)) and view.tap_battle_cell(Vector2i(3,2)),"real move preview")
    check(board.state==prior and not d.active(),"preview cannot animate")
    view.call("_cancel_3d_order")
    check(board.state==prior and not d.active(),"canceled preview cannot animate")
    var expected:Dictionary=Session.move(prior,"fly",Vector2i(3,2))
    check(view.tap_battle_cell(Vector2i(2,2)) and view.tap_battle_cell(Vector2i(3,2)) and view.tap_battle_cell(Vector2i(3,2)),"live confirmed move")
    d=driver(view)
    check(expected.get("valid",false) and board.state==expected["state"] and d!=null and d.active(),"one real move and playback")
    if d!=null and d.active():
        var actor:=scene(view).get_node("Unidad3D_fly") as Node3D
        var focus:Vector3=Terrain.world_at(Vector2i(3,2))+Vector3(0,2.45,0)
        var a:Image=await capture(view,board,"player-start",focus)
        d.advance(Motion.MOVE_TIME*0.37)
        var b:Image=await capture(view,board,"player-mid",focus)
        check(changes(a,b)>12,"actual same-camera flight raster changes")
        d.advance(Motion.MOVE_TIME)
        check(not d.active() and is_equal_approx(actor.position.x,3*Terrain.CELL),"exact end")
        await capture(view,board,"player-end",focus)
    _close_and_track(board,view)
    await _settle_board_audio("player flight")

func ai_cases(board:Control,view:Control)->void:
    for mode in ["detailed","fast","disabled","replaced","mutated","reopen"]:
        var own:=Roles.make_unit("heli",0,Vector2i(2,3),"transport_heli")
        own["hp"]=1
        var enemy:=Roles.make_unit("aa",1,Vector2i(3,3),"mobile_aa")
        var reserve:=Roles.make_unit("reserve",0,Vector2i(1,6),"line")
        var prior:Dictionary=Session.start([own,enemy,reserve],plain(),1)
        var reference:Dictionary=AI.step(prior)
        check(reference.get("valid",false) and reference.get("action")=="attack" and reference.get("defender_id")=="heli","deterministic actual AI defeat "+mode)
        if reference.get("action")!="attack":continue
        board.state=prior.duplicate(true)
        board.selected_id=""
        board.ai_enabled=true
        board.ai_detailed=mode!="fast"
        check(view.open_from_board(board),"live AI scene "+mode)
        check(board.call("_begin_ai_turn") and board.call("_advance_ai_action"),"actual AI commit "+mode)
        check(board.state==reference["state"],"same authoritative state "+mode)
        var receipt:Dictionary=view.get("_a06_ai_receipt")
        check(receipt.is_empty()==(mode=="fast"),"receipt gate "+mode)
        if mode=="disabled":board.ai_detailed=false
        elif mode=="replaced":board.state=board.state.duplicate(true)
        elif mode=="mutated":board.state["_test_nonce"]=1
        elif mode=="reopen":
            _close_and_track(board,view)
            check(view.open_from_board(board),"reopen drops receipt")
        var authority:Dictionary=board.state.duplicate(true)
        view.sync_live_battle(901)
        var s:=scene(view)
        var positive:bool=mode=="detailed"
        check(s!=null and s.has_node("EfectoCaidaA06_heli")==positive and not s.has_node("Unidad3D_heli"),"only exact observable defeat animates "+mode)
        if positive and s!=null and s.has_node("EfectoCaidaA06_heli"):
            var d:=driver(view)
            var wreck:=s.get_node("EfectoCaidaA06_heli") as Node3D
            var identity:int=wreck.get_instance_id()
            var focus:Vector3=Terrain.world_at(Vector2i(2,3))+Vector3(0,1.5,0)
            var a:Image=await capture(view,board,"ai-crash-start",focus)
            if d!=null:d.advance(0.6)
            var b:Image=await capture(view,board,"ai-crash-mid",focus)
            check(changes(a,b)>12,"actual crash raster changes")
            view.call("_refresh_from_board")
            var retained:=scene(view).get_node_or_null("EfectoCaidaA06_heli") as Node3D
            check(retained!=null and retained.get_instance_id()==identity,"actual wreck identity retained")
            d=driver(view)
            if d!=null:
                d.advance(Motion.CRASH_TIME)
                await process_frame
                check(not scene(view).has_node("EfectoCaidaA06_heli"),"wreck retired")
        check(board.state==authority and (view.get("_a06_ai_receipt") as Dictionary).is_empty(),"read-only once "+mode)
        _close_and_track(board,view)
        check(not board.is_connected("tactical_action_committed",Callable(view,"_record_a06_ai_action")),"observer disconnected")
        board.call("_reset_ai_presentation")
        await _settle_board_audio(mode)

func ai_flight(board:Control,view:Control)->void:
    for detailed in [true,false]:
        var observer:=Roles.make_unit("observer",0,Vector2i(4,3),"line")
        var heli:=Roles.make_unit("fly-ai",1,Vector2i(2,3),"transport_heli")
        # Limit only this fixture to one step; production movement stays unchanged.
        heli["move_points"]=1
        var prior:Dictionary=Session.start([observer,heli],plain(),1)
        var expected:Dictionary=AI.step(prior)
        check(expected.get("valid",false) and expected.get("action")=="move" and expected.get("unit_id")=="fly-ai","actual unarmed AI relocation")
        if expected.get("action")!="move":continue
        var target:Vector2i=expected["destination"]
        check(target==Vector2i(3,3),"adjacent public AI fixture")
        check(expected["state"]==Session.move(prior,"fly-ai",target).get("state",{}),"same independent authority")
        board.state=prior.duplicate(true)
        board.selected_id=""
        board.ai_enabled=true
        board.ai_detailed=detailed
        check(view.open_from_board(board),"actual AI flight map")
        check(board.call("_begin_ai_turn") and board.call("_advance_ai_action"),"actual AI flight confirmed")
        check(board.state==expected["state"],"committed AI move")
        var receipt:Dictionary=view.get("_a06_ai_receipt")
        check(receipt.is_empty()!=detailed,"only detailed flight receipt")
        view.sync_live_battle(902)
        var d:=driver(view)
        var actor:=scene(view).get_node_or_null("Unidad3D_fly-ai") as Node3D
        check(d!=null and actor!=null and d.active()==detailed,"observable real AI flight only")
        if d!=null and actor!=null:
            if detailed:
                check(is_equal_approx(actor.position.x,2*Terrain.CELL),"AI flight starts at public origin")
                d.advance(0.25)
                check(actor.position.x>2*Terrain.CELL and actor.position.x<3*Terrain.CELL,"actual AI midflight")
                d.advance(0.25)
                check(not d.active(),"AI flight fits presentation interval")
            check(is_equal_approx(actor.position.x,float(target.x)*Terrain.CELL),"exact AI destination")
        check(board.state==expected["state"] and (view.get("_a06_ai_receipt") as Dictionary).is_empty(),"AI flight read-only and consumed")
        _close_and_track(board,view)
        board.call("_reset_ai_presentation")
        await _settle_board_audio("AI flight "+str(detailed))

func _run()->void:
    root.size=Vector2i(1152,648)
    var board:=Board.new()
    board.autosave_enabled=false
    root.add_child(board)
    board.set_process(false)
    var view:=View.new()
    root.add_child(view)
    await player_move(board,view)
    await ai_cases(board,view)
    await ai_flight(board,view)
    _remember_board_playbacks(board)
    var player_ref:WeakRef=weakref(board.get("_sfx"))
    view.free()
    board.free()
    check(player_ref.get_ref()==null and Mixer.managed_voice_count()==0,"live owner and reservations retired synchronously")
    await process_frame
    await process_frame
    var pending:Array[String]=await retirement.drain(self,2000)
    check(pending.is_empty() and retirement.observed>0 and retirement.observed==retirement.released,"all observed native board playbacks retired: "+str(pending))
    print("A06_NATIVE_RETIREMENT observed=",retirement.observed," released=",retirement.released)
    if failures==0:print("PASS A06 LIVE MAP: confirmed player flight, six AI defeat modes, two AI flight modes, raster and wreck continuity")
    quit(0 if failures==0 else 1)
