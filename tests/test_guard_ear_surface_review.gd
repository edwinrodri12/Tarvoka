extends "res://tests/test_guard_curved_visor_review.gd"
const Ear=preload("res://scripts/ui/InfantryGuardEarSurfaceReview.gd")
const HeadComparison=preload("res://scripts/ui/InfantryGuardHeadComparison.gd")
const LowerBody=preload("res://scripts/ui/InfantryGuardLowerBodyReview.gd")
const EAR_OUT: String="res://build/qa/guard-ear-surface-review"

func _normal_proof(before: ArrayMesh,after: ArrayMesh)->Dictionary:
    if before.get_faces()!=after.get_faces():
        return {}
    if before.get_aabb()!=after.get_aabb():
        return {}
    var old_arrays: Array=before.surface_get_arrays(0)
    var new_arrays: Array=after.surface_get_arrays(0)
    for channel in range(Mesh.ARRAY_MAX):
        if channel not in [Mesh.ARRAY_NORMAL,Mesh.ARRAY_TANGENT] and old_arrays[channel]!=new_arrays[channel]:
            return {}
    var a: PackedVector3Array=old_arrays[Mesh.ARRAY_NORMAL]
    var b: PackedVector3Array=new_arrays[Mesh.ARRAY_NORMAL]
    var faces: PackedVector3Array=new_arrays[Mesh.ARRAY_VERTEX]
    var basis: PackedFloat32Array=new_arrays[Mesh.ARRAY_TANGENT]
    if a.size()!=b.size() or b.size()!=faces.size() or basis.size()!=4*faces.size():
        return {}
    var changed: int=0
    var seams: Dictionary={}
    var min_dot: float=1.0
    var max_tangent_dot: float=0.0
    for i in range(b.size()):
        var offset: int=int(i/3)*3
        var n: Vector3=(faces[offset+2]-faces[offset]).cross(faces[offset+1]-faces[offset]).normalized()
        if not b[i].is_finite() or absf(b[i].length()-1.0)>1e-4 or b[i].dot(n)<Ear.COS_LIMIT-1e-5:
            return {}
        var tangent:=Vector3(basis[4*i],basis[4*i+1],basis[4*i+2])
        var orthogonality: float=absf(tangent.dot(b[i]))
        if not tangent.is_finite() or not is_finite(basis[4*i+3]) or absf(tangent.length()-1.0)>0.0002 or orthogonality>0.001 or absf(absf(basis[4*i+3])-1.0)>0.0001:
            return {}
        max_tangent_dot=maxf(max_tangent_dot,orthogonality)
        min_dot=minf(min_dot,b[i].dot(n))
        if not a[i].is_equal_approx(b[i]):
            changed+=1
        var existing: Array=seams.get(faces[i],[])
        existing.append(b[i])
        seams[faces[i]]=existing
    var hard: int=0
    var smooth: int=0
    for point in seams:
        var normals: Array=seams[point]
        var min_pair: float=1.0
        for x in normals:
            for y in normals:
                min_pair=minf(min_pair,(x as Vector3).dot(y))
        if min_pair<0.80:
            hard+=1
        elif min_pair>0.9999:
            smooth+=1
    return {"changed_normals":changed,"hard_vertices":hard,"smooth_vertices":smooth,"minimum_face_dot":min_dot,"exact_render_geometry":true,"max_tangent_dot":max_tangent_dot}

func _capture_ear(view: SubViewport,label: String)->PackedByteArray:
    for i in range(2):
        await process_frame
        await RenderingServer.frame_post_draw
    var im: Image=view.get_texture().get_image()
    if im==null or im.is_empty():
        check(false,"missing render")
        return PackedByteArray()
    im.convert(Image.FORMAT_RGBA8)
    check(im.save_png(EAR_OUT+"/"+label+".png")==OK,"actual capture "+label)
    return im.get_data()

