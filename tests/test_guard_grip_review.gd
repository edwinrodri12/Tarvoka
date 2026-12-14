extends SceneTree
const Models=preload("res://scripts/ui/UnitModels3D.gd")
const Grip=preload("res://scripts/ui/InfantryGuardGripReview.gd")
const Family=preload("res://scripts/ui/InfantryFamilyV1.gd")
const OUT="res://build/qa/guard-grip-review"
var failures: int=0
func _initialize()->void:
    call_deferred("_run")
func check(ok: bool,label: String)->void:
    if not ok:
        failures+=1
        push_error("GUARD GRIP: "+label)
func _resources(model: Node3D)->Dictionary:
    var out: Dictionary={}
    for n in model.find_children("*","MeshInstance3D",true,false):
        var part: MeshInstance3D=n as MeshInstance3D
        if part.mesh==null:
            continue
        check(not out.has(str(part.name)),"unique physical part name")
        out[str(part.name)]={"mesh":part.mesh.get_instance_id(),"material":part.material_override.get_instance_id() if part.material_override!=null else 0,"faces":part.mesh.get_faces()}
    return out
func _error(model: Node3D)->Dictionary:
    var parts: Dictionary=Grip._parts(model)
    if parts.is_empty():
        return {}
    var gun: Node3D=parts["gun"]
    var worst: float=0.0
    var elbow_error: float=0.0
    for row in parts["rows"]:
        var arm: Node3D=row["arm"]
        var palm: MeshInstance3D=row["palm"]
        var forearm: MeshInstance3D=row["forearm"]
        var box: AABB=row["bounds"]
        var center: Vector3=box.get_center()
        var upper:=Vector3(center.x,box.end.y,center.z)
        var lower:=Vector3(center.x,box.position.y,center.z)
        var desired: Vector3=gun.to_global(Grip._target(row))
        var grip: MeshInstance3D=row["grip"]
        check(grip.mesh.get_aabb().has_point(grip.to_local(desired)),"contact inside actual grip mesh bounds")
        check(palm.visible and forearm.visible and grip.visible,"contact pieces visible")
        worst=maxf(worst,maxf(desired.distance_to(palm.global_position),desired.distance_to(forearm.to_global(lower))))
        elbow_error=maxf(elbow_error,arm.to_global(Grip.ELBOW).distance_to(forearm.to_global(upper)))
    return {"wrist":worst,"elbow":elbow_error}
func _capture(view: SubViewport,label: String)->PackedByteArray:
    for i in range(2):
        await process_frame
        await RenderingServer.frame_post_draw
    var image: Image=view.get_texture().get_image()
    if image==null or image.is_empty():
        check(false,"missing frame")
        return PackedByteArray()
    image.convert(Image.FORMAT_RGBA8)
    check(image.get_size()==Vector2i(640,400) and image.save_png(OUT+"/"+label+".png")==OK,"archive "+label)
    return image.get_data()
# Exact same physical rig and persistent visual damage, with transform
# tolerance for the engine's repeated Euler/quaternion round trip.
func _fallen_pose_equal(model:Node3D,expected:Dictionary)->bool:
    if Family.damage_stage(model)!=4:return false
    for node in expected:
        if not is_instance_valid(node) or not node.transform.is_equal_approx(expected[node][0]) or node.visible!=expected[node][1]:return false
    return true

func _terminal_damage_contract(model:Node3D)->Dictionary:
    var start:int=failures
    var rig:Node3D=model.find_child("Infanteria_3D",true,false) as Node3D
    var flash:Node3D=model.find_child("V2_DestelloDisparo3D",true,false) as Node3D
    var casing:Node3D=model.find_child("V2_CasquilloFisico",true,false) as Node3D
    # LOD8 deliberately omits the hero-only brass casing. Enforce the
    # actual tactical FX budget rather than requiring a LOD13 node.
    var casing_absent:bool=casing==null and not model.get_meta("tarvoka_infantry_v2_hero",true) and int(model.get_meta("tarvoka_infantry_lod",0))==8
    if rig==null or flash==null or not casing_absent:
        check(false,"terminal tactical rig or LOD effect contract")
        return {"passed":false,"late_actions":0,"casing_absent":casing_absent}
    check(Family.set_damage(model,2) and Models.pose_model("line",model,"attack",.375),"living attack fixture")
    check(flash.visible and Family.damage_stage(model)==2,"living attack effects retained")
    check(Models.pose_model("line",model,"damage",1.0,Vector2i(1,0)),"terminal damage transition")
    check(Family.damage_stage(model)==4 and is_equal_approx(rig.rotation_degrees.z,-74.0) and is_equal_approx(rig.position.y,-.22) and not flash.visible,"same frame fallen and effects cleared")
    var expected:Dictionary=Grip._pose_snapshot(model)["nodes"]
    for row in Grip._parts(model)["rows"]:
        for label in ["palm","forearm"]:
            var part:Node3D=row[label]
            expected[part]=[part.transform,part.visible]
    var count:int=0
    for kind in ["idle","move","aim","attack","capture","work","repair","damage","damaged","hit_bullet","hit_explosive"]:
        for phase in [.0,.375,1.0]:
            check(Models.pose_model("line",model,kind,phase,Vector2i(-1,0)),"late terminal animation "+kind)
            check(_fallen_pose_equal(model,expected) and not flash.visible,"terminal state unchanged "+kind)
            var e:Dictionary=_error(model)
            check(e.get("wrist",1.0)<1e-5 and e.get("elbow",1.0)<1e-5,"terminal grip retained")
            count+=1
    check(not Grip.pose(model,"unknown",.375) and _fallen_pose_equal(model,expected),"invalid terminal action is nonmutating")
    check(Family.set_damage(model,2) and Models.pose_model("line",model,"attack",.375) and flash.visible and is_zero_approx(rig.rotation_degrees.z),"explicit fixture reset re-enables living effects")
    check(model.find_child("V2_CasquilloFisico",true,false)==null,"no hero FX allocation during terminal transition")
    return {"passed":failures==start,"late_actions":count,"casing_absent":casing_absent}

