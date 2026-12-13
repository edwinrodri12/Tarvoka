extends Control
# Disposable on-device GLES3 rendering and resource test. Not the playable
# Main scene, not the Studio UI, not an ARM64 physical performance claim.
const SOURCE_COMMIT:="EXACT_SOURCE_SHA"
const OUT:="user://guard-android-visual/"
const Models=preload("res://scripts/ui/UnitModels3D.gd")
const Family=preload("res://scripts/ui/InfantryFamilyV1.gd")
const Grip=preload("res://scripts/ui/InfantryGuardGripReview.gd")
const Shoulder=preload("res://scripts/ui/InfantryGuardShoulderReview.gd")
const Equipment=preload("res://scripts/ui/InfantryGuardEquipmentReview.gd")
const Face=preload("res://scripts/ui/InfantryGuardFaceFinish.gd")
const Body=preload("res://scripts/ui/InfantryGuardBodyPreset.gd")
const FULL_TEXTURES:int=39
const FULL_BYTES:int=1987895
const FULL_DELTA:int=212
var failures:Array[String]=[]
var view:SubViewport
var cam:Camera3D
var status:Label

func _ready()->void:
    call_deferred("_run")

func check(ok:bool,message:String)->bool:
    if not ok:
        failures.append(message)
        push_error("GUARD_ANDROID_CHECK: "+message)
    return ok

# Exercise the real production-candidate transaction, not a duplicate
# implementation of the individual art layers in a QA harness.
func _set_all(actor:Node3D,on:bool)->bool:
    var wanted:int=Body.FULL if on else 0
    if Body.mask(actor)==wanted and actor.has_meta(Body.FLAG)==on:return true
    if on and (Body.mask(actor)!=0 or actor.has_meta(Body.FLAG)):return false
    if not on and (Body.mask(actor)!=Body.FULL or not actor.has_meta(Body.FLAG)):return false
    return Body.toggle(actor) and Body.mask(actor)==wanted and actor.has_meta(Body.FLAG)==on

func _actor(faction:int,pos:Vector3=Vector3.ZERO)->Node3D:
    var actor:Node3D=Models.build("line",faction,true,8)
    if actor==null:return null
    view.add_child(actor)
    actor.position=pos
    if not Grip.apply(actor) or not Shoulder.apply(actor) or not Equipment.apply(actor) or not Face.apply(actor):
        actor.free()
        return null
    if Body.mask(actor)!=0 or not Models.pose_model("line",actor,"idle",0.0,Vector2i(0,-1)):
        actor.free()
        return null
    return actor

func _state(actor:Node3D)->Dictionary:
    var out:Dictionary={}
    for n in actor.find_children("*","MeshInstance3D",true,false):
        var p:MeshInstance3D=n as MeshInstance3D
        if p.mesh==null:continue
        out[str(actor.get_path_to(p))]=[p.mesh.get_instance_id(),p.material_override.get_instance_id() if p.material_override!=null else 0,p.transform,p.visible]
    return out

func _triangles(actor:Node3D)->int:
    var result:int=0
    for n in actor.find_children("*","MeshInstance3D",true,false):
        var p:MeshInstance3D=n as MeshInstance3D
        if p.mesh!=null and p.is_visible_in_tree():result+=int(p.mesh.get_faces().size()/3)
    return result

func _resource_ids(actor:Node3D,base:Dictionary)->Dictionary:
    var result:Dictionary={}
    var textures:Dictionary={}
    var bytes:int=0
    for key in base:
        var p:MeshInstance3D=actor.get_node(NodePath(key)) as MeshInstance3D
        var old:Array=base[key]
        if p.mesh.get_instance_id()!=old[0]:result[p.mesh.get_instance_id()]=weakref(p.mesh)
        var mat:StandardMaterial3D=p.material_override as StandardMaterial3D
        if mat==null or mat.get_instance_id()==old[1]:continue
        result[mat.get_instance_id()]=weakref(mat)
        for tex in [mat.albedo_texture,mat.roughness_texture,mat.normal_texture]:
            if tex==null or textures.has(tex.get_instance_id()):continue
            textures[tex.get_instance_id()]=true
            result[tex.get_instance_id()]=weakref(tex)
            var im:Image=tex.get_image()
            if im==null or im.get_size()!=Vector2i(128,128) or not im.has_mipmaps():return {}
            bytes+=im.get_data().size()
    return {"resources":result,"textures":textures.size(),"bytes":bytes}

