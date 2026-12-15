extends SceneTree
# Actual Board/View confirmation plus native hit/wreck fixtures. The direct
# fixtures test audio ownership, not a second source of combat authority.
const Board=preload("res://scripts/ui/TouchBoard.gd")
const View=preload("res://scripts/ui/Battle3DMapView.gd")
const Session=preload("res://scripts/core/BattleSession.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const A06=preload("res://scripts/ui/A06TransportHelicopterV1.gd")
const M04=preload("res://scripts/ui/M04FrigateV1.gd")
const A06Motion=preload("res://scripts/ui/A06BattleMotion.gd")
const M04Motion=preload("res://scripts/ui/M04BattleMotionV1.gd")
const A06Receipts=preload("res://scripts/ui/A06BattleReceipts.gd")
const M04Receipts=preload("res://scripts/ui/M04BattleReceiptsV1.gd")
const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
var checks:int=0
var failures:int=0
var cues:Array[String]=[]
var board:Board
var audio:Node
var owner:Control
var cells:Dictionary
const CELL:=Vector2i(1,0)
const ORIGIN:=Vector2i(0,0)

func _initialize()->void:
    _run.call_deferred()

func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:
        failures+=1
        push_error("A06/M04 tactical audio: "+label)

func terrain(naval:bool)->Array:
    var rows:Array=[]
    for y in range(8):
        var row:Array=[]
        for x in range(10):
            row.append("water" if naval and y>0 else "plain")
        rows.append(row)
    return rows

func voices(cue:String)->int:
    var count:int=0
    for voice in audio.get("_voices"):
        if voice.playing and voice.get_meta("cue","")==cue:count+=1
    return count

func reset_audio()->void:
    audio.stop_all()
    cues.clear()

func tick(driver:Node,naval:bool,delta:float)->void:
    if naval:driver.call("_process",delta)
    else:driver.call("advance",delta)
    driver.set_process(false)

func move_case(naval:bool)->void:
    var role:String="frigate" if naval else "transport_heli"
    var cue:String="ship_heavy" if naval else "rotor_heavy"
    var driver_name:String=M04Receipts.DRIVER if naval else A06Receipts.DRIVER
    var view:=View.new()
    root.add_child(view)
    reset_audio()
    var baseline:Dictionary=Session.start([Roles.make_unit("a",0,Vector2i(2,2),role),Roles.make_unit("reserve",0,Vector2i(1,5),"patrol" if naval else "line"),Roles.make_unit("remote",1,Vector2i(9,7),"frigate" if naval else "line")],terrain(naval),0,true)
    var expected:Dictionary=Session.move(baseline,"a",Vector2i(3,2))
    board.state=baseline.duplicate(true)
    board.selected_id=""
    check(expected.get("valid",false) and view.open_from_board(board),"real board "+role)
    check(view.tap_battle_cell(Vector2i(2,2)) and view.tap_battle_cell(Vector2i(3,2)),"preview "+role)
    check(cues.count(cue)==0 and board.state==baseline,"preview silent "+role)
    view.call("_cancel_3d_order")
    check(cues.count(cue)==0 and board.state==baseline,"cancel silent "+role)
    check(view.tap_battle_cell(Vector2i(2,2)) and view.tap_battle_cell(Vector2i(3,2)) and view.tap_battle_cell(Vector2i(3,2)),"actual confirmation "+role)
    var scene:=view.get("_scene") as Node3D
    var driver:Node=scene.get_node_or_null(driver_name) if scene!=null else null
    if driver==null:
        check(false,"actual native driver "+role)
        view.close_view()
        view.queue_free()
        return
    driver.set_process(false)
    check(board.state==expected.get("state",{}),"authority unchanged "+role)
    check(cues.count(cue)==0 and voices(cue)==0,"no early motor "+role)
    check(board.claim_native_sfx(view,"a","move",role)==null,"duplicate grant rejected "+role)
    check(board.claim_native_sfx(view,"a","attack",role)==null and board.claim_native_sfx(view,"remote","move",role)==null,"wrong grant rejected "+role)
    board._flush_sfx_receipts()
    tick(driver,naval,.2)
    check(cues.count(cue)==1 and voices(cue)==1,"one native motor "+role)
    tick(driver,naval,1.0)
    check(cues.count(cue)==1 and voices(cue)==0 and board.state==expected.get("state",{}),"completion and authority "+role)
    view.close_view()
    view.queue_free()
    await process_frame
    await process_frame

func make_scene(naval:bool)->Node3D:
    var scene:=Node3D.new()
    scene.set_meta("visual_only",true)
    scene.set_meta("viewer",0)
    scene.set_meta("public_cells",cells)
    root.add_child(scene)
    return scene

func make_driver(scene:Node3D,naval:bool)->Node:
    var driver:Node=M04Motion.new() if naval else A06Motion.new()
    driver.set("cell_span",1.0)
    scene.add_child(driver)
    driver.set_process(false)
    return driver

func make_actor(scene:Node3D,naval:bool,id:String)->Node3D:
    var actor:Node3D=M04.build(0,8) if naval else A06.build(0,8)
    actor.name="Unidad3D_"+id
    actor.position=Vector3(1,0,0)
    actor.set_meta("cell",CELL)
    actor.set_meta("faction",0)
    actor.set_meta("visual_layer","naval" if naval else "air")
    actor.set_meta("tarvoka_m04_game_role" if naval else "tarvoka_a06_game_role","frigate" if naval else "transport_heli")
    if naval:M04.set_damage(actor,3)
    else:A06.pose(actor,"idle",0.0,3)
    scene.add_child(actor)
    return actor

func receipt(role:String,id:String,fatal:bool=false)->void:
    board._route_sfx_receipt({"kind":"attack","id":"","role":"","target_id":id,"effect":{"origin":Vector2i(-1,-1),"target":CELL,"attacker_role":"","defender_role":role,"damage":1,"destroyed":fatal}})

func impact_case(naval:bool)->void:
    var role:String="frigate" if naval else "transport_heli"
    var hit_cue:String="impact_metal" if naval else "impact_airframe"
    var wreck_cue:String="sinking_hull" if naval else "airframe_crash"
    var kind:String="water" if naval else "plain"
    cells={ORIGIN:{"kind":kind,"seen":true,"visible":true},CELL:{"kind":kind,"seen":true,"visible":true}}
    var scene:=make_scene(naval)
    var driver:=make_driver(scene,naval)
    var target:=make_actor(scene,naval,"hit")
    reset_audio()
    board.set_sfx_3d_owner(owner)
    if not naval:
        # Real public A06 motion, with target still visible but origin hidden.
        check(bool(driver.call("play_move","hit",ORIGIN,Vector3.ZERO,false)),"A06 confirmed origin fixture")
        board._route_sfx_receipt({"kind":"move","id":"hit","role":role,"weather":"clear","effect":{}})
        var motor:Node=board.claim_native_sfx(owner,"hit","move",role)
        check(motor==audio,"one rotor grant")
        if motor!=null:driver.call("bind_confirmed_move_sfx","hit",motor,owner)
        board._flush_sfx_receipts()
        tick(driver,false,.2)
        check(voices("rotor_heavy")==1,"rotor audible on public trajectory")
        cells[ORIGIN]["visible"]=false
        tick(driver,false,.1)
        check(voices("rotor_heavy")==0 and not driver.call("active"),"origin fog retires movement and sound")
        cells[ORIGIN]["visible"]=true
        tick(driver,false,.1)
        check(cues.count("rotor_heavy")==1 and voices("rotor_heavy")==0,"visibility return never replays rotor")
        reset_audio()
    receipt(role,"hit")
    var accepted:bool=bool(driver.call("play_hit","hit",false if naval else "bullet"))
    check(accepted,"public target accepts hit "+role)
    check(board.claim_native_hit(owner,"wrong",role).is_empty(),"wrong target rejected "+role)
    var grant:Dictionary=board.claim_native_hit(owner,"hit",role)
    check(grant.get("audio")==audio and grant.get("cue")==hit_cue,"hidden origin reveals only impact material "+role)
    if not grant.is_empty():
        driver.call("bind_confirmed_hit_sfx","hit",grant["audio"],owner,grant["cue"])
    check(board.claim_native_hit(owner,"hit",role).is_empty(),"duplicate hit rejected "+role)
    board._flush_sfx_receipts()
    tick(driver,naval,.2)
    check(cues.count(hit_cue)==1,"one visible hit "+role)
    cells[CELL]["visible"]=false
    tick(driver,naval,.1)
    cells[CELL]["visible"]=true
    tick(driver,naval,1.0)
    check(cues.count(hit_cue)==1,"no replay on visibility return "+role)
    reset_audio()
    receipt(role,"hit")
    check(bool(driver.call("play_hit","hit",false if naval else "bullet")),"fresh hit "+role)
    grant=board.claim_native_hit(owner,"hit",role)
    if not grant.is_empty():
        driver.call("bind_confirmed_hit_sfx","hit",grant["audio"],owner,grant["cue"])
    board._flush_sfx_receipts()
    Mixer.set_level("effects",0)
    Mixer.set_level("effects",100)
    tick(driver,naval,.2)
    tick(driver,naval,1.0)
    check(cues.is_empty(),"mute invalidates old hit "+role)
    reset_audio()
    var wreck:=make_actor(scene,naval,"wreck")
    receipt(role,"wreck",true)
    var defeated:Dictionary={"units":[{"id":"wreck","role":role,"hp":0,"pos":CELL,"faction":0}]}
    var entry:Dictionary=driver.call("take_retired","wreck") if naval else driver.call("take_defeated","wreck",defeated)
    var adopted:bool=not entry.is_empty() and bool(driver.call("adopt_retired" if naval else "adopt_wreck",entry))
    check(adopted,"actual public wreck adoption "+role)
    var player:Node=board.claim_native_wreck(owner,"wreck",role)
    check(player==audio,"one public wreck grant "+role)
    if adopted and player!=null:
        driver.call("bind_confirmed_wreck_sfx",wreck,player,owner)
    check(board.claim_native_wreck(owner,"wreck",role)==null,"duplicate wreck rejected "+role)
    board._flush_sfx_receipts()
    tick(driver,naval,.1)
    check(cues.count("fire_loop")==1 and voices("fire_loop")==1,"visible wreck fire "+role)
    var carried:Array=driver.call("take_retired_for_refresh" if naval else "take_wrecks_for_refresh")
    var next_scene:=make_scene(naval)
    var next_driver:=make_driver(next_scene,naval)
    check(carried.size()==1,"same wreck carried "+role)
    if carried.size()==1:
        check(bool(next_driver.call("adopt_retired" if naval else "adopt_wreck",carried[0])),"adopt same wreck and lease "+role)
        check(not bool(next_driver.call("adopt_retired" if naval else "adopt_wreck",carried[0])),"duplicate adoption refused "+role)
    tick(next_driver,naval,3.0)
    tick(next_driver,naval,3.0)
    check(cues.count(wreck_cue)==1 and cues.count("fire_loop")==1 and voices("fire_loop")==0,"one destruction and completed loop "+role)
    audio.call("_process",1.0)
    check(cues.count(hit_cue)==1,"ordinary impact retained on destruction "+role)
    board.release_sfx_3d_owner(owner)
    reset_audio()
    next_scene.queue_free()
    scene.queue_free()
    await process_frame
    await process_frame

func _run()->void:
    if DisplayServer.get_name()=="headless":
        push_error("A06/M04 tactical audio requires display")
        quit(1)
        return
    root.size=Vector2i(1280,720)
    Mixer.ensure()
    check(Mixer.set_level("effects",100),"isolated effects")
    board=Board.new()
    root.add_child(board)
    board.set_process(false)
    board.ai_enabled=false
    board.autosave_enabled=false
    board.require_order_confirmation=true
    audio=board.get("_sfx") as Node
    audio.prewarm_enabled=false
    audio.set_process(false)
    audio.cue_requested.connect(func(cue:String):cues.append(cue))
    owner=Control.new()
    root.add_child(owner)
    for naval in [false,true]:
        await move_case(naval)
        await impact_case(naval)
    board.release_sfx_3d_owner(owner)
    reset_audio()
    owner.queue_free()
    board.queue_free()
    await process_frame
    await process_frame
    await create_timer(.35,true,false,true).timeout
    check(Mixer.managed_voice_count()==0,"all reservations retired")
    print("A06/M04 tactical audio: checks=%d failures=%d"%[checks,failures])
    quit(1 if failures else 0)