func _run()->void:
    var rows: Array[Dictionary]=[]
    for faction in range(8):
        var model: Node3D=Models.build("line",faction,true,8)
        root.add_child(model)
        var before: Dictionary=_resources(model)
        var initial: Dictionary=_error(model)
        check(not initial.is_empty() and initial.get("wrist",0.0)>0.05,"original physical hand gap measured")
        check(Grip.apply(model),"apply "+str(faction))
        check(not Grip.apply(model),"reject duplicate")
        var installed: Dictionary=_error(model)
        check(not Grip.pose(model,"unknown",0.5) and not Grip.pose(model,"move",NAN) and not Grip.pose(model,"move",1.1) and _error(model)==installed,"invalid pose rejected before mutation")
        var max_wrist: float=0.0
        var max_elbow: float=0.0
        var count: int=0
        for kind in ["idle","move","aim","attack","capture","damage"]:
            for progress in [0.0,0.25,0.5,0.75,1.0]:
                for heading in [Vector2i(0,-1),Vector2i(1,0)]:
                    check(Family.set_damage(model,2),"set D2")
                    check(Grip.pose(model,kind,progress,heading),"pose "+kind+" "+str(progress))
                    var e: Dictionary=_error(model)
                    check(not e.is_empty(),"valid rig")
                    if not e.is_empty():
                        max_wrist=maxf(max_wrist,e["wrist"])
                        max_elbow=maxf(max_elbow,e["elbow"])
                    count+=1
        check(max_wrist<0.00001 and max_elbow<0.00001,"actual forearm endpoints and palm anchor")
        var terminal:Dictionary=_terminal_damage_contract(model)
        check(_resources(model)==before,"no mesh or material changed")
        rows.append({"faction":faction,"poses":count,"terminal":terminal,"initial_wrist_error":initial.get("wrist",0.0),"max_wrist_error":max_wrist,"max_elbow_error":max_elbow})
        model.free()
    var hero: Node3D=Models.build("line",0,true,13)
    check(not Grip.apply(hero),"hero excluded")
    check(hero.find_child("V2_CasquilloFisico",true,false)!=null,"hero-only casing exists in LOD13")
    hero.free()
    var other: Node3D=Models.build("infantry_engineer",0,true,8)
    check(not Grip.apply(other),"engineer excluded")
    other.free()
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))==OK,"output")
    var view:=SubViewport.new()
    view.size=Vector2i(640,400)
    view.own_world_3d=true
    view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    root.add_child(view)
    var world:=WorldEnvironment.new()
    var env:=Environment.new()
    env.background_mode=Environment.BG_COLOR
    env.background_color=Color("#263f50")
    env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color=Color("#dce8ef")
    env.ambient_light_energy=0.55
    world.environment=env
    view.add_child(world)
    var light:=DirectionalLight3D.new()
    light.rotation_degrees=Vector3(-56,-36,0)
    light.light_energy=1.0
    view.add_child(light)
    var cam:=Camera3D.new()
    cam.projection=Camera3D.PROJECTION_ORTHOGONAL
    cam.size=3.6
    view.add_child(cam)
    cam.position=Vector3(2,1.55,-5)
    cam.look_at(Vector3(0,0.92,0))
    cam.current=true
    var baseline: Node3D=Models.build("line",0,true,8)
    var candidate: Node3D=Models.build("line",0,true,8)
    view.add_child(baseline)
    view.add_child(candidate)
    check(Grip.apply(candidate),"visual candidate")
    for kind in ["idle","move","attack"]:
        var t: float=0.375 if kind!="idle" else 0.0
        Models.pose_model("line",baseline,kind,t)
        check(Grip.pose(candidate,kind,t),"visual pose")
        baseline.show()
        candidate.hide()
        var a: PackedByteArray=await _capture(view,kind+"_original")
        baseline.hide()
        candidate.show()
        var b: PackedByteArray=await _capture(view,kind+"_grip")
        check(not a.is_empty() and a!=b,"visible physical correction "+kind)
    view.free()
    var f: FileAccess=FileAccess.open(OUT+"/receipt.json",FileAccess.WRITE)
    if f!=null:
        f.store_string(JSON.stringify({"schema":1,"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"failures":failures,"scope":"isolated opt-in Guard visual rig, not default or gameplay"},"  "))
        f.close()
    print("GUARD GRIP ",JSON.stringify(rows))
    if failures>0:
        quit(1)
    else:
        print("PASS GUARD GRIP REVIEW")
        quit(0)
