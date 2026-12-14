extends SceneTree
# Integration regression: both visual controllers must consume the same
# authoritative exchange independently, never claim the other role's actor.
const Terrain=preload("res://scripts/ui/BattleTerrain3D.gd")
const Session=preload("res://scripts/core/BattleSession.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Board=preload("res://scripts/ui/TouchBoard.gd")
const View=preload("res://scripts/ui/Battle3DMapView.gd")
const M02=preload("res://scripts/ui/M02MissileBoatV1.gd")
const M06=preload("res://scripts/ui/M06SubmarineV1.gd")
const A02=preload("res://scripts/ui/M02BattleActionsV1.gd")
const A06=preload("res://scripts/ui/M06BattleActionsV1.gd")
const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
var failures:int=0
var audio:Node
var requests:Array[String]=[]
var started:Array[String]=[]
var lease_checks:int=0

func _requested(cue:String)->void:
    requests.append(cue)

func _started(cue:String)->void:
    started.append(cue)
var cases:Array=[]
func _initialize()->void:
    call_deferred("_run")
func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("MIXED NAVAL: "+label)
func water()->Array:
    var rows:Array=[]
    for y in range(8):
        var row:Array=[]
        for x in range(10):
            row.append("plain" if y==0 else "water")
        rows.append(row)
    return rows
func scene(view:Control)->Node3D:
    return view.get("_scene") as Node3D
func driver(view:Control,code:String)->Node:
    var node:Node=scene(view).get_node_or_null(code+"_AccionesBatalla")
    if node!=null:
        node.set_process(false)
    return node
func hp(state:Dictionary,id:String)->int:
    for unit in state["units"]:
        if unit["id"]==id:
            return int(unit["hp"])
    return -1
func code_for(role:String)->String:
    return "M06" if role=="submarine" else "M02"
func count(d:Node,kind:String)->int:
    if d==null:
        return 0
    var entries:Array=d.get("_effects")
    return entries.filter(func(e:Dictionary)->bool:return e["kind"]==kind).size()
func verify_ownership(view:Control,label:String)->void:
    var owners:Dictionary={}
    for code in ["M02","M06"]:
        var d:Node=driver(view,code)
        if d==null:
            continue
        var entries:Array=d.get("_effects")
        var seen:Dictionary={}
        for entry in entries:
            var actor:Node3D=entry["actor"] as Node3D
            check(is_instance_valid(actor) and actor.get_parent()==scene(view),"live scene owner "+label)
            if not is_instance_valid(actor):
                continue
            check(M06.has_model(actor) if code=="M06" else M02.has_model(actor),"role ownership "+label+" "+code)
            var id:int=actor.get_instance_id()
            check(not owners.has(id) or owners[id]==code,"no cross-controller actor "+label)
            owners[id]=code
            var key:String=str(id)+":"+str(entry["kind"])
            check(not seen.has(key),"no duplicate visual "+label+" "+key)
            seen[key]=true
func verify_audio_leases(view:Control,label:String)->void:
    for code in ["M02","M06"]:
        var d:Node=driver(view,code)
        if d==null:
            continue
        for entry in d.get("_effects"):
            lease_checks+=1
            check(entry.has("sfx"),"accepted public action owns matching audio "+label+" "+code+" "+str(entry["kind"]))
            if entry.has("sfx"):
                check(entry["sfx"].live(),"native lease is live before phase "+label+" "+code)
func capture(view:Control,board:Control,label:String)->void:
    var frozen:Dictionary=board.state.duplicate(true)
    for code in ["M02","M06"]:
        driver(view,code)
    var viewport:SubViewport=view.get("preview") as SubViewport
    var holder:SubViewportContainer=view.get("holder") as SubViewportContainer
    var cam:Camera3D=view.get("camera") as Camera3D
    var rest_stretch:bool=holder.stretch
    var rest_shrink:int=holder.stretch_shrink
    var rest_size:Vector2i=viewport.size
    var rest_mode:int=viewport.render_target_update_mode
    var rest_transform:Transform3D=cam.transform
    var rest_cam:float=cam.size
    holder.stretch=false
    await process_frame
    await process_frame
    viewport.size=Vector2i(900,650)
    viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    var focus:Vector3=Terrain.world_at(Vector2i(2,2))+Vector3(Terrain.CELL*0.5,0,0)
    cam.size=5.0
    cam.position=focus+Vector3(4,5,4)
    cam.look_at(focus)
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var image:Image=viewport.get_texture().get_image()
    check(image!=null and not image.is_empty() and image.get_size()==Vector2i(900,650),"actual raster "+label)
    if image!=null and not image.is_empty():
        check(image.save_png("res://build/qa/mixed-naval-audio/"+label+".png")==OK,"saved raster "+label)
    cam.transform=rest_transform
    cam.size=rest_cam
    viewport.render_target_update_mode=rest_mode
    holder.stretch_shrink=rest_shrink
    holder.stretch=rest_stretch
    if rest_stretch:
        view.call_deferred("_sync_viewport_size")
    else:
        viewport.size=rest_size
    check(board.state==frozen,"capture read-only "+label)
func _run()->void:
    var folder:String=ProjectSettings.globalize_path("res://build/qa/mixed-naval-audio")
    check(DirAccess.dir_exists_absolute(folder) or DirAccess.make_dir_recursive_absolute(folder)==OK,"evidence directory")
    var board:Control=Board.new()
    root.add_child(board)
    board.set_process(false)
    board.ai_enabled=false
    board.autosave_enabled=false
    board.require_order_confirmation=true
    audio=board.get("_sfx") as Node
    if not is_instance_valid(audio):
        push_error("Real mixed naval board has no SFX owner")
        quit(1)
        return
    audio.set_process(false)
    audio.prewarm_enabled=false
    Mixer.ensure()
    Mixer.set_level("effects",80)
    audio.cue_requested.connect(_requested)
    audio.cue_started.connect(_started)
    var view:Control=View.new()
    root.add_child(view)
    var signals:Array=[]
    var listener:Callable=func(event:Dictionary):signals.append(event)
    board.connect("tactical_action_committed",listener)
    var counter_seen:bool=false
    for attacker_role in ["missile_boat","submarine"]:
        var target_role:String="submarine" if attacker_role=="missile_boat" else "missile_boat"
        for lethal in [false,true]:
            var label:String=code_for(attacker_role)+("_fatal" if lethal else "_normal")
            var a:Dictionary=Roles.make_unit("a",0,Vector2i(2,2),attacker_role)
            var b:Dictionary=Roles.make_unit("b",1,Vector2i(3,2),target_role)
            if lethal:
                b["hp"]=1
            var remote:Dictionary=Roles.make_unit("remote",1,Vector2i(9,7),target_role)
            var baseline:Dictionary=Session.start([a,b,remote],water(),0,true)
            board.state=baseline.duplicate(true)
            board.selected_id=""
            signals.clear()
            audio.stop_all()
            requests.clear()
            started.clear()
            await process_frame
            check(view.open_from_board(board),"open "+label)
            check(not scene(view).has_node("Unidad3D_remote"),"hidden contact "+label)
            var expected:Dictionary=Session.attack(baseline,"a","b")
            check(expected.get("valid",false),"independent rules "+label)
            if not expected.get("valid",false):
                view.close_view()
                continue
            check(view.tap_battle_cell(Vector2i(2,2)) and view.tap_battle_cell(Vector2i(3,2)),"quote "+label)
            check(board.state==baseline and signals.is_empty(),"preview does not commit "+label)
            view.call("_cancel_3d_order")
            check(board.state==baseline and signals.is_empty(),"cancel does not commit "+label)
            check(view.tap_battle_cell(Vector2i(3,2)) and view.tap_battle_cell(Vector2i(3,2)),"confirm "+label)
            check(board.state==expected["state"] and signals.size()==1,"one authoritative order "+label)
            var ad:Node=driver(view,code_for(attacker_role))
            var bd:Node=driver(view,code_for(target_role))
            check(ad!=null and bd!=null,"both real controllers "+label)
            if ad==null or bd==null:
                view.close_view()
                continue
            verify_ownership(view,label)
            verify_audio_leases(view,label)
            var a_hp:int=hp(board.state,"a")
            var b_hp:int=hp(board.state,"b")
            var counter:bool=int(expected.get("counter_damage",0))>0
            counter_seen=counter_seen or (counter and a_hp>0 and b_hp>0)
            check(a_hp>=0 and b_hp>=0 and (not lethal or b_hp==0),"rules outcome "+label)
            check(count(ad,"attack")==int(a_hp>0) and count(ad,"impact")==int(a_hp>0 and counter) and count(ad,"sink")==int(a_hp==0),"attacker effects "+label)
            check(count(bd,"attack")==int(b_hp>0 and counter) and count(bd,"impact")==int(b_hp>0 and int(expected.get("damage",0))>0) and count(bd,"sink")==int(b_hp==0),"defender effects "+label)
            board.call("_flush_sfx_receipts")
            var primary_cue:String="torpedo" if attacker_role=="submarine" else "missile"
            if a_hp>0:
                check(not requests.has(primary_cue),"no duplicate generic primary before native marker "+label)
            for d in [ad,bd]:
                d.advance(0.30)
            if a_hp>0:
                check(requests.count(primary_cue)==1 and started.count(primary_cue)==1,"one actual native primary at marker "+label)
            verify_ownership(view,label+" phase")
            if a_hp>0:
                var attacker:Node3D=scene(view).get_node_or_null("Unidad3D_a") as Node3D
                check(attacker!=null and attacker.get_meta(A06.FLAG if attacker_role=="submarine" else A02.FLAG,"")=="attack","confirmed visual attack "+label)
            await capture(view,board,label)
            if b_hp==0:
                var name:String="EfectoHundimiento"+code_for(target_role)+"_b"
                var wreck:Node3D=scene(view).get_node_or_null(name) as Node3D
                check(wreck!=null and not scene(view).has_node("Unidad3D_b"),"exact defeated model "+label)
                if wreck!=null:
                    var wreck_id:int=wreck.get_instance_id()
                    view.call("_refresh_from_board")
                    bd=driver(view,code_for(target_role))
                    var carried:Node3D=scene(view).get_node_or_null(name) as Node3D
                    check(carried!=null and carried.get_instance_id()==wreck_id,"same wreck across refresh "+label)
                    if bd!=null:
                        bd.advance(5.0)
                        bd.advance(5.0)
                    check(not scene(view).has_node(name),"wreck expires "+label)
            check(board.state==expected["state"] and signals.size()==1,"visual-only playback "+label)
            cases.append({"case":label,"attacker_hp":a_hp,"defender_hp":b_hp,"counter":counter,"commits":signals.size()})
            view.close_view()
            check(board.get("_sfx_3d_owner")==null and board.get("_sfx_3d_receipts").is_empty(),"audio view scope retired "+label)
            check(audio.get("_pending").is_empty(),"pending combat audio retired "+label)
            for voice in audio.get("_voices"):
                check(not voice.playing and voice.stream==null,"closed view retires voice and stream "+label)
            check(not board.is_connected("tactical_action_committed",view._record_m02_ai_action) and not board.is_connected("tactical_action_committed",view._record_m06_ai_action),"both listeners released "+label)
    check(counter_seen,"at least one living cross-role counterattack")
    check(cases.size()==4,"all four exchanges exercised")
    check(lease_checks>=8,"actual native leases across mixed exchanges")
    print("Mixed live native audio leases checked: ",lease_checks)
    var report:=FileAccess.open(folder+"/receipt.json",FileAccess.WRITE)
    if report!=null:
        report.store_string(JSON.stringify({"source_commit":OS.get_environment("GITHUB_SHA"),"cases":cases,"failures":failures,"release_approved":false},"  "))
        report.close()
    else:
        check(false,"receipt file")
    board.disconnect("tactical_action_committed",listener)
    audio.stop_all()
    audio.cue_requested.disconnect(_requested)
    audio.cue_started.disconnect(_started)
    await create_timer(0.35,true,false,true).timeout
    view.queue_free()
    board.queue_free()
    await process_frame
    await process_frame
    check(not is_instance_valid(view) and not is_instance_valid(board) and not is_instance_valid(audio),"actual audio and scene owners freed")
    if failures==0:
        print("PASS MIXED NAVAL AUDIO: actual confirmed orders, native leases, one primary cue and read-only state")
    quit(0 if failures==0 else 1)
