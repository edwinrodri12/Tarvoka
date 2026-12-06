extends SceneTree
const Terrain=preload("res://scripts/ui/BattleTerrain3D.gd")
const Session=preload("res://scripts/core/BattleSession.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Board=preload("res://scripts/ui/TouchBoard.gd")
const Orders=preload("res://scripts/ui/Battle3DOrders.gd")
const Bridge=preload("res://scripts/ui/M03BattleReceiptsV1.gd")
var failures:int=0
func _initialize()->void:
    call_deferred("_run")
func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("M03 receipt: "+label)
func water()->Array:
    var rows:Array=[]
    for y in range(8):
        var row:Array=[]
        for x in range(10):
            row.append("plain" if y==0 else "water")
        rows.append(row)
    return rows
func scene(state:Dictionary,viewer:int=0)->Node3D:
    var s:Node3D=Terrain.build(state,"",viewer)
    if s!=null:
        root.add_child(s)
    return s
func move_order(id:String,target:Vector2i)->Dictionary:
    return {"kind":"move","unit_id":id,"cell":target}
# Exercise the authoritative combat action with real mixed fleets, not
# fabricated damage. Only the public corvette may appear in the receipt.
func _mixed_exchange(attacker_role:String,defender_role:String)->void:
    var prior:Dictionary=Session.start([
        Roles.make_unit("mixed-a",0,Vector2i(2,2),attacker_role),
        Roles.make_unit("mixed-b",1,Vector2i(3,2),defender_role)
    ],water())
    var before:Node3D=scene(prior)
    check(before!=null,"mixed fleet builds "+attacker_role+"/"+defender_role)
    if before==null:
        return
    var order:Dictionary={"kind":"attack","unit_id":"mixed-a","target_id":"mixed-b","cell":Vector2i(3,2)}
    var action:Dictionary=Session.attack(prior,"mixed-a","mixed-b")
    check(action.get("valid",false),"authoritative mixed exchange "+attacker_role+"/"+defender_role)
    if not action.get("valid",false):
        before.free()
        return
    var after:Dictionary=action["state"]
    var frozen:Dictionary=after.duplicate(true)
    var event:Dictionary={"kind":"attack","unit_id":"mixed-a","result":action}
    var captured:Dictionary=Bridge.capture(before,prior,order,0,Terrain.CELL)
    check(not captured.is_empty(),"public mixed capture")
    var receipt:Dictionary=Bridge.seal(captured,event,after)
    var expected_id:String="mixed-a" if attacker_role=="corvette" else "mixed-b"
    var expected:Dictionary=receipt.get("expected",{})
    check(not receipt.is_empty() and captured.is_empty() and expected.size()==1 and expected.has(expected_id),"only public M03 in mixed receipt")
    check(not receipt.has("exchange"),"private exchange snapshot never forwarded")
    for key in ["damage","counter_damage","consumed_unit_id"]:
        var tampered:Dictionary=action.duplicate(false)
        if key=="consumed_unit_id":
            tampered[key]="" if attacker_role=="usv" else "mixed-a"
        else:
            tampered[key]=int(action[key])+1
        var bad:Dictionary=Bridge.capture(before,prior,order,0,Terrain.CELL)
        var bad_event:Dictionary={"kind":"attack","unit_id":"mixed-a","result":tampered}
        check(Bridge.seal(bad,bad_event,after).is_empty() and bad.is_empty(),"mixed forged "+key+" rejected "+attacker_role+"/"+defender_role)
    check(after==frozen,"mixed proof is read-only")
    before.free()

func _run()->void:
    _mixed_exchange("corvette","patrol")
    _mixed_exchange("patrol","corvette")
    _mixed_exchange("usv","corvette")
    var a:Dictionary=Roles.make_unit("a",0,Vector2i(2,2),"corvette")
    var b:Dictionary=Roles.make_unit("b",1,Vector2i(4,2),"corvette")
    b["hp"]=1
    var board:Control=Board.new()
    root.add_child(board)
    board.ai_enabled=false
    board.autosave_enabled=false
    board.require_order_confirmation=true
    var prior:Dictionary=Session.start([a,b],water())
    board.state=prior
    var events:Array[Dictionary]=[]
    board.tactical_action_committed.connect(func(event:Dictionary):events.append(event))
    var before:Node3D=scene(prior)
    check(before!=null,"actual public battle")
    if before==null:
        quit(1)
        return
    var order:Dictionary=move_order("a",Vector2i(3,2))
    order["target_id"]=""
    var captured:Dictionary=Bridge.capture(before,prior,order,0,Terrain.CELL)
    check(not captured.is_empty(),"capture actual friendly move")
    check(Orders.select(board,"a"),"select actual mover")
    var move_quote:Dictionary=Orders.request_preview(board,Orders.legal_intent(board.state,"a",Vector2i(3,2)))
    check(Orders.owns_preview(board,move_quote) and move_quote.get("order")==order,"owned real move preview")
    var committed:bool=Orders.confirm(board,move_quote)
    check(committed and events.size()==1,"actual board confirms move exactly once")
    if not committed or events.size()!=1:
        before.free()
        quit(1)
        return
    var moved:Dictionary=events.pop_back()
    var after:Dictionary=board.state
    check(is_same(moved["result"]["state"],after),"real board move identity")
    var frozen:Dictionary=after.duplicate(true)
    var stale:Dictionary=Bridge.capture(before,prior,order,0,Terrain.CELL)
    check(Bridge.seal(stale,moved,after.duplicate(true)).is_empty() and stale.is_empty(),"different state identity rejected and retired")
    var sealed:Dictionary=Bridge.seal(captured,moved,after)
    check(not sealed.is_empty() and captured.is_empty(),"exact move sealed once")
    var invalid:Dictionary=Bridge.capture(before,prior,order,0,Terrain.CELL)
    var invalid_receipt:Dictionary=Bridge.seal(invalid,moved,after)
    var live:Dictionary=after["units"][0]
    var hp:int=live["hp"]
    live["hp"]=hp-1
    check(Bridge.collect(invalid_receipt,before,after,Terrain.CELL).is_empty(),"in-place mutation rejected")
    live["hp"]=hp
    var replaced_capture:Dictionary=Bridge.capture(before,prior,order,0,Terrain.CELL)
    var replaced_receipt:Dictionary=Bridge.seal(replaced_capture,moved,after)
    var replaced_effects:Dictionary=Bridge.collect(replaced_receipt,before,after,Terrain.CELL)
    var effects:Dictionary=Bridge.collect(sealed,before,after,Terrain.CELL)
    check(not effects.is_empty() and sealed.is_empty(),"confirmed move consumed once")
    before.free()
    var next:Node3D=scene(after)
    check(not Bridge.play(replaced_effects,next,after.duplicate(true),Terrain.CELL) and replaced_effects.is_empty(),"replaced state between collect and rebuild rejected")
    check(Bridge.play(effects,next,after,Terrain.CELL) and effects.is_empty(),"confirmed move starts on rebuilt scene")
    var driver:Node=next.get_node(Bridge.DRIVER)
    driver.set_process(false)
    var model:Node3D=next.get_node("Unidad3D_a")
    check((model.get_node("Estela") as Node3D).visible and is_equal_approx(model.position.x,2*Terrain.CELL),"actual wake and origin")
    driver._process(5.0)
    check((model.get_node("Estela") as Node3D).visible,"first slow frame retains wake")
    driver._process(5.0)
    check(is_equal_approx(model.position.x,3*Terrain.CELL) and after==frozen,"confirmed final and read-only state")
    var attack_order:Dictionary={"kind":"attack","unit_id":"a","target_id":"b","cell":Vector2i(4,2)}
    var attack_capture:Dictionary=Bridge.capture(next,after,attack_order,0,Terrain.CELL)
    check(Orders.select(board,"a"),"select actual attacker")
    var attack_quote:Dictionary=Orders.request_preview(board,Orders.legal_intent(board.state,"a",Vector2i(4,2),"b"))
    check(Orders.owns_preview(board,attack_quote) and attack_quote.get("order")==attack_order,"owned real attack preview")
    var hit_committed:bool=Orders.confirm(board,attack_quote)
    check(hit_committed and events.size()==1,"actual board confirms attack exactly once")
    if hit_committed and events.size()==1:
        var hit:Dictionary=events.pop_back()
        var combat:Dictionary=board.state
        check(is_same(hit["result"]["state"],combat),"real board attack identity")
        var saved:Dictionary=combat.duplicate(true)
        # Mutate only the event, preserving the real committed state identity.
        # Even a fatal hit must report the exact engine-capped HP loss.
        for key in ["damage","counter_damage"]:
            var bad_capture:Dictionary=Bridge.capture(next,after,attack_order,0,Terrain.CELL)
            var bad_event:Dictionary=hit.duplicate(false)
            var bad_result:Dictionary=hit["result"].duplicate(false)
            bad_result[key]=int(bad_result[key])+1
            bad_event["result"]=bad_result
            check(is_same(bad_result["state"],combat),"mutated event still references committed state")
            check(Bridge.seal(bad_capture,bad_event,combat).is_empty() and bad_capture.is_empty(),"inflated "+key+" rejected")
        var reduced_capture:Dictionary=Bridge.capture(next,after,attack_order,0,Terrain.CELL)
        var reduced_event:Dictionary=hit.duplicate(false)
        var reduced_result:Dictionary=hit["result"].duplicate(false)
        reduced_result["damage"]=maxi(0,int(reduced_result["damage"])-1)
        reduced_event["result"]=reduced_result
        check(Bridge.seal(reduced_capture,reduced_event,combat).is_empty(),"understated damage rejected")
        var seal:Dictionary=Bridge.seal(attack_capture,hit,combat)
        check(not seal.is_empty(),"actual attack sealed")
        var e:Dictionary=Bridge.collect(seal,next,combat,Terrain.CELL)
        check(e.get("wrecks",[]).size()==1,"actual fatal hit transfers public wreck")
        next.free()
        var final_scene:Node3D=scene(combat)
        check(Bridge.play(e,final_scene,combat,Terrain.CELL),"surviving attacker plays")
        var d:Node=final_scene.get_node(Bridge.DRIVER)
        d.set_process(false)
        d._process(0.18)
        check(final_scene.has_node("EfectoHundimientoM03_b") and not final_scene.has_node("Unidad3D_b"),"wreck is not a live actor")
        var entries:Array[Dictionary]=Bridge.carry(final_scene,combat,combat)
        check(entries.size()==1,"confirmed wreck carries")
        final_scene.free()
        var rebuilt:Node3D=scene(combat)
        Bridge.adopt(rebuilt,entries,Terrain.CELL)
        check(rebuilt.has_node("EfectoHundimientoM03_b") and combat==saved,"same observer restores cosmetic wreck, no state change")
        rebuilt.free()
    else:
        next.free()
    var enemy:Dictionary=Roles.make_unit("enemy",1,Vector2i(9,7),"corvette")
    var own:Dictionary=Roles.make_unit("own",0,Vector2i(1,2),"corvette")
    var fog:Dictionary=Session.start([own,enemy],water(),0,true)
    var fog_scene:Node3D=scene(fog)
    check(Bridge.capture(fog_scene,fog,move_order("enemy",Vector2i(8,7)),0,Terrain.CELL,true).is_empty(),"hidden observed receipt rejected")
    fog_scene.free()
    board.free()
    if failures==0:
        print("PASS M03 committed receipt bridge: real engine move and fatal attack, exact identity, mutation, fog and wreck refresh")
    quit(0 if failures==0 else 1)