func _contact(actor:Node3D)->bool:
    var rig:Dictionary=Grip._parts(actor)
    if rig.is_empty():return false
    var gun:Node3D=rig["gun"] as Node3D
    for row in rig["rows"]:
        var arm:Node3D=row["arm"] as Node3D
        var forearm:MeshInstance3D=row["forearm"] as MeshInstance3D
        var palm:MeshInstance3D=row["palm"] as MeshInstance3D
        var b:AABB=row["bounds"]
        var center:Vector3=b.get_center()
        var wrist:Vector3=gun.to_global(Grip._target(row))
        if wrist.distance_to(palm.global_position)>=1e-5 or wrist.distance_to(forearm.to_global(Vector3(center.x,b.position.y,center.z)))>=1e-5:return false
        if arm.to_global(Grip.ELBOW).distance_to(forearm.to_global(Vector3(center.x,b.end.y,center.z)))>=1e-5:return false
    return true

# Verify a destroyed rig with the full twelve-layer transaction active.
# Late notifications must neither move it nor resurrect firing effects.
func _terminal(actor:Node3D,faction:int)->Dictionary:
    var start:int=failures.size()
    var rig:Node3D=actor.find_child("Infanteria_3D",true,false) as Node3D
    var flash:Node3D=actor.find_child("V2_DestelloDisparo3D",true,false) as Node3D
    var casing:Node3D=actor.find_child("V2_CasquilloFisico",true,false) as Node3D
    # The tactical LOD8 model has a muzzle flash but not the hero-only casing.
    var casing_absent:bool=casing==null and not actor.get_meta("tarvoka_infantry_v2_hero",true) and int(actor.get_meta("tarvoka_infantry_lod",0))==8
    if not check(rig!=null and flash!=null and casing_absent,"terminal tactical rig and LOD effect contract"):
        return {"passed":false,"late_actions":0,"exact_raster":false,"casing_absent":casing_absent}
    var prefix:String="f%d_terminal_"%faction
    check(Family.set_damage(actor,2) and Models.pose_model("line",actor,"attack",.375,Vector2i(1,0)) and flash.visible,"living attack effects")
    var attack:PackedByteArray=await _frame(prefix+"attack")
    check(Models.pose_model("line",actor,"damage",1.0,Vector2i(1,0)) and Family.damage_stage(actor)==4 and is_equal_approx(rig.rotation_degrees.z,-74.0) and is_equal_approx(rig.position.y,-.22) and not flash.visible,"same-frame terminal rest")
    var fallen:PackedByteArray=await _frame(prefix+"fallen")
    check(not attack.is_empty() and not fallen.is_empty() and attack!=fallen,"visible terminal transition")
    var expected:Dictionary=Grip._pose_snapshot(actor)["nodes"]
    for row in Grip._parts(actor).get("rows",[]):
        for label in ["palm","forearm"]:
            var part:Node3D=row[label]
            expected[part]=[part.transform,part.visible]
    var count:int=0
    var late_exact:bool=false
    for kind in ["idle","move","aim","attack","capture","work","repair","damage","damaged","hit_bullet","hit_explosive"]:
        for phase in [0.0,.375,1.0]:
            check(Models.pose_model("line",actor,kind,phase,Vector2i(-1,0)),"late action "+kind)
            var stable:bool=Family.damage_stage(actor)==4 and not flash.visible
            for node in expected:
                stable=stable and is_instance_valid(node) and node.transform.is_equal_approx(expected[node][0]) and node.visible==expected[node][1]
            check(stable and _contact(actor) and Body.mask(actor)==Body.FULL,"terminal stable full rig "+kind)
            if kind=="attack" and phase==.375:
                var late:PackedByteArray=await _frame(prefix+"late")
                late_exact=not late.is_empty() and late==fallen
            count+=1
    check(late_exact,"late attack does not change fallen raster")
    check(Family.set_damage(actor,2) and Models.pose_model("line",actor,"attack",.375,Vector2i(1,0)) and flash.visible and is_zero_approx(rig.rotation_degrees.z),"explicit fixture reset only")
    var recovered:PackedByteArray=await _frame(prefix+"recovered")
    var recovered_exact:bool=not recovered.is_empty() and recovered==attack
    check(recovered_exact,"explicit fixture reset restores living attack raster")
    check(actor.find_child("V2_CasquilloFisico",true,false)==null,"no hero FX allocation during terminal transition")
    return {"passed":failures.size()==start,"late_actions":count,"exact_raster":late_exact and recovered_exact,"casing_absent":casing_absent}

