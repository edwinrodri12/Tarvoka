extends SceneTree
# No synthetic battle commits: confirm through real Board + 3D view.
const Board=preload("res://scripts/ui/TouchBoard.gd")
const View=preload("res://scripts/ui/Battle3DMapView.gd")
const Session=preload("res://scripts/core/BattleSession.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Receipts=preload("res://scripts/ui/M08BattleReceiptsV1.gd")
const Motion=preload("res://scripts/ui/M08BattleMotionV1.gd")
const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
var failures:int=0
var checks:int=0
var started:Array[String]=[]
var requested:Array[String]=[]

func _initialize()->void:
    call_deferred("_run")

func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:
        failures+=1
        push_error("M08 tactical SFX: "+label)

func water()->Array:
    var rows:Array=[]
    for y in range(8):
        var row:Array=[]
        for x in range(10):
            row.append("plain" if y==0 else "water")
        rows.append(row)
    return rows

func motors(board:Board)->int:
    var count:int=0
    for voice in board._sfx._voices:
        if voice.playing and voice.get_meta("cue","")=="boat_light":
            count+=1
    return count

func _run()->void:
    if DisplayServer.get_name()=="headless":
        push_error("M08 tactical SFX needs real display")
        quit(1)
        return
    Mixer.ensure()
    check(Mixer.set_level("effects",100),"isolated audio profile")
    var board:=Board.new()
    root.add_child(board)
    board.set_process(false)
    board._sfx.prewarm_enabled=false
    board.ai_enabled=false
    board.autosave_enabled=false
    board.require_order_confirmation=true
    var view:=View.new()
    root.add_child(view)
    var baseline:Dictionary=Session.start([Roles.make_unit("a",0,Vector2i(2,2),"usv"),Roles.make_unit("b",1,Vector2i(4,2),"corvette"),Roles.make_unit("reserve",0,Vector2i(1,5),"patrol"),Roles.make_unit("remote",1,Vector2i(9,7),"usv")],water(),0,true)
    var expected:Dictionary=Session.move(baseline,"a",Vector2i(3,2))
    check(expected.get("valid",false),"independent engine move")
    board.state=baseline.duplicate(true)
    board.selected_id=""
    await process_frame
    check(view.open_from_board(board),"open live view")
    board._sfx.cue_started.connect(func(cue:String):started.append(cue))
    board._sfx.cue_requested.connect(func(cue:String):requested.append(cue))
    check(view.tap_battle_cell(Vector2i(2,2)) and view.tap_battle_cell(Vector2i(3,2)),"preview")
    check(requested.count("boat_light")==0 and board.state==baseline,"preview silent")
    view.call("_cancel_3d_order")
    check(requested.count("boat_light")==0 and board.state==baseline,"cancel silent")
    check(view.tap_battle_cell(Vector2i(3,2)) and view.tap_battle_cell(Vector2i(3,2)),"actual confirmed move")
    var scene:Node3D=view.get("_scene") as Node3D
    var driver:Motion=scene.get_node_or_null(Receipts.DRIVER) as Motion if scene!=null else null
    if driver==null:
        check(false,"actual M08 controller")
        quit(1)
        return
    driver.set_process(false)
    check(board.state==expected["state"] and driver._active.has("a") and driver._active["a"].has("sfx"),"one exact committed move owns lease")
    check(requested.count("boat_light")==0 and motors(board)==0,"no generic/early motor")
    check(board.claim_native_sfx(view,"a","move","usv")==null,"duplicate claim rejected")
    check(board.claim_native_sfx(view,"remote","move","usv")==null and board.claim_native_sfx(view,"a","attack","usv")==null,"hidden and unsupported attack claims rejected")
    driver._process(.2)
    check(started.count("boat_light")==1 and motors(board)==1,"first actual wake frame starts motor")
    await process_frame
    check(started.count("boat_light")==1 and requested.count("boat_light")==1,"deferred generic fallback suppressed")
    driver._process(1.0)
    check(not driver._active.has("a") and motors(board)==0,"completion retires exact motor")
    check(board.state==expected["state"],"audio never mutates authoritative state")
    view.close_view()
    board.state=baseline.duplicate(true)
    board.selected_id=""
    check(view.open_from_board(board),"fresh live view")
    check(view.tap_battle_cell(Vector2i(2,2)) and view.tap_battle_cell(Vector2i(3,2)) and view.tap_battle_cell(Vector2i(3,2)),"second confirmed move")
    scene=view.get("_scene") as Node3D
    driver=scene.get_node_or_null(Receipts.DRIVER) as Motion if scene!=null else null
    if driver==null:
        check(false,"second actual controller")
        quit(1)
        return
    driver.set_process(false)
    driver._process(.2)
    check(started.count("boat_light")==2 and motors(board)==1,"fresh accepted move")
    view.close_view()
    check(motors(board)==0,"close invalidates active motor immediately")
    await process_frame
    check(requested.count("boat_light")==2,"close prevents stale deferred fallback")
    view.queue_free()
    board.queue_free()
    await process_frame
    await process_frame
    await create_timer(.35,true,false,true).timeout
    check(Mixer.managed_voice_count()==0,"scene exit retires audio reservations")
    print("M08 tactical SFX: checks=%d failures=%d"%[checks,failures])
    quit(1 if failures else 0)
