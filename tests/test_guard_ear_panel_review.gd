extends "res://tests/test_guard_helmet_panel_review.gd"
const EarPanel=preload("res://scripts/ui/InfantryGuardEarPanelReview.gd")
const EAR_PANEL_OUT:String="res://build/qa/guard-ear-panel-review"

func _ear_panel_frame(view:SubViewport,label:String)->PackedByteArray:
    for i in range(2):
        await process_frame
        await RenderingServer.frame_post_draw
    var im:Image=view.get_texture().get_image()
    if im==null or im.is_empty():
        check(false,"actual ear viewport")
        return PackedByteArray()
    im.convert(Image.FORMAT_RGBA8)
    check(im.save_png(EAR_PANEL_OUT+"/"+label+".png")==OK,"capture "+label)
    return im.get_data()

func _ear_maps(mat:StandardMaterial3D)->Dictionary:
    if not mat.normal_enabled:return {}
    var images:Array[Image]=[]
    var bytes:int=0
    for tex in [mat.albedo_texture,mat.roughness_texture,mat.normal_texture]:
        if tex==null:return {}
        var im:Image=tex.get_image()
        if im==null or im.get_size()!=EarPanel.SIZE or not im.has_mipmaps():return {}
        images.append(im)
        bytes+=im.get_data().size()
    if images[0].get_format()!=Image.FORMAT_RGB8 or images[1].get_format()!=Image.FORMAT_R8 or images[2].get_format()!=Image.FORMAT_RGB8 or mat.roughness_texture_channel!=BaseMaterial3D.TEXTURE_CHANNEL_RED:return {}
    var dark:int=0
    var relief:int=0
    for y in range(EarPanel.SIZE.y):
        for x in range(EarPanel.SIZE.x):
            var a:Color=images[0].get_pixel(x,y)
            var n:Color=images[2].get_pixel(x,y)
            if a.r<.95:dark+=1
            if absf(n.r-.5)>.02 or absf(n.g-.5)>.02:relief+=1
            if x>=105 and (a.r<.999 or absf(n.r-.5)>.005 or absf(n.g-.5)>.005):return {}
    if dark<100 or relief<100 or bytes!=152915:return {}
    return {"bytes":bytes,"dark":dark,"relief":relief,"roughness_format":"R8"}