func _frame(label:String)->PackedByteArray:
    for i in range(3):
        await get_tree().process_frame
        await RenderingServer.frame_post_draw
    var im:Image=view.get_texture().get_image()
    if im==null or im.is_empty():return PackedByteArray()
    im.convert(Image.FORMAT_RGBA8)
    check(im.get_size()==view.size and im.save_png(OUT+label+".png")==OK,"actual Android frame "+label)
    return im.get_data()

func _camera(target:Vector3,zoom:float)->void:
    cam.position=target+Vector3(3.0,2.0,-6.0)
    cam.look_at(target,Vector3.UP)
    cam.size=zoom

func _frames(actors:Array[Node3D],animated:bool)->Array[float]:
    var timings:Array[float]=[]
    for i in range(36):
        var start:int=Time.get_ticks_usec()
        if animated:
            for j in range(actors.size()):
                var actor:Node3D=actors[j]
                check(Models.pose_model("line",actor,"move",float((i+j)%24)/24.0,Vector2i(0,-1)) and _contact(actor),"concurrent pose")
        await get_tree().process_frame
        await RenderingServer.frame_post_draw
        if i>=6:timings.append(float(Time.get_ticks_usec()-start)/1000.0)
    return timings

func _run()->void:
    check(OS.get_name()=="Android" and OS.has_feature("android"),"native Android runtime")
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))==OK,"output")
    var container:=SubViewportContainer.new()
    container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    container.stretch=true
    add_child(container)
    view=SubViewport.new()
    view.own_world_3d=true
    view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    container.add_child(view)
    var env_node:=WorldEnvironment.new()
    var env:=Environment.new()
    env.background_mode=Environment.BG_COLOR
    env.background_color=Color("#263f50")
    env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color=Color("#dce8ef")
    env.ambient_light_energy=.55
    env_node.environment=env
    view.add_child(env_node)
    var light:=DirectionalLight3D.new()
    light.rotation_degrees=Vector3(-56,-36,0)
    light.light_energy=1.0
    view.add_child(light)
    cam=Camera3D.new()
    cam.projection=Camera3D.PROJECTION_ORTHOGONAL
    cam.keep_aspect=Camera3D.KEEP_HEIGHT
    cam.near=.05
    cam.far=100.0
    view.add_child(cam)
    cam.current=true
    status=Label.new()
    status.position=Vector2(12,8)
    status.text="TARVOKA | GUARD ANDROID VISUAL QA"
    status.mouse_filter=Control.MOUSE_FILTER_IGNORE
    add_child(status)
    await get_tree().process_frame
    await get_tree().process_frame
    check(view.size.x>view.size.y and view.size.y>=300,"landscape native viewport")
    _camera(Vector3(0,.92,0),3.6)
    var rows:Array[Dictionary]=[]
    for faction in range(8):
        var actor:Node3D=_actor(faction)
        if not check(actor!=null,"build faction "+str(faction)):continue
        var base:Dictionary=_state(actor)
        var tri:int=_triangles(actor)
        var original:PackedByteArray=await _frame("f%d_original"%faction)
        if not check(_set_all(actor,true),"actual twelve-layer transaction"):actor.free();continue
        var active:Dictionary=_state(actor)
        var resources:Dictionary=_resource_ids(actor,base)
        if not check(not resources.is_empty(),"resource inventory"):actor.free();continue
        var inventory:Dictionary=Body.part_evidence(actor)
        var triangle_delta:int=_triangles(actor)-tri
        check(triangle_delta==FULL_DELTA and inventory.get("parts",[]).size()==29 and inventory.get("unique_textures")==FULL_TEXTURES and resources["resources"].size()>=FULL_TEXTURES and resources["textures"]==FULL_TEXTURES and resources["bytes"]==FULL_BYTES,"exact twelve-layer budget")
        var candidate:PackedByteArray=await _frame("f%d_candidate"%faction)
        check(not original.is_empty() and candidate!=original,"visible change")
        var poses:int=0
        for kind in ["idle","move","aim","attack","capture","damage"]:
            for phase in [0.0,.375,1.0]:
                for heading in [Vector2i(0,-1),Vector2i(1,0)]:
                    check(Family.set_damage(actor,2),"reset sample damage")
                    check(Models.pose_model("line",actor,kind,phase,heading) and _contact(actor),"pose contact")
                    check(Body.mask(actor)==Body.FULL,"animation retains full body")
                    poses+=1
        var terminal:Dictionary=await _terminal(actor,faction)
        for damage in range(5):check(Family.set_damage(actor,damage),"damage")
        check(Family.set_damage(actor,0) and Models.pose_model("line",actor,"idle",0.0,Vector2i(0,-1)),"return idle")
        check(_set_all(actor,false),"restore layers")
        # Animation may recompute the same pose; compare exact mesh/material IDs
        # independently, and capture a fresh stable baseline before warm switch.
        var restored_state:Dictionary=_state(actor)
        for key in base:check(restored_state[key][0]==base[key][0] and restored_state[key][1]==base[key][1],"restore mesh/material")
        check(_set_all(actor,true),"warm layers")
        var warm_state:Dictionary=_state(actor)
        for key in active:check(warm_state[key][0]==active[key][0] and warm_state[key][1]==active[key][1],"reuse same resources")
        # Compare warm on/off at a fixed post-animation pose.
        var warm:PackedByteArray=await _frame("f%d_warm"%faction)
        check(_set_all(actor,false),"restore warm")
        var restored:PackedByteArray=await _frame("f%d_restored"%faction)
        check(_set_all(actor,true),"second warm")
        var warm_again:PackedByteArray=await _frame("f%d_warm_again"%faction)
        check(warm==warm_again and restored==original and candidate==warm and restored!=warm and not warm.is_empty(),"exact same-idle original and warm raster")
        check(Body.part_evidence(actor)==inventory,"warm exact inventory")
        check(_set_all(actor,false) and Body.Arm.select(actor,true) and Body.mask(actor)==2048,"isolated arm first")
        var arm:PackedByteArray=await _frame("f%d_arm"%faction)
        var arm_inventory:Dictionary=Body.part_evidence(actor)
        check(arm_inventory.get("unique_textures")==6 and Body.toggle(actor) and Body.mask(actor)==Body.FULL,"preset from arm-only")
        var mixed_full:PackedByteArray=await _frame("f%d_mixed_full"%faction)
        check(Body.part_evidence(actor)==inventory and mixed_full==candidate and arm!=original and arm!=candidate,"full finish exact from partial")
        check(Body.toggle(actor) and Body.mask(actor)==2048 and Body.part_evidence(actor)==arm_inventory,"restore exact prior arm-only inventory")
        var mixed_restored:PackedByteArray=await _frame("f%d_mixed_restored"%faction)
        check(mixed_restored==arm and Body.Arm.select(actor,false) and Body.mask(actor)==0,"restore exact prior arm-only raster")
        var final_frame:PackedByteArray=await _frame("f%d_final"%faction)
        check(final_frame==original and not final_frame.is_empty(),"exact final original raster")
        var refs:Dictionary=resources["resources"]
        actor.free()
        await get_tree().process_frame
        await get_tree().process_frame
        var retained:int=0
        for id in refs:
            if refs[id].get_ref()!=null:retained+=1
        check(retained==0,"released native actor resources")
        rows.append({"faction":faction,"poses":poses,"damage":5,"triangle_delta":triangle_delta,"terminal":terminal,"parts":inventory.get("parts",[]).size(),"exact_mixed":mixed_restored==arm and mixed_full==candidate and final_frame==original,"tracked":refs.size(),"textures":resources["textures"],"texture_bytes":resources["bytes"],"retained":retained,"exact_warm":warm==warm_again and restored==original and candidate==warm and not warm.is_empty()})
    var actors:Array[Node3D]=[]
    var weak:Dictionary={}
    var decoded:int=0
    var tracked_total:int=0
    for faction in range(8):
        var actor:Node3D=_actor(faction,Vector3(float(faction%4-1.5)*1.25,0,float(floori(float(faction)/4.0))*1.55))
        if check(actor!=null,"concurrent actor"):actors.append(actor)
    _camera(Vector3(0,1.0,.78),5.1)
    for actor in actors:check(Models.pose_model("line",actor,"idle",0.0,Vector2i(0,-1)) and _contact(actor),"group stable original pose")
    var base_frame:PackedByteArray=await _frame("eight_original")
    var base_times:Array[float]=await _frames(actors,true)
    for actor in actors:
        check(Models.pose_model("line",actor,"idle",0.0,Vector2i(0,-1)) and _contact(actor),"same group pose before activation")
        var original:Dictionary=_state(actor)
        if not check(_set_all(actor,true),"concurrent all layers"):continue
        var res:Dictionary=_resource_ids(actor,original)
        if not check(not res.is_empty(),"concurrent resources"):continue
        for id in res["resources"]:
            check(not weak.has(id),"no mutable bank shared across actors")
            weak[id]=res["resources"][id]
        check(res["textures"]==FULL_TEXTURES and res["bytes"]==FULL_BYTES,"concurrent exact texture budget")
        tracked_total+=res["resources"].size()
        decoded+=int(res["bytes"])
    var candidate_frame:PackedByteArray=await _frame("eight_candidate")
    var candidate_times:Array[float]=await _frames(actors,true)
    check(actors.size()==8 and weak.size()==tracked_total and tracked_total>=8*FULL_TEXTURES and decoded==8*FULL_BYTES and base_frame!=candidate_frame,"eight live actors")
    for actor in actors:
        check(Models.pose_model("line",actor,"idle",0.0,Vector2i(0,-1)) and _set_all(actor,false),"group exact idle restoration")
    var restored_group:PackedByteArray=await _frame("eight_restored")
    check(restored_group==base_frame and not base_frame.is_empty(),"group exact rendered return")
    var actual_actors:int=actors.size()
    for actor in actors:actor.free()
    actors.clear()
    await get_tree().process_frame
    await get_tree().process_frame
    var retained:int=0
    for id in weak:
        if weak[id].get_ref()!=null:retained+=1
    check(retained==0,"all candidate resources released")
    # Keep the final actual group screenshot available through the Android
    # artifact; the scene remains in the disposable QA app, not production.
    var receipt:Dictionary={"source_commit":SOURCE_COMMIT,"platform":OS.get_name(),"architecture":"x86_64" if OS.has_feature("x86_64") else "unknown","engine":Engine.get_version_info(),"adapter":RenderingServer.get_video_adapter_name(),"viewport":[view.size.x,view.size.y],"rows":rows,"group":{"actors":actual_actors,"tracked":weak.size(),"retained":retained,"texture_bytes":decoded,"exact_return":restored_group==base_frame and not base_frame.is_empty(),"base_frame_ms":base_times,"candidate_frame_ms":candidate_times},"failures":failures,"scope":"Android emulator, actual native GLES compatibility renderer, isolated art scene; wall-clock sample not physical ARM64 performance"}
    var file:=FileAccess.open(OUT+"receipt.json",FileAccess.WRITE)
    if file!=null:
        file.store_string(JSON.stringify(receipt,"  "))
        file.close()
    else:check(false,"receipt")
    status.text="TARVOKA GUARD ANDROID QA | "+("PASS" if failures.is_empty() else "FAIL")
    print("GUARD_ANDROID_VISUAL_PASS" if failures.is_empty() else "GUARD_ANDROID_VISUAL_FAIL")
