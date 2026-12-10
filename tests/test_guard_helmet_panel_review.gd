extends "res://tests/test_guard_mask_relief_review.gd"
const HelmetDetail=preload("res://scripts/ui/InfantryGuardHelmetPanelReview.gd")
const HelmetShell=preload("res://scripts/ui/InfantryGuardHelmetShellReview.gd")
const HelmetBoot=preload("res://scripts/ui/InfantryGuardBootFinish.gd")
const HELMET_OUT:String="res://build/qa/guard-helmet-panel-review"

func _helmet_capture(view:SubViewport,label:String)->PackedByteArray:
    for i in range(2):
        await process_frame
        await RenderingServer.frame_post_draw
    var im:Image=view.get_texture().get_image()
    if im==null or im.is_empty():
        check(false,"actual helmet raster")
        return PackedByteArray()
    im.convert(Image.FORMAT_RGBA8)
    check(im.save_png(HELMET_OUT+"/"+label+".png")==OK,"capture "+label)
    return im.get_data()

func _map_proof(mat:StandardMaterial3D)->Dictionary:
    if not mat.normal_enabled:return {}
    var images:Array[Image]=[]
    var bytes:int=0
    for tex in [mat.albedo_texture,mat.roughness_texture,mat.normal_texture]:
        if tex==null:return {}
        var im:Image=tex.get_image()
        if im==null or im.get_size()!=HelmetDetail.SIZE or not im.has_mipmaps():return {}
        images.append(im)
        bytes+=im.get_data().size()
    if images[0].get_format()!=Image.FORMAT_RGB8 or images[1].get_format()!=Image.FORMAT_R8 or images[2].get_format()!=Image.FORMAT_RGB8 or mat.roughness_texture_channel!=BaseMaterial3D.TEXTURE_CHANNEL_RED:return {}
    var changed:int=0
    var relief:int=0
    for y in range(HelmetDetail.SIZE.y):
        for x in range(HelmetDetail.SIZE.x):
            var a:Color=images[0].get_pixel(x,y)
            var n:Color=images[2].get_pixel(x,y)
            if a.r<.97:changed+=1
            if absf(n.r-.5)>.015 or absf(n.g-.5)>.015:relief+=1
            if x<18 or x>237 or y<16:
                if a.r<.999 or absf(n.r-.5)>.005 or absf(n.g-.5)>.005:return {}
    if changed<100 or relief<100 or bytes!=305837:return {}
    return {"bytes":bytes,"dark_texels":changed,"normal_texels":relief,"roughness_format":"R8"}

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(HELMET_OUT))==OK,"output")
    check(HelmetDetail.mesh_with_uv(null)==null,"reject missing geometry")
    var rows:Array[Dictionary]=[]
    for faction in range(8):
        var actor:Node3D=Models.build("line",faction,true,8)
        root.add_child(actor)
        check(not HelmetDetail.select(actor,true),"reject default")
        if not Grip.apply(actor) or not Shoulder.apply(actor) or not Equipment.apply(actor) or not Face.apply(actor) or not HeadComparison.select(actor,true) or not MaskShellReview.select(actor,true):
            check(false,"certified shell prerequisites")
            actor.free()
            continue
        var helmet:MeshInstance3D=actor.find_child(HelmetBoot.HELMET,true,false) as MeshInstance3D
        var band:MeshInstance3D=actor.find_child(HelmetShell.BAND,true,false) as MeshInstance3D
        var before:Dictionary=_state(actor)
        var old:ArrayMesh=helmet.mesh as ArrayMesh
        var material:StandardMaterial3D=helmet.material_override as StandardMaterial3D
        var budget:int=_visible_triangles(actor)
        if not HelmetDetail.select(actor,true):
            check(false,"select actual helmet panel")
            actor.free()
            continue
        var after:Dictionary=_state(actor)
        var next:ArrayMesh=helmet.mesh as ArrayMesh
        var coat:StandardMaterial3D=helmet.material_override as StandardMaterial3D
        var exact:bool=old.get_faces()==next.get_faces() and old.get_aabb()==next.get_aabb() and old.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]==next.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
        var delta:int=_visible_triangles(actor)-budget
        check(exact and delta==0,"exact geometry and triangle budget")
        var changed:int=0
        var path:String=str(actor.get_path_to(helmet))
        for key in before:
            if before[key]==after[key]:continue
            changed+=1
            check(key==path,"only helmet changed")
            for field in ["transform","parent","visible","bounds"]:check(before[key][field]==after[key][field],"preserve "+field)
        check(changed==1 and before.size()==after.size() and coat.albedo_color==material.albedo_color and coat.metallic==material.metallic,"same parts and paint")
        var maps:Dictionary=_map_proof(coat)
        check(not maps.is_empty(),"bounded actual PBR maps")
        check(not MaskShellReview.select(actor,false) and _state(actor)==after,"reject incompatible parent toggle")
        var saved:Transform3D=band.transform
        band.position.x+=.001
        var bad:Dictionary=_state(actor)
        check(not HelmetDetail.select(actor,false) and _state(actor)==bad,"reject changed stripe without mutation")
        band.transform=saved
        check(HelmetDetail.select(actor,false) and _state(actor)==before,"exact restore")
        check(HelmetDetail.select(actor,true) and _state(actor)==after,"warm exact reuse")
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
            check(helmet.mesh==next and helmet.material_override==coat,"resources survive damage")
        rows.append({"faction":faction,"poses":poses,"damage":5,"exact_geometry":exact,"triangle_delta":delta,"maps":maps})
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
    check(HeadComparison.select(actor,true) and MaskShellReview.select(actor,true),"native rounded shell")
    var views:Dictionary={}
    for spec in [[225.0,"oblique"],[270.0,"side"],[0.0,"rear"]]:
        var label:String=spec[1]
        studio.call("_infantry_review_look",spec[0],label)
        var baseline:Dictionary=_state(actor)
        var camera:Transform3D=studio.camera.global_transform
        var zoom:float=studio.camera.size
        var before:PackedByteArray=await _helmet_capture(view,label+"_original")
        var region:Rect2i=_head_rect(actor,studio.camera,view.size)
        check(HelmetDetail.select(actor,true),"native candidate "+label)
        var after:PackedByteArray=await _helmet_capture(view,label+"_candidate")
        var proof:Dictionary=_pixel_proof(before,after,view.size,region)
        check(_pixel_gate(proof),"localized helmet raster "+label)
        check(HelmetDetail.select(actor,false) and _state(actor)==baseline,"exact restore")
        var restored:PackedByteArray=await _helmet_capture(view,label+"_restored")
        check(restored==before and studio.model_root==actor and studio.preview==view and studio.camera.global_transform==camera and studio.camera.size==zoom,"exact raster and framing")
        views[label]=proof
    studio.free()
    var file:FileAccess=FileAccess.open(HELMET_OUT+"/receipt.json",FileAccess.WRITE)
    if file==null:check(false,"receipt")
    else:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"views":views,"failures":failures,"scope":"isolated helmet surface only"},"  "))
        file.close()
    if failures==0:print("PASS GUARD HELMET PANEL PBR")
    quit(0 if failures==0 else 1)
