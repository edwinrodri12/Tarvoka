extends SceneTree
# Actual Board + 3D view for committed actions, then focused receipt-boundary cases.
const Art=preload("res://scripts/ui/A04CombatDroneV1.gd")
const Actions=preload("res://scripts/ui/A04BattleActionsV1.gd")
const Board=preload("res://scripts/ui/TouchBoard.gd")
const View=preload("res://scripts/ui/Battle3DMapView.gd")
const Session=preload("res://scripts/core/BattleSession.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Rules=preload("res://scripts/core/Rules.gd")
const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
var board:Board
var owner:Control
var audio:Node
var cues:Array[String]=[]
var checks:int=0
var failures:int=0
var cell:=Vector2i(1,0)
var origin:=Vector2i(0,0)
var cells:Dictionary

func _initialize()->void:
    call_deferred("_run")

func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:
        failures+=1
        push_error("A04 tactical SFX: "+label)

func plain()->Array:
    var rows:Array=[]
    for y in range(Rules.HEIGHT):
        var row:Array=[]
        for x in range(Rules.WIDTH):
            row.append("plain")
        rows.append(row)
    return rows

func driver(view:Control)->Actions:
    var scene:Node3D=view.get("_scene")
    var ctrl:=scene.get_node_or_null(Actions.DRIVER) as Actions if is_instance_valid(scene) else null
    if ctrl!=null:
        ctrl.set_process(false)
    return ctrl

func active(cue:String)->int:
    var n:int=0
    for v in audio.get("_voices"):
        if v.playing and v.get_meta("cue","")==cue:
            n+=1
    return n

func reset()->void:
    audio.stop_all()
    cues.clear()

func make_scene()->Node3D:
    var scene:=Node3D.new()
    scene.set_meta("visual_only",true)
    scene.set_meta("viewer",0)
    scene.set_meta("public_cells",cells)
    root.add_child(scene)
    return scene

func controller(scene:Node3D)->Actions:
    var ctrl:=Actions.new()
    scene.add_child(ctrl)
    ctrl.set_process(false)
    return ctrl

func actor(scene:Node3D,id:String,stage:int)->Node3D:
    var m:=Art.build(0,8)
    m.name="Unidad3D_"+id
    m.position=Vector3(2.4,0,0)
    m.set_meta("cell",cell)
    m.set_meta("faction",0)
    m.set_meta("a04_rest_position",m.position)
    Art.pose(m,"idle",0.0,stage)
    scene.add_child(m)
    return m

func receipt(id:String,fatal:bool=false)->void:
    board._route_sfx_receipt({"kind":"attack","id":"","role":"","target_id":id,"effect":{"origin":Vector2i(-1,-1),"target":cell,"attacker_role":"","defender_role":"ucav","damage":1,"destroyed":fatal}})

func _run()->void:
    if DisplayServer.get_name()=="headless":
        push_error("A04 tactical SFX requires display")
        quit(1)
        return
    Mixer.ensure()
    check(Mixer.set_level("effects",100),"isolated effects")
    board=Board.new()
    root.add_child(board)
    board.set_process(false)
    board.ai_enabled=false
    board.autosave_enabled=false
    board.require_order_confirmation=true
    audio=board.get("_sfx") as Node
    if not is_instance_valid(audio):
        check(false,"actual Board audio")
        quit(1)
        return
    audio.set_process(false)
    audio.prewarm_enabled=false
    audio.cue_requested.connect(func(cue:String):cues.append(cue))
    var view:=View.new()
    root.add_child(view)
    var baseline:=Session.start([Roles.make_unit("a",0,Vector2i(2,2),"ucav"),Roles.make_unit("target",1,Vector2i(4,2),"tank"),Roles.make_unit("remote",1,Vector2i(Rules.WIDTH-1,Rules.HEIGHT-1),"line")],plain(),0,true)
    board.state=baseline.duplicate(true)
    board.selected_id=""
    await process_frame
    check(view.open_from_board(board),"actual live battle")
    check(view.tap_battle_cell(Vector2i(2,2)) and view.tap_battle_cell(Vector2i(3,2)),"real move preview")
    view.call("_cancel_3d_order")
    check(cues.is_empty() and board.state==baseline,"preview and cancel silent")
    var expected:Dictionary=Session.move(baseline,"a",Vector2i(3,2))
    check(view.tap_battle_cell(Vector2i(2,2)) and view.tap_battle_cell(Vector2i(3,2)) and view.tap_battle_cell(Vector2i(3,2)),"real confirmed move")
    var ctrl:=driver(view)
    if ctrl==null:
        check(false,"actual native driver")
        quit(1)
        return
    check(board.state==expected["state"] and ctrl._effects.size()==1 and ctrl._effects[0].has("sfx"),"accepted native movement lease, no state mutation")
    board._flush_sfx_receipts()
    check(cues.is_empty(),"generic movement suppressed before visible motion")
    ctrl.advance(.2)
    check(cues==["jet_light"] and active("jet_light")==1,"one native engine")
    ctrl.advance(1.0)
    check(active("jet_light")==0,"movement completion")
    reset()
    expected=Session.attack(board.state,"a","target")
    check(view.tap_battle_cell(Vector2i(4,2)) and view.tap_battle_cell(Vector2i(4,2)),"real confirmed attack")
    ctrl=driver(view)
    if ctrl==null:
        check(false,"actual attack driver")
        quit(1)
        return
    check(board.state==expected["state"] and ctrl._effects.any(func(e:Dictionary)->bool:return e.get("kind")=="attack" and e.has("sfx")),"real committed native missile")
    board._flush_sfx_receipts()
    check(cues.count("missile")==0,"generic launch suppressed")
    ctrl.advance(.05)
    check(cues.count("missile")==0,"early flash before marker is silent")
    ctrl.advance(2.0)
    check(cues.count("missile")==1,"long frame preserves missile at native flash")
    ctrl.advance(1.0)
    audio._process(1.0)
    check(cues.count("missile")==1 and board.state==expected["state"],"no duplicate launch, rules unchanged")
    view.close_view()
    reset()
    # Reciprocal fixture reused from the original authoritative A04 suite.
    baseline=Session.start([Roles.make_unit("counter_a04",1,Vector2i(3,2),"ucav"),Roles.make_unit("counter_aa",0,Vector2i(4,2),"mobile_aa")],plain(),0)
    expected=Session.attack(baseline,"counter_aa","counter_a04")
    check(expected.get("valid",false) and int(expected.get("damage",0))>0 and int(expected.get("counter_damage",0))>0,"independent reciprocal exchange")
    board.state=baseline.duplicate(true)
    board.selected_id=""
    check(view.open_from_board(board),"reciprocal live view")
    check(view.tap_battle_cell(Vector2i(4,2)) and view.tap_battle_cell(Vector2i(3,2)) and view.tap_battle_cell(Vector2i(3,2)),"real reciprocal confirmation")
    ctrl=driver(view)
    if ctrl==null:
        check(false,"counter native driver")
        quit(1)
        return
    check(board.state==expected["state"] and ctrl._effects.size()==2,"two authoritative visual actions")
    check(ctrl._effects.any(func(e:Dictionary)->bool:return e.get("kind")=="attack" and e.has("sfx")),"native counter owns independent lease")
    check(board.claim_native_counter_sfx(view,"counter_a04","ucav")==null,"counter cannot be claimed twice")
    board._flush_sfx_receipts()
    check(cues.count("missile")==0,"generic counter suppressed")
    ctrl.advance(.2)
    check(cues.count("missile")==0,"impact precedes counter")
    ctrl.advance(2.0)
    check(cues.count("missile")==0,"queued counter does not overlap impact")
    ctrl.advance(.2)
    check(cues.count("missile")==1,"one counter missile at its own flash")
    ctrl.advance(2.0)
    audio._process(2.0)
    check(cues.count("missile")==1 and board.state==expected["state"],"no duplicate counter or changed combat")
    view.close_view()
    reset()
    owner=Control.new()
    root.add_child(owner)
    board.set_sfx_3d_owner(owner)
    cells={origin:{"kind":"plain","seen":true,"visible":true},cell:{"kind":"plain","seen":true,"visible":true}}
    var scene:=make_scene()
    ctrl=controller(scene)
    var m:=actor(scene,"hit",3)
    receipt("hit")
    check(ctrl.play({"id":"hit","kind":"impact","cell":cell,"faction":0,"viewer":0}),"accepted public damage")
    check(board.claim_native_hit(owner,"hit","submarine").is_empty(),"wrong role denied")
    var claim:Dictionary=board.claim_native_hit(owner,"hit","ucav")
    check(claim.get("cue")=="impact_airframe" and claim.get("audio")==audio,"hidden origin only public material cue")
    if not claim.is_empty():
        ctrl.bind_confirmed_hit_sfx("hit",claim["audio"],owner,claim["cue"])
    check(board.claim_native_hit(owner,"hit","ucav").is_empty(),"duplicate impact denied")
    board._flush_sfx_receipts()
    ctrl.advance(.02)
    check(cues.is_empty(),"early impact marker silent")
    ctrl.advance(2.0)
    check(cues==["impact_airframe","fire_loop"] and active("fire_loop")==1,"actual hit and visible flame")
    cells[cell]["visible"]=false
    ctrl.advance(.1)
    check(active("fire_loop")==0,"fog retires owned fire")
    cells[cell]["visible"]=true
    ctrl.advance(1.0)
    check(cues.size()==2,"fog reveal never replays")
    reset()
    var wreck:=actor(scene,"wreck",3)
    scene.remove_child(wreck)
    receipt("wreck",true)
    check(ctrl.play_wreck({"actor":wreck,"id":"wreck","cell":cell,"faction":0,"viewer":0}),"public defeated actor accepted")
    var grant:Node=board.claim_native_wreck(owner,"wreck","ucav")
    check(grant==audio and board.claim_native_wreck(owner,"wreck","ucav")==null,"one exact wreck grant")
    ctrl.bind_confirmed_wreck_sfx(wreck,grant,owner)
    board._flush_sfx_receipts()
    ctrl.advance(.08)
    check(cues.count("airframe_crash")==0,"early descent before crash marker")
    ctrl.advance(2.0)
    check(cues.count("airframe_crash")==1 and cues.count("fire_loop")==1,"one native falling wreck with fire")
    var dead:Dictionary={"terrain":[["plain"]],"units":[{"id":"wreck","role":"ucav","hp":0,"pos":cell,"faction":0}]}
    var carried:Array[Dictionary]=ctrl.take_wrecks(dead,dead)
    var next_scene:=make_scene()
    var next_ctrl:=controller(next_scene)
    check(carried.size()==1,"exact wreck lease carried")
    if carried.size()==1:
        check(next_ctrl.resume_wreck(carried[0]),"same wreck resumes")
    next_ctrl.advance(2.0)
    audio._process(1.0)
    check(cues.count("airframe_crash")==1 and cues.count("impact_airframe")==1 and active("fire_loop")==0,"one crash, public impact retained, fire retired")
    board.release_sfx_3d_owner(owner)
    reset()
    scene.queue_free()
    next_scene.queue_free()
    owner.queue_free()
    view.queue_free()
    board.queue_free()
    await process_frame
    await process_frame
    await create_timer(.35,true,false,true).timeout
    check(Mixer.managed_voice_count()==0,"teardown")
    print("A04 tactical SFX: checks=%d failures=%d"%[checks,failures])
    quit(1 if failures else 0)
