extends SceneTree
const Terrain=preload("res://scripts/ui/BattleTerrain3D.gd")
const Session=preload("res://scripts/core/BattleSession.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Visibility=preload("res://scripts/core/Visibility.gd")
const Bridge=preload("res://scripts/ui/M08BattleReceiptsV1.gd")
const Motion=preload("res://scripts/ui/M08BattleMotionV1.gd")
var failures:int=0

func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        printerr("FAIL M08 motion: "+label)

func _initialize()->void:
    preload("res://tests/reduced_models.gd").units()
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
    var prior:Dictionary=Session.start([Roles.make_unit("a",0,Vector2i(2,2),"usv"),Roles.make_unit("b",1,Vector2i(7,6),"corvette")],water())
    var before:Node3D=scene(prior,high_quality)
    check(before!=null,"move public scene")
    if before==null:
        return
    var actor:=before.get_node_or_null("Unidad3D_a") as Node3D
    check(actor!=null and actor.get_meta("m08_art_revision","")==("1.7" if high_quality else "1.3"),"factory supplies released tactical identity")
    if actor!=null:
        var revision:Variant=actor.get_meta("m08_art_revision")
        check(Motion.public_model(before,"a")==actor,"accept released public actor")
        for invalid in ["1.2",("1.3" if high_quality else "1.7"),"99.9",""]:
            actor.set_meta("m08_art_revision",invalid)
            check(Motion.public_model(before,"a")==null,"reject stale/inspection/unknown revision "+invalid)
        actor.set_meta("m08_art_revision",revision)
        check(Motion.public_model(before,"a")==actor,"restore exact released actor")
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
        check(model.position.is_equal_approx(endpoint-Vector3(Terrain.CELL,0,0)) and model.get_node("Estela").visible,"start at public origin")
        driver._process(5.0)
        check(model.position.x>endpoint.x-Terrain.CELL and model.position.x<endpoint.x and model.get_node("Estela").visible,"retain intermediate slow frame")
        driver._process(5.0)
        check(model.position.is_equal_approx(endpoint) and not model.get_node("Estela").visible,"end at authoritative destination")
        check(not driver.play_move("a",Vector2i(2,2),endpoint,true),"reject invalid side/origin")
    check(after==frozen,"movement playback leaves state unchanged")
    next.free()
    before.free()

func test_exchange(consumed:bool)->void:
    var a:Dictionary=Roles.make_unit("a",0,Vector2i(2,2),"usv" if consumed else "corvette")
    var b:Dictionary=Roles.make_unit("b",1,Vector2i(3,2),"corvette" if consumed else "usv")
    if not consumed:
        b["hp"]=1
    var prior:Dictionary=Session.start([a,b,Roles.make_unit("reserve-a",0,Vector2i(2,4),"patrol"),Roles.make_unit("reserve-b",1,Vector2i(7,6),"patrol")],water())
    var before:Node3D=scene(prior)
    if before==null:
        check(false,"exchange scene")
        return
    var order:Dictionary={"kind":"attack","unit_id":"a","target_id":"b"}
    var result:Dictionary=Session.attack(prior,"a","b")
    check(result.get("valid")==true,"authoritative exchange")
    if result.get("valid")!=true:
        before.free()
        return
    var after:Dictionary=result["state"]
    var frozen:Dictionary=after.duplicate(true)
    var event:Dictionary={"kind":"attack","unit_id":"a","result":result}
    var id:String="a" if consumed else "b"
    var cap:Dictionary=Bridge.capture(before,prior,order,0,Terrain.CELL)
    check(not cap.is_empty(),"public exchange capture")
    for key in ["damage","counter_damage","consumed_unit_id"]:
        var forged:Dictionary=result.duplicate(false)
        forged[key]=("invalid" if key=="consumed_unit_id" else int(result[key])+1)
        var invalid:Dictionary=Bridge.capture(before,prior,order,0,Terrain.CELL)
        check(Bridge.seal(invalid,{"kind":"attack","unit_id":"a","result":forged},after).is_empty(),"reject forged "+key)
    var receipt:Dictionary=Bridge.seal(cap,event,after)
    var expected:Dictionary=receipt.get("expected",{})
    check(expected.size()==1 and expected.has(id) and not receipt.has("source") and not receipt.has("other"),"only public M08 facts")
    if not expected.has(id):
        before.free()
        return
    check(expected[id]["kind"]==("consumed" if consumed else "defeated"),"distinct retirement reason")
    if consumed:
        check(expected[id]["loss"]==0 and result.get("consumed_unit_id")=="a","no fabricated counterattack")
    var effects:Dictionary=Bridge.collect(receipt,before,after,Terrain.CELL)
    check(effects.get("retired",[]).size()==1,"extract one public nonselectable model")
    var next:Node3D=scene(after)
    if next==null:
        Bridge.discard(effects)
        before.free()
        check(false,"exchange refresh")
        return
    check(Bridge.play(effects,next,after,Terrain.CELL),"adopt confirmed cosmetic retirement")
    var retired:=next.get_node_or_null("EfectoRetiroM08_"+id) as Node3D
    var driver:=next.get_node_or_null(Bridge.DRIVER) as Motion
    check(retired!=null and driver!=null and not next.has_node("Unidad3D_"+id),"no selectable defeated actor")
    if retired!=null and driver!=null:
        driver.set_process(false)
        check(not retired.has_meta("cell") and not retired.has_meta("faction") and not retired.has_meta("selected"),"remove tactical identity")
        driver._process(5.0)
        var ship:=retired.get_node("Buque") as Node3D
        if consumed:
            check(ship.scale.x<1 and ship.scale.x>0 and ship.position.y==0 and not retired.get_node("Buque/Impacto").visible,"consumed retirement is not a hit")
        else:
            check(ship.position.y<0 and ship.position.y>-1.0,"confirmed sinking intermediate")
        driver._process(5.0)
        check(retired.is_queued_for_deletion(),"bounded retirement completes")
    check(after==frozen,"combat playback leaves state unchanged")
    next.free()
    before.free()

func test_fog()->void:
    var prior:Dictionary=Session.start([Roles.make_unit("a",0,Vector2i(1,1),"patrol"),Roles.make_unit("hidden",1,Vector2i(9,7),"usv")],water(),0,true)
    var s:Node3D=scene(prior)
    check(s!=null,"fog scene")
    if s==null:
        return
    check(not Visibility.is_unit_visible(prior,0,"hidden") and Motion.public_model(s,"hidden")==null,"hidden M08 unavailable")
    var cap:Dictionary=Bridge.capture(s,prior,{"kind":"move","unit_id":"hidden","cell":Vector2i(8,7)},0,Terrain.CELL,true)
    check(cap.is_empty(),"hidden order rejected")
    s.free()

func run()->void:
    test_move()
    test_move(true)
    test_exchange(true)
    test_exchange(false)
    test_fog()
    if failures==0:
        print("PASS M08 confirmed motion: authoritative moves, one-way consumption, defeat, forged receipts and fog")
    quit(0 if failures==0 else 1)
