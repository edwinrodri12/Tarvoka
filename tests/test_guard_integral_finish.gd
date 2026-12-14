extends SceneTree
const Models=preload("res://scripts/ui/UnitModels3D.gd")
const Grip=preload("res://scripts/ui/InfantryGuardGripReview.gd")
const Shoulder=preload("res://scripts/ui/InfantryGuardShoulderReview.gd")
const Equipment=preload("res://scripts/ui/InfantryGuardEquipmentReview.gd")
const Face=preload("res://scripts/ui/InfantryGuardFaceFinish.gd")
const Integral=preload("res://scripts/ui/InfantryGuardIntegralReview.gd")
const Body=Integral.Body
const OUT="res://build/qa/guard-integral-finish"
var failures:int=0

func _initialize()->void:
    call_deferred("_run")

func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("GUARD INTEGRAL: "+label)

func state(actor:Node3D)->Dictionary:
    var rows:Dictionary={}
    for node in actor.find_children("*","MeshInstance3D",true,false):
        var p:MeshInstance3D=node as MeshInstance3D
        rows[str(actor.get_path_to(p))]=[p.get_instance_id(),p.mesh.get_instance_id() if p.mesh!=null else 0,p.material_override.get_instance_id() if p.material_override!=null else 0,p.transform,p.visible]
    var meta:Dictionary={}
    for key in Body.FLAGS+Body.BANKS+[Body.FLAG]+Integral.HEAD_FLAGS+Integral.HEAD_BANKS+[Integral.FLAG]:
        if actor.has_meta(key):meta[key]=actor.get_meta(key)
    return {"rows":rows,"meta":meta}

func capture(view:SubViewport,label:String)->PackedByteArray:
    for i in range(3):
        await process_frame
        await RenderingServer.frame_post_draw
    var image:Image=view.get_texture().get_image()
    if image==null or image.is_empty():return PackedByteArray()
    image.convert(Image.FORMAT_RGBA8)
    check(image.save_png(OUT+"/"+label+".png")==OK,"capture "+label)
    return image.get_data()

func press_integral(studio:Control)->bool:
    var matches:Array[Button]=[]
    for node in studio._guard_grip_panel.find_children("*","Button",true,false):
        var button:Button=node as Button
        if button.text in ["Acabado integral · aplicar","Integral · restaurar"]:matches.append(button)
    if matches.size()!=1 or not matches[0].is_visible_in_tree() or matches[0].disabled:return false
    matches[0].pressed.emit()
    return true

func head_region(actor:Node3D,cam:Camera3D,size:Vector2i)->Rect2i:
    var head:Node3D=actor.find_child("CabezaRig",true,false) as Node3D
    if not is_instance_valid(head):return Rect2i()
    var lo:=Vector2(INF,INF)
    var hi:=Vector2(-INF,-INF)
    for node in head.find_children("*","MeshInstance3D",true,false):
        var part:MeshInstance3D=node as MeshInstance3D
        if part.mesh==null or not part.is_visible_in_tree():continue
        for corner in range(8):
            var world:Vector3=part.to_global(part.mesh.get_aabb().get_endpoint(corner))
            if cam.is_position_behind(world):return Rect2i()
            var p:Vector2=cam.unproject_position(world)
            if not p.is_finite():return Rect2i()
            lo=lo.min(p)
            hi=hi.max(p)
    if not lo.is_finite() or not hi.is_finite():return Rect2i()
    var a:=Vector2i(int(floor(lo.x))-4,int(floor(lo.y))-4)
    var b:=Vector2i(int(ceil(hi.x))+5,int(ceil(hi.y))+5)
    return Rect2i(a,b-a).intersection(Rect2i(Vector2i.ZERO,size))

