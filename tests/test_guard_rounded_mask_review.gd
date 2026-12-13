extends "res://tests/test_guard_mask_surface_review.gd"
const Rounded=preload("res://scripts/ui/InfantryGuardRoundedMaskReview.gd")
const ROUNDED_OUT:String="res://build/qa/guard-rounded-mask-review"

func _rounded_topology(mesh:ArrayMesh,triangles:int=160,vertices:int=82,edge_count:int=240)->Dictionary:
    var arrays:Array=mesh.surface_get_arrays(0)
    var faces:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
    var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
    var tangents:PackedFloat32Array=arrays[Mesh.ARRAY_TANGENT]
    if faces.size()!=triangles*3 or normals.size()!=faces.size() or tangents.size()!=faces.size()*4:
        return {}
    var ids:Dictionary={}
    var edges:Dictionary={}
    var min_dot:float=1.0
    var max_tangent:float=0.0
    for i in range(0,faces.size(),3):
        var face:Vector3=(faces[i+2]-faces[i]).cross(faces[i+1]-faces[i])
        if not face.is_finite() or face.length_squared()<1e-14:
            return {}
        face=face.normalized()
        if face.dot((faces[i]+faces[i+1]+faces[i+2])/3.0-mesh.get_aabb().get_center())<=0.0:
            return {}
        for j in range(3):
            var k:int=i+j
            var p:Vector3=faces[k]
            var q:Vector3=faces[i+(j+1)%3]
            if not ids.has(p):ids[p]=ids.size()
            if not ids.has(q):ids[q]=ids.size()
            var ia:int=ids[p]
            var ib:int=ids[q]
            if ia==ib:return {}
            var key:Vector2i=Vector2i(mini(ia,ib),maxi(ia,ib))
            var record:Vector2i=edges.get(key,Vector2i.ZERO)
            record.x+=1
            record.y+=1 if ia<ib else -1
            edges[key]=record
            var n:Vector3=normals[k]
            var tangent:=Vector3(tangents[4*k],tangents[4*k+1],tangents[4*k+2])
            if not n.is_finite() or not tangent.is_finite() or absf(n.length()-1.0)>0.0002 or absf(tangent.length()-1.0)>0.0002 or absf(n.dot(tangent))>0.001 or absf(absf(tangents[4*k+3])-1.0)>0.0001:
                return {}
            min_dot=minf(min_dot,n.dot(face))
            max_tangent=maxf(max_tangent,absf(n.dot(tangent)))
    for edge in edges.values():
        if edge!=Vector2i(2,0):
            return {}
    if ids.size()!=vertices or edges.size()!=edge_count or min_dot<0.8498:
        return {}
    return {"vertices":ids.size(),"edges":edges.size(),"triangles":triangles,"euler":ids.size()-edges.size()+triangles,"minimum_face_dot":min_dot,"maximum_tangent_dot":max_tangent}

