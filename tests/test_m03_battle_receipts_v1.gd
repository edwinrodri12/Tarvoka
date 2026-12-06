extends SceneTree
const Terrain=preload("res://scripts/ui/BattleTerrain3D.gd")
const Session=preload("res://scripts/core/BattleSession.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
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
func _run()->void:
    var a:Dictionary=Roles.make_unit("a",0,Vector2i(2,2),"corvette")
    var b:Dictionary=Roles.make_unit("b",1,Vector2i(4,2),"corvette")
    b["hp"]=1
    var prior:Dictionary=Session.start([a,b],water())
    var before:Node3D=scene(prior)
    check(before!=null,"actual public battle")
    if before==null:
        quit(1)
        return
    var order:Dictionary=move_order("a",Vector2i(3,2))
    var captured:Dictionary=Bridge.capture(before,prior,order,0,Terrain.CELL)
    check(not captured.is_empty(),"capture actual friendly move")
    var moved:Dictionary=Session.move(prior,"a",Vector2i(3,2))
    check(moved.get("valid",false),"actual engine move")
    if not moved.get("valid",false):
        before.free()
        quit(1)
        return
    var after:Dictionary=moved["state"]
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
    var effects:Dictionary=Bridge.collect(sealed,before,after,Terrain.CELL)
    check(not effects.is_empty() and sealed.is_empty(),"confirmed move consumed once")
    before.free()
    var next:Node3D=scene(after)
    check(Bridge.play(effects,next,after,Terrain.CELL) and effects.is_empty(),"confirmed move starts on rebuilt scene")
    var driver:Node=next.get_node(Bridge.DRIVER)
    driver.set_process(false)
    var model:Node3D=next.get_node("Unidad3D_a")
    check((model.get_node("Estela") as Node3D).visible and is_equal_approx(model.position.x,2*Terrain.CELL),"actual wake and origin")
    driver._process(5.0)
    check(is_equal_approx(model.position.x,3*Terrain.CELL) and after==frozen,"confirmed final and read-only state")
    var attack_order:Dictionary={"kind":"attack","unit_id":"a","target_id":"b"}
    var attack_capture:Dictionary=Bridge.capture(next,after,attack_order,0,Terrain.CELL)
    var hit:Dictionary=Session.attack(after,"a","b")
    check(hit.get("valid",false),"actual engine attack")
    if hit.get("valid",false):
        var combat:Dictionary=hit["state"]
        var saved:Dictionary=combat.duplicate(true)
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
    if failures==0:
        print("PASS M03 committed receipt bridge: real engine move and fatal attack, exact identity, mutation, fog and wreck refresh")
    quit(0 if failures==0 else 1)
