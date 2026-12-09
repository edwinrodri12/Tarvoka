extends "res://tests/test_guard_continuous_mask_review.gd"
const Relief=preload("res://scripts/ui/InfantryGuardMaskReliefReview.gd")
const RELIEF_OUT:String="res://build/qa/guard-mask-relief-review"

func _texture_proof(mat:StandardMaterial3D)->Dictionary:
    if not mat.normal_enabled or mat.albedo_texture==null or mat.roughness_texture==null or mat.normal_texture==null:return {}
    var bytes:int=0
    var images:Array[Image]=[]
    for tex in [mat.albedo_texture,mat.roughness_texture,mat.normal_texture]:
        var im:Image=tex.get_image()
        if im==null or im.get_size()!=Relief.TEX_SIZE or not im.has_mipmaps():return {}
        bytes+=im.get_data().size()
        images.append(im)
    var dark:int=0
    var relief:int=0
    var rough:int=0
    for y in range(Relief.TEX_SIZE.y):
        for x in range(Relief.TEX_SIZE.x):
            var a:Color=images[0].get_pixel(x,y)
            var n:Color=images[2].get_pixel(x,y)
            if a.r<.8:dark+=1
            if absf(n.r-.5)>.025 or absf(n.g-.5)>.025:relief+=1
            if images[1].get_pixel(x,y).r>images[1].get_pixel(Relief.TEX_SIZE.x-1,y).r+.01:rough+=1
            if x>95 and (a.r<.999 or absf(n.r-.5)>.005 or absf(n.g-.5)>.005):return {}
    if dark<30 or relief<30 or rough<30 or bytes>110000:return {}
    return {"bytes":bytes,"dark_texels":dark,"relief_texels":relief,"roughness_texels":rough,"textures":3}

