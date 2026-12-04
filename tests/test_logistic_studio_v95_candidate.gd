extends SceneTree

const Models=preload("res://scripts/ui/UnitModels3D.gd")
const Candidate=preload("res://scripts/ui/LogisticStudioCanteenReview.gd")
const Pack=preload("res://scripts/ui/LogisticStudioPackReview.gd")
const Sculpt=preload("res://scripts/ui/MedicStudioSculptReview.gd")
const Rig=preload("res://scripts/ui/InfantryFamilyV1.gd")
const OUT := "res://build/qa/logistic-studio-v95"
const ROLE := "infantry_logistic"
var errors: int=0
var checks: int=0

func check(ok: bool, description: String)->void:
    checks+=1
    if not ok:
        errors+=1
        push_error("V95 STUDIO CANDIDATE: "+description)

func _initialize()->void:
    call_deferred("_run")

func snapshot(model: Node3D)->Dictionary:
    var result: Dictionary={}
    for item in model.find_children("*","MeshInstance3D",true,false):
        var part: MeshInstance3D=item as MeshInstance3D
        var path: String=str(model.get_path_to(part))
        result[path]=[part.mesh,part.material_override,part.transform,part.visible,part.get_meta(Sculpt.STAGE_MATS,[])]
    return result

func unchanged_except_canteens(model: Node3D,before: Dictionary)->void:
    var after: Dictionary=snapshot(model)
    check(before.size()==after.size(),"no new/removed mesh nodes")
    for path in before:
        check(after.has(path),"retained mesh path "+path)
        if not after.has(path):
            continue
        if path.ends_with("V4_CantimploraSuministro_-1") or path.ends_with("V4_CantimploraSuministro_1"):
            check(before[path][0]!=after[path][0],"actual changed canteen geometry "+path)
        else:
            check(before[path]==after[path],"unchanged resource, material, transform, visibility and damage palette "+path)

func capture(view: SubViewport,camera: Camera3D,model: Node3D,label: String,center: Vector3)->void:
    camera.size=0.76
    for side in [-1,0,1]:
        camera.position=center+model.global_transform.basis*Vector3(float(side)*1.2,-0.05,2.4)
        camera.look_at(center,Vector3.UP)
        await process_frame
        await RenderingServer.frame_post_draw
        var image: Image=view.get_texture().get_image()
        check(image!=null and not image.is_empty() and image.get_size()==view.size,"native framebuffer "+label)
        if image!=null and not image.is_empty():
            check(image.save_png(OUT+"/%s_%d.png"%[label,side])==OK,"saved native capture "+label)

func _vkey(v: Vector3) -> String:
    return "%d:%d:%d" % [
        roundi(v.x*100000.0),roundi(v.y*100000.0),roundi(v.z*100000.0)]

func closed_solid(mesh: Mesh) -> bool:
    if not mesh is ArrayMesh or mesh.get_surface_count()==0:
        return false
    for surf in range(mesh.get_surface_count()):
        var arrays: Array=mesh.surface_get_arrays(surf)
        var points: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
        # SurfaceTool commits unindexed triangle soups. Godot returns Nil
        # for ARRAY_INDEX, not an empty PackedInt32Array. Both encodings
        # must be handled without a runtime type error.
        var index_field: Variant=arrays[Mesh.ARRAY_INDEX]
        var indices: PackedInt32Array=(
            index_field if index_field is PackedInt32Array else PackedInt32Array())
        var edges: Dictionary={}
        var count: int=indices.size() if indices.size()>0 else points.size()
        if count==0 or count%3!=0:
            return false
        for i in range(0,count,3):
            var keys: Array[String]=[]
            for j in range(3):
                var index: int=indices[i+j] if indices.size()>0 else i+j
                keys.append(_vkey(points[index]))
            for j in range(3):
                var edge: Array[String]=[keys[j],keys[(j+1)%3]]
                edge.sort()
                var signature: String=edge[0]+"|"+edge[1]
                edges[signature]=int(edges.get(signature,0))+1
        for uses in edges.values():
            if int(uses)!=2:
                return false
    return true

