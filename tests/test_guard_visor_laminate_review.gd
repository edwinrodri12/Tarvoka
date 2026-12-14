extends "res://tests/test_guard_ear_panel_review.gd"
const Lens=preload("res://scripts/ui/InfantryGuardVisorLaminateReview.gd")
const LensCurved=preload("res://scripts/ui/InfantryGuardCurvedVisorReview.gd")
const LensModes=preload("res://scripts/ui/InfantryGuardMaskStudioModes.gd")
const LENS_OUT:String="res://build/qa/guard-visor-laminate"

func _lens_maps(mat:StandardMaterial3D,source:StandardMaterial3D)->Dictionary:
    if not mat.clearcoat_enabled or mat.clearcoat!=source.clearcoat or mat.clearcoat_roughness!=source.clearcoat_roughness or mat.normal_enabled or mat.emission_enabled or mat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED:return {}
    var images:Array[Image]=[]
    var bytes:int=0
    for tex in [mat.albedo_texture,mat.roughness_texture]:
        if tex==null:return {}
        var im:Image=tex.get_image()
        if im==null or im.get_size()!=Lens.SIZE or not im.has_mipmaps():return {}
        images.append(im)
        bytes+=im.get_data().size()
    if images[0].get_format()!=Image.FORMAT_RGB8 or images[1].get_format()!=Image.FORMAT_R8 or mat.roughness_texture_channel!=BaseMaterial3D.TEXTURE_CHANNEL_RED:return {}
    var changed:int=0
    var rough:int=0
    for y in range(Lens.SIZE.y):
        for x in range(Lens.SIZE.x):
            var a:Color=images[0].get_pixel(x,y)
            var r:Color=images[1].get_pixel(x,y)
            if a.r<.95:changed+=1
            if r.r>source.roughness+.02:rough+=1
            if a.a<.999 or r.a<.999:return {}
            if x>=217:
                if a!=Color.WHITE or absf(r.r-source.roughness)>.004:return {}
    if changed<500 or rough<100 or bytes!=174764:return {}
    return {"bytes":bytes,"tint_texels":changed,"roughness_texels":rough,"roughness_format":"R8"}

func _lens_frame(view:SubViewport,label:String)->PackedByteArray:
    for i in range(2):
        await process_frame
        await RenderingServer.frame_post_draw
    var im:Image=view.get_texture().get_image()
    if im==null or im.is_empty():
        check(false,"actual viewport")
        return PackedByteArray()
    im.convert(Image.FORMAT_RGBA8)
    check(im.save_png(LENS_OUT+"/"+label+".png")==OK,"capture "+label)
    return im.get_data()

func _atlas_proof()->bool:
    var rough:float=.085
    for j in range(129):
        var y:float=.10+.80*float(j)/128.0
        var left:Vector4=Lens._sample(Vector2(.05,y),rough)
        var right:Vector4=Lens._sample(Vector2(.80,y),rough)
        if not left.is_equal_approx(right):return false
        if not Lens._sample(Vector2(.04,y),rough).is_equal_approx(left):return false
        if not Lens._sample(Vector2(.81,y),rough).is_equal_approx(right):return false
    for i in range(257):
        var x:float=.05+.75*float(i)/256.0
        if not Lens._sample(Vector2(x,.08),rough).is_equal_approx(Lens._sample(Vector2(x,.10),rough)):return false
        if not Lens._sample(Vector2(x,.92),rough).is_equal_approx(Lens._sample(Vector2(x,.90),rough)):return false
    for x in [.85,.86,.95,1.0]:
        for y in [0.0,.35,.65,1.0]:
            if Lens._sample(Vector2(x,y),rough)!=Vector4(1,1,1,rough):return false
    return true

func _thin_seal_proof()->bool:
    var center:Vector4=Lens._sample(Vector2(.425,.5),.085)
    var inner:Vector4=Lens._sample(Vector2(.74,.5),.085)
    var edge:Vector4=Lens._sample(Vector2(.78,.5),.085)
    var rim:Vector4=Lens._sample(Vector2(.80,.5),.085)
    # A readable aperture, softer transition and still an actual sealing edge.
    return center.x>.80 and inner.x>.70 and edge.x>.63 and edge.x<inner.x and rim.x<.57 and rim.x>.50 and center.w<edge.w and edge.w<rim.w

