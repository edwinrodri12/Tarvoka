extends "res://tests/test_guard_grip_review.gd"
const Battle=preload("res://scripts/ui/BattleTerrain3D.gd")
const Style=preload("res://scripts/ui/VisualStyle.gd")
const LIFECYCLE_OUT="res://build/qa/guard-grip-lifecycle"

func _fixture(pair: int)->Dictionary:
    var cells: Dictionary={}
    var units: Array[Dictionary]=[]
    for i in range(2):
        var cell:=Vector2i(i,0)
        cells[cell]={"kind":"plain","visible":true,"seen":true,"details":true}
        units.append({"id":"grip_%d"%i,"role":"line","faction":i,"hp":10,"pos":cell})
    var hidden:=Vector2i(0,1)
    cells[hidden]={"kind":"plain","visible":false,"seen":true,"details":false}
    units.append({"id":"hidden","role":"line","faction":1,"hp":10,"pos":hidden})
    return {"state":{"units":units,"visual_factions":{"0":Style.FACTIONS[pair*2]["key"],"1":Style.FACTIONS[pair*2+1]["key"]}},"cells":cells}

func _transforms(model: Node3D)->Dictionary:
    var result: Dictionary={}
    for child in model.find_children("*","Node3D",true,false):
        var part: Node3D=child as Node3D
        result[str(model.get_path_to(part))]=[part.transform,part.visible]
    return result

func _run()->void:
    var rows: Array[Dictionary]=[]
    for pair in range(4):
        var fixture: Dictionary=_fixture(pair)
        var saved: Dictionary=fixture.duplicate(true)
        var state: Dictionary=fixture["state"]
        var cells: Dictionary=fixture["cells"]
        var parent:=Node3D.new()
        root.add_child(parent)
        var stats: Dictionary=Battle._make_units(parent,state,cells,"grip_0",0,true,true,true)
        check(stats["guard_sculpt_count"]==2 and stats["guard_grip_count"]==2 and stats["hidden_enemies"]==1,"actual factory opted in only public actors")
        check(not parent.has_node("Unidad3D_hidden"),"hidden actor never created")
        for side in range(2):
            var model: Node3D=parent.get_node_or_null("Unidad3D_grip_%d"%side) as Node3D
            var other: Node3D=parent.get_node_or_null("Unidad3D_grip_%d"%(1-side)) as Node3D
            if model==null or other==null:
                check(false,"real actors present")
                continue
            var resources: Dictionary=_resources(model)
            var other_state: Dictionary=_transforms(other)
            var other_stage: int=Family.damage_stage(other)
            var pos: Vector3=model.position
            var count: int=0
            var max_wrist: float=0.0
            var max_elbow: float=0.0
            var rest: Dictionary=_error(model)
            check(not rest.is_empty() and rest["wrist"]<1e-5,"real factory grips in contact")
            for stage in range(5):
                for kind in ["idle","move","aim","attack","capture","work","repair","damage","damaged","hit_bullet","hit_explosive"]:
                    for phase in [0.0,0.375,1.0]:
                        for heading in [Vector2i(0,-1),Vector2i(1,0)]:
                            check(Family.set_damage(model,stage),"set stage")
                            check(Models.pose_model("line",model,kind,phase,heading),"central pose "+kind)
                            var e: Dictionary=_error(model)
                            check(not e.is_empty(),"valid grip after central pose")
                            if not e.is_empty():
                                max_wrist=maxf(max_wrist,e["wrist"])
                                max_elbow=maxf(max_elbow,e["elbow"])
                            var expected: int=maxi(stage,clampi(ceili(phase*4.0),0,4)) if kind=="damage" else stage
                            check(Family.damage_stage(model)==expected,"damage stage preserved")
                            count+=1
            check(max_wrist<1e-5 and max_elbow<1e-5,"all central pose contacts")
            var arm: Node3D=model.find_child("BrazoRig_1",true,false) as Node3D
            var old_position: Vector3=arm.position
            arm.position.x+=3.0
            var before: Dictionary=_transforms(model)
            var old_stage: int=Family.damage_stage(model)
            check(not Models.pose_model("line",model,"damage",0.9),"malformed reach rejected")
            check(_transforms(model)==before and Family.damage_stage(model)==old_stage,"base pose rolled back atomically")
            arm.position=old_position
            check(not Models.pose_model("line",model,"move",NAN),"invalid input rejected by central path")
            Models.restore_model_pose("line",model)
            var restored: Dictionary=_error(model)
            check(not restored.is_empty() and restored["wrist"]<1e-5 and restored["elbow"]<1e-5,"central restore preserves grip contact")
            check(Family.damage_stage(model)==0,"existing restore stage semantics")
            check(_resources(model)==resources and model.position==pos,"geometry/materials and grounded root unchanged")
            check(_transforms(other)==other_state and Family.damage_stage(other)==other_stage,"other faction pose/damage isolated")
            rows.append({"faction":pair*2+side,"poses":count,"max_wrist_error":max_wrist,"max_elbow_error":max_elbow,"rollback":true,"restore":true})
        check(fixture==saved,"read-only tactical state")
        parent.free()
    var fixture: Dictionary=_fixture(0)
    var parent:=Node3D.new()
    root.add_child(parent)
    var stats: Dictionary=Battle._make_units(parent,fixture["state"],fixture["cells"],"grip_0",0)
    check(stats["guard_sculpt_count"]==0 and stats["guard_grip_count"]==0,"V1 default unchanged")
    parent.free()
    parent=Node3D.new()
    root.add_child(parent)
    stats=Battle._make_units(parent,fixture["state"],fixture["cells"],"grip_0",0,true,true)
    check(stats["guard_sculpt_count"]==2 and stats["guard_grip_count"]==0,"V2 existing opt-in unchanged")
    parent.free()
    check(rows.size()==8,"all eight actual factions")
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(LIFECYCLE_OUT))==OK,"receipt dir")
    var file: FileAccess=FileAccess.open(LIFECYCLE_OUT+"/receipt.json",FileAccess.WRITE)
    if file!=null:
        file.store_string(JSON.stringify({"schema":1,"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"failures":failures},"  "))
        file.close()
    else:
        check(false,"receipt")
    print("GUARD GRIP LIFECYCLE ",JSON.stringify(rows))
    if failures>0:
        quit(1)
    else:
        print("PASS GUARD GRIP LIFECYCLE")
        quit(0)
