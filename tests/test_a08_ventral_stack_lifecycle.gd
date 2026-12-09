extends "res://tests/test_a08_ventral_service_review.gd"
const Stack=preload("res://scripts/ui/A08VentralDetailStack.gd")
const STACK_OUT:String="res://build/qa/a08-ventral-stack"
var transitions:int=0
var rejects:int=0

func inventory(actor:Node3D)->Dictionary:
    var result:Dictionary={}
    for node in actor.find_children("*","Node3D",true,false):
        var part:=node as Node3D
        var row:Array=[part.get_instance_id(),part.transform,part.visible]
        if part is MeshInstance3D:
            row.append_array([part.mesh,part.material_override])
        result[str(actor.get_path_to(part))]=row
    return result

func unchanged(actor:Node3D,before:Dictionary)->void:
    var now:=inventory(actor)
    for path in before:
        check(now.has(path) and now[path]==before[path],"unchanged existing node "+str(path))

func reject(actor:Node3D,target:int)->void:
    var before:=inventory(actor)
    var level_before:int=Stack.level(actor)
    check(not Stack.set_level(actor,target),"rejected transition")
    check(Stack.level(actor)==level_before and inventory(actor)==before,"exact rejection rollback")
    rejects+=1

func _run()->void:
    for faction in range(-1,8):
        for lod in [6,8,13]:
            var actor:=candidate(faction,lod)
            root.add_child(actor)
            check(Stack.level(actor)==0,"initial level")
            reject(actor,-1)
            reject(actor,4)
            if lod!=13:
                reject(actor,1)
                reject(actor,2)
                reject(actor,3)
                actor.free()
                continue
            var hull:=actor.get_node("Airframe/Fuselage") as MeshInstance3D
            for damage in [0,2,4]:
                for action in ["idle","attack","destroy"]:
                    check(Art.pose(actor,action,0.5,damage),"active pose")
                    var original:=inventory(actor)
                    # All transitions occur on the same actor at active pose.
                    for target in [3,1,2,0,2,3,0]:
                        check(Stack.set_level(actor,target) and Stack.level(actor)==target,"stack transition")
                        unchanged(actor,original)
                        var current:=inventory(actor)
                        check(Stack.set_level(actor,target) and inventory(actor)==current,"idempotence")
                        transitions+=1
                    check(inventory(actor)==original,"exact original after complete cycles")
            # Fail on a later stage after earlier layers were added. The
            # foreign node must survive and every newly added layer roll back.
            check(Art.pose(actor,"attack",0.5,0),"active collision test")
            for label in ["ReviewVentralForwardL","ReviewVentralGrilleL","ReviewAftRailL"]:
                var collision:=Node3D.new()
                collision.name=label
                hull.add_child(collision)
                reject(actor,3)
                collision.free()
            check(Stack.set_level(actor,1),"preserve pre-existing first layer")
            var blocker:=Node3D.new()
            blocker.name="ReviewAftRailR"
            hull.add_child(blocker)
            reject(actor,3)
            blocker.free()
            check(Stack.set_level(actor,3),"full stack")
            # Corrupt a budget receipt without changing geometry; preflight
            # must not accept a partial or forged state.
            actor.set_meta("a08_aft_rail_triangles",191)
            reject(actor,0)
            actor.set_meta("a08_aft_rail_triangles",192)
            check(Stack.set_level(actor,0),"reverse dependency order")
            actor.free()
    check(transitions==567 and rejects==153,"full matrix counts")
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(STACK_OUT))==OK,"output directory")
    var file:=FileAccess.open(STACK_OUT+"/receipt.json",FileAccess.WRITE)
    check(file!=null,"receipt")
    if file!=null:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"transitions":transitions,"rejects":rejects,"failures":failures},"  "))
        file.close()
    if failures==0:print("PASS A08 VENTRAL STACK: 567 active transitions, 153 exact rejections, 27 variants")
    quit(0 if failures==0 else 1)