func _press_lens(studio:Control)->bool:
    var buttons:Array[Button]=[]
    for node in studio._guard_grip_panel.find_children("*","Button",true,false):
        var b:Button=node as Button
        if b.text=="Cristal óptico":buttons.append(b)
    if buttons.size()!=1 or not buttons[0].is_visible_in_tree() or buttons[0].disabled:return false
    buttons[0].pressed.emit()
    return true

func _run()->void:
    check(_atlas_proof(),"mirror exact and protected optical atlas edges")
    check(_thin_seal_proof(),"thinner optical gasket and scalar roughness falloff")
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(LENS_OUT))==OK,"output")
    check(Lens.mesh_with_uv(null)==null,"reject missing geometry")
    var rows:Array[Dictionary]=[]
    for faction in range(8):
        var actor:Node3D=Models.build("line",faction,true,8)
        root.add_child(actor)
        check(not Lens.select(actor,true),"ordinary Guard excluded")
        if not Grip.apply(actor) or not Shoulder.apply(actor) or not Equipment.apply(actor) or not Face.apply(actor) or not HeadComparison.select(actor,true) or not MaskShellReview.select(actor,true) or not HelmetDetail.select(actor,true) or not EarPanel.select(actor,true):
            check(false,"certified prior layers")
            actor.free()
            continue
        var part:MeshInstance3D=actor.find_child(Face.VISOR,true,false) as MeshInstance3D
        var highlight:MeshInstance3D=actor.find_child(LensCurved.REFLECTION,true,false) as MeshInstance3D
        var old:ArrayMesh=part.mesh as ArrayMesh
        var material:StandardMaterial3D=part.material_override as StandardMaterial3D
        var baseline:Dictionary=_state(actor)
        var budget:int=_visible_triangles(actor)
        highlight.show()
        var malformed:Dictionary=_state(actor)
        check(not Lens.select(actor,true) and _state(actor)==malformed and not actor.has_meta(Lens.BANK),"reject visible fake highlight atomically")
        highlight.hide()
        if not Lens.select(actor,true):
            check(false,"actual optical candidate")
            actor.free()
            continue
        var after:Dictionary=_state(actor)
        var next:ArrayMesh=part.mesh as ArrayMesh
        var coat:StandardMaterial3D=part.material_override as StandardMaterial3D
        var exact:bool=next.get_faces()==old.get_faces() and next.get_aabb()==old.get_aabb() and next.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]==old.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
        check(exact and _visible_triangles(actor)==budget and not highlight.visible,"exact geometry and opaque reflection")
        var changed:int=0
        var path:String=str(actor.get_path_to(part))
        for key in baseline:
            if baseline[key]==after[key]:continue
            changed+=1
            check(key==path,"only visor changes")
            for field in ["transform","parent","visible","bounds"]:check(baseline[key][field]==after[key][field],"preserve "+field)
        check(changed==1 and baseline.size()==after.size() and coat.albedo_color==material.albedo_color and coat.metallic==material.metallic,"same authored paint and parts")
        var maps:Dictionary=_lens_maps(coat,material)
        check(not maps.is_empty(),"actual bounded optical maps")
        check(not HeadComparison.select(actor,false) and _state(actor)==after,"reject incompatible parent")
        var highlight_transform:Transform3D=highlight.transform
        highlight.position.x+=.001
        var bad:Dictionary=_state(actor)
        check(not Lens.select(actor,false) and _state(actor)==bad,"late restore rejected without mutations")
        highlight.transform=highlight_transform
        check(Lens.select(actor,false) and _state(actor)==baseline,"exact original resources")
        check(Lens.select(actor,true) and _state(actor)==after,"warm exact resources")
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
            check(part.mesh==next and part.material_override==coat,"optical resources retained")
        rows.append({"faction":faction,"poses":poses,"damage":5,"exact_geometry":exact,"triangle_delta":0,"maps":maps})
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
    check(studio.call("_guard_grip_compare",true,true,true,true,true,true,2),"native inspection entry")
    studio.call("_infantry_review_focus",true)
    var actor:Node3D=studio.model_root
    var view:SubViewport=studio.preview
    check(HeadComparison.select(actor,true) and MaskShellReview.select(actor,true) and HelmetDetail.select(actor,true) and EarPanel.select(actor,true),"actual helmet and ear layers")
    for i in range(3):check(LensModes.cycle(actor),"actual mask layer cycle")
    check(LensModes.mode(actor)==3,"mask PBR active")
    await process_frame
    await process_frame
    var controls:Dictionary=studio.call("_guard_web_controls_snapshot")
    var button_info:Dictionary=controls.get("buttons",{}).get("visor_laminate",{})
    check(button_info.get("label_fits")==true,"optical control fits desktop sidebar "+str(button_info))
    var views:Dictionary={}
    for spec in [[180.0,"front"],[225.0,"oblique"],[270.0,"side"]]:
        var label:String=spec[1]
        studio.call("_infantry_review_look",spec[0],label)
        var baseline:Dictionary=_state(actor)
        var original_entry:Dictionary=studio.call("_guard_entry_evidence")
        check(original_entry.get("visor_laminate",{}).get("active")==false,"original optical evidence")
        var camera:Transform3D=studio.camera.global_transform
        var zoom:float=studio.camera.size
        var before:PackedByteArray=await _lens_frame(view,label+"_original")
        var region:Rect2i=_head_rect(actor,studio.camera,view.size)
        check(_press_lens(studio) and actor.has_meta(Lens.FLAG),"actual candidate button "+label)
        var current_entry:Dictionary=studio.call("_guard_entry_evidence")
        var optical:Dictionary=current_entry.get("visor_laminate",{})
        check(optical.get("active")==true and optical.get("triangles")==112 and optical.get("albedo_map")==true and optical.get("roughness_map")==true and optical.get("reflection_hidden")==true,"actual opaque optical evidence")
        for key in ["helmet_panel","ear_panel","mask_studio_mode","visible_triangles","transparent_surfaces"]:check(current_entry.get(key)==original_entry.get(key),"independent "+key)
        var active_state:Dictionary=_state(actor)
        studio.call("_guard_head_comparison_button")
        check(_state(actor)==active_state and actor.has_meta(Lens.FLAG),"reject incompatible parent control atomically")
        var after:PackedByteArray=await _lens_frame(view,label+"_candidate")
        var proof:Dictionary=_pixel_proof(before,after,view.size,region)
        check(_pixel_gate(proof),"localized optical raster "+label)
        check(_press_lens(studio) and not actor.has_meta(Lens.FLAG) and _state(actor)==baseline,"actual restore button "+label)
        check(studio.call("_guard_entry_evidence")==original_entry,"exact original entry evidence")
        var restored:PackedByteArray=await _lens_frame(view,label+"_restored")
        check(restored==before and studio.model_root==actor and studio.preview==view and studio.camera.global_transform==camera and studio.camera.size==zoom,"exact raster and framing")
        views[label]=proof
    root.size=Vector2i(844,390)
    await process_frame
    await process_frame
    controls=studio.call("_guard_web_controls_snapshot")
    button_info=controls.get("buttons",{}).get("visor_laminate",{})
    check(button_info.get("label_fits")==true,"optical control fits mobile sidebar "+str(button_info))
    var mobile_original:Dictionary=_state(actor)
    check(_press_lens(studio) and actor.has_meta(Lens.FLAG),"mobile optical button")
    check(_press_lens(studio) and not actor.has_meta(Lens.FLAG) and _state(actor)==mobile_original,"mobile optical exact return")
    check(_press_lens(studio) and actor.has_meta(Lens.FLAG),"active before specialist transition")
    var retired:WeakRef=weakref(actor)
    studio.call("_display_role","infantry_engineer")
    await process_frame
    var other:Node3D=studio.model_root
    studio.call("_guard_visor_laminate_button")
    check(studio.model_root==other and not other.has_meta(Lens.FLAG) and studio.call("_guard_visor_laminate_evidence").is_empty(),"specialist isolated")
    await process_frame
    await process_frame
    check(retired.get_ref()==null,"retired optical actor released")
    studio.free()
    var file:FileAccess=FileAccess.open(LENS_OUT+"/receipt.json",FileAccess.WRITE)
    if file==null:check(false,"receipt")
    else:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"views":views,"failures":failures,"native_button":true,"scope":"opaque curved optical laminate, three other PBR layers active"},"  "))
        file.close()
    if failures==0:print("PASS GUARD VISOR OPTICAL LAMINATE")
    quit(0 if failures==0 else 1)