func _press_head(studio: Control)->void:
    var found: Array[Button]=[]
    for node in studio._guard_grip_panel.find_children("*","Button",true,false):
        var button: Button=node as Button
        if button.text=="Casco curvo · comparar":
            found.append(button)
    check(found.size()==1,"single actual head comparison button")
    if found.size()==1:
        found[0].pressed.emit()

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(EAR_OUT))==OK,"output")
    check(Ear.finish(null)==null,"null mesh rejected")
    var rows: Array[Dictionary]=[]
    for faction in range(8):
        var actor: Node3D=Models.build("line",faction,true,8)
        root.add_child(actor)
        check(not Ear.apply(actor),"base excluded")
        if not Grip.apply(actor) or not Shoulder.apply(actor) or not Equipment.apply(actor) or not Face.apply(actor):
            check(false,"prerequisites")
            actor.free()
            continue
        var invalid: MeshInstance3D=actor.find_child(Face.EAR%1,true,false) as MeshInstance3D
        var saved: Mesh=invalid.mesh
        invalid.mesh=BoxMesh.new()
        var bad: Dictionary=_state(actor)
        check(not Ear.apply(actor) and _state(actor)==bad and not actor.has_meta(Ear.FLAG),"late malformed ear atomic")
        invalid.mesh=saved
        var old: Dictionary=_state(actor)
        var old_triangles: int=_visible_triangles(actor)
        var old_meshes: Dictionary={}
        for side in [-1,1]:
            var part: MeshInstance3D=actor.find_child(Face.EAR%side,true,false) as MeshInstance3D
            old_meshes[part.name]=part.mesh
        if faction==0:
            var source: ArrayMesh=old_meshes[Face.EAR%-1] as ArrayMesh
            var arrays: Array=source.surface_get_arrays(0)
            var positions: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
            check(positions!=source.get_faces(),"actual source distinguishes render and collision coordinates")
            var changed_inside_cell: bool=false
            var snap:=Vector3.ONE*0.0001
            for i in range(positions.size()):
                var moved: Vector3=positions[i]+Vector3(0,0.000001,0)
                if moved!=positions[i] and moved.snapped(snap)==positions[i].snapped(snap):
                    positions[i]=moved
                    changed_inside_cell=true
                    break
            check(changed_inside_cell,"sub-collision-grid perturbation constructed")
            arrays[Mesh.ARRAY_VERTEX]=positions
            var perturbed:=ArrayMesh.new()
            perturbed.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
            perturbed.surface_set_material(0,source.surface_get_material(0))
            perturbed.surface_set_name(0,source.surface_get_name(0))
            check(perturbed.get_faces()==source.get_faces() and not Ear.same_render_geometry(source,perturbed),"snapped geometry equality cannot certify render positions")
        if not Ear.apply(actor):
            check(false,"apply smooth ear surface")
            actor.free()
            continue
        var next: Dictionary=_state(actor)
        check(old.size()==next.size() and not Ear.apply(actor) and _state(actor)==next,"no duplicate application")
        var parts: Array[Dictionary]=[]
        for key in old:
            if old[key]==next[key]:
                continue
            var part: MeshInstance3D=actor.get_node(NodePath(key)) as MeshInstance3D
            check(old_meshes.has(part.name),"only two ears changed")
            if not old_meshes.has(part.name):
                continue
            for field in ["material","transform","parent","visible"]:
                check(old[key][field]==next[key][field],"preserve "+field)
            check(Face._same_bounds(old[key]["bounds"],next[key]["bounds"]),"exact bounds")
            var proof: Dictionary=_normal_proof(old_meshes[part.name],part.mesh)
            check(proof.get("changed_normals",0)>0 and proof.get("smooth_vertices",0)>0 and proof.get("hard_vertices",0)>0,"actual smooth sidewalls and rigid seams")
            parts.append(proof)
        check(parts.size()==2 and _visible_triangles(actor)==old_triangles,"zero new triangles")
        var poses: int=0
        for kind in ["idle","move","aim","attack","capture","damage"]:
            for phase in [0.0,0.375,1.0]:
                for heading in [Vector2i(0,-1),Vector2i(1,0)]:
                    check(Models.pose_model("line",actor,kind,phase,heading),"actual pose")
                    var e: Dictionary=_error(actor)
                    check(e.get("wrist",1.0)<1e-5 and e.get("elbow",1.0)<1e-5,"same grip")
                    poses+=1
        for stage in range(5):
            check(Family.set_damage(actor,stage),"damage")
            for side in [-1,1]:
                var p: MeshInstance3D=actor.find_child(Face.EAR%side,true,false) as MeshInstance3D
                check(p.mesh.get_instance_id()==next[str(actor.get_path_to(p))]["mesh"],"normal resource retained")
        rows.append({"faction":faction,"poses":poses,"damage_stages":5,"changed_parts":parts.size(),"triangle_delta":0,"normal_proof":parts})
        actor.free()
    root.size=Vector2i(1280,720)
    var scene: PackedScene=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    if scene==null:
        quit(1)
        return
    var studio: Control=scene.instantiate() as Control
    root.add_child(studio)
    await process_frame
    studio.call("_studio_jump_category",0)
    studio.call("_studio_select_tab",1)
    studio.call("_display_role","line")
    check(studio.call("_guard_grip_compare",true,true,true,true,true,true,2),"actual native mask")
    studio.call("_infantry_review_focus",true)
    var actor: Node3D=studio.model_root
    check(studio._guard_face_focus,"actual focused LOD8 actor")
    var view: SubViewport=studio.preview
    studio.call("_infantry_review_look",225.0,"oblique")
    var original_pixels: PackedByteArray=await _capture_ear(view,"comparison_original")
    var original_state: Dictionary=_state(actor)
    var original_triangles: int=_visible_triangles(actor)
    var camera_before: Transform3D=studio.camera.global_transform
    var zoom_before: float=studio.camera.size
    var reflection: MeshInstance3D=actor.find_child(Curved.REFLECTION,true,false) as MeshInstance3D
    var original_reflection: Mesh=reflection.mesh
    reflection.mesh=null
    var bad: Dictionary=_state(actor)
    check(not HeadComparison.select(actor,true) and _state(actor)==bad and not actor.has_meta(HeadComparison.BANK),"late reflection rejects cold selection atomically")
    reflection.mesh=original_reflection
    _press_head(studio)
    check(HeadComparison.active(actor) and studio.model_root==actor and studio.preview==view and studio._guard_face_focus,"real connected head comparison preserves actor and focus")
    var candidate_state: Dictionary=_state(actor)
    check(_visible_triangles(actor)==original_triangles+124 and not reflection.visible,"actual +124 triangles and highlight hidden")
    var candidate_pixels: PackedByteArray=await _capture_ear(view,"comparison_candidate")
    var comparison_proof: Dictionary=_pixel_proof(original_pixels,candidate_pixels,view.size,_head_rect(actor,studio.camera,view.size))
    check(_pixel_gate(comparison_proof),"actual localized combined head change")
    check(HeadComparison.select(actor,true) and _state(actor)==candidate_state,"active selection no-op")
    check(LowerBody.select(actor,true) and HeadComparison.active(actor),"activate lower body with curved head")
    var both_state: Dictionary=_state(actor)
    check(HeadComparison.select(actor,false) and actor.has_meta(LowerBody.FLAG),"restore head with lower body active")
    check(HeadComparison.select(actor,true) and _state(actor)==both_state,"warm head with active lower body retains exact resources")
    check(LowerBody.select(actor,false) and _state(actor)==candidate_state and HeadComparison.active(actor),"restore lower body independently")
    reflection.show()
    var invalid_active: Dictionary=_state(actor)
    check(not HeadComparison.select(actor,false) and _state(actor)==invalid_active and HeadComparison.active(actor),"late visibility corruption rejected atomically")
    reflection.hide()
    for variant in [0,1,2]:
        check(studio.call("_guard_grip_compare",true,true,true,true,true,true,variant),"actual facial swap with curved head")
        check(studio.model_root==actor and HeadComparison.active(actor) and studio._guard_face_focus,"curved head remains active")
    check(_state(actor)==candidate_state,"exact combined candidate after facial swaps")
    _press_head(studio)
    check(not HeadComparison.active(actor) and _state(actor)==original_state and reflection.visible,"restore original resources and reflection")
    var restored_pixels: PackedByteArray=await _capture_ear(view,"comparison_restored")
    check(restored_pixels==original_pixels,"exact original raster restored")
    _press_head(studio)
    check(HeadComparison.active(actor) and _state(actor)==candidate_state,"warm candidate exact resources")
    var warm_pixels: PackedByteArray=await _capture_ear(view,"comparison_warm")
    check(warm_pixels==candidate_pixels,"warm candidate exact raster")
    _press_head(studio)
    var final_pixels: PackedByteArray=await _capture_ear(view,"comparison_final")
    var comparison_ok: bool=studio.model_root==actor and studio.preview==view and studio._guard_face_focus and studio.camera.global_transform==camera_before and studio.camera.size==zoom_before and _state(actor)==original_state and final_pixels==original_pixels
    check(comparison_ok,"exact final camera, resources and raster")
    check(Curved.apply(actor),"actual optional curved visor baseline")
    studio.call("_infantry_review_look",225.0,"oblique")
    var before_front: PackedByteArray=await _capture_ear(view,"front_previous")
    var size: Vector2i=view.size
    var front_rect: Rect2i=_head_rect(actor,studio.camera,size)
    studio.call("_infantry_review_look",270.0,"side")
    var before_side: PackedByteArray=await _capture_ear(view,"side_previous")
    var side_rect: Rect2i=_head_rect(actor,studio.camera,size)
    check(Ear.apply(actor),"actual Studio ear finish")
    studio.call("_infantry_review_look",225.0,"oblique")
    var after_front: PackedByteArray=await _capture_ear(view,"front_candidate")
    studio.call("_infantry_review_look",270.0,"side")
    var after_side: PackedByteArray=await _capture_ear(view,"side_candidate")
    var proof: Dictionary={"front":_pixel_proof(before_front,after_front,size,front_rect),"side":_pixel_proof(before_side,after_side,size,side_rect)}
    check(studio.preview==view and studio.model_root==actor and _pixel_gate(proof["front"]) and _pixel_gate(proof["side"]),"localized actual normal differences")
    studio.free()
    var file: FileAccess=FileAccess.open(EAR_OUT+"/receipt.json",FileAccess.WRITE)
    if file==null:
        check(false,"receipt")
    else:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"failures":failures,"pixel_proof":proof,"comparison_proof":comparison_proof,"comparison_restored":comparison_ok,"scope":"optional reversible head and ear shading; no public route"},"  "))
        file.close()
    if failures>0:
        quit(1)
    else:
        print("PASS GUARD EAR SURFACE REVIEW")
        quit(0)
