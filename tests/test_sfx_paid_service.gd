extends SceneTree
const Board=preload("res://scripts/ui/TouchBoard.gd")
const Session=preload("res://scripts/core/BattleSession.gd")
const Services=preload("res://scripts/core/CampServices.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Logistics=preload("res://scripts/core/Logistics.gd")
const Mixer=preload("res://scripts/audio/SfxMixerV1.gd")
const POLICY={"medical_hp":2,"medical_cost":40}
var checks:=0
var failures:=0
var cues:Array[String]=[]

func _initialize()->void:
    call_deferred("_run")

func check(ok:bool,label:String)->void:
    checks+=1
    if not ok:
        failures+=1
        push_error("SFX PAID SERVICE: "+label)

func fixture(large:bool=false)->Dictionary:
    var terrain:Array=[]
    for y in range(8):
        var row:Array=[]
        row.resize(10)
        row.fill("plain")
        terrain.append(row)
    var units:Array=[
        Roles.make_unit("supply",0,Vector2i(3,2),"tank"),
        Roles.make_unit("supply2",0,Vector2i(4,2),"tank"),
        Roles.make_unit("wounded",0,Vector2i(6,2),"line"),
        Roles.make_unit("foe",1,Vector2i(8,6),"tank")]
    if large:
        for y in range(8):
            for x in range(10):
                var pos:=Vector2i(x,y)
                if pos in [Vector2i(3,2),Vector2i(4,2),Vector2i(6,2),Vector2i(8,6)]:
                    continue
                if units.size()<49:
                    units.append(Roles.make_unit("extra_%d"%units.size(),0,pos,"line"))
    var state:Dictionary=Session.start(units,terrain,0,false,false,true,true)
    for site in state["economy"]["sites"]:
        site["owner"]=0
    var rules:Dictionary={"construction":{"defensivo":{"cost":80,"hp":7},"reconocimiento":{"cost":70,"hp":5,"vision":2},"suministros":{"cost":90,"hp":6},"medico":{"cost":60,"hp":5}},"medical":POLICY}
    state=Session.configure_camps(state,rules)["state"]
    state["camps"]=[
        {"kind":"suministros","owner":0,"pos":Vector2i(3,2),"hp":6,"max_hp":6,"vision":0},
        {"kind":"suministros","owner":0,"pos":Vector2i(4,2),"hp":6,"max_hp":6,"vision":0},
        {"kind":"medico","owner":0,"pos":Vector2i(6,2),"hp":5,"max_hp":5,"vision":0}]
    state["units"][0]["ammo"]-=2
    state["units"][1]["ammo"]-=1
    state["units"][2]["hp"]-=2
    state["economy"]["credits"][0]=200
    return state

func _run()->void:
    for large in [false,true]:
        var initial:Dictionary=fixture(large)
        var copy:Dictionary=initial.duplicate(true)
        var receipt:Dictionary={"stale":true}
        var actual:Dictionary=Services.apply_end_turn(initial,POLICY,receipt)
        check(actual==Services.apply_end_turn(initial,POLICY),"same state and cost with/without receipt "+str(large))
        check(initial==copy,"input immutable "+str(large))
        check(receipt=={"side":0,"supplied":true,"treated":true},"aggregate only, no private unit or price "+str(large))
        check(actual["units"][0]["ammo"]==Logistics.ammo_capacity("tank") and actual["units"][1]["ammo"]==Logistics.ammo_capacity("tank") and actual["units"][2]["hp"]==10,"actual supply and healing "+str(large))
        var result:Dictionary=Session.end_turn(initial,{},receipt)
        check(result.get("valid",false) and result==Session.end_turn(initial),"exact authoritative turn result "+str(large))
        check(receipt=={"side":0,"supplied":true,"treated":true},"session carries exact accepted receipts "+str(large))
        check(not Session.end_turn(initial,{"medical_hp":1,"medical_cost":1},receipt).get("valid",false) and receipt.is_empty(),"rejected turn clears stale receipt "+str(large))
        initial["economy"]["credits"][0]=0
        actual=Services.apply_end_turn(initial,POLICY,receipt)
        check(receipt.is_empty() and actual==initial,"unpaid service silent "+str(large))
        initial["economy"]["credits"][0]=24
        actual=Services.apply_end_turn(initial,POLICY,receipt)
        check(receipt=={"side":0,"supplied":true} and actual["units"][2]["hp"]==8,"partial credit budget produces only supply "+str(large))
    var board:=Board.new()
    root.add_child(board)
    board.set_process(false)
    board.autosave_enabled=false
    var audio:Node=board.get("_sfx") as Node
    audio.set_process(false)
    audio.prewarm_enabled=false
    check(Mixer.set_level("effects",100),"isolated effects enabled")
    audio.cue_requested.connect(func(cue:String): cues.append(cue))
    board.ai_enabled=true
    board.ai_detailed=true
    board.state=fixture()
    board.finish_turn()
    check(cues==["supply","medical"],"actual human board paid service, exactly one of each")
    board._reset_ai_presentation()
    audio.stop_all()
    cues.clear()
    board.ai_enabled=false
    board.state=fixture()
    board.finish_turn()
    check(cues.is_empty(),"hotseat next viewer receives no old private services")
    audio.stop_all()
    cues.clear()
    board.ai_enabled=true
    board.state=fixture()
    board.tactical_phase_completed.connect(func(_side:int): audio.stop_all(),CONNECT_ONE_SHOT)
    board.finish_turn()
    check(cues.is_empty(),"phase callback invalidates stale service scope")
    board._reset_ai_presentation()
    audio.stop_all()
    cues.clear()
    var receipt:Dictionary={"side":1,"supplied":true,"treated":true}
    audio.play_public_services(receipt,0,0)
    check(cues.is_empty(),"hidden enemy receipt silent")
    receipt["side"]=0
    audio.cue_requested.connect(func(_cue:String): audio.stop_all(),CONNECT_ONE_SHOT)
    audio.play_public_services(receipt,0,0)
    check(cues==["supply"],"reentrant stop cancels second category")
    cues.clear()
    check(Mixer.set_level("effects",0),"mute effects")
    audio.play_public_services(receipt,0,0)
    check(cues.is_empty(),"muted services never requested")
    board.free()
    await process_frame
    print("SFX_PAID_SERVICE checks=",checks," failures=",failures)
    quit(1 if failures else 0)