# Reconstruct the previous grayscale RGB8 allocation from the exact R8
# base texels; prove every mip-level red byte and actual GL output equal.
func _legacy_roughness(mat:StandardMaterial3D)->ImageTexture:
    var scalar:Image=mat.roughness_texture.get_image()
    if scalar==null or scalar.get_format()!=Image.FORMAT_R8 or not scalar.has_mipmaps():return null
    var rgb:=Image.create(scalar.get_width(),scalar.get_height(),false,Image.FORMAT_RGB8)
    for y in range(scalar.get_height()):
        for x in range(scalar.get_width()):
            var r:float=scalar.get_pixel(x,y).r
            rgb.set_pixel(x,y,Color(r,r,r,1))
    if rgb.generate_mipmaps()!=OK:return null
    var src:PackedByteArray=scalar.get_data()
    var dst:PackedByteArray=rgb.get_data()
    if dst.size()!=src.size()*3:return null
    for i in range(src.size()):
        if dst[i*3]!=src[i] or dst[i*3+1]!=src[i] or dst[i*3+2]!=src[i]:return null
    return ImageTexture.create_from_image(rgb)

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(EAR_PANEL_OUT))==OK,"output")
    check(EarPanel.mesh_with_uv(null,1)==null,"missing mesh")
    var rows:Array[Dictionary]=[]
    for faction in range(8):
        var actor:Node3D=Models.build("line",faction,true,8)
        root.add_child(actor)
        check(not EarPanel.select(actor,true),"default excluded")
        if not Grip.apply(actor) or not Shoulder.apply(actor) or not Equipment.apply(actor) or not Face.apply(actor) or not HeadComparison.select(actor,true) or not MaskShellReview.select(actor,true) or not HelmetDetail.select(actor,true):
            check(false,"actual certified prerequisites")
            actor.free()
            continue
        var left:MeshInstance3D=actor.find_child(Face.EAR%-1,true,false) as MeshInstance3D
        var right:MeshInstance3D=actor.find_child(Face.EAR%1,true,false) as MeshInstance3D
        var original:Dictionary=_state(actor)
        var budget:int=_visible_triangles(actor)
        var saved:Mesh=right.mesh
        right.mesh=BoxMesh.new()
        var malformed:Dictionary=_state(actor)
        check(not EarPanel.select(actor,true) and _state(actor)==malformed and not actor.has_meta(EarPanel.BANK),"atomic late malformed right ear")
        right.mesh=saved
        var old:Array[Mesh]=[left.mesh,right.mesh]
        var materials:Array[Material]=[left.material_override,right.material_override]
        if not EarPanel.select(actor,true):
            check(false,"bilateral candidate")
            actor.free()
            continue
        var candidate:Dictionary=_state(actor)
        var changed:int=0
        var paths:Array[String]=[str(actor.get_path_to(left)),str(actor.get_path_to(right))]
        for key in original:
            if original[key]==candidate[key]:continue
            changed+=1
            check(key in paths,"only ear protectors changed")
            for field in ["transform","parent","visible","bounds"]:check(original[key][field]==candidate[key][field],"preserve "+field)
        check(changed==2 and original.size()==candidate.size() and _visible_triangles(actor)==budget,"exact two parts and triangle budget")
        var maps:Array[Dictionary]=[]
        for i in range(2):
            var part:MeshInstance3D=[left,right][i]
            var mesh:ArrayMesh=part.mesh as ArrayMesh
            var mat:StandardMaterial3D=part.material_override as StandardMaterial3D
            var exact:bool=mesh.get_aabb()==old[i].get_aabb() and mesh.get_faces()==old[i].get_faces() and mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]==old[i].surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
            check(exact and mat.albedo_color==materials[i].albedo_color and mat.metallic==materials[i].metallic,"exact authored geometry and paint")
            var proof:Dictionary=_ear_maps(mat)
            check(not proof.is_empty(),"actual texture budget and quiet island")
            maps.append(proof)
        if materials[0]==materials[1]:check(left.material_override==right.material_override,"shared maps for identical source")
        check(not HeadComparison.select(actor,false) and _state(actor)==candidate,"reject incompatible parent toggle")
        var saved_transform:Transform3D=right.transform
        right.position.y+=.001
        var bad:Dictionary=_state(actor)
        check(not EarPanel.select(actor,false) and _state(actor)==bad,"late restore atomic")
        right.transform=saved_transform
        check(EarPanel.select(actor,false) and _state(actor)==original,"exact original resources")
        check(EarPanel.select(actor,true) and _state(actor)==candidate,"warm exact resources")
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
            for part in [left,right]:
                check(part.mesh.get_instance_id()==candidate[str(actor.get_path_to(part))]["mesh"] and part.material_override.get_instance_id()==candidate[str(actor.get_path_to(part))]["material"],"ear resources retained")
        rows.append({"faction":faction,"poses":poses,"damage":5,"triangle_delta":0,"parts":changed,"maps":maps})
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
    check(HeadComparison.select(actor,true) and MaskShellReview.select(actor,true) and HelmetDetail.select(actor,true),"native finished helmet")
    var views:Dictionary={}
    for spec in [[90.0,"left"],[270.0,"right"],[225.0,"oblique"]]:
        var label:String=spec[1]
        studio.call("_infantry_review_look",spec[0],label)
        var baseline:Dictionary=_state(actor)
        var camera:Transform3D=studio.camera.global_transform
        var zoom:float=studio.camera.size
        var before:PackedByteArray=await _ear_panel_frame(view,label+"_original")
        var region:Rect2i=_head_rect(actor,studio.camera,view.size)
        check(EarPanel.select(actor,true),"candidate "+label)
        var after:PackedByteArray=await _ear_panel_frame(view,label+"_candidate")
        var proof:Dictionary=_pixel_proof(before,after,view.size,region)
        check(_pixel_gate(proof),"localized bilateral cup detail "+label)
        var helmet:MeshInstance3D=actor.find_child(HelmetBoot.HELMET,true,false) as MeshInstance3D
        var left:MeshInstance3D=actor.find_child(Face.EAR%-1,true,false) as MeshInstance3D
        var right:MeshInstance3D=actor.find_child(Face.EAR%1,true,false) as MeshInstance3D
        var materials:Array[StandardMaterial3D]=[]
        var originals:Array[Texture2D]=[]
        var legacy:Array[ImageTexture]=[]
        for part in [helmet,left,right]:
            var mat:StandardMaterial3D=part.material_override as StandardMaterial3D
            if mat in materials:continue
            materials.append(mat)
            originals.append(mat.roughness_texture)
            legacy.append(_legacy_roughness(mat))
        var unique:bool=materials.size()==2 and not legacy.has(null)
        check(unique,"exact shared ear and separate helmet RGB8 mip equivalence")
        if unique:
            for i in range(materials.size()):materials[i].roughness_texture=legacy[i]
        var rgb_frame:PackedByteArray=await _ear_panel_frame(view,label+"_legacy_rgb8")
        for i in range(materials.size()):materials[i].roughness_texture=originals[i]
        var r8_frame:PackedByteArray=await _ear_panel_frame(view,label+"_warm_r8")
        check(unique and after==rgb_frame and after==r8_frame,"pixel-identical R8 and legacy RGB8 render "+label)
        proof["r8_equals_rgb8"]=unique and after==rgb_frame and after==r8_frame
        proof["old_payload_bytes"]=589824
        proof["new_payload_bytes"]=458752
        check(EarPanel.select(actor,false) and _state(actor)==baseline,"restore "+label)
        var restored:PackedByteArray=await _ear_panel_frame(view,label+"_restored")
        check(restored==before and studio.model_root==actor and studio.preview==view and studio.camera.global_transform==camera and studio.camera.size==zoom,"exact raster and framing")
        views[label]=proof
    studio.free()
    var file:FileAccess=FileAccess.open(EAR_PANEL_OUT+"/receipt.json",FileAccess.WRITE)
    if file==null:check(false,"receipt")
    else:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"views":views,"failures":failures,"scope":"optional two ear protectors only"},"  "))
        file.close()
    if failures==0:print("PASS GUARD EAR PANEL PBR")
    quit(0 if failures==0 else 1)
