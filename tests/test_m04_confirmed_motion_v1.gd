extends SceneTree
const Terrain=preload("res://scripts/ui/BattleTerrain3D.gd")
const Session=preload("res://scripts/core/BattleSession.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Visibility=preload("res://scripts/core/Visibility.gd")
const Bridge=preload("res://scripts/ui/M04BattleReceiptsV1.gd")
const Motion=preload("res://scripts/ui/M04BattleMotionV1.gd")
var failures:int=0

func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        printerr("FAIL M04 motion: "+label)

func _initialize()->void:
    call_deferred("run")

func water()->Array:
    var rows:Array=[]
    for y in range(8):
        var row:Array=[]
        for x in range(10):
            row.append("plain" if y==0 else "water")
        rows.append(row)
    return rows

func scene(state:Dictionary,high_quality:bool=false)->Node3D:
    var s:Node3D=Terrain.build(state,"",0,false,false,false,false,false,high_quality)
    if s!=null:
        root.add_child(s)
    return s

func test_move(high_quality:bool=false)->void:
    var prior:Dictionary=Session.start([Roles.make_unit("a",0,Vector2i(2,2),"frigate"),Roles.make_unit("b",1,Vector2i(7,6),"corvette")],water())
    var before:Node3D=scene(prior,high_quality)
    check(before!=null,"move public scene")
    if before==null:
        return
    var order:Dictionary={"kind":"move","unit_id":"a","cell":Vector2i(3,2)}
    var result:Dictionary=Session.move(prior,"a",order["cell"])
    check(result.get("valid")==true,"authoritative move")
    if result.get("valid")!=true:
        before.free()
        return
    var after:Dictionary=result["state"]
    var frozen:Dictionary=after.duplicate(true)
    var event:Dictionary={"kind":"move","unit_id":"a","result":result}
    var captured:Dictionary=Bridge.capture(before,prior,order,0,Terrain.CELL)
    check(not captured.is_empty(),"public move capture")
    var stale:Dictionary=Bridge.capture(before,prior,order,0,Terrain.CELL)
    check(Bridge.seal(stale,event,after.duplicate(true)).is_empty() and stale.is_empty(),"reject equal but non-authoritative state identity")
    var wrong:Dictionary=Bridge.capture(before,prior,order,0,Terrain.CELL)
    check(Bridge.seal(wrong,{"kind":"move","unit_id":"b","result":result},after).is_empty(),"reject mismatched event")
    var receipt:Dictionary=Bridge.seal(captured,event,after)
    check(not receipt.is_empty() and captured.is_empty(),"consume exact capture")
    var effects:Dictionary=Bridge.collect(receipt,before,after,Terrain.CELL)
    check(not effects.is_empty() and receipt.is_empty(),"consume exact receipt")
    var next:Node3D=scene(after,high_quality)
    check(next!=null,"move refreshed scene")
    if next==null:
        Bridge.discard(effects)
        before.free()
        return
    var model:Node3D=Motion.public_model(next,"a")
    check(model!=null,"dedicated refreshed actor")
    if model==null:
        Bridge.discard(effects)
        next.free()
        before.free()
        return
    var endpoint:Vector3=model.position
    check(Bridge.play(effects,next,after,Terrain.CELL) and effects.is_empty(),"play confirmed move")
    var driver:=next.get_node_or_null(Bridge.DRIVER) as Motion
    check(driver!=null,"real motion driver")
    if driver!=null:
        driver.set_process(false)
        check(model.position.is_equal_approx(endpoint-Vector3(Terrain.CELL,0,0)) and model.get_node("Wake").visible,"start at public origin")
        driver._process(5.0)
        check(model.position.x>endpoint.x-Terrain.CELL and model.position.x<endpoint.x and model.get_node("Wake").visible,"retain intermediate slow frame")
        driver._process(5.0)
        check(model.position.is_equal_approx(endpoint) and not model.get_node("Wake").visible,"end at authoritative destination")
        check(not driver.play_move("a",Vector2i(2,2),endpoint,true),"reject invalid side/origin")
    check(after==frozen,"movement playback leaves state unchanged")
    next.free()
    before.free()

func test_exchange(mode:String)->void:
    var a:Dictionary=Roles.make_unit("a",0,Vector2i(2,2),"usv" if mode=="hit" else ("frigate" if mode=="fire" else "corvette"))
    var b:Dictionary=Roles.make_unit("b",1,Vector2i(3,2),"corvette" if mode=="fire" else "frigate")
    if mode!="hit":
        b["hp"]=1
    var prior:Dictionary=Session.start([a,b,Roles.make_unit("reserve-a",0,Vector2i(2,4),"patrol"),Roles.make_unit("reserve-b",1,Vector2i(7,6),"patrol")],water())
    var before:Node3D=scene(prior)
    if before==null:
        check(false,"exchange scene")
        return
    var order:Dictionary={"kind":"attack","unit_id":"a","target_id":"b"}
    var result:Dictionary=Session.attack(prior,"a","b")
    check(result.get("valid")==true,"authoritative exchange "+mode)
    if result.get("valid")!=true:
        before.free()
        return
    var after:Dictionary=result["state"]
    var frozen:Dictionary=after.duplicate(true)
    var event:Dictionary={"kind":"attack","unit_id":"a","result":result}
    var id:String="a" if mode=="fire" else "b"
    var cap:Dictionary=Bridge.capture(before,prior,order,0,Terrain.CELL)
    check(not cap.is_empty(),"public exchange capture "+mode)
    for key in ["damage","counter_damage","consumed_unit_id"]:
        var forged:Dictionary=result.duplicate(false)
        forged[key]=("invalid" if key=="consumed_unit_id" else int(result[key])+1)
        var invalid:Dictionary=Bridge.capture(before,prior,order,0,Terrain.CELL)
        check(Bridge.seal(invalid,{"kind":"attack","unit_id":"a","result":forged},after).is_empty(),"reject forged "+key+" "+mode)
    var receipt:Dictionary=Bridge.seal(cap,event,after)
    var expected:Dictionary=receipt.get("expected",{})
    check(expected.size()==1 and expected.has(id) and not receipt.has("source") and not receipt.has("other"),"only public M04 facts "+mode)
    if not expected.has(id):
        before.free()
        return
    check(expected[id]["kind"]==("defeated" if mode=="sink" else "hit"),"exact effect reason "+mode)
    check(bool(expected[id]["fires"])==(mode=="fire"),"confirmed firing only "+mode)
    var effects:Dictionary=Bridge.collect(receipt,before,after,Terrain.CELL)
    check(effects.get("retired",[]).size()==(1 if mode=="sink" else 0),"retirement policy "+mode)
    var next:Node3D=scene(after)
    if next==null:
        Bridge.discard(effects)
        before.free()
        check(false,"exchange refresh")
        return
    check(Bridge.play(effects,next,after,Terrain.CELL),"play confirmed exchange "+mode)
    var driver:=next.get_node_or_null(Bridge.DRIVER) as Motion
    check(driver!=null,"actual motion driver")
    if driver!=null:
        driver.set_process(false)
        if mode=="sink":
            var retired:=next.get_node_or_null("EfectoHundimientoM04_"+id) as Node3D
            check(retired!=null and not next.has_node("Unidad3D_"+id),"nonselectable defeat")
            if retired!=null:
                var placement:Transform3D=retired.transform
                check(not retired.has_meta("cell") and not retired.has_meta("faction") and not retired.has_meta("selected"),"remove tactical identity")
                driver._process(5.0)
                var ship:=retired.get_node("Buque") as Node3D
                check(ship.position.y<0 and ship.position.y>-1.65 and retired.transform==placement,"confirmed sinking intermediate")
                driver._process(5.0)
                check(retired.is_queued_for_deletion() and ship.position.y<=-1.64,"fully submerged and bounded retirement")
        else:
            var model:=Motion.public_model(next,id)
            check(model!=null,"surviving public model")
            if model!=null:
                var placement:Transform3D=model.transform
                check(model.has_node("Buque/M04_DestelloConfirmado")==(mode=="fire"),"actual outgoing pulse")
                check((model.get_node("Buque/Impact") as Node3D).visible==(mode=="hit"),"incoming impact only")
                driver._process(5.0)
                check(model.transform==placement,"effect does not mutate placement")
                driver._process(5.0)
                check(not model.has_node("Buque/M04_DestelloConfirmado") and not (model.get_node("Buque/Impact") as Node3D).visible,"effect expiry")
    check(after==frozen,"combat playback leaves state unchanged "+mode)
    next.free()
    before.free()

func test_fog()->void:
    var prior:Dictionary=Session.start([Roles.make_unit("a",0,Vector2i(1,1),"patrol"),Roles.make_unit("hidden",1,Vector2i(9,7),"frigate")],water(),0,true)
    var s:Node3D=scene(prior)
    check(s!=null,"fog scene")
    if s==null:
        return
    check(not Visibility.is_unit_visible(prior,0,"hidden") and Motion.public_model(s,"hidden")==null,"hidden M04 unavailable")
    var cap:Dictionary=Bridge.capture(s,prior,{"kind":"move","unit_id":"hidden","cell":Vector2i(8,7)},0,Terrain.CELL,true)
    check(cap.is_empty(),"hidden order rejected")
    s.free()

func run()->void:
    test_move()
    test_move(true)
    test_exchange("hit")
    test_exchange("fire")
    test_exchange("sink")
    test_fog()
    if failures==0:
        print("PASS M04 confirmed motion: authoritative moves, incoming/outgoing effects, defeat, forged receipts and fog")
    quit(0 if failures==0 else 1)
