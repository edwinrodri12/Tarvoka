extends SceneTree
const Terrain=preload("res://scripts/ui/BattleTerrain3D.gd")
const Session=preload("res://scripts/core/BattleSession.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Board=preload("res://scripts/ui/TouchBoard.gd")
const Orders=preload("res://scripts/ui/Battle3DOrders.gd")
const Bridge=preload("res://scripts/ui/A06BattleReceipts.gd")
const Motion=preload("res://scripts/ui/A06BattleMotion.gd")
var failures:int=0
func _initialize()->void:
    _run.call_deferred()
func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("A06 receipts: "+label)
func plain()->Array:
    var rows:Array=[]
    for y in range(8):
        var row:Array=[]
        for x in range(10):row.append("plain")
        rows.append(row)
    return rows
func scene(state:Dictionary,viewer:int=0)->Node3D:
    var s:=Terrain.build(state,"",viewer)
    if s!=null:root.add_child(s)
    return s
func order_move(id:String,cell:Vector2i)->Dictionary:
    return {"kind":"move","unit_id":id,"cell":cell,"target_id":""}
func run_move()->void:
    var board:=Board.new()
    root.add_child(board)
    board.ai_enabled=false
    board.autosave_enabled=false
    board.require_order_confirmation=true
    var prior:Dictionary=Session.start([Roles.make_unit("fly",0,Vector2i(2,2),"transport_heli"),Roles.make_unit("enemy",1,Vector2i(8,6),"line")],plain())
    board.state=prior
    var events:Array[Dictionary]=[]
    board.tactical_action_committed.connect(func(event:Dictionary):events.append(event))
    var before:=scene(prior)
    if before==null:
        check(false,"move scene")
        board.free()
        return
    var order:=order_move("fly",Vector2i(3,2))
    var cap:=Bridge.capture(before,prior,order,0,Terrain.CELL)
    check(not cap.is_empty(),"actual move captured")
    check(Orders.select(board,"fly"),"select transport")
    var quote:=Orders.request_preview(board,Orders.legal_intent(board.state,"fly",Vector2i(3,2)))
    check(Orders.owns_preview(board,quote) and quote.get("order")==order,"owned order preview")
    var committed:bool=Orders.confirm(board,quote)
    check(committed and events.size()==1,"exactly one real board confirmation")
    if committed and events.size()==1:
        var event:Dictionary=events[0]
        var after:Dictionary=board.state
        var frozen:Dictionary=after.duplicate(true)
        var bad:=Bridge.capture(before,prior,order,0,Terrain.CELL)
        check(Bridge.seal(bad,event,after.duplicate(true)).is_empty() and bad.is_empty(),"wrong state identity rejected")
        var sealed:=Bridge.seal(cap,event,after)
        check(not sealed.is_empty() and cap.is_empty(),"single-use receipt")
        var stale:=Bridge.capture(before,prior,order,0,Terrain.CELL)
        var stale_seal:=Bridge.seal(stale,event,after)
        var u:Dictionary=after["units"][0]
        var hp:int=u["hp"]
        u["hp"]=hp-1
        check(Bridge.collect(stale_seal,before,after,Terrain.CELL).is_empty(),"mutation rejected")
        u["hp"]=hp
        var effects:=Bridge.collect(sealed,before,after,Terrain.CELL)
        check(not effects.is_empty() and sealed.is_empty(),"one collection")
        before.free()
        before=null
        var next:=scene(after)
        if next!=null:
            check(Bridge.play(effects,next,after,Terrain.CELL) and effects.is_empty(),"actual rebuilt flight")
            check(not Bridge.play(effects,next,after,Terrain.CELL),"receipt cannot replay")
            var driver:=next.get_node_or_null(Bridge.DRIVER) as Motion
            var actor:=next.get_node_or_null("Unidad3D_fly") as Node3D
            if driver!=null and actor!=null:
                driver.set_process(false)
                check(is_equal_approx(actor.position.x,2*Terrain.CELL),"old public position")
                driver.advance(Motion.MOVE_TIME*0.37)
                check(actor.position.x>2*Terrain.CELL and actor.position.x<3*Terrain.CELL,"flight interpolation")
                driver.advance(Motion.MOVE_TIME)
                check(is_equal_approx(actor.position.x,3*Terrain.CELL) and not driver.active(),"exact committed destination")
            else:check(false,"actual actor and driver")
            check(after==frozen,"move read-only")
            next.free()
    if is_instance_valid(before):before.free()
    board.free()

func run_hit(hp:int)->void:
    var attacker:=Roles.make_unit("aa",0,Vector2i(2,2),"mobile_aa")
    var target:=Roles.make_unit("heli",1,Vector2i(3,2),"transport_heli")
    target["hp"]=hp
    var prior:Dictionary=Session.start([attacker,target,Roles.make_unit("reserve",1,Vector2i(8,6),"line")],plain())
    var before:=scene(prior)
    if before==null:
        check(false,"combat scene")
        return
    var order:Dictionary={"kind":"attack","unit_id":"aa","target_id":"heli","cell":Vector2i(3,2)}
    var cap:=Bridge.capture(before,prior,order,0,Terrain.CELL)
    var result:Dictionary=Session.attack(prior,"aa","heli")
    check(result.get("valid",false),"real anti-air attack")
    if not result.get("valid",false):
        before.free()
        return
    var after:Dictionary=result["state"]
    var frozen:=after.duplicate(true)
    var event:Dictionary={"kind":"attack","unit_id":"aa","result":result}
    for key in ["damage","counter_damage","consumed_unit_id"]:
        var forged:=result.duplicate(false)
        forged[key]="aa" if key=="consumed_unit_id" else int(result[key])+1
        var bad:=Bridge.capture(before,prior,order,0,Terrain.CELL)
        check(Bridge.seal(bad,{"kind":"attack","unit_id":"aa","result":forged},after).is_empty(),"forged "+key+" rejected")
    var sealed:=Bridge.seal(cap,event,after)
    var expected:Dictionary=sealed.get("expected",{})
    check(expected.size()==1 and expected.has("heli"),"only actual public transport in receipt")
    var effects:=Bridge.collect(sealed,before,after,Terrain.CELL)
    var fatal:bool=hp==1
    check(effects.get("wrecks",[]).size()==(1 if fatal else 0),"only confirmed defeat produces wreck")
    before.free()
    var rebuilt:=scene(after)
    if rebuilt==null:
        Bridge.adopt(null,effects.get("wrecks",[]),Terrain.CELL)
        check(false,"rebuilt combat")
        return
    check(Bridge.play(effects,rebuilt,after,Terrain.CELL),"real impact or wreck playback")
    var d:=rebuilt.get_node_or_null(Bridge.DRIVER) as Motion
    if d==null:
        check(false,"combat driver")
        rebuilt.free()
        return
    d.set_process(false)
    if fatal:
        var wreck:=rebuilt.get_node_or_null("EfectoCaidaA06_heli") as Node3D
        check(wreck!=null and not rebuilt.has_node("Unidad3D_heli"),"wreck not a selectable actor")
        if wreck!=null:
            var start:float=wreck.position.y
            d.advance(0.35)
            check(wreck.position.y<start and not wreck.has_meta("cell"),"actual fall, no live metadata")
            var entries:=Bridge.carry(rebuilt,after,after)
            check(entries.size()==1,"one wreck survives scene refresh")
            var old:WeakRef=weakref(wreck)
            rebuilt.free()
            rebuilt=scene(after)
            check(Bridge.adopt(rebuilt,entries,Terrain.CELL)==1 and entries.is_empty(),"same wreck adopted once")
            if rebuilt!=null:
                d=rebuilt.get_node_or_null(Bridge.DRIVER) as Motion
                check(d!=null and old.get_ref()==rebuilt.get_node_or_null("EfectoCaidaA06_heli"),"same actor instance")
                if d!=null:
                    d.set_process(false)
                    d.advance(Motion.CRASH_TIME)
                    await process_frame
                    check(old.get_ref()==null,"bounded wreck lifetime")
    else:
        var actor:=rebuilt.get_node_or_null("Unidad3D_heli") as Node3D
        if actor!=null:
            var impact:=actor.get_node("Airframe/Effects/Impact") as Node3D
            d.advance(Motion.HIT_TIME*0.35)
            check(impact.visible,"actual impact effect")
            d.advance(Motion.HIT_TIME)
            check(not impact.visible,"impact restores")
        else:check(false,"surviving transport")
    check(after==frozen,"combat read-only")
    if is_instance_valid(rebuilt):rebuilt.free()

func run_long_move()->void:
    var prior:Dictionary=Session.start([Roles.make_unit("fly-long",0,Vector2i(2,2),"transport_heli"),Roles.make_unit("reserve",1,Vector2i(8,6),"line")],plain())
    var before:=scene(prior)
    var order:=order_move("fly-long",Vector2i(4,2))
    var cap:=Bridge.capture(before,prior,order,0,Terrain.CELL)
    var result:Dictionary=Session.move(prior,"fly-long",Vector2i(4,2))
    check(result.get("valid",false),"real long move")
    if result.get("valid",false):
        var after:Dictionary=result["state"]
        var sealed:=Bridge.seal(cap,{"kind":"move","unit_id":"fly-long","result":result},after)
        var effects:=Bridge.collect(sealed,before,after,Terrain.CELL)
        var next:=scene(after)
        check(Bridge.play(effects,next,after,Terrain.CELL),"long move presentation")
        if next!=null:
            var actor:=next.get_node_or_null("Unidad3D_fly-long") as Node3D
            var d:=next.get_node_or_null(Bridge.DRIVER) as Motion
            if d!=null and actor!=null:
                check(is_equal_approx(actor.position.x,4*Terrain.CELL),"no invented long route")
                d.advance(Motion.MOVE_TIME*0.37)
                check(is_equal_approx(actor.position.x,4*Terrain.CELL) and d.active(),"long flight animation in place")
                d.advance(Motion.MOVE_TIME)
                check(not d.active(),"long flight completes")
            else:check(false,"long move actor and driver")
            next.free()
    if before!=null:before.free()

func run_observed()->void:
    var own:=Roles.make_unit("own",0,Vector2i(2,2),"mobile_aa")
    var enemy:=Roles.make_unit("enemy",1,Vector2i(4,2),"transport_heli")
    var prior:Dictionary=Session.start([own,enemy],plain(),1,true)
    var before:=scene(prior)
    if before==null:
        check(false,"observed scene")
        return
    var order:=order_move("enemy",Vector2i(5,2))
    check(Bridge.capture(before,prior,order_move("enemy",Vector2i(6,2)),0,Terrain.CELL,true).is_empty(),"no inferred long enemy flight")
    var cap:=Bridge.capture(before,prior,order,0,Terrain.CELL,true)
    var result:Dictionary=Session.move(prior,"enemy",Vector2i(5,2))
    check(result.get("valid",false),"actual enemy move")
    if result.get("valid",false):
        # Wrap the real committed Session result in the documented BasicAI
        # event shape. Full board AI wiring has its own integration gate.
        result["action"]="move"
        result["unit_id"]="enemy"
        result["destination"]=Vector2i(5,2)
        var after:Dictionary=result["state"]
        var sealed:=Bridge.seal(cap,{"kind":"move","unit_id":"enemy","result":result},after)
        var effects:=Bridge.collect(sealed,before,after,Terrain.CELL)
        var next:=scene(after)
        check(Bridge.play(effects,next,after,Terrain.CELL),"observable enemy move receipt")
        if next!=null:next.free()
    before.free()
    enemy["pos"]=Vector2i(9,7)
    var fog:Dictionary=Session.start([own,enemy],plain(),1,true)
    var hidden:=scene(fog)
    check(Bridge.capture(hidden,fog,order_move("enemy",Vector2i(8,7)),0,Terrain.CELL,true).is_empty(),"hidden enemy never captured")
    if hidden!=null:hidden.free()

func _run()->void:
    run_move()
    await run_hit(9)
    await run_hit(1)
    run_observed()
    run_long_move()
    if failures==0:print("PASS A06 COMMITTED RECEIPTS: board move, engine impact and defeat, observer policy, single-use wreck lifecycle")
    quit(0 if failures==0 else 1)
