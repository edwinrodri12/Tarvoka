extends "res://tests/test_guard_ear_surface_review.gd"
const SurfaceReview=preload("res://scripts/ui/InfantryGuardMaskSurfaceReview.gd")
const SURFACE_OUT: String="res://build/qa/guard-mask-surface-review"
const MaskShellReview=preload("res://scripts/ui/InfantryGuardShellComparison.gd")

func _mask_normal_proof(old: ArrayMesh,next: ArrayMesh)->Dictionary:
    if old.get_faces()!=next.get_faces() or old.get_aabb()!=next.get_aabb():
        return {}
    var a: Array=old.surface_get_arrays(0)
    var b: Array=next.surface_get_arrays(0)
    for channel in range(Mesh.ARRAY_MAX):
        if channel not in [Mesh.ARRAY_NORMAL,Mesh.ARRAY_TANGENT] and a[channel]!=b[channel]:
            return {}
    if (old.surface_get_format(0)&(Mesh.ARRAY_FORMAT_TEX_UV|Mesh.ARRAY_FORMAT_TEX_UV2|Mesh.ARRAY_FORMAT_INDEX))!=0:
        return {}
    var faces: PackedVector3Array=b[Mesh.ARRAY_VERTEX]
    var tangents: PackedFloat32Array=b[Mesh.ARRAY_TANGENT]
    if faces.size()!=next.get_faces().size() or tangents.size()!=4*faces.size():
        return {}
    var before: PackedVector3Array=a[Mesh.ARRAY_NORMAL]
    var after: PackedVector3Array=b[Mesh.ARRAY_NORMAL]
    var changed: int=0
    var minimum: float=1.0
    var max_tangent_dot: float=0.0
    for i in range(faces.size()):
        var offset: int=int(i/3)*3
        var n: Vector3=(faces[offset+2]-faces[offset]).cross(faces[offset+1]-faces[offset]).normalized()
        if not after[i].is_finite() or absf(after[i].length()-1.0)>1e-4 or after[i].dot(n)<SurfaceReview.MIN_FACE_DOT-1e-5:
            return {}
        var tangent:=Vector3(tangents[4*i],tangents[4*i+1],tangents[4*i+2])
        var alignment: float=absf(after[i].dot(tangent))
        if not tangent.is_finite() or absf(tangent.length()-1.0)>0.0002 or alignment>0.001 or not is_finite(tangents[4*i+3]) or absf(absf(tangents[4*i+3])-1.0)>0.0001:
            return {}
        max_tangent_dot=maxf(max_tangent_dot,alignment)
        if not after[i].is_equal_approx(before[i]):
            changed+=1
        minimum=minf(minimum,after[i].dot(n))
    if changed==0:
        return {}
    return {"triangles":int(faces.size()/3),"changed_normals":changed,"minimum_face_dot":minimum,"max_tangent_dot":max_tangent_dot,"same_geometry":true}

# All coordinates are in the actual shared head rig. These source sections
# are convex: a beveled box and parallel, homothetic octagonal plate rings.
# Their planar cross-sections therefore admit a convex-hull reconstruction.
func _head_faces(part: MeshInstance3D)->PackedVector3Array:
    # Independent contact audit also uses exact rendering coordinates.
    var faces: PackedVector3Array=part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
    for i in range(faces.size()):
        faces[i]=part.transform*faces[i]
    return faces

func _section(faces: PackedVector3Array,y: float)->PackedVector2Array:
    var points:=PackedVector2Array()
    for i in range(0,faces.size(),3):
        for j in range(3):
            var a: Vector3=faces[i+j]
            var b: Vector3=faces[i+(j+1)%3]
            if absf(a.y-b.y)<=1e-8 or y<minf(a.y,b.y) or y>maxf(a.y,b.y):
                continue
            var v: Vector3=a.lerp(b,(y-a.y)/(b.y-a.y))
            var xy:=Vector2(v.x,v.z)
            if not points.has(xy):
                points.append(xy)
    if points.size()<3:
        return PackedVector2Array()
    var hull: PackedVector2Array=Geometry2D.convex_hull(points)
    if hull.size()>1 and hull[0]==hull[hull.size()-1]:
        hull.remove_at(hull.size()-1)
    return hull

func _polygon_area(poly: PackedVector2Array)->float:
    var twice: float=0.0
    for i in range(poly.size()):
        twice+=poly[i].cross(poly[(i+1)%poly.size()])
    return absf(twice)*0.5

