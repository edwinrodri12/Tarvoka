extends SceneTree
const Terrain=preload("res://scripts/ui/BattleTerrain3D.gd")
const Session=preload("res://scripts/core/BattleSession.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Board=preload("res://scripts/ui/TouchBoard.gd")
const View=preload("res://scripts/ui/Battle3DMapView.gd")
const AI=preload("res://scripts/core/BasicAI.gd")
const Bridge=preload("res://scripts/ui/M08BattleReceiptsV1.gd")
const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
const Retirement=preload("res://tests/helpers/NativePlaybackRetirement.gd")
var retirement:=Retirement.new()
var failures:int=0
func _initialize()->void:
    call_deferred("_run")
func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("M08 live: "+label)
func water()->Array:
    var rows:Array=[]
    for y in range(8):
        var row:Array=[]
        for x in range(10):
            row.append("plain" if y==0 else "water")
        rows.append(row)
    return rows
func live_scene(view:Control)->Node3D:
    return view.get("_scene") as Node3D
func driver(view:Control)->Node:
    var d:Node=live_scene(view).get_node_or_null(Bridge.DRIVER)
    check(d!=null,"public driver present")
    if d!=null:
        d.set_process(false)
    return d
func capture_live(view:Control,board:Control,label:String,focus:Vector3)->Image:
    var frozen:Dictionary=board.state.duplicate(true)
    # Playback._refresh() may re-enable _process after a manual step.
    # Freeze exactly the chosen phase before waiting for GPU readback.
    var playback:Node=live_scene(view).get_node(Bridge.DRIVER)
    playback.set_process(false)
    var channels:Dictionary={}
    for key in ["_active","_retired"]:
        channels[key]=playback.get(key).duplicate(true)
    var viewport:SubViewport=view.get("preview") as SubViewport
    var holder:SubViewportContainer=view.get("holder") as SubViewportContainer
    var cam:Camera3D=view.get("camera") as Camera3D
    var rest_stretch:bool=holder.stretch
    var rest_shrink:int=holder.stretch_shrink
    var rest_viewport:Vector2i=viewport.size
    var rest_update:int=viewport.render_target_update_mode
    var rest_transform:Transform3D=cam.transform
    var rest_size:float=cam.size
    holder.stretch=false
    await process_frame
    await process_frame
    viewport.size=Vector2i(900,650)
    viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    cam.size=5.0
    cam.position=focus+Vector3(4.0,5.0,4.0)
    cam.look_at(focus)
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var image:Image=viewport.get_texture().get_image()
    var folder:String=ProjectSettings.globalize_path("res://build/qa/m08-live")
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"live raster directory")
    check(image!=null and not image.is_empty() and image.get_size()==Vector2i(900,650),"actual live framebuffer "+label)
    if image!=null and not image.is_empty():
        check(image.save_png(folder+"/"+label+".png")==OK,"actual live capture "+label)
    cam.transform=rest_transform
    cam.size=rest_size
    viewport.render_target_update_mode=rest_update
    holder.stretch_shrink=rest_shrink
    holder.stretch=rest_stretch
    if rest_stretch:
        view.call_deferred("_sync_viewport_size")
    else:
        viewport.size=rest_viewport
    check(board.state==frozen,"live raster read-only "+label)
    for key in channels:
        check(playback.get(key)==channels[key],"readback preserves chosen animation phase "+label+" "+key)
    return image

func raster_change(a:Image,b:Image)->int:
    if a==null or b==null or a.is_empty() or b.is_empty() or a.get_size()!=b.get_size():
        return 0
    var changed:int=0
    for y in range(0,a.get_height(),3):
        for x in range(0,a.get_width(),3):
            var p:Color=a.get_pixel(x,y)
            var q:Color=b.get_pixel(x,y)
            if absf(p.r-q.r)+absf(p.g-q.g)+absf(p.b-q.b)>0.05:
                changed+=1
    return changed

func _remember_board_playbacks(board:Control)->void:
    var player:Node=board.get("_sfx") as Node
    check(is_instance_valid(player),"board owns native audio")
    if not is_instance_valid(player):return
    retirement.remember(player._weather,str(player.get("_environment_cue")))
    for voice in player._voices:
        if is_instance_valid(voice):retirement.remember(voice,str(voice.get_meta("cue","effect")))

