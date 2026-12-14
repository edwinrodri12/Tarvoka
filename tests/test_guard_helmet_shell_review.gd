extends "res://tests/test_guard_ear_surface_review.gd"
const Shell=preload("res://scripts/ui/InfantryGuardHelmetShellReview.gd")
const Collar=preload("res://scripts/ui/InfantryGuardNeckCollarReview.gd")
const ShellComparison=preload("res://scripts/ui/InfantryGuardShellComparison.gd")
const SHELL_OUT: String="res://build/qa/guard-helmet-shell-review"

func _shell_topology(mesh: ArrayMesh,triangle_count: int=896,vertex_count: int=450,edge_count: int=1344,min_alignment: float=0.80)->Dictionary:
    var faces: PackedVector3Array=mesh.get_faces()
    var ns: PackedVector3Array=mesh.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]
    if faces.size()!=3*triangle_count or ns.size()!=faces.size():
        return {}
    var vertices: Dictionary={}
    var edges: Dictionary={}
    var directions: Dictionary={}
    var min_dot: float=1.0
    for i in range(0,faces.size(),3):
        var n: Vector3=(faces[i+2]-faces[i]).cross(faces[i+1]-faces[i])
        if n.length_squared()<1e-14:
            return {}
        n=n.normalized()
        for j in range(3):
            var v: Vector3=ns[i+j]
            if not v.is_finite() or absf(v.length()-1.0)>1e-4:
                print("GUARD TOPOLOGY invalid normal ",i+j," length=",v.length())
                return {}
            min_dot=minf(min_dot,v.dot(n))
            var a: String=str(faces[i+j])
            var b: String=str(faces[i+(j+1)%3])
            var edge: String=a+"|"+b if a<b else b+"|"+a
            vertices[a]=true
            edges[edge]=int(edges.get(edge,0))+1
            directions[edge]=int(directions.get(edge,0))+(1 if a<b else -1)
    if vertices.size()!=vertex_count or edges.size()!=edge_count or min_dot<min_alignment:
        print("GUARD TOPOLOGY inventory/alignment: vertices=",vertices.size()," edges=",edges.size()," min_dot=",min_dot," required=",min_alignment)
        return {}
    for key in edges:
        if edges[key]!=2 or directions[key]!=0:
            print("GUARD TOPOLOGY unmatched edge ",key)
            return {}
    return {"triangles":triangle_count,"vertices":vertex_count,"edges":edge_count,"minimum_face_dot":min_dot}

func _band_proof(helmet: MeshInstance3D,band: MeshInstance3D)->Dictionary:
    var faces: PackedVector3Array=band.mesh.get_faces()
    var front_count: int=0
    var rear_count: int=0
    var front_min: float=INF
    var front_max: float=-INF
    var rear_min: float=INF
    var rear_max: float=-INF
    var edges: Dictionary={}
    var directions: Dictionary={}
    var vertices: Dictionary={}
    if faces.size()!=528:
        return {}
    for i in range(0,faces.size(),3):
        var front: bool=true
        var rear: bool=true
        if (faces[i+1]-faces[i]).cross(faces[i+2]-faces[i]).length_squared()<1e-14:
            return {}
        for j in range(3):
            var p: Vector3=faces[i+j]
            var gap: float=Trim.surface_z(helmet,Vector2(p.x,p.y))-p.z
            if not is_finite(gap) or (absf(gap-Trim.OUTSET)>0.0001 and absf(gap+Trim.INSET)>0.0001):
                return {}
            front=front and gap>0.0138
            rear=rear and gap<-0.0058
            var a: String=str(p)
            var b: String=str(faces[i+(j+1)%3])
            var edge: String=a+"|"+b if a<b else b+"|"+a
            vertices[a]=true
            edges[edge]=int(edges.get(edge,0))+1
            directions[edge]=int(directions.get(edge,0))+(1 if a<b else -1)
        if front or rear:
            for a in range(5):
                for b in range(5-a):
                    var p: Vector3=(faces[i]*float(a)+faces[i+1]*float(b)+faces[i+2]*float(4-a-b))/4.0
                    var gap: float=Trim.surface_z(helmet,Vector2(p.x,p.y))-p.z
                    if not is_finite(gap):
                        return {}
                    if front:
                        front_count+=1
                        front_min=minf(front_min,gap)
                        front_max=maxf(front_max,gap)
                    else:
                        rear_count+=1
                        rear_min=minf(rear_min,-gap)
                        rear_max=maxf(rear_max,-gap)
    if front_count!=960 or rear_count!=960 or front_min<=0.003 or rear_min<=0.003 or front_max>=0.022 or rear_max>=0.022 or vertices.size()!=90 or edges.size()!=264:
        return {}
    for key in edges:
        if edges[key]!=2 or directions[key]!=0:
            return {}
    return {"triangles":176,"vertices":90,"edges":264,"front_samples":front_count,"rear_samples":rear_count,"front_min":front_min,"front_max":front_max,"rear_min":rear_min,"rear_max":rear_max}

