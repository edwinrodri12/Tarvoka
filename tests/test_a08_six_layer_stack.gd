extends "res://tests/test_a08_five_layer_stack.gd"
const Satin=preload("res://scripts/ui/A08ControlSurfaceSatinReview.gd")

func _run()->void:
    var transitions:int=0
    var rejects:int=0
    for faction in range(-1,8):
        for lod in [6,8,13]:
            var actor:=candidate(faction,lod)
            root.add_child(actor)
            check(Stack.level(actor)==0,"initial")
            if lod<13:
                var state:=inventory(actor)
                check(not Stack.set_level(actor,6) and inventory(actor)==state,"tactical rejection")
                rejects+=1
                actor.free()
                continue
            var shells:=Satin.parts(actor)
            var original_meshes:Array[Mesh]=[shells[0].mesh,shells[1].mesh]
            var original_materials:Array[Material]=[shells[0].material_override,shells[1].material_override]
            for damage in [0,2,4]:
                for action in ["idle","attack","destroy"]:
                    check(Art.pose(actor,action,0.5,damage),"active pose")
                    var original:=inventory(actor)
                    for target in [6,5,6,2,6,4,3,1,0]:
                        check(Stack.set_level(actor,target) and Stack.level(actor)==target,"six-layer transition")
                        var state:=inventory(actor)
                        check(Stack.set_level(actor,target) and inventory(actor)==state,"idempotence")
                        check(Dorsal.parts(actor).size()==(4 if target>=5 else 0),"exact dorsal inventory")
                        for i in range(2):
                            check(shells[i].mesh.get_faces()==original_meshes[i].get_faces() and shells[i].get_aabb()==original_meshes[i].get_aabb(),"exact geometry")
                            check((shells[i].mesh!=original_meshes[i])==(target==6),"UV layer only")
                            if target==6:check(shells[i].material_override!=original_materials[i],"private material")
                            else:check(shells[i].material_override==original_materials[i],"exact material restoration")
                        transitions+=1
                    check(inventory(actor)==original,"exact restoration including pose")
            # Corrupt the last predecessor material. The lower five layers
            # must roll back without changing existing actor state.
            var mat:Material=shells[1].material_override
            shells[1].material_override=null
            var corrupt:=inventory(actor)
            check(not Stack.set_level(actor,6) and Stack.level(actor)==0 and inventory(actor)==corrupt,"atomic rollback all new layers")
            rejects+=1
            check(Stack.set_level(actor,5),"predecessor still valid")
            corrupt=inventory(actor)
            check(not Stack.set_level(actor,6) and Stack.level(actor)==5 and inventory(actor)==corrupt,"retain preexisting dorsal")
            rejects+=1
            shells[1].material_override=mat
            check(Stack.set_level(actor,6),"restore then activate")
            var before:=inventory(actor)
            check(not Dorsal.remove(actor) and inventory(actor)==before and Stack.level(actor)==6,"out of order rejected")
            rejects+=1
            var active:Material=shells[0].material_override
            shells[0].material_override=null
            corrupt=inventory(actor)
            check(Stack.level(actor)==-1 and not Stack.set_level(actor,0) and inventory(actor)==corrupt,"corrupt active material")
            rejects+=1
            shells[0].material_override=active
            var mapped:Mesh=shells[1].mesh
            shells[1].mesh=original_meshes[1]
            corrupt=inventory(actor)
            check(Stack.level(actor)==-1 and not Stack.set_level(actor,0) and inventory(actor)==corrupt,"corrupt mapped mesh")
            rejects+=1
            shells[1].mesh=mapped
            check(Stack.set_level(actor,0) and shells[0].mesh==original_meshes[0] and shells[1].mesh==original_meshes[1],"reverse all six")
            actor.free()
    check(transitions==729 and rejects==63,"full lifecycle counts")
    if failures==0:print("PASS A08 SIX-LAYER STACK: 729 transitions, 63 exact rejections, 27 variants")
    quit(0 if failures==0 else 1)
