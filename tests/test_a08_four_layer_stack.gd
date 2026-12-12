extends SceneTree
# Standalone lifecycle test: do not depend on a research-branch-only test script.
const Art=preload("res://scripts/ui/A08BomberV1.gd")
const Wing=preload("res://scripts/ui/A08WingJoinFinishReview.gd")
const Stack=preload("res://scripts/ui/A08VentralDetailStack.gd")
const VentralSkin=preload("res://scripts/ui/A08VentralSkinDetailReview.gd")

var failures:int=0

func _initialize()->void:
    call_deferred("_run")

func check(ok:bool,message:String)->void:
    if not ok:
        failures+=1
        if failures<=40:push_error("A08 four-layer stack: "+message)

func candidate(faction:int,lod:int)->Node3D:
    # Construct the certified seated predecessor, then explicitly apply
    # the sixth finish; do not silently rely on the last boolean default.
    var model:=Art.build(faction,lod,true,true,true,true,true,true,true,true,true,true,true,true,true,false)
    if lod==13:check(Wing.apply(model),"exact textured wing predecessor")
    check(model.has_meta(Wing.FLAG)==(lod==13),"wing predecessor capability")
    return model

func inventory(actor:Node3D)->Dictionary:
    var result:Dictionary={}
    for node in actor.find_children("*","Node3D",true,false):
        var part:=node as Node3D
        var row:Array=[part.get_instance_id(),part.transform,part.visible]
        if part is MeshInstance3D:row.append_array([part.mesh,part.material_override])
        result[str(actor.get_path_to(part))]=row
    return result

func _run()->void:
    var transitions:int=0
    var rejects:int=0
    for faction in range(-1,8):
        for lod in [6,8,13]:
            var actor:=candidate(faction,lod)
            root.add_child(actor)
            check(Stack.level(actor)==0,"initial")
            if lod<13:
                var original:=inventory(actor)
                check(not Stack.set_level(actor,4) and inventory(actor)==original,"tactical exact rejection")
                rejects+=1
                actor.free()
                continue
            var hull:=actor.get_node("Airframe/Fuselage") as MeshInstance3D
            var original_material:Material=hull.material_override
            for damage in [0,2,4]:
                for action in ["idle","attack","destroy"]:
                    check(Art.pose(actor,action,0.5,damage),"active pose")
                    var original:=inventory(actor)
                    for target in [4,2,4,3,0,3,4,0]:
                        check(Stack.set_level(actor,target) and Stack.level(actor)==target,"exact layer transition")
                        var current:=inventory(actor)
                        check(Stack.set_level(actor,target) and inventory(actor)==current,"idempotence")
                        check((hull.material_override!=original_material)==(target==4),"only skin changes hull material")
                        if target==4:
                            var active:=hull.material_override as StandardMaterial3D
                            check(active!=null and active.albedo_texture==VentralSkin.texture(false),"cached texture")
                        transitions+=1
                    check(inventory(actor)==original,"exact same actor and pose restored")
            # A wrong hull material is accepted by the geometry layers, but not
            # by the fourth skin layer. Roll back only newly added layers.
            check(Art.pose(actor,"attack",0.5,0),"open bay")
            var foreign:=original_material.duplicate() as StandardMaterial3D
            foreign.albedo_texture=null
            hull.material_override=foreign
            var before:=inventory(actor)
            check(not Stack.set_level(actor,4) and Stack.level(actor)==0 and inventory(actor)==before,"rollback fourth-layer failure")
            rejects+=1
            hull.material_override=original_material
            check(Stack.set_level(actor,3),"pre-existing geometry stack")
            before=inventory(actor)
            hull.material_override=foreign
            var foreign_state:=inventory(actor)
            check(not Stack.set_level(actor,4) and Stack.level(actor)==3 and inventory(actor)==foreign_state,"preserve existing predecessor")
            rejects+=1
            hull.material_override=original_material
            check(inventory(actor)==before and Stack.set_level(actor,4),"restore and activate")
            var active_material:Material=hull.material_override
            hull.material_override=foreign
            foreign_state=inventory(actor)
            check(Stack.level(actor)==-1 and not Stack.set_level(actor,0) and inventory(actor)==foreign_state,"reject corrupted material state")
            rejects+=1
            hull.material_override=active_material
            check(Stack.set_level(actor,0) and hull.material_override==original_material,"exact reverse order")
            actor.free()
    check(transitions==648 and rejects==45,"full lifecycle counts")
    if failures==0:print("PASS A08 FOUR-LAYER STACK: 648 active transitions, 45 exact rejections, 27 variants")
    quit(0 if failures==0 else 1)