func _capture_shell(view: SubViewport,label: String)->PackedByteArray:
    for i in range(2):
        await process_frame
        await RenderingServer.frame_post_draw
    var im: Image=view.get_texture().get_image()
    if im==null or im.is_empty():
        check(false,"missing actual shell frame")
        return PackedByteArray()
    im.convert(Image.FORMAT_RGBA8)
    check(im.save_png(SHELL_OUT+"/"+label+".png")==OK,"archive shell "+label)
    return im.get_data()

func _press_shell(studio: Control)->void:
    var found: Array[Button]=[]
    for node in studio._guard_grip_panel.find_children("*","Button",true,false):
        var button: Button=node as Button
        if button.text=="Carcasa y cuello · comparar":
            found.append(button)
    check(found.size()==1,"single actual shell comparison button")
    if found.size()==1:
        found[0].pressed.emit()

func _refit_parity(helmet: MeshInstance3D,source: Mesh)->Dictionary:
    if not is_instance_valid(helmet) or source==null:
        return {}
    var probe:=MeshInstance3D.new()
    probe.mesh=source
    probe.transform=helmet.transform
    var start: int=Time.get_ticks_usec()
    var reference: ArrayMesh=Trim._shell(probe)
    var reference_us: int=Time.get_ticks_usec()-start
    start=Time.get_ticks_usec()
    var fit: Dictionary=Shell.refit_band(probe)
    var cached_us: int=Time.get_ticks_usec()-start
    probe.free()
    if reference==null or fit.is_empty():
        return {}
    var actual: ArrayMesh=fit["mesh"] as ArrayMesh
    if actual==null or reference.get_faces()!=actual.get_faces() or reference.surface_get_arrays(0)!=actual.surface_get_arrays(0) or reference.get_aabb()!=actual.get_aabb():
        return {}
    fit.erase("mesh")
    fit["reference_us"]=reference_us
    fit["cached_us"]=cached_us
    fit["exact_arrays"]=true
    return fit

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHELL_OUT))==OK,"output")
    check(Shell.build(AABB())==null and Collar.build(AABB())==null,"reject empty envelopes")
    # Reproduce both envelopes: primitive reported bounds, and explicitly
    # elliptical sampled bounds of the ten-sided physical source. Neither
    # case may depend on an idealized circular approximation.
    var cylinder:=CylinderMesh.new()
    cylinder.top_radius=0.145
    cylinder.bottom_radius=0.145
    cylinder.height=0.17
    cylinder.radial_segments=10
    var radius_z: float=0.145*sin(TAU*2.0/10.0)
    var synthetic: Array[Dictionary]=[]
    for bounds in [cylinder.get_aabb(),AABB(Vector3(-0.145,-0.085,-radius_z),Vector3(0.29,0.17,2.0*radius_z)),AABB(Vector3(-0.145,-0.085,-0.145),Vector3(0.29,0.17,0.29))]:
        var candidate: ArrayMesh=Collar.build(bounds)
        check(candidate!=null,"actual and elliptical collar envelopes")
        if candidate==null:
            continue
        var topology: Dictionary=_shell_topology(candidate,264,134,396,0.84)
        check(not topology.is_empty() and Face._same_bounds(bounds,candidate.get_aabb()),"bounded angular bisectors on all collar envelopes")
        synthetic.append({"bounds":[bounds.size.x,bounds.size.y,bounds.size.z],"topology":topology})
    check(synthetic.size()==3,"all synthetic collar envelopes")
    var rows: Array[Dictionary]=[]
    for faction in range(8):
        var actor: Node3D=Models.build("line",faction,true,8)
        root.add_child(actor)
        check(not Shell.apply(actor) and not Collar.apply(actor),"uncertified base rejected")
        if not Grip.apply(actor) or not Shoulder.apply(actor) or not Equipment.apply(actor) or not Face.apply(actor) or not Curved.apply(actor) or not Ear.apply(actor):
            check(false,"actual certified prerequisites")
            actor.free()
            continue
        var band: MeshInstance3D=actor.find_child(Shell.BAND,true,false) as MeshInstance3D
        var helmet: MeshInstance3D=actor.find_child(Boot.HELMET,true,false) as MeshInstance3D
        var saved: Mesh=band.mesh
        band.mesh=null
        var malformed: Dictionary=_state(actor)
        check(not Shell.apply(actor) and _state(actor)==malformed and not actor.has_meta(Shell.FLAG),"late malformed band rejects atomically")
        band.mesh=saved
        var old: Dictionary=_state(actor)
        var previous_triangles: int=_visible_triangles(actor)
        var previous_parity: Dictionary=_refit_parity(helmet,helmet.mesh)
        var rounded_mesh: ArrayMesh=Shell.build(helmet.mesh.get_aabb())
        var rounded_parity: Dictionary=_refit_parity(helmet,rounded_mesh)
        check(not previous_parity.is_empty() and not rounded_parity.is_empty(),"exact original and rounded band arrays including normals")
        check(_state(actor)==old,"detached parity never mutates actor")
        for perf in [previous_parity,rounded_parity]:
            check(perf.get("requests",0)==1965 and perf.get("unique",1965)<1965 and perf.get("triangle_tests",0)<perf.get("reference_triangle_tests",0),"exact memo reduces actual ray calls")
        if not Shell.apply(actor):
            check(false,"actual shell and refit")
            actor.free()
            continue
        var next: Dictionary=_state(actor)
        check(old.size()==next.size() and not Shell.apply(actor) and _state(actor)==next,"no added nodes or duplicate application")
        var changes: int=0
        for key in old:
            if old[key]==next[key]:
                continue
            changes+=1
            var part: MeshInstance3D=actor.get_node(NodePath(key)) as MeshInstance3D
            check(part==helmet or part==band,"only helmet and faction band")
            for field in ["material","transform","visible","parent"]:
                check(old[key][field]==next[key][field],"preserve "+field)
            if part==helmet:
                check(Face._same_bounds(old[key]["bounds"],next[key]["bounds"]),"exact helmet envelope")
        var topology: Dictionary=_shell_topology(helmet.mesh)
        var seating: Dictionary=_band_proof(helmet,band)
        check(changes==2 and not topology.is_empty() and not seating.is_empty() and _visible_triangles(actor)==previous_triangles+796,"closed smooth shell and physically seated identity")
        var neck: MeshInstance3D=actor.find_child(Collar.NECK,true,false) as MeshInstance3D
        var neck_original: Mesh=neck.mesh
        var neck_material: Material=neck.material_override
        var neck_transform: Transform3D=neck.transform
        var prior_neck_triangles: int=int(neck_original.get_faces().size()/3)
        var prior_neck_visible: int=_visible_triangles(actor)
        neck.mesh=BoxMesh.new()
        var bad_neck: Dictionary=_state(actor)
        check(not Collar.apply(actor) and _state(actor)==bad_neck and not actor.has_meta(Collar.FLAG),"reject altered neck atomically")
        neck.mesh=neck_original
        if not Collar.apply(actor):
            check(false,"install actual molded neck collar")
            actor.free()
            continue
        var collar_state: Dictionary=_state(actor)
        var neck_path: String=str(actor.get_path_to(neck))
        var collar_changes: int=0
        for key in next:
            if next[key]!=collar_state[key]:
                collar_changes+=1
                check(key==neck_path,"collar modifies only actual neck")
        var collar_topology: Dictionary=_shell_topology(neck.mesh,264,134,396,0.84)
        check(collar_changes==1 and next.size()==collar_state.size() and neck.material_override==neck_material and neck.transform==neck_transform and Face._same_bounds(neck_original.get_aabb(),neck.mesh.get_aabb()),"same neck rig/material/envelope")
        check(not collar_topology.is_empty() and _visible_triangles(actor)==prior_neck_visible+264-prior_neck_triangles,"closed collar with bounded geometry")
        check(not Collar.apply(actor) and _state(actor)==collar_state,"no duplicate collar")
        var poses: int=0
        for kind in ["idle","move","aim","attack","capture","damage"]:
            for phase in [0.0,0.375,1.0]:
                for heading in [Vector2i(0,-1),Vector2i(1,0)]:
                    check(Models.pose_model("line",actor,kind,phase,heading),"actual pose")
                    var e: Dictionary=_error(actor)
                    check(e.get("wrist",1.0)<1e-5 and e.get("elbow",1.0)<1e-5,"same physical grip")
                    poses+=1
        for stage in range(5):
            check(Family.set_damage(actor,stage),"damage stage")
            for part in [helmet,band,neck]:
                check(part.mesh.get_instance_id()==collar_state[str(actor.get_path_to(part))]["mesh"],"retain actual candidate geometry")
        rows.append({"faction":faction,"poses":poses,"damage_stages":5,"changed_parts":changes,"triangle_delta":796,"topology":topology,"seating":seating,"collar":collar_topology,"collar_bounds":[neck_original.get_aabb().size.x,neck_original.get_aabb().size.y,neck_original.get_aabb().size.z],"collar_previous_triangles":prior_neck_triangles,"collar_delta":264-prior_neck_triangles,"refit_original":previous_parity,"refit_rounded":rounded_parity})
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
    check(studio.call("_guard_grip_compare",true,true,true,true,true,true,2),"actual mask variant")
    studio.call("_infantry_review_focus",true)
    var actor: Node3D=studio.model_root
    check(studio._guard_face_focus and HeadComparison.select(actor,true),"actual curved head baseline")
    var view: SubViewport=studio.preview
    studio.call("_infantry_review_look",225.0,"oblique")
    check(LowerBody.select(actor,true),"actual simultaneous lower-body control")
    var base_state: Dictionary=_state(actor)
    var base_pixels: PackedByteArray=await _capture_shell(view,"comparison_original")
    var base_rect: Rect2i=_head_rect(actor,studio.camera,view.size)
    var base_camera: Transform3D=studio.camera.global_transform
    var base_zoom: float=studio.camera.size
    var live_neck: MeshInstance3D=actor.find_child(Collar.NECK,true,false) as MeshInstance3D
    var saved_neck: Mesh=live_neck.mesh
    live_neck.mesh=BoxMesh.new()
    var incomplete: Dictionary=_state(actor)
    check(not ShellComparison.select(actor,true) and _state(actor)==incomplete and not actor.has_meta(ShellComparison.BANK) and not actor.has_meta(Shell.FLAG) and not actor.has_meta(Collar.FLAG),"late invalid collar preserves every resource")
    live_neck.mesh=saved_neck
    _press_shell(studio)
    check(ShellComparison.active(actor) and HeadComparison.active(actor) and actor.has_meta(LowerBody.FLAG),"all three independent comparisons active")
    var full_state: Dictionary=_state(actor)
    var candidate_pixels: PackedByteArray=await _capture_shell(view,"comparison_candidate")
    var comparison_proof: Dictionary=_pixel_proof(base_pixels,candidate_pixels,view.size,base_rect)
    check(_pixel_gate(comparison_proof),"localized actual full shell and collar change")
    check(ShellComparison.select(actor,true) and _state(actor)==full_state,"active shell no-op")
    # Warm cache must fail closed for every late invalid resource, and not
    # reset the other two comparison controls, even on a disable request.
    var saved_transform: Transform3D=live_neck.transform
    live_neck.position.x+=0.01
    var shifted: Dictionary=_state(actor)
    check(not ShellComparison.select(actor,false) and _state(actor)==shifted and ShellComparison.active(actor),"warm altered transform rejects atomically")
    live_neck.transform=saved_transform
    var saved_material: Material=live_neck.material_override
    live_neck.material_override=saved_material.duplicate()
    var replaced: Dictionary=_state(actor)
    check(not ShellComparison.select(actor,false) and _state(actor)==replaced and ShellComparison.active(actor),"warm replaced material rejects atomically")
    live_neck.material_override=saved_material
    live_neck.hide()
    var hidden: Dictionary=_state(actor)
    check(not ShellComparison.select(actor,false) and _state(actor)==hidden and ShellComparison.active(actor),"warm hidden part rejects atomically")
    live_neck.show()
    var bank: Variant=actor.get_meta(ShellComparison.BANK)
    actor.set_meta(ShellComparison.BANK,[{}])
    check(not ShellComparison.select(actor,false) and _state(actor)==full_state and ShellComparison.active(actor),"malformed bank rejects atomically")
    actor.set_meta(ShellComparison.BANK,bank)
    check(_state(actor)==full_state and HeadComparison.active(actor) and actor.has_meta(LowerBody.FLAG),"all restored after negative probes")
    check(HeadComparison.select(actor,false) and ShellComparison.active(actor) and actor.has_meta(LowerBody.FLAG),"head control independent")
    check(HeadComparison.select(actor,true) and _state(actor)==full_state,"head warm resources restored")
    check(LowerBody.select(actor,false) and ShellComparison.active(actor) and HeadComparison.active(actor),"lower-body control independent")
    check(LowerBody.select(actor,true) and _state(actor)==full_state,"body warm resources restored")
    for variant in [0,1,2]:
        check(studio.call("_guard_grip_compare",true,true,true,true,true,true,variant),"actual live facial swap with full shell")
        check(studio.model_root==actor and ShellComparison.active(actor) and HeadComparison.active(actor) and actor.has_meta(LowerBody.FLAG),"all three controls survive face change")
    check(_state(actor)==full_state,"exact resource state after face changes")
    _press_shell(studio)
    var restored: PackedByteArray=await _capture_shell(view,"comparison_restored")
    check(not ShellComparison.active(actor) and _state(actor)==base_state and restored==base_pixels,"restore all three original shell resources and raster")
    check(ShellComparison.select(actor,false) and _state(actor)==base_state,"inactive warm shell no-op")
    _press_shell(studio)
    var warm: PackedByteArray=await _capture_shell(view,"comparison_warm")
    check(ShellComparison.active(actor) and _state(actor)==full_state and warm==candidate_pixels,"warm shell exact resources and raster")
    _press_shell(studio)
    var final_frame: PackedByteArray=await _capture_shell(view,"comparison_final")
    var comparison_ok: bool=not ShellComparison.active(actor) and _state(actor)==base_state and final_frame==base_pixels and studio.model_root==actor and studio.preview==view and studio._guard_face_focus and studio.camera.global_transform==base_camera and studio.camera.size==base_zoom
    check(comparison_ok,"exact final full comparison actor, viewport, camera and pixels")
    check(LowerBody.select(actor,false),"restore body before isolated shell evidence")
    var before_front: PackedByteArray=await _capture_shell(view,"front_previous")
    var size: Vector2i=view.size
    var front_rect: Rect2i=_head_rect(actor,studio.camera,size)
    studio.call("_infantry_review_look",270.0,"side")
    var before_side: PackedByteArray=await _capture_shell(view,"side_previous")
    var side_rect: Rect2i=_head_rect(actor,studio.camera,size)
    var camera_before: Transform3D=studio.camera.global_transform
    var zoom_before: float=studio.camera.size
    check(Shell.apply(actor) and studio.camera.global_transform==camera_before and studio.camera.size==zoom_before,"actual same-camera shell")
    studio.call("_infantry_review_look",225.0,"oblique")
    var after_front: PackedByteArray=await _capture_shell(view,"front_candidate")
    studio.call("_infantry_review_look",270.0,"side")
    var after_side: PackedByteArray=await _capture_shell(view,"side_candidate")
    var proof: Dictionary={"front":_pixel_proof(before_front,after_front,size,front_rect),"side":_pixel_proof(before_side,after_side,size,side_rect)}
    check(studio.preview==view and studio.model_root==actor and _pixel_gate(proof["front"]) and _pixel_gate(proof["side"]),"localized real rounded shell render")
    var collar_before_side: PackedByteArray=after_side
    var collar_before_front: PackedByteArray=after_front
    check(Collar.apply(actor),"actual native neck collar after helmet")
    studio.call("_infantry_review_look",225.0,"oblique")
    var collar_after_front: PackedByteArray=await _capture_shell(view,"collar_front")
    studio.call("_infantry_review_look",270.0,"side")
    var collar_after_side: PackedByteArray=await _capture_shell(view,"collar_side")
    var collar_proof: Dictionary={"front":_pixel_proof(collar_before_front,collar_after_front,size,front_rect),"side":_pixel_proof(collar_before_side,collar_after_side,size,side_rect)}
    check(studio.preview==view and studio.model_root==actor and _pixel_gate(collar_proof["front"]) and _pixel_gate(collar_proof["side"]),"actual localized collar detail")
    studio.free()
    var file: FileAccess=FileAccess.open(SHELL_OUT+"/receipt.json",FileAccess.WRITE)
    if file==null:
        check(false,"receipt")
    else:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"collar_envelopes":synthetic,"failures":failures,"pixel_proof":proof,"collar_pixel_proof":collar_proof,"comparison_proof":comparison_proof,"comparison_restored":comparison_ok,"scope":"optional reversible helmet shell, refitted faction band and neck collar; no default or public route"},"  "))
        file.close()
    if failures>0:
        quit(1)
    else:
        print("PASS GUARD HELMET SHELL REVIEW")
        quit(0)