# The actual forearm endpoint must meet the actual palm after every
# native pose, not merely appear close in one camera view.

func logistic_raw_vertices_v94(mesh: Mesh)->PackedVector3Array:
    if mesh==null or not mesh is ArrayMesh or mesh.get_surface_count()!=1:
        return PackedVector3Array()
    if mesh.surface_get_primitive_type(0)!=Mesh.PRIMITIVE_TRIANGLES:
        return PackedVector3Array()
    var arrays: Array=mesh.surface_get_arrays(0)
    var indices: Variant=arrays[Mesh.ARRAY_INDEX]
    if indices!=null and not indices.is_empty():
        return PackedVector3Array()
    return arrays[Mesh.ARRAY_VERTEX]

# Count both physical layers, not merely proximity to either permitted offset.

func logistic_shell_z_v94(faces: PackedVector3Array,x: float,y: float)->float:
    var top: float=-INF
    for i in range(0,faces.size(),3):
        var a: Vector3=faces[i]
        var b: Vector3=faces[i+1]
        var c: Vector3=faces[i+2]
        var bx: float=b.x-a.x
        var by: float=b.y-a.y
        var cx: float=c.x-a.x
        var cy: float=c.y-a.y
        var det: float=bx*cy-by*cx
        if absf(det)<0.0000000001:
            continue
        var px: float=x-a.x
        var py: float=y-a.y
        var u: float=(px*cy-py*cx)/det
        var v: float=(bx*py-by*px)/det
        if u>=-0.00002 and v>=-0.00002 and u+v<=1.00002:
            top=maxf(top,a.z+u*(b.z-a.z)+v*(c.z-a.z))
    return top

# Independently read the actual rendering vertex buffer, not the snapped
# TriangleMesh returned by get_faces(). Both authored surfaces are unindexed.

func canteen_mount_interval_v95(faces: PackedVector3Array,x: float,z: float)->Vector2:
    var low: float=INF
    var high: float=-INF
    for i in range(0,faces.size(),3):
        var hit: Variant=Geometry3D.ray_intersects_triangle(Vector3(x,-2,z),Vector3.UP,faces[i],faces[i+1],faces[i+2])
        if hit is Vector3:
            low=minf(low,hit.y)
            high=maxf(high,hit.y)
    return Vector2(low,high)

