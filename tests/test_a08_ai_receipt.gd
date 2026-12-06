extends SceneTree
const Receipt=preload("res://scripts/ui/A08AIAttackReceipt.gd")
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
        push_error("A08 AI receipt: "+label)

func _run() -> void:
    for mode in ["hit","defeat","hidden_defeat","first_turn"]:
        var tiles:Array=[]
        for y in range(8):
            var row:Array=[]
            for x in range(10):
                row.append("plain")
            tiles.append(row)
        var victim:Dictionary=Roles.make_unit("A08-target",0,Vector2i(2,3),"bomber")
        if mode in ["defeat","hidden_defeat"]:
            victim["hp"]=1
        # Only the visible-defeat case requires a nearby observer after the
        # bomber dies. In nonlethal cases a nearby guard is a competing kill.
        var reserve_cell:Vector2i=Vector2i(2,4) if mode=="defeat" else Vector2i(9,7)
        var reserve:Dictionary=Roles.make_unit("reserve",0,reserve_cell,"line")
        var enemy:Dictionary=Roles.make_unit("fighter",1,Vector2i(3,3),"fighter")
        var before:Dictionary=Session.start([victim,reserve,enemy],tiles,0 if mode=="first_turn" else 1,true)
        var ai_before:Dictionary=before
        if mode=="first_turn":
            ai_before=Session.end_turn(before).get("state",{})
        # AI adds the committed action discriminator; Session.attack alone
        # returns the legal exchange but not the AI event envelope.
        var expected:Dictionary=Session.attack(ai_before,"fighter","A08-target")
        var attack:Dictionary=AI.step(ai_before)
        var actual_attack:bool=attack.get("valid",false) and attack.get("action")=="attack" and attack.get("attacker_id")=="fighter" and attack.get("defender_id")=="A08-target"
        check(actual_attack,"actual AI attack "+mode)
        if not actual_attack:
            print("Unexpected AI fixture ",mode,": ",attack.get("action")," ",attack.get("attacker_id")," ",attack.get("defender_id"))
            continue
        check(expected.get("valid",false) and attack["state"]==expected["state"],"exact engine authority "+mode)
        var after:Dictionary=attack["state"]
        var facts:Dictionary={"kind":"attack","unit_id":"fighter","result":attack}
        var scene:=Node3D.new()
        root.add_child(scene)
        var model:Node3D=Art.build(0,6)
        model.name="Unidad3D_A08-target"
        scene.add_child(model)
        var before_copy:Dictionary=before.duplicate(true)
        var after_copy:Dictionary=after.duplicate(true)
        var visible_after:bool=Visibility.visible_cells(after,0).has(Vector2i(2,3))
        check(visible_after==(mode!="hidden_defeat"),"actual visibility "+mode)
        var captured:Dictionary=Receipt.capture(facts,before,after,scene,0,true,true)
        if mode=="hidden_defeat":
            check(captured.is_empty(),"hidden defeat never captured")
        else:
            var actors:Dictionary=captured.get("participants",{})
            check(actors.size()==1 and actors.get("A08-target",{}).get("model")==model,"same public model "+mode)
            var expected_hp:int=-1
            for unit in after["units"]:
                if unit.get("id")=="A08-target":
                    expected_hp=unit["hp"]
            check(actors.get("A08-target",{}).get("after_hp")==expected_hp and expected_hp>=0,"actual HP "+mode)
            check(not Receipt.consume(captured,after).is_empty() and captured.is_empty(),"exact receipt consumed once")
            check(Receipt.consume(captured,after).is_empty(),"no duplicate playback")
        check(Receipt.capture(facts,before,after,scene,0,false,true).is_empty(),"non-AI rejected")
        check(Receipt.capture(facts,before,after,scene,0,true,false).is_empty(),"unobservable rejected")
        check(Receipt.capture(facts,before,after,scene,1,true,true).is_empty(),"viewer changed")
        check(Receipt.capture(facts,before,after.duplicate(true),scene,0,true,true).is_empty(),"equal but replaced snapshot rejected")
        var bad:Dictionary=facts.duplicate(false)
        bad["unit_id"]="wrong"
        check(Receipt.capture(bad,before,after,scene,0,true,true).is_empty(),"wrong authority")
        var missing_action:Dictionary=attack.duplicate(false)
        missing_action.erase("action")
        bad=facts.duplicate(false)
        bad["result"]=missing_action
        check(Receipt.capture(bad,before,after,scene,0,true,true).is_empty(),"missing action discriminator rejected")
        var wrong_result:Dictionary=attack.duplicate(false)
        wrong_result["damage"]=0
        bad=facts.duplicate(false)
        bad["result"]=wrong_result
        check(Receipt.capture(bad,before,after,scene,0,true,true).is_empty(),"unsupported HP loss rejected")
        var stale:Dictionary=Receipt.capture(facts,before,after,scene,0,true,true)
        check(Receipt.consume(stale,after.duplicate(true)).is_empty() and stale.is_empty(),"stale receipt cleared")
        if mode!="hidden_defeat":
            var mutated:Dictionary=Receipt.capture(facts,before,after,scene,0,true,true)
            check(not mutated.is_empty(),"valid receipt before in-place change")
            after["_a08_test_mutation"]=true
            check(Receipt.consume(mutated,after).is_empty() and mutated.is_empty(),"mutated same-reference snapshot rejected")
            after.erase("_a08_test_mutation")
        model.visible=false
        check(Receipt.capture(facts,before,after,scene,0,true,true).is_empty(),"nonpublic model rejected")
        check(before==before_copy and after==after_copy and model.get_parent()==scene,"no mutation or detach")
        scene.free()
        await process_frame
    if failures==0:
        print("PASS A08 AI RECEIPT: ",checks," checks across real engine attacks")
    quit(0 if failures==0 else 1)
