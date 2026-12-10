extends "res://tests/test_a08_four_layer_stack.gd"
const Dorsal=preload("res://scripts/ui/A08DorsalControlFairingsReview.gd")

func _run()->void:
    var transitions:int=0
    var rejects:int=0
    for faction in range(-1,8):
        for lod in [6,8,13]:
            var actor:=candidate(faction,lod)
            root.add_child(actor)
            check(Stack.level(actor)==0,"initial")
            if lod<13:
                var tactical:=inventory(actor)
                check(not Stack.set_level(actor,5) and inventory(actor)==tactical,"tactical rejection")
                rejects+=1
                actor.free()
                continue
            var hull:=actor.get_node("Airframe/Fuselage") as MeshInstance3D
            var original_material:Material=hull.material_override
            for damage in [0,2,4]:
                for action in ["idle","attack","destroy"]:
                    check(Art.pose(actor,action,0.5,damage),"active pose")
                    var original:=inventory(actor)
                    for target in [5,4,5,2,5,3,1,0]:
                        check(Stack.set_level(actor,target) and Stack.level(actor)==target,"five-layer transition")
                        var state:=inventory(actor)
                        check(Stack.set_level(actor,target) and inventory(actor)==state,"idempotence")
                        check(Dorsal.parts(actor).size()==(4 if target==5 else 0),"exact dorsal inventory")
                        check((hull.material_override!=original_material)==(target>=4),"skin predecessor")
                        transitions+=1
                    check(inventory(actor)==original,"exact restoration including pose")
            # Force a name collision at the last layer; earlier layers must roll back.
            var support:=actor.get_node("Airframe/Wing_-1/WingShell") as Node3D
            var collision:=Node3D.new()
            collision.name="ReviewControlActuatorInner"
            support.add_child(collision)
            var before:=inventory(actor)
            check(not Stack.set_level(actor,5) and Stack.level(actor)==0 and inventory(actor)==before,"atomic rollback all newly added layers")
            rejects+=1
            check(Stack.set_level(actor,4),"certified predecessor")
            before=inventory(actor)
            check(not Stack.set_level(actor,5) and Stack.level(actor)==4 and inventory(actor)==before,"preserve pre-existing skin")
            rejects+=1
            collision.free()
            check(Stack.set_level(actor,5),"activate after collision resolved")
            before=inventory(actor)
            check(not VentralSkin.remove(actor) and inventory(actor)==before and Stack.level(actor)==5,"prevent out-of-order skin removal")
            rejects+=1
            actor.set_meta("a08_dorsal_control_triangles",191)
            check(Stack.level(actor)==-1 and not Stack.set_level(actor,0) and inventory(actor)==before,"reject corrupt budget")
            rejects+=1
            actor.set_meta("a08_dorsal_control_triangles",192)
            var part:=Dorsal.parts(actor)[0]
            var mat:Material=part.material_override
            part.material_override=null
            var corrupted:=inventory(actor)
            check(Stack.level(actor)==-1 and not Stack.set_level(actor,0) and inventory(actor)==corrupted,"reject corrupt material")
            rejects+=1
            part.material_override=mat
            check(Stack.set_level(actor,0) and hull.material_override==original_material,"reverse five layers")
            actor.free()
    check(transitions==648 and rejects==63,"full lifecycle counts")
    if failures==0:print("PASS A08 FIVE-LAYER STACK: 648 transitions, 63 exact rejections, 27 variants")
    quit(0 if failures==0 else 1)
