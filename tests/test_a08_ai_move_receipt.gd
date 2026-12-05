extends SceneTree
const Receipt=preload("res://scripts/ui/A08AIMoveReceipt.gd")
const Session=preload("res://scripts/core/BattleSession.gd")
const AI=preload("res://scripts/core/BasicAI.gd")
const Roles=preload("res://scripts/core/UnitRoles.gd")
const Art=preload("res://scripts/ui/A08BomberV1.gd")
const Visibility=preload("res://scripts/core/Visibility.gd")
var failures:int=0
var checks:int=0

func _initialize() -> void:
    call_deferred("_run")

func check(ok:bool,label:String) -> void:
    checks+=1
    if not ok:
        failures+=1
        push_error("A08 AI movement: "+label)

func _run() -> void:
    for mode in ["adjacent","west","straight","vertical","actual_ai","diagonal","blocked","hidden_origin","hidden_target","hidden_middle"]:
        var tiles:Array=[]
        for y in range(8):
            var row:Array=[]
            for x in range(10):
                row.append("plain")
            tiles.append(row)
        var origin:=Vector2i(2,3)
        var target:=Vector2i(3,3)
        var observer_cell:=Vector2i(9,7)
        var fog:bool=mode.begins_with("hidden")
        if mode=="west":
            target=Vector2i(1,3)
        elif mode in ["straight","blocked","hidden_origin","hidden_target"]:
            target=Vector2i(4,3)
        elif mode=="vertical":
            target=Vector2i(2,5)
        elif mode=="diagonal":
            target=Vector2i(3,4)
        elif mode=="hidden_middle":
            target=Vector2i(6,3)
        if mode=="actual_ai":
            observer_cell=Vector2i(6,3)
        elif mode=="hidden_origin":
            observer_cell=Vector2i(4,4)
        elif mode in ["hidden_target","hidden_middle"]:
            observer_cell=Vector2i(2,4)
        var observer:Dictionary=Roles.make_unit("observer",0,observer_cell,"line")
        if fog:
            observer["vision"]=1
        var bomber:Dictionary=Roles.make_unit("A08-enemy",1,origin,"bomber")
        var units:Array=[observer,bomber]
        if mode=="blocked":
            units.append(Roles.make_unit("air_blocker",0,Vector2i(3,3),"fighter"))
        if mode=="hidden_middle":
            var extra:Dictionary=Roles.make_unit("second_observer",0,Vector2i(6,4),"line")
            extra["vision"]=1
            units.append(extra)
        var before:Dictionary=Session.start(units,tiles,1,fog)
        var result:Dictionary
        if mode=="actual_ai":
            result=AI.step(before)
            check(result.get("valid",false) and result.get("action")=="move" and result.get("unit_id")=="A08-enemy","actual BasicAI move fixture")
            if result.get("action")!="move" or result.get("unit_id")!="A08-enemy":
                continue
            target=result["destination"]
            check(target==Vector2i(3,3),"AI shortest straight relocation")
            check(result.get("state")==Session.move(before,"A08-enemy",target).get("state"),"AI movement exact independent authority")
        else:
            result=Session.move(before,"A08-enemy",target)
            result["action"]="move"
            result["unit_id"]="A08-enemy"
            result["destination"]=target
        check(result.get("valid",false),"real legal engine move "+mode)
        if not result.get("valid",false):
            continue
        var after:Dictionary=result["state"]
        var facts:Dictionary={"kind":"move","unit_id":"A08-enemy","result":result}
        var scene:=Node3D.new()
        root.add_child(scene)
        # Deliberately provide even a false public model in hidden cases;
        # independent before/after visibility must still reject it.
        var model:Node3D=Art.build(1,6)
        model.name="Unidad3D_A08-enemy"
        model.set_meta("cell",origin)
        model.set_meta("faction",1)
        model.set_meta("visual_layer","air")
        scene.add_child(model)
        var before_copy:Dictionary=before.duplicate(true)
        var after_copy:Dictionary=after.duplicate(true)
        var positive:bool=mode in ["adjacent","west","straight","vertical","actual_ai"]
        if mode=="hidden_middle":
            var seen:Dictionary=Visibility.visible_cells(before,0)
            check(seen.has(origin) and seen.has(target) and not seen.has(Vector2i(4,3)),"both endpoints visible but interior hidden")
        var receipt:Dictionary=Receipt.capture(facts,before,after,scene,0,true,true)
        check(receipt.is_empty()!=positive,"only fully public straight paths accepted "+mode)
        if positive:
            var record:Dictionary=Receipt.consume(receipt,after)
            check(record.get("origin")==origin and record.get("target")==target and record.get("id")=="A08-enemy","exact public endpoints "+mode)
            check(receipt.is_empty() and Receipt.consume(receipt,after).is_empty(),"one consumption "+mode)
            var stale:Dictionary=Receipt.capture(facts,before,after,scene,0,true,true)
            check(Receipt.consume(stale,after.duplicate(true)).is_empty() and stale.is_empty(),"equal replacement rejected")
            stale=Receipt.capture(facts,before,after,scene,0,true,true)
            after["_test_nonce"]=1
            check(Receipt.consume(stale,after).is_empty() and stale.is_empty(),"in-place change rejected")
            after.erase("_test_nonce")
            check(Receipt.capture(facts,before,after,scene,0,false,true).is_empty(),"non AI rejected")
            check(Receipt.capture(facts,before,after,scene,0,true,false).is_empty(),"unobservable rejected")
            check(Receipt.capture(facts,before,after,scene,1,true,true).is_empty(),"wrong viewer rejected")
            var forged:Dictionary=facts.duplicate(false)
            forged["unit_id"]="wrong"
            check(Receipt.capture(forged,before,after,scene,0,true,true).is_empty(),"wrong event actor rejected")
            model.set_meta("cell",target)
            check(Receipt.capture(facts,before,after,scene,0,true,true).is_empty(),"wrong old model cell rejected")
            model.set_meta("cell",origin)
            model.visible=false
            check(Receipt.capture(facts,before,after,scene,0,true,true).is_empty(),"invisible old model rejected")
            model.visible=true
        check(before==before_copy and after==after_copy and model.get_parent()==scene,"capture never mutates or detaches "+mode)
        scene.free()
        await process_frame
    if failures==0:
        print("PASS A08 AI MOVEMENT RECEIPT: ",checks," checks")
    quit(0 if failures==0 else 1)