func _contact_proof(actor: Node3D)->Dictionary:
    var chin: MeshInstance3D=actor.find_child(Jaw.CHIN,true,false) as MeshInstance3D
    var a: PackedVector3Array=_head_faces(chin)
    var a_low: float=INF
    var a_high: float=-INF
    for p in a:
        a_low=minf(a_low,p.y)
        a_high=maxf(a_high,p.y)
    var rows: Array[Dictionary]=[]
    for side in [-1,1]:
        var cheek: MeshInstance3D=actor.find_child(Jaw.CHEEK%side,true,false) as MeshInstance3D
        var b: PackedVector3Array=_head_faces(cheek)
        var b_low: float=INF
        var b_high: float=-INF
        for p in b:
            b_low=minf(b_low,p.y)
            b_high=maxf(b_high,p.y)
        var low: float=maxf(a_low,b_low)
        var high: float=minf(a_high,b_high)
        if high-low<0.05:
            return {}
        var areas: Array[float]=[]
        var positive: int=0
        for slice in range(1,12):
            var y: float=lerpf(low,high,float(slice)/12.0)
            var pa: PackedVector2Array=_section(a,y)
            var pb: PackedVector2Array=_section(b,y)
            if pa.size()<3 or pb.size()<3:
                return {}
            var area: float=0.0
            for poly in Geometry2D.intersect_polygons(pa,pb):
                area+=_polygon_area(poly)
            if not is_finite(area):
                return {}
            areas.append(area)
            if area>0.0001:
                positive+=1
        if positive<10 or areas[5]<0.003:
            return {}
        rows.append({"side":side,"overlap_height":high-low,"positive_slices":positive,"areas":areas})
    for i in range(11):
        if absf(float(rows[0]["areas"][i])-float(rows[1]["areas"][i]))>1e-5:
            return {}
    return {"slices_per_side":11,"rows":rows}

func _surface_capture(view: SubViewport,label: String)->PackedByteArray:
    for i in range(2):
        await process_frame
        await RenderingServer.frame_post_draw
    var im: Image=view.get_texture().get_image()
    if im==null or im.is_empty():
        check(false,"missing real mask frame")
        return PackedByteArray()
    im.convert(Image.FORMAT_RGBA8)
    check(im.save_png(SURFACE_OUT+"/"+label+".png")==OK,"capture "+label)
    return im.get_data()

func _press_mask_surface(studio: Control)->void:
    _press_mask_control(studio,"Acabado de máscara · comparar")