func check_logistic_canteens_v95(model: Node3D,role: String,faction: int,hero: bool)->void:
    var expected: bool=role=="infantry_logistic" and hero
    check(int(model.get_meta(Candidate.LOGISTIC_CANTEEN_V95,0))==(2 if expected else 0),"V95 canteens only on detailed logistic")
    if role!="infantry_logistic":
        return
    var shared_mesh: Mesh=null
    var shared_material: Material=null
    for side in [-1,1]:
        var part: MeshInstance3D=model.find_child("V4_CantimploraSuministro_%d"%side,true,false) as MeshInstance3D
        if not expected:
            check(part==null,"V95 mobile no extra canteens")
            continue
        var module: MeshInstance3D=model.find_child("V4_ModuloSuministro_%d"%side,true,false) as MeshInstance3D
        check(part!=null and module!=null,"V95 real canteen and support")
        if part==null or module==null or part.mesh==null or module.mesh==null:
            continue
        check(part.visible and part.get_parent()==module.get_parent() and part.mesh is ArrayMesh and closed_solid(part.mesh),"V95 sealed bottle on existing torso rig")
        if not part.mesh is ArrayMesh:
            continue
        var raw: PackedVector3Array=logistic_raw_vertices_v94(part.mesh)
        check(raw.size()==1728 and int(part.get_meta("tarvoka_v95_legacy_triangles",0))==144,"V95 exact 576 triangles replacing 144")
        var bounds: AABB=part.mesh.get_aabb()
        check(bounds.position.is_equal_approx(Vector3(-0.060,-0.120,-0.043)) and bounds.end.is_equal_approx(Vector3(0.060,0.125,0.043)),"V95 compact bottle bounds")
        check(absf(part.position.y+bounds.position.y+0.48)<0.00001,"V95 preserves original lowest height")
        var colors: PackedColorArray=part.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
        var tones: Dictionary={}
        for color in colors:
            tones[color.to_rgba32()]=true
        check(colors.size()==raw.size() and tones.size()==3,"V95 three real vertex color zones")
        var mat: StandardMaterial3D=part.material_override as StandardMaterial3D
        check(mat!=null and mat.vertex_color_use_as_albedo and mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and part.has_meta(Sculpt.STAGE_MATS),"V95 opaque shared PBR and damage materials")
        if shared_mesh!=null:
            check(shared_mesh==part.mesh and shared_material==part.material_override,"V95 both canteens reuse geometry and material")
        shared_mesh=part.mesh
        shared_material=part.material_override
        var relative: Transform3D=module.transform.affine_inverse()*part.transform
        var faces: PackedVector3Array=logistic_raw_vertices_v94(module.mesh)
        var unique: Dictionary={}
        for v in raw:
            if absf(v.y-0.125)<0.000001:
                unique[v]=true
        check(unique.size()==17,"V95 top stem has seventeen independent contact vertices")
        for v in unique:
            var q: Vector3=relative*v
            var interval: Vector2=canteen_mount_interval_v95(faces,q.x,q.z)
            check(is_finite(interval.x) and is_finite(interval.y) and q.y-interval.x>=0.01 and q.y-interval.x<=0.05 and q.y<interval.y,"V95 top stem truly embeds in lower module")
        if side==1 and faction==0:
            var detached: Transform3D=relative
            detached.origin.y-=0.10
            check(not Candidate._canteen_mount_v95(module,detached,part.mesh as ArrayMesh),"V95 detached canteen cannot pass support test")

# V95 movement checks use the real posed transforms in the viewport.
# For the closed upper thigh, independently test the front/rear interval
# at each unique canteen vertex. This is sampled penetration QA, not a
# full swept-volume collision solver.

func canteen_thigh_clear_v95(part: MeshInstance3D,thigh: MeshInstance3D)->bool:
    var bounds: AABB=thigh.mesh.get_aabb()
    var relative: Transform3D=thigh.global_transform.affine_inverse()*part.global_transform
    if not bounds.intersects(relative*part.mesh.get_aabb()):
        return true
    var raw: PackedVector3Array=logistic_raw_vertices_v94(thigh.mesh)
    var reversed:=PackedVector3Array()
    for point in raw:
        reversed.append(Vector3(point.x,point.y,-point.z))
    var tested: Dictionary={}
    for vertex in logistic_raw_vertices_v94(part.mesh):
        if tested.has(vertex):
            continue
        tested[vertex]=true
        var p: Vector3=relative*vertex
        if not bounds.has_point(p):
            continue
        var front: float=-logistic_shell_z_v94(reversed,p.x,p.y)
        var back: float=logistic_shell_z_v94(raw,p.x,p.y)
        if is_finite(front) and is_finite(back) and p.z>front+0.001 and p.z<back-0.001:
            print("V95 sampled thigh penetration %s/%s %s"%[part.name,thigh.name,p])
            return false
    return true