func _relief_capture(view:SubViewport,label:String)->PackedByteArray:
    for i in range(2):
        await process_frame
        await RenderingServer.frame_post_draw
    var im:Image=view.get_texture().get_image()
    if im==null or im.is_empty():
        check(false,"missing real relief frame")
        return PackedByteArray()
    im.convert(Image.FORMAT_RGBA8)
    check(im.save_png(RELIEF_OUT+"/"+label+".png")==OK,"capture "+label)
    return im.get_data()

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(RELIEF_OUT))==OK,"output")
    check(Relief.mesh_with_uv(null)==null,"null rejected")
    var rows:Array[Dictionary]=[]
    for faction in range(8):
        var actor:Node3D=Models.build("line",faction,true,8)
        root.add_child(actor)
        check(not Relief.select(actor,true),"default excluded")
        if not Grip.apply(actor) or not Shoulder.apply(actor) or not Equipment.apply(actor) or not Face.apply(actor) or not Jaw.apply(actor) or not Mask.apply(actor) or not Rounded.select(actor,true) or not HeadComparison.select(actor,true) or not Continuous.select(actor,true):
            check(false,"certified continuous prerequisites")
            actor.free()
            continue
        var chin:MeshInstance3D=actor.find_child(Jaw.CHIN,true,false) as MeshInstance3D
        var old:ArrayMesh=chin.mesh as ArrayMesh
        var old_mat:StandardMaterial3D=chin.material_override as StandardMaterial3D
        var baseline:Dictionary=_state(actor)
        var triangles:int=_visible_triangles(actor)
        var before_contact:Dictionary=_contact_proof(actor)
        var before_visor:Dictionary=_visor_contact(actor)
        if not Relief.select(actor,true):
            check(false,"PBR relief selected")
            actor.free()
            continue
        var candidate:Dictionary=_state(actor)
        var path:String=str(actor.get_path_to(chin))
        var next:ArrayMesh=chin.mesh as ArrayMesh
        var mat:StandardMaterial3D=chin.material_override as StandardMaterial3D
        var a:Array=old.surface_get_arrays(0)
        var b:Array=next.surface_get_arrays(0)
        var exact:bool=old.get_aabb()==next.get_aabb() and old.get_faces()==next.get_faces() and a[Mesh.ARRAY_VERTEX]==b[Mesh.ARRAY_VERTEX]
        for channel in range(Mesh.ARRAY_MAX):
            if channel not in [Mesh.ARRAY_NORMAL,Mesh.ARRAY_TANGENT,Mesh.ARRAY_TEX_UV]:exact=exact and a[channel]==b[channel]
        check(exact and _visible_triangles(actor)==triangles,"exact geometry, zero triangle cost")
        check(_contact_proof(actor)==before_contact and _visor_contact(actor)==before_visor,"exact physical contacts")
        var changed:int=0
        for key in baseline:
            if baseline[key]==candidate[key]:continue
            changed+=1
            check(key==path,"only central plate changed")
            for field in ["transform","parent","visible","bounds"]:check(baseline[key][field]==candidate[key][field],"preserve "+field)
        check(changed==1 and candidate.size()==baseline.size(),"same nodes")
        check(mat!=old_mat and mat.albedo_color==old_mat.albedo_color and mat.metallic==old_mat.metallic and not old_mat.normal_enabled and old_mat.albedo_texture==null,"isolated cloned material")
        var topology:Dictionary=_rounded_topology(next,192,98,288)
        var texture:Dictionary=_texture_proof(mat)
        check(not topology.is_empty() and not texture.is_empty(),"mesh basis and real maps")
        check(not Continuous.select(actor,false) and _state(actor)==candidate,"no incompatible layer removal")
        check(Relief.select(actor,false) and _state(actor)==baseline,"exact restore")
        check(Relief.select(actor,true) and _state(actor)==candidate,"exact warm cache")
        var poses:int=0
        for kind in ["idle","move","aim","attack","capture","damage"]:
            for phase in [0.0,.375,1.0]:
                for heading in [Vector2i(0,-1),Vector2i(1,0)]:
                    check(Models.pose_model("line",actor,kind,phase,heading),"pose")
                    var e:Dictionary=_error(actor)
                    check(e.get("wrist",1.0)<1e-5 and e.get("elbow",1.0)<1e-5,"grip")
                    poses+=1
        for stage in range(5):
            check(Family.set_damage(actor,stage),"damage")
            check(chin.mesh==next and chin.material_override==mat,"resources survive damage")
        rows.append({"faction":faction,"poses":poses,"damage_stages":5,"triangle_delta":0,"exact_geometry":exact,"topology":topology,"texture":texture})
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
    check(studio.call("_guard_grip_compare",true,true,true,true,true,true,2),"native baseline")
    studio.call("_infantry_review_focus",true)
    var actor:Node3D=studio.model_root
    var view:SubViewport=studio.preview
    check(Rounded.select(actor,true) and HeadComparison.select(actor,true) and LowerBody.select(actor,true) and MaskShellReview.select(actor,true) and Continuous.select(actor,true),"actual continuous")
    var proofs:Dictionary={}
    for spec in [[180.0,"front"],[225.0,"oblique"]]:
        var label:String=spec[1]
        studio.call("_infantry_review_look",spec[0],label)
        var baseline:Dictionary=_state(actor)
        var camera:Transform3D=studio.camera.global_transform
        var zoom:float=studio.camera.size
        var before:PackedByteArray=await _relief_capture(view,label+"_baseline")
        var region:Rect2i=_head_rect(actor,studio.camera,view.size)
        check(Relief.select(actor,true),"actual relief "+label)
        var after:PackedByteArray=await _relief_capture(view,label+"_candidate")
        var proof:Dictionary=_pixel_proof(before,after,view.size,region)
        check(_pixel_gate(proof),"localized real relief "+label)
        check(Relief.select(actor,false) and _state(actor)==baseline,"exact original resources")
        var restored:PackedByteArray=await _relief_capture(view,label+"_restored")
        check(before==restored and studio.model_root==actor and studio.preview==view and studio.camera.global_transform==camera and studio.camera.size==zoom,"exact raster and framing")
        proofs[label]=proof
    studio.free()
    var f:FileAccess=FileAccess.open(RELIEF_OUT+"/receipt.json",FileAccess.WRITE)
    if f==null:check(false,"receipt")
    else:
        f.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"views":proofs,"failures":failures,"scope":"isolated PBR relief, exact continuous geometry, no default change"},"  "))
        f.close()
    if failures==0:print("PASS GUARD MASK PBR RELIEF")
    quit(0 if failures==0 else 1)