func _press_mask_control(studio: Control,label: String)->void:
    var found: Array[Button]=[]
    for node in studio._guard_grip_panel.find_children("*","Button",true,false):
        var button: Button=node as Button
        if button.text==label:
            found.append(button)
    check(found.size()==1,"single actual comparison button: "+label)
    if found.size()==1:
        found[0].pressed.emit()

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SURFACE_OUT))==OK,"output")
    check(SurfaceReview.finish(null,true)==null,"reject invalid source")
    # The engine's fallback vector is antiparallel for (1,1,-1).
    # Exercise both signs and every diagonal/cardinal direction.
    for x in [-1.0,0.0,1.0]:
        for y in [-1.0,0.0,1.0]:
            for z in [-1.0,0.0,1.0]:
                var n:=Vector3(x,y,z).normalized()
                if n==Vector3.ZERO:
                    continue
                var tangent: Vector3=SurfaceReview._safe_tangent(n)
                check(tangent.is_finite() and absf(tangent.length()-1.0)<0.0001 and absf(tangent.dot(n))<0.0001,"stable diagonal and cardinal tangent")
    var rows: Array[Dictionary]=[]
    for faction in range(8):
        var actor: Node3D=Models.build("line",faction,true,8)
        root.add_child(actor)
        check(not SurfaceReview.select(actor,true),"exclude uncertified baseline")
        if not Grip.apply(actor) or not Shoulder.apply(actor) or not Equipment.apply(actor) or not Face.apply(actor) or not Jaw.apply(actor) or not Mask.apply(actor):
            check(false,"certified mask prerequisites")
            actor.free()
            continue
        var original: Dictionary=_state(actor)
        var contact: Dictionary=_contact_proof(actor)
        check(not contact.is_empty(),"actual bilateral chin and cheek overlap")
        var original_meshes: Array[ArrayMesh]=[]
        for label in SurfaceReview.LABELS:
            var p: MeshInstance3D=actor.find_child(label,true,false) as MeshInstance3D
            original_meshes.append(p.mesh as ArrayMesh)
        if faction==0:
            var distinct_render_vertices: bool=false
            for source in original_meshes:
                var positions: PackedVector3Array=source.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
                if positions!=source.get_faces():
                    distinct_render_vertices=true
            check(distinct_render_vertices,"actual renderer vertices differ from snapped collision mesh")
            var indexed_arrays: Array=original_meshes[0].surface_get_arrays(0)
            var indices:=PackedInt32Array()
            for i in range(original_meshes[0].get_faces().size()):
                indices.append(i)
            indexed_arrays[Mesh.ARRAY_INDEX]=indices
            var indexed:=ArrayMesh.new()
            indexed.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,indexed_arrays)
            check(SurfaceReview.finish(indexed,true)==null,"reject unsupported indexed layout")
            var uv_arrays: Array=original_meshes[0].surface_get_arrays(0)
            var uv:=PackedVector2Array()
            uv.resize(original_meshes[0].get_faces().size())
            uv_arrays[Mesh.ARRAY_TEX_UV]=uv
            var textured:=ArrayMesh.new()
            textured.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,uv_arrays)
            check(SurfaceReview.finish(textured,true)==null,"reject authored UV even with valid geometry")
            var broken_arrays: Array=original_meshes[0].surface_get_arrays(0)
            var ns: PackedVector3Array=broken_arrays[Mesh.ARRAY_NORMAL]
            var ts:=PackedFloat32Array()
            ts.resize(ns.size()*4)
            for i in range(ns.size()):
                # Deliberately parallel, not a valid tangent basis.
                ts[4*i]=ns[i].x
                ts[4*i+1]=ns[i].y
                ts[4*i+2]=ns[i].z
                ts[4*i+3]=1.0
            broken_arrays[Mesh.ARRAY_TANGENT]=ts
            var broken_basis:=ArrayMesh.new()
            broken_basis.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,broken_arrays)
            var repaired: ArrayMesh=SurfaceReview.finish(broken_basis,true)
            check(repaired!=null and not _mask_normal_proof(broken_basis,repaired).is_empty(),"repair derived tangent singularity without geometry change")
        var last: MeshInstance3D=actor.find_child(SurfaceReview.LABELS[2],true,false) as MeshInstance3D
        last.hide()
        var malformed: Dictionary=_state(actor)
        check(not SurfaceReview.select(actor,true) and _state(actor)==malformed and not actor.has_meta(SurfaceReview.FLAG+"_bank"),"atomic invalid last cheek")
        last.show()
        var count: int=_visible_triangles(actor)
        if not SurfaceReview.select(actor,true):
            check(false,"apply actual mask shading")
            actor.free()
            continue
        var candidate: Dictionary=_state(actor)
        var normal_proof: Array[Dictionary]=[]
        var changes: int=0
        for key in original:
            if original[key]!=candidate[key]:
                changes+=1
                var p: MeshInstance3D=actor.get_node(NodePath(key)) as MeshInstance3D
                var index: int=SurfaceReview.LABELS.find(str(p.name))
                check(index>=0,"only mask plates")
                if index>=0:
                    var proof: Dictionary=_mask_normal_proof(original_meshes[index],p.mesh as ArrayMesh)
                    check(not proof.is_empty(),"only normal and derived tangent basis changed")
                    normal_proof.append(proof)
                for field in ["material","transform","visible","parent","bounds"]:
                    check(original[key][field]==candidate[key][field],"preserve "+field)
        check(changes==3 and normal_proof.size()==3 and _visible_triangles(actor)==count and original.size()==candidate.size(),"zero triangle or node cost")
        check(_contact_proof(actor)==contact,"exact physical contact unchanged by shading")
        check(SurfaceReview.select(actor,false) and _state(actor)==original,"exact cold restore")
        check(SurfaceReview.select(actor,true) and _state(actor)==candidate,"exact warm reuse")
        var poses: int=0
        for kind in ["idle","move","aim","attack","capture","damage"]:
            for phase in [0.0,0.375,1.0]:
                for heading in [Vector2i(0,-1),Vector2i(1,0)]:
                    check(Models.pose_model("line",actor,kind,phase,heading),"real pose")
                    var e: Dictionary=_error(actor)
                    check(e.get("wrist",1.0)<1e-5 and e.get("elbow",1.0)<1e-5,"grip unchanged")
                    poses+=1
        for stage in range(5):
            check(Family.set_damage(actor,stage),"damage stage")
            for label in SurfaceReview.LABELS:
                var p: MeshInstance3D=actor.find_child(label,true,false) as MeshInstance3D
                check(p.mesh.get_instance_id()==candidate[str(actor.get_path_to(p))]["mesh"],"retain mesh during damage")
        rows.append({"faction":faction,"poses":poses,"damage_stages":5,"changed_parts":changes,"triangle_delta":0,"normal_proof":normal_proof,"contact":contact})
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
    check(studio.call("_guard_grip_compare",true,true,true,true,true,true,2),"actual mask baseline")
    studio.call("_infantry_review_focus",true)
    var actor: Node3D=studio.model_root
    var view: SubViewport=studio.preview
    _press_mask_control(studio,"Casco curvo · comparar")
    _press_mask_control(studio,"Biselado inferior · comparar")
    _press_mask_control(studio,"Carcasa y cuello · comparar")
    check(HeadComparison.active(actor),"actual curved helmet")
    check(actor.has_meta(LowerBody.FLAG),"actual lower-body comparison")
    check(MaskShellReview.active(actor),"actual rounded shell and collar")
    studio.call("_infantry_review_look",225.0,"oblique")
    var original: Dictionary=_state(actor)
    var base_evidence: Dictionary=studio.call("_guard_mask_surface_evidence")
    check(base_evidence.get("active",true)==false and base_evidence.get("parts",[]).size()==3,"read-only original mask evidence")
    var front: PackedByteArray=await _surface_capture(view,"comparison_original")
    var region: Rect2i=_head_rect(actor,studio.camera,view.size)
    var camera: Transform3D=studio.camera.global_transform
    var zoom: float=studio.camera.size
    # Warm the original three-variant cache without altering the selected mask.
    check(studio.call("_guard_grip_compare",true,true,true,true,true,true,1),"warm jaw")
    check(studio.call("_guard_grip_compare",true,true,true,true,true,true,0),"warm protection")
    check(studio.call("_guard_grip_compare",true,true,true,true,true,true,2),"restore cached mask")
    check(_state(actor)==original,"warm original mask exact")
    var builds: int=studio._guard_face_cache_builds
    _press_mask_surface(studio)
    check(actor.has_meta(SurfaceReview.FLAG),"actual native mask finish control")
    var candidate: Dictionary=_state(actor)
    var active_evidence: Dictionary=studio.call("_guard_mask_surface_evidence")
    var evidence_valid: bool=active_evidence.get("active",false)==true and active_evidence.get("parts",[]).size()==3 and base_evidence.get("parts",[]).size()==3
    if evidence_valid:
        for i in range(3):
            var part: Dictionary=active_evidence["parts"][i]
            var prior: Dictionary=base_evidence["parts"][i]
            evidence_valid=evidence_valid and part["name"]==prior["name"] and part["mesh_id"]!=prior["mesh_id"] and part["material_id"]==prior["material_id"] and part["triangles"]==prior["triangles"]
    check(evidence_valid,"read-only candidate evidence from actual live meshes")
    var changed: PackedByteArray=await _surface_capture(view,"comparison_candidate")
    var independent: int=0
    for label in ["Carcasa y cuello · comparar","Casco curvo · comparar","Biselado inferior · comparar"]:
        _press_mask_control(studio,label)
        check(actor.has_meta(SurfaceReview.FLAG) and studio.call("_guard_mask_surface_evidence")==active_evidence,"other control preserves active mask "+label)
        _press_mask_control(studio,label)
        var exact_other: bool=_state(actor)==candidate and studio.call("_guard_mask_surface_evidence")==active_evidence and studio.model_root==actor and studio.preview==view and studio.camera.global_transform==camera and studio.camera.size==zoom
        check(exact_other,"independent warm return "+label)
        if exact_other:
            independent+=1
    var proof: Dictionary=_pixel_proof(front,changed,view.size,region)
    check(_pixel_gate(proof),"localized visible normal change")
    check(studio.call("_guard_grip_compare",true,true,true,true,true,true,2) and _state(actor)==candidate,"same variant retains valid overlay")
    var bank: Dictionary=SurfaceReview.original_meshes(actor)
    check(bank.size()==3,"base resources available without removing candidate")
    # Rejection of a malformed live resource must not silently remove shading.
    var cheek: MeshInstance3D=actor.find_child(Jaw.CHEEK%1,true,false) as MeshInstance3D
    var saved: Mesh=cheek.mesh
    cheek.mesh=BoxMesh.new()
    var malformed: Dictionary=_state(actor)
    check(not studio.call("_guard_grip_compare",true,true,true,true,true,true,1) and _state(actor)==malformed and actor.has_meta(SurfaceReview.FLAG),"corrupt live overlay rejects swap atomically")
    cheek.mesh=saved
    check(studio.call("_guard_grip_compare",true,true,true,true,true,true,1) and not actor.has_meta(SurfaceReview.FLAG),"valid jaw switch removes overlay")
    _press_mask_surface(studio)
    check(not actor.has_meta(SurfaceReview.FLAG),"mask control excluded in jaw")
    check(studio.call("_guard_grip_compare",true,true,true,true,true,true,0),"valid protection switch")
    check(studio.call("_guard_grip_compare",true,true,true,true,true,true,2) and _state(actor)==original,"base mask restored from ordinary face cache")
    check(studio._guard_face_cache_builds==builds and HeadComparison.active(actor) and actor.has_meta(LowerBody.FLAG) and MaskShellReview.active(actor),"no extra variant builds, independent controls retained")
    var restored: PackedByteArray=await _surface_capture(view,"comparison_restored")
    _press_mask_surface(studio)
    check(actor.has_meta(SurfaceReview.FLAG) and _state(actor)==candidate,"warm button reuses candidate resources")
    var warm: PackedByteArray=await _surface_capture(view,"comparison_warm")
    _press_mask_surface(studio)
    check(not actor.has_meta(SurfaceReview.FLAG) and _state(actor)==original,"final original resources")
    var final_frame: PackedByteArray=await _surface_capture(view,"comparison_final")
    var exact: bool=front==restored and front==final_frame and changed==warm and studio.model_root==actor and studio.preview==view and studio.camera.global_transform==camera and studio.camera.size==zoom
    check(exact,"exact actual return and warm raster")
    check(studio.call("_guard_mask_surface_evidence")==base_evidence,"read-only original evidence restored")
    _press_mask_surface(studio)
    check(actor.has_meta(SurfaceReview.FLAG),"active before specialist role change")
    var retired: WeakRef=weakref(actor)
    studio.call("_display_role","infantry_engineer")
    var specialist: Node3D=studio.model_root
    var specialist_state: Dictionary=_state(specialist)
    var stale_safe: bool=not specialist.has_meta(SurfaceReview.FLAG) and studio.call("_guard_mask_surface_evidence")=={}
    for label in ["Acabado de máscara · comparar","Carcasa y cuello · comparar","Casco curvo · comparar","Biselado inferior · comparar"]:
        var hidden: Button=null
        for node in studio._guard_grip_panel.find_children("*","Button",true,false):
            var button: Button=node as Button
            if button.text==label:
                hidden=button
                break
        if hidden==null or hidden.is_visible_in_tree():
            stale_safe=false
            continue
        hidden.pressed.emit()
        stale_safe=stale_safe and studio.model_root==specialist and _state(specialist)==specialist_state and not specialist.has_meta(SurfaceReview.FLAG)
    await process_frame
    await process_frame
    stale_safe=stale_safe and retired.get_ref()==null
    check(stale_safe,"specialist isolation and retired actor release")
    studio.call("_display_role","line")
    var reset: bool=studio.call("_studio_apply_guard_entry","proteccion") and not studio.model_root.has_meta(SurfaceReview.FLAG) and not MaskShellReview.active(studio.model_root) and not HeadComparison.active(studio.model_root) and not studio.model_root.has_meta(LowerBody.FLAG)
    check(reset,"all four experimental controls reset on new guard")
    studio.free()
    var file: FileAccess=FileAccess.open(SURFACE_OUT+"/receipt.json",FileAccess.WRITE)
    if file==null:
        check(false,"receipt")
    else:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"failures":failures,"comparison_proof":proof,"comparison_restored":exact,"four_controls":{"other_warm_returns":independent,"live_evidence_valid":evidence_valid,"specialist_isolated":stale_safe,"new_guard_reset":reset},"scope":"isolated optional normal-only mask candidate; no public route"},"  "))
        file.close()
    if failures>0:
        quit(1)
    else:
        print("PASS GUARD MASK SURFACE REVIEW")
        quit(0)