func _rounded_capture(view:SubViewport,label:String)->PackedByteArray:
    for i in range(2):
        await process_frame
        await RenderingServer.frame_post_draw
    var im:Image=view.get_texture().get_image()
    if im==null or im.is_empty():
        check(false,"missing rounded mask frame")
        return PackedByteArray()
    im.convert(Image.FORMAT_RGBA8)
    check(im.save_png(ROUNDED_OUT+"/"+label+".png")==OK,"rounded mask capture "+label)
    return im.get_data()

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ROUNDED_OUT))==OK,"rounded output")
    check(Rounded.plate(null,1)==null,"null rejected")
    var rows:Array[Dictionary]=[]
    for faction in range(8):
        var actor:Node3D=Models.build("line",faction,true,8)
        root.add_child(actor)
        check(not Rounded.select(actor,true),"uncertified role rejected")
        if not Grip.apply(actor) or not Shoulder.apply(actor) or not Equipment.apply(actor) or not Face.apply(actor) or not Jaw.apply(actor) or not Mask.apply(actor):
            check(false,"rounded prerequisites")
            actor.free()
            continue
        var original:Dictionary=_state(actor)
        var contact:Dictionary=_contact_proof(actor)
        check(not contact.is_empty(),"original contact")
        check(SurfaceReview.select(actor,true),"certified shading baseline")
        var shaded:Dictionary=_state(actor)
        check(not Rounded.select(actor,true) and _state(actor)==shaded,"existing surface overlay cannot be overwritten")
        check(SurfaceReview.select(actor,false) and _state(actor)==original,"restore exact original")
        var last:MeshInstance3D=actor.find_child(Jaw.CHEEK%1,true,false) as MeshInstance3D
        last.hide()
        var bad:Dictionary=_state(actor)
        check(not Rounded.select(actor,true) and _state(actor)==bad and not actor.has_meta(Rounded.BANK),"late invalid cheek atomic")
        last.show()
        var triangles:int=_visible_triangles(actor)
        if not Rounded.select(actor,true):
            check(false,"rounded candidate selected")
            actor.free()
            continue
        var candidate:Dictionary=_state(actor)
        var proofs:Array[Dictionary]=[]
        var changes:int=0
        for key in original:
            if original[key]==candidate[key]:continue
            changes+=1
            var part:MeshInstance3D=actor.get_node(NodePath(key)) as MeshInstance3D
            check(str(part.name) in [Jaw.CHEEK%-1,Jaw.CHEEK%1],"only two cheeks change")
            for field in ["material","transform","parent","visible","bounds"]:
                check(original[key][field]==candidate[key][field],"preserve "+field)
            var proof:Dictionary=_rounded_topology(part.mesh as ArrayMesh)
            check(not proof.is_empty(),"closed outward manifold and orthogonal shading")
            proofs.append(proof)
        check(changes==2 and original.size()==candidate.size() and _visible_triangles(actor)==triangles+160,"bounded 160 triangle budget")
        var updated_contact:Dictionary=_contact_proof(actor)
        check(not updated_contact.is_empty(),"rounded bilateral chin contact")
        var ratios:Array[float]=[]
        if not contact.is_empty() and not updated_contact.is_empty():
            for i in range(2):
                var old_area:float=0.0
                var new_area:float=0.0
                for area in contact["rows"][i]["areas"]:old_area+=float(area)
                for area in updated_contact["rows"][i]["areas"]:new_area+=float(area)
                var ratio:float=new_area/maxf(1e-9,old_area)
                check(ratio>=0.9 and ratio<=1.1,"contact retained within ten percent")
                ratios.append(ratio)
        check(not SurfaceReview.select(actor,true) and _state(actor)==candidate,"normal-only overlay cannot replace rounded geometry")
        check(Rounded.select(actor,false) and _state(actor)==original,"exact cold restore")
        check(Rounded.select(actor,true) and _state(actor)==candidate,"exact warm reuse")
        var poses:int=0
        for kind in ["idle","move","aim","attack","capture","damage"]:
            for phase in [0.0,0.375,1.0]:
                for heading in [Vector2i(0,-1),Vector2i(1,0)]:
                    check(Models.pose_model("line",actor,kind,phase,heading),"actual pose")
                    var e:Dictionary=_error(actor)
                    check(e.get("wrist",1.0)<1e-5 and e.get("elbow",1.0)<1e-5,"grip retained")
                    poses+=1
        for stage in range(5):
            check(Family.set_damage(actor,stage),"actual damage")
            for side in [-1,1]:
                var part:MeshInstance3D=actor.find_child(Jaw.CHEEK%side,true,false) as MeshInstance3D
                check(part.mesh.get_instance_id()==candidate[str(actor.get_path_to(part))]["mesh"],"damage retains rounded resource")
        rows.append({"faction":faction,"poses":poses,"damage_stages":5,"changed_parts":changes,"triangle_delta":160,"topology":proofs,"contact_ratio":ratios,"contact":updated_contact})
        actor.free()
    root.size=Vector2i(1280,720)
    var scene:PackedScene=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    if scene==null:
        quit(1)
        return
    var studio:Control=scene.instantiate() as Control
    root.add_child(studio)
    await process_frame
    studio.call("_studio_jump_category",0)
    studio.call("_studio_select_tab",1)
    studio.call("_display_role","line")
    check(studio.call("_guard_grip_compare",true,true,true,true,true,true,2),"native mask baseline")
    studio.call("_infantry_review_focus",true)
    var actor:Node3D=studio.model_root
    var view:SubViewport=studio.preview
    check(HeadComparison.select(actor,true) and LowerBody.select(actor,true) and MaskShellReview.select(actor,true),"existing independent finishes")
    var proofs:Dictionary={}
    for spec in [[225.0,"oblique"],[270.0,"side"],[180.0,"front"]]:
        var label:String=spec[1]
        studio.call("_infantry_review_look",spec[0],label)
        check(SurfaceReview.select(actor,true),"certified mask finish "+label)
        var original:Dictionary=_state(actor)
        var camera:Transform3D=studio.camera.global_transform
        var zoom:float=studio.camera.size
        var baseline:PackedByteArray=await _rounded_capture(view,label+"_baseline")
        var region:Rect2i=_head_rect(actor,studio.camera,view.size)
        check(SurfaceReview.select(actor,false) and Rounded.select(actor,true),"rounded geometry "+label)
        var candidate:PackedByteArray=await _rounded_capture(view,label+"_candidate")
        var proof:Dictionary=_pixel_proof(baseline,candidate,view.size,region)
        check(_pixel_gate(proof),"localized visible rounded geometry "+label)
        check(Rounded.select(actor,false) and SurfaceReview.select(actor,true) and _state(actor)==original,"exact restore "+label)
        var restored:PackedByteArray=await _rounded_capture(view,label+"_restored")
        check(baseline==restored and studio.model_root==actor and studio.preview==view and studio.camera.global_transform==camera and studio.camera.size==zoom,"exact raster and camera "+label)
        proofs[label]=proof
        check(SurfaceReview.select(actor,false),"release shading")
    studio.free()
    var f:FileAccess=FileAccess.open(ROUNDED_OUT+"/receipt.json",FileAccess.WRITE)
    if f==null:
        check(false,"rounded receipt")
    else:
        f.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"views":proofs,"failures":failures,"scope":"isolated geometry candidate; no public control or default changes"},"  "))
        f.close()
    if failures==0:print("PASS GUARD ROUNDED MASK REVIEW")
    quit(0 if failures==0 else 1)