func _close_and_track(board:Control,view:Control)->void:
    _remember_board_playbacks(board)
    view.close_view()
    var player:Node=board.get("_sfx") as Node
    if is_instance_valid(player):
        check(not player._weather.playing and player._weather.stream==null,"weather stream retired on view close")
    check(Mixer.managed_voice_count()==0,"view close releases reservations synchronously")

func _settle_board_audio(label:String)->void:
    var pending:Array[String]=await retirement.drain(self,2000)
    check(pending.is_empty(),"native board playback retirement "+label+": "+str(pending))

func _run()->void:
    var board:Control=Board.new()
    root.add_child(board)
    board.set_process(false)
    var player:Node=board.get("_sfx") as Node
    check(is_instance_valid(player),"native board audio owner exists")
    if is_instance_valid(player):
        player.cue_started.connect(func(_cue:String):_remember_board_playbacks(board))
    board.ai_enabled=false
    board.autosave_enabled=false
    board.require_order_confirmation=true
    var view:Control=View.new()
    root.add_child(view)
    var a:Dictionary=Roles.make_unit("a",0,Vector2i(2,2),"usv")
    var b:Dictionary=Roles.make_unit("b",1,Vector2i(4,2),"corvette")
    var reserve:Dictionary=Roles.make_unit("reserve",0,Vector2i(1,5),"patrol")
    var remote:Dictionary=Roles.make_unit("remote",1,Vector2i(9,7),"usv")
    var baseline:Dictionary=Session.start([a,b,reserve,remote],water(),0,true)
    board.state=baseline.duplicate(true)
    board.selected_id=""
    await process_frame
    check(view.open_from_board(board),"actual live map")
    _remember_board_playbacks(board)
    check(not live_scene(view).has_node("Unidad3D_remote"),"hidden contact excluded")
    check(view.tap_battle_cell(Vector2i(2,2)) and view.tap_battle_cell(Vector2i(3,2)),"real preview")
    check(board.state==baseline and not live_scene(view).has_node(Bridge.DRIVER),"preview creates no effects")
    view.call("_cancel_3d_order")
    check(board.state==baseline and not live_scene(view).has_node(Bridge.DRIVER),"cancel has no effects")
    check(view.tap_battle_cell(Vector2i(3,2)),"new quote")
    board.selected_id=""
    view.call("_confirm_3d_order")
    check(board.state==baseline and not live_scene(view).has_node(Bridge.DRIVER),"stale quote rejected")
    var expected:Dictionary=Session.move(baseline,"a",Vector2i(3,2))
    check(expected.get("valid",false),"independent engine movement")
    check(view.tap_battle_cell(Vector2i(2,2)) and view.tap_battle_cell(Vector2i(3,2)) and view.tap_battle_cell(Vector2i(3,2)),"actual live confirmation")
    var d:Node=driver(view)
    if d==null:
        view.free()
        board.free()
        quit(1)
        return
    var m:=live_scene(view).get_node("Unidad3D_a") as Node3D
    check(board.state==expected["state"] and d.get("_active").size()==1,"one authoritative move and active wake")
    check(m.get_node("Estela").visible and is_equal_approx(m.position.x,2*Terrain.CELL),"actual origin")
    d._process(.3)
    var focus:Vector3=Terrain.world_at(Vector2i(3,2))
    var sailing:Image=await capture_live(view,board,"live-move",focus)
    d._process(5.0)
    check(is_equal_approx(m.position.x,3*Terrain.CELL) and not m.get_node("Estela").visible,"navigation settles")
    var settled:Image=await capture_live(view,board,"live-settled",focus)
    check(raster_change(sailing,settled)>12,"actual same-camera navigation raster")
    var combat:Dictionary=Session.attack(board.state,"a","b")
    check(combat.get("valid",false),"independent engine attack")
    check(view.tap_battle_cell(Vector2i(4,2)) and view.tap_battle_cell(Vector2i(4,2)),"actual live attack")
    check(board.state==combat["state"],"one authoritative combat")
    d=driver(view)
    var retired:=live_scene(view).get_node_or_null("EfectoRetiroM08_a") as Node3D
    check(retired!=null and not live_scene(view).has_node("Unidad3D_a"),"consumed drone not selectable")
    if d!=null and retired!=null:
        var retired_id:int=retired.get_instance_id()
        d._process(.4)
        var ship:=retired.get_node("Buque") as Node3D
        check(ship.scale.x<1 and ship.scale.x>0 and not retired.get_node("Buque/Impacto").visible,"consumption not fabricated hit")
        var consumed:Image=await capture_live(view,board,"live-consumed",focus)
        var before:Transform3D=ship.transform
        view.call("_refresh_from_board")
        d=driver(view)
        retired=live_scene(view).get_node_or_null("EfectoRetiroM08_a") as Node3D
        check(retired!=null and retired.get_instance_id()==retired_id and (retired.get_node("Buque") as Node3D).transform.is_equal_approx(before),"same retirement node and phase after refresh")
        if d!=null and retired!=null:
            d._process(5.0)
            check(retired.is_queued_for_deletion(),"effect expires")
            await process_frame
            check(not live_scene(view).has_node("EfectoRetiroM08_a"),"expired effect removed")
    _close_and_track(board,view)
    await _settle_board_audio("closed view")
    check(not board.is_connected("tactical_action_committed",view._record_m08_ai_action),"live signal disconnected")
    for mode in ["detailed","fast","disabled","stale"]:
        var own:Dictionary=Roles.make_unit("own",0,Vector2i(2,3),"corvette")
        var enemy:Dictionary=Roles.make_unit("enemy",1,Vector2i(3,3),"usv")
        var spare:Dictionary=Roles.make_unit("spare",0,Vector2i(1,6),"corvette")
        var enemy_spare:Dictionary=Roles.make_unit("enemy-spare",1,Vector2i(9,7),"patrol")
        var initial:Dictionary=Session.start([own,enemy,spare,enemy_spare],water(),1)
        var reference:Dictionary=AI.step(initial)
        check(reference.get("valid",false) and reference.get("action")=="attack" and reference.get("attacker_id")=="enemy","deterministic AI fixture %s (valid=%s action=%s attacker=%s)"%[mode,str(reference.get("valid")),str(reference.get("action")),str(reference.get("attacker_id"))])
        if not reference.get("valid",false) or reference.get("action")!="attack" or reference.get("attacker_id")!="enemy":
            continue
        board.state=initial.duplicate(true)
        board.selected_id=""
        board.ai_enabled=true
        board.ai_detailed=mode!="fast"
        check(view.open_from_board(board),"live AI map "+mode)
        _remember_board_playbacks(board)
        check(board.call("_begin_ai_turn") and board.call("_advance_ai_action"),"real AI commit "+mode)
        check(board.state==reference["state"],"AI authoritative equality "+mode)
        var receipt:Dictionary=view.get("_m08_ai_receipt")
        check(receipt.is_empty()==(mode=="fast"),"detailed receipt only "+mode)
        if mode=="disabled":
            board.ai_detailed=false
        elif mode=="stale":
            board.state=board.state.duplicate(true)
        view.sync_live_battle(100)
        var active:=live_scene(view).get_node_or_null("EfectoRetiroM08_enemy") as Node3D
        check(is_instance_valid(active)==(mode=="detailed"),"detailed presentation policy "+mode)
        check(board.state==reference["state"],"playback read-only "+mode)
        if mode=="detailed" and is_instance_valid(active):
            d=driver(view)
            if d!=null:
                d._process(.3)
                await capture_live(view,board,"live-ai-consumed",Terrain.world_at(Vector2i(3,3)))
        _close_and_track(board,view)
        await _settle_board_audio("closed view")
        board.call("_reset_ai_presentation")
    _remember_board_playbacks(board)
    var player_ref:WeakRef=weakref(board.get("_sfx"))
    view.free()
    board.free()
    check(player_ref.get_ref()==null and Mixer.managed_voice_count()==0,"live owner and reservations retired synchronously")
    await process_frame
    await process_frame
    await _settle_board_audio("owner deletion")
    check(retirement.observed>0 and retirement.observed==retirement.released,"all observed native board playbacks retired")
    print("M08_NATIVE_RETIREMENT observed=",retirement.observed," released=",retirement.released)
    if failures==0:
        print("PASS M08 live map: real player confirmation, cancel, movement, retirement continuity and detailed AI policy")
    quit(0 if failures==0 else 1)