func check_logistic_canteen_motion_v95(model: Node3D)->void:
    var bottles: Array[MeshInstance3D]=[]
    var thighs: Array[MeshInstance3D]=[]
    var anchors: Array[Transform3D]=[]
    for side in [-1,1]:
        var part: MeshInstance3D=model.find_child("V4_CantimploraSuministro_%d"%side,true,false) as MeshInstance3D
        var thigh: MeshInstance3D=model.find_child("V2_MusloTaper_%d"%side,true,false) as MeshInstance3D
        if part==null or thigh==null or not part.mesh is ArrayMesh or not thigh.mesh is ArrayMesh:
            check(false,"V95 posed physical meshes are required")
            return
        bottles.append(part)
        thighs.append(thigh)
        anchors.append(part.transform)
    var palette: Array=bottles[0].get_meta(Sculpt.STAGE_MATS,[])
    check(palette.size()==5,"V95 five reversible damage materials")
    if palette.size()!=5:
        return
    for action in ["idle","move","run","work","aim","attack","hit_bullet"]:
        for phase in [0.0,0.25,0.5,0.75,1.0]:
            check(Models.pose_model("infantry_logistic",model,action,phase),"V95 real motion "+action)
            for i in range(bottles.size()):
                check(bottles[i].transform.is_equal_approx(anchors[i]) and canteen_thigh_clear_v95(bottles[i],thighs[i]),"V95 bottle stays anchored without sampled thigh penetration "+action+" "+str(phase))
    for stage in range(1,5):
        check(Rig.set_damage(model,stage) and Models.pose_model("infantry_logistic",model,"move",0.25),"V95 persistent damage stage "+str(stage))
        for i in range(bottles.size()):
            check(bottles[i].material_override==palette[stage] and bottles[i].transform.is_equal_approx(anchors[i]),"V95 exact staged canteen material and anchor")
    Models.restore_model_pose("infantry_logistic",model)
    check(Rig.damage_stage(model)==0 and bottles[0].material_override==palette[0] and bottles[1].material_override==palette[0],"V95 clean restoration")

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))==OK,"QA folder")
    var view:=SubViewport.new()
    view.size=Vector2i(840,700)
    view.own_world_3d=true
    view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    root.add_child(view)
    var world:=WorldEnvironment.new()
    var env:=Environment.new()
    env.background_mode=Environment.BG_COLOR
    env.background_color=Color("#202e38")
    env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color=Color.WHITE
    env.ambient_light_energy=0.8
    world.environment=env
    view.add_child(world)
    var light:=DirectionalLight3D.new()
    light.rotation_degrees=Vector3(-40,25,0)
    light.light_energy=1.2
    view.add_child(light)
    var camera:=Camera3D.new()
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    view.add_child(camera)
    camera.make_current()
    # The exact published V94.5 factory is the baseline. Never alter it.
    for faction in range(8):
        var model: Node3D=Models.build_studio_infantry(ROLE,faction,13)
        check(model!=null,"published V94.5 source faction %d"%faction)
        if model==null:
            continue
        view.add_child(model)
        Models.restore_model_pose(ROLE,model)
        var left: MeshInstance3D=model.find_child("V4_CantimploraSuministro_-1",true,false) as MeshInstance3D
        var right: MeshInstance3D=model.find_child("V4_CantimploraSuministro_1",true,false) as MeshInstance3D
        check(left!=null and right!=null and Pack.logistic_pack_visible_v94(model),"exact original rear kit")
        if left==null or right==null:
            model.free()
            continue
        var center: Vector3=(left.global_position+right.global_position)*0.5
        if faction in [0,5]:
            await capture(view,camera,model,"baseline_f%d"%faction,center)
        var before: Dictionary=snapshot(model)
        if faction==0:
            # The second support cannot partially replace the first canteen.
            var module: MeshInstance3D=model.find_child("V4_ModuloSuministro_1",true,false) as MeshInstance3D
            if module!=null:
                var saved: Mesh=module.mesh
                module.mesh=BoxMesh.new()
                check(not Candidate.apply_candidate(model),"invalid second support rejected")
                check(left.mesh is CylinderMesh and not model.has_meta(Candidate.LOGISTIC_CANTEEN_V95),"atomic preflight")
                module.mesh=saved
                check(snapshot(model)==before,"invalid mount leaves baseline unchanged")
            else:
                check(false,"negative control support exists")
            check(Rig.set_damage(model,2),"set damaged negative control")
            var damaged: Dictionary=snapshot(model)
            check(not Candidate.apply_candidate(model) and snapshot(model)==damaged,"refuses non-clean model without mutation")
            Models.restore_model_pose(ROLE,model)
            check(Rig.damage_stage(model)==0 and left.mesh is CylinderMesh and right.mesh is CylinderMesh,"clean baseline restored")
            before=snapshot(model)
        check(Candidate.apply_candidate(model),"apply V95 candidate faction %d"%faction)
        if not Candidate.candidate_visible(model):
            check(false,"candidate must pass physical and staged receipt")
            model.free()
            continue
        unchanged_except_canteens(model,before)
        check_logistic_canteens_v95(model,ROLE,faction,true)
        if faction in [0,5]:
            # Identical camera target and view as the baseline, not recentered.
            await capture(view,camera,model,"candidate_f%d"%faction,center)
        check(not Candidate.apply_candidate(model),"duplicate application refused")
        check_logistic_canteen_motion_v95(model)
        check(Candidate.candidate_visible(model),"receipt after all motions and restored damage")
        # Real live switch, on the exact same model at clean and damaged
        # states. Keep every non-canteen resource and local transform.
        var original_left: Mesh=before.keys().filter(func(k): return str(k).ends_with("V4_CantimploraSuministro_-1")).map(func(k): return before[k][0])[0]
        check(Candidate.set_live_candidate(model,false),"restore exact original live canteens")
        check(left.mesh==original_left and not left.has_meta(Sculpt.STAGE_MATS) and not model.has_meta(Candidate.LOGISTIC_CANTEEN_V95),"original resource and metadata restored")
        check(Rig.set_damage(model,3) and Models.pose_model(ROLE,model,"idle",0.0),"damaged live baseline")
        var live_baseline: Dictionary=snapshot(model)
        check(Candidate.set_live_candidate(model,true) and Candidate.candidate_visible(model) and Rig.damage_stage(model)==3,"enable V95 on same damaged model")
        unchanged_except_canteens(model,live_baseline)
        check(Candidate.set_live_candidate(model,true),"same-revision enable is idempotent")
        check(Candidate.set_live_candidate(model,false) and snapshot(model)==live_baseline and Rig.damage_stage(model)==3,"damaged live baseline exactly restored")
        check(Candidate.set_live_candidate(model,false),"same-revision disable is idempotent")
        Models.restore_model_pose(ROLE,model)
        check(Candidate.set_live_candidate(model,true) and Candidate.candidate_visible(model),"reenable clean candidate for remaining controls")
        if faction==0:
            var anchor: Transform3D=left.transform
            left.position.y-=0.1
            check(not Candidate.candidate_visible(model),"detached real mesh rejected")
            left.transform=anchor
            left.visible=false
            check(not Candidate.candidate_visible(model),"hidden canteen rejected")
            left.visible=true
            check(Candidate.candidate_visible(model),"exact restored receipt")
        model.free()
        for lod in [8,13]:
            var tactical: Node3D=Models.build(ROLE,faction,true,lod)
            check(tactical!=null,"tactical factory LOD%d"%lod)
            if tactical!=null:
                var original: Dictionary=snapshot(tactical)
                check(not Candidate.apply_candidate(tactical) and snapshot(tactical)==original,"tactical model never altered")
                tactical.free()
        var low: Node3D=Models.build_studio_infantry(ROLE,faction,8)
        check(low!=null,"published low LOD")
        if low!=null:
            var original: Dictionary=snapshot(low)
            check(not Candidate.apply_candidate(low) and snapshot(low)==original,"Studio LOD8 never altered")
            low.free()
    for role in ["line","infantry_commando","infantry_sniper","infantry_engineer","infantry_medic"]:
        var other: Node3D=Models.build_studio_infantry(role,0,13)
        check(other!=null,"other Studio role "+role)
        if other!=null:
            var original: Dictionary=snapshot(other)
            check(not Candidate.apply_candidate(other) and snapshot(other)==original,"other role unmodified "+role)
            other.free()
    view.free()
    if errors==0:
        print("PASS LOGISTIC STUDIO V95 CANDIDATE: %d checks"%checks)
    else:
        push_error("FAIL LOGISTIC STUDIO V95 CANDIDATE: %d of %d checks"%[errors,checks])
    quit(0 if errors==0 else 1)