# Independent topology proof on the final textured arrays: exact welded
# positions, closed edges, consistent winding and unit tangent basis.
func cheek_topology(mesh:ArrayMesh)->bool:
    if mesh==null or mesh.get_surface_count()!=1:return false
    var faces:PackedVector3Array=mesh.get_faces()
    if faces.size()!=576:return false
    var points:Dictionary={}
    var edges:Dictionary={}
    var directed:Dictionary={}
    for i in range(0,faces.size(),3):
        var a:Vector3=faces[i]
        var b:Vector3=faces[i+1]
        var c:Vector3=faces[i+2]
        if not a.is_finite() or not b.is_finite() or not c.is_finite() or (b-a).cross(c-a).length_squared()<1e-14:return false
        var indices:Array[int]=[]
        for p in [a,b,c]:
            if not points.has(p):points[p]=points.size()
            indices.append(points[p])
        for j in range(3):
            var x:int=indices[j]
            var y:int=indices[(j+1)%3]
            if x==y:return false
            var key:=Vector2i(mini(x,y),maxi(x,y))
            edges[key]=int(edges.get(key,0))+1
            directed[key]=int(directed.get(key,0))+(1 if x<y else -1)
    if points.size()!=98 or edges.size()!=288 or points.size()-edges.size()+192!=2:return false
    for key in edges:
        if edges[key]!=2 or directed[key]!=0:return false
    var arrays:Array=mesh.surface_get_arrays(0)
    var uv:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
    if uv.size()!=faces.size():return false
    for q in uv:
        if not q.is_finite() or q.x<0.0 or q.x>1.0 or q.y<0.0 or q.y>1.0:return false
    return Integral.LowerArmor.Relief.Surface._basis_valid(arrays)

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))==OK,"output")
    root.size=Vector2i(1280,720)
    var scene:PackedScene=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    if scene==null:quit(1);return
    var studio:Control=scene.instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    studio.call("_studio_jump_category",0)
    studio.call("_studio_select_tab",1)
    var rows:Array[Dictionary]=[]
    var retired:Array[WeakRef]=[]
    for faction in range(8):
        root.size=Vector2i(1280,720) if faction<4 else Vector2i(844,390)
        studio.call("_display_role","line")
        studio.call("_on_faction",faction)
        check(studio.call("_guard_grip_compare",true,true,true,true,true,true),"base protection")
        await process_frame
        var actor:Node3D=studio.model_root
        var camera:Camera3D=studio.camera
        var view:SubViewport=studio.preview
        var prefix:String="f%d_"%faction
        # Force a late optical failure after body/crown/ear application.
        if faction==0:
            var lens:MeshInstance3D=actor.find_child(Face.VISOR,true,false) as MeshInstance3D
            var old:Material=lens.material_override
            var bad:StandardMaterial3D=old.duplicate() as StandardMaterial3D
            bad.emission_enabled=true
            lens.material_override=bad
            var rejected:Dictionary=state(actor)
            check(not Integral.apply(actor) and state(actor)==rejected and Body.mask(actor)==0,"late failure exact rollback")
            rejected={}
            lens.material_override=old
        # Start from a different prior body selection on alternating factions.
        var prior_mask:int=0 if faction%2==0 else 2048
        if prior_mask!=0:check(Body.Arm.select(actor,true),"prior arm")
        var prior_state:Dictionary=state(actor)
        check(press_integral(studio) and not Integral.evidence(actor).is_empty(),"real integral button")
        check(press_integral(studio) and Body.mask(actor)==prior_mask and state(actor)["rows"]==prior_state["rows"] and not actor.has_meta(Body.FLAG) and not actor.has_meta(Integral.FLAG),"button restores zero or mixed body")
        prior_state={}
        check(Body.toggle(actor),"body baseline")
        if faction==0:
            # Manual composition is visually valid but has no integral owner.
            var manual_base:Dictionary=state(actor)
            check(Integral.Head.select(actor,true) and Integral.Shell.select(actor,true) and Integral.Helmet.select(actor,true) and Integral.Ear.select(actor,true) and Integral.Lens.select(actor,true) and Integral.LowerArmor.select(actor,true),"assemble independent complete head")
            var manual:Dictionary=state(actor)
            check(not Integral.evidence(actor).is_empty() and not actor.has_meta(Integral.FLAG),"manual finish without owner")
            check(not Integral.apply(actor) and not Integral.restore(actor) and state(actor)==manual,"unowned finish rejected without mutation")
            check(Integral.LowerArmor.select(actor,false) and Integral.Lens.select(actor,false) and Integral.Ear.select(actor,false) and Integral.Helmet.select(actor,false) and Integral.Head.select(actor,false) and Integral.Shell.select(actor,false),"independent manual restore")
            check(state(actor)["rows"]==manual_base["rows"] and actor.get_meta(Body.FLAG)==manual_base["meta"][Body.FLAG],"manual restoration preserves prior body owner")
            manual={};manual_base={}
        var body:Dictionary=Body.part_evidence(actor)
        var before:Dictionary=state(actor)
        var base:Dictionary=studio.call("_guard_entry_evidence")
        var camera_pose:Transform3D=camera.global_transform
        var zoom:float=camera.size
        var region:Rect2i=head_region(actor,camera,view.size)
        var original:PackedByteArray=await capture(view,prefix+"body")
        check(studio.call("_studio_apply_guard_entry","acabado-integral"),"integral entry")
        var active:Dictionary=Integral.evidence(actor)
        var current:Dictionary=studio.call("_guard_entry_evidence")
        check(active.get("lower_triangles")==576 and active.get("lower_original_triangles")==864 and current.get("visible_triangles")==6496 and base.get("visible_triangles")==5720,"exact 6496 triangle inspection budget")
        var shell_receipt:Dictionary=current.get("shell_review",{})
        var shell_parts:Array=shell_receipt.get("parts",[])
        check(shell_receipt.get("active")==true and shell_parts.size()==3 and shell_parts[0].get("triangles")==896,"actual public shell evidence matches new topology")
        check(active.get("lower_contact",0.0)>=.002 and active.get("lower_contact",0.0)<=.009 and active.get("lower_textures",[]).size()==6,"continuous PBR contact and map inventory")
        check(not active.is_empty() and active.get("head_textures",0)==14 and current.get("visible_meshes")==base.get("visible_meshes")-1 and current.get("transparent_surfaces")==0,"actual integrated geometry and maps")
        check(studio.model_root==actor and studio.preview==view and camera.global_transform==camera_pose and camera.size==zoom and Body.part_evidence(actor)==body,"same actor camera and twelve body layers")
        var left:MeshInstance3D=actor.find_child(Integral.LowerArmor.LABELS[0],true,false) as MeshInstance3D
        var right:MeshInstance3D=actor.find_child(Integral.LowerArmor.LABELS[1],true,false) as MeshInstance3D
        var chin:MeshInstance3D=actor.find_child(Integral.LowerArmor.LABELS[2],true,false) as MeshInstance3D
        check(left.material_override==right.material_override and left.material_override!=chin.material_override and left.mesh!=right.mesh,"cheek pair shares PBR atlas but not geometry or chin material")
        check(cheek_topology(left.mesh as ArrayMesh) and cheek_topology(right.mesh as ArrayMesh),"both cheek meshes closed with 192 triangles, 98 welded vertices, 288 edges and valid UV tangent basis")
        var live:Dictionary=state(actor)
        check(studio.call("_studio_apply_guard_entry","acabado-integral") and state(actor)==live and Integral.evidence(actor)==active,"idempotent entry")
        if faction==0:
            var receipt:Dictionary=(actor.get_meta(Integral.FLAG) as Dictionary).duplicate(true)
            actor.set_meta(Integral.FLAG,{"actor":actor.get_instance_id(),"mask":0,"wrong_key":null})
            var malformed:Dictionary=state(actor)
            check(not Integral.restore(actor) and state(actor)==malformed,"reject malformed owner receipt")
            actor.set_meta(Integral.FLAG,receipt)
            var helmet:MeshInstance3D=actor.find_child(Integral.Shell.LABELS[0],true,false) as MeshInstance3D
            var mat:Material=helmet.material_override
            helmet.material_override=mat.duplicate()
            malformed=state(actor)
            check(Integral.evidence(actor).is_empty() and not Integral.apply(actor) and state(actor)==malformed,"reject substituted helmet material")
            check(not Integral.restore(actor) and state(actor)==malformed,"late restore rollback on substituted helmet")
            helmet.material_override=mat
            check(state(actor)==live,"negative controls leave original integral state")
            malformed={}
            var cheek:MeshInstance3D=actor.find_child(Integral.LowerArmor.LABELS[0],true,false) as MeshInstance3D
            var coat:Material=cheek.material_override
            cheek.material_override=coat.duplicate()
            malformed=state(actor)
            check(Integral.evidence(actor).is_empty() and not Integral.restore(actor) and state(actor)==malformed,"lower armor substituted coat rejected")
            cheek.material_override=coat
            check(state(actor)==live,"lower armor negative control leaves original state")
            malformed={}
        region=region.merge(head_region(actor,camera,view.size))
        check(region.has_area(),"projected head region")
        var candidate:PackedByteArray=await capture(view,prefix+"integral")
        check(not original.is_empty() and original!=candidate,"visible integral improvement")
        # Explicit partial manual change remains reversible by the integral owner.
        check(Integral.Lens.select(actor,false),"individual lens comparison")
        check(press_integral(studio),"restore integral with manually disabled lens")
        check(state(actor)["rows"]==before["rows"] and Body.part_evidence(actor)==body and Integral.evidence(actor).is_empty() and not actor.has_meta(Integral.FLAG) and actor.get_meta(Body.FLAG)==before["meta"][Body.FLAG],"exact previous full body and receipt")
        var restored:PackedByteArray=await capture(view,prefix+"restored")
        check(restored==original and not restored.is_empty(),"exact full frame restore")
        # Reopen from warm banks without replacing the actor.
        check(Integral.apply(actor) and state(actor)["rows"]==live["rows"] and Integral.evidence(actor)==active,"warm resource reuse")
        var warm:PackedByteArray=await capture(view,prefix+"warm")
        check(warm==candidate and not warm.is_empty(),"exact warm frame")
        var before_focus_yaw:float=actor.rotation_degrees.y
        studio.call("_infantry_review_focus",true)
        studio.call("_infantry_review_look",180.0,"front")
        var front:PackedByteArray=await capture(view,prefix+"front")
        var front_region:Rect2i=head_region(actor,camera,view.size)
        check(not front.is_empty() and front_region.get_area()>region.get_area(),"frontal head inspection")
        studio.call("_infantry_review_look",270.0,"side")
        var side:PackedByteArray=await capture(view,prefix+"closeup")
        check(not side.is_empty() and side!=front,"distinct front and side rasters")
        var close_region:Rect2i=head_region(actor,camera,view.size)
        var focus:Dictionary={"same_actor":studio.model_root==actor and studio.preview==view and studio.camera==camera,"same_resources":Integral.evidence(actor)==active and state(actor)["rows"]==live["rows"],"focus_active":bool(studio.get("_guard_face_focus")),"body_camera_size":zoom,"camera_size":camera.size,"head_bbox":[close_region.position.x,close_region.position.y,close_region.end.x,close_region.end.y]}
        check(focus["same_actor"] and focus["same_resources"] and focus["focus_active"] and camera.size>0.0 and camera.size<zoom and close_region.get_area()>region.get_area(),"real same-actor closeup magnification")
        rows.append({"faction":faction,"body_textures":body.get("unique_textures"),"head_textures":active.get("head_textures"),"base_triangles":base.get("visible_triangles"),"triangles":current.get("visible_triangles"),"visible_meshes":current.get("visible_meshes"),"parts":active.get("parts",[]).size(),"lower_triangles":active.get("lower_triangles"),"lower_original_triangles":active.get("lower_original_triangles"),"lower_contact":active.get("lower_contact"),"lower_textures":active.get("lower_textures",[]).size(),"front_bbox":[front_region.position.x,front_region.position.y,front_region.end.x,front_region.end.y],"prior_mask":prior_mask,"exact_restore":restored==original,"warm_exact":warm==candidate,"head_bbox":[region.position.x,region.position.y,region.end.x,region.end.y],"closeup":focus})
        studio.call("_infantry_review_focus",false)
        check(not bool(studio.get("_guard_face_focus")) and studio.model_root==actor and camera.global_transform.is_equal_approx(camera_pose) and is_equal_approx(camera.size,zoom) and is_equal_approx(actor.rotation_degrees.y,before_focus_yaw) and Integral.evidence(actor)==active,"closeup releases original camera and actor resources")
        before={};live={};retired.append(weakref(actor))
        studio.call("_display_role","infantry_engineer")
        await process_frame
        check(not Integral.apply(studio.model_root) and Integral.evidence(studio.model_root).is_empty(),"specialist isolated")
    await process_frame
    await process_frame
    var retained:int=0
    for w in retired:
        if w.get_ref()!=null:retained+=1
    check(retired.size()==8 and retained==0,"retired actor lifecycle")
    var file:FileAccess=FileAccess.open(OUT+"/receipt.json",FileAccess.WRITE)
    if file==null:check(false,"receipt")
    else:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"retired":retired.size(),"retained":retained,"failures":failures},"  "))
        file.close()
    studio.free()
    if failures==0:print("PASS GUARD INTEGRAL FINISH")
    quit(0 if failures==0 else 1)
