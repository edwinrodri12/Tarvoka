extends "res://tests/test_guard_visor_laminate_review.gd"
const Textile=preload("res://scripts/ui/InfantryGuardPackTextileReview.gd")
const Chest=preload("res://scripts/ui/InfantryGuardChestPanelReview.gd")
const PACK_OUT:String="res://build/qa/guard-pack-textile"

func _pack_maps(mat:StandardMaterial3D,source:StandardMaterial3D)->Dictionary:
    if not mat.normal_enabled or mat.albedo_color!=source.albedo_color or mat.metallic!=source.metallic:return {}
    var images:Array[Image]=[]
    var bytes:int=0
    for tex in [mat.albedo_texture,mat.roughness_texture,mat.normal_texture]:
        if tex==null:return {}
        var im:Image=tex.get_image()
        if im==null or im.get_size()!=Textile.SIZE or not im.has_mipmaps():return {}
        images.append(im)
        bytes+=im.get_data().size()
    if images[0].get_format()!=Image.FORMAT_RGB8 or images[1].get_format()!=Image.FORMAT_R8 or images[2].get_format()!=Image.FORMAT_RGB8 or bytes!=152915:return {}
    var relief:int=0
    var dark:int=0
    for y in range(Textile.SIZE.y):
        for x in range(Textile.SIZE.x):
            var a:Color=images[0].get_pixel(x,y)
            var r:Color=images[1].get_pixel(x,y)
            var n:Color=images[2].get_pixel(x,y)
            if a.r<.95:dark+=1
            if absf(n.r-.5)>.02 or absf(n.g-.5)>.02:relief+=1
            if x<10 or x>=118 or y<20:
                if a!=Color.WHITE or absf(r.r-source.roughness)>.004 or absf(n.r-.5)>.005 or absf(n.g-.5)>.005:return {}
    if dark<100 or relief<100:return {}
    return {"bytes":bytes,"dark":dark,"relief":relief,"roughness_format":"R8"}

func _pack_rect(part:MeshInstance3D,camera:Camera3D,size:Vector2i)->Rect2i:
    var lo:=Vector2(INF,INF)
    var hi:=Vector2(-INF,-INF)
    for i in range(8):
        var p:Vector2=camera.unproject_position(part.to_global(part.mesh.get_aabb().get_endpoint(i)))
        lo=lo.min(p)
        hi=hi.max(p)
    var a:=Vector2i(int(floor(lo.x))-8,int(floor(lo.y))-8)
    var b:=Vector2i(int(ceil(hi.x))+9,int(ceil(hi.y))+9)
    return Rect2i(a,b-a).intersection(Rect2i(Vector2i.ZERO,size))

func _pack_frame(view:SubViewport,label:String)->PackedByteArray:
    for i in range(2):
        await process_frame
        await RenderingServer.frame_post_draw
    var im:Image=view.get_texture().get_image()
    if im==null or im.is_empty():return PackedByteArray()
    im.convert(Image.FORMAT_RGBA8)
    check(im.save_png(PACK_OUT+"/"+label+".png")==OK,"capture "+label)
    return im.get_data()

func _pack_uv_contract(source:ArrayMesh)->bool:
    var faces:PackedVector3Array=source.get_faces()
    var bounds:AABB=source.get_aabb()
    var tops:int=0
    var bottoms:int=0
    for i in range(0,faces.size(),3):
        var top:bool=true
        var bottom:bool=true
        for j in range(3):
            top=top and absf(faces[i+j].y-bounds.end.y)<1e-5
            bottom=bottom and absf(faces[i+j].y-bounds.position.y)<1e-5
        var uv:PackedVector2Array=Textile._triangle_uv(faces,i,bounds)
        if uv.size()!=3 or absf((uv[1]-uv[0]).cross(uv[2]-uv[0]))<1e-9:return false
        if top or bottom:
            if top:tops+=1
            else:bottoms+=1
            for p in uv:
                if p.y>.11 or Textile._height(p)!=0.0:return false
    return tops==10 and bottoms==10 and faces.size()==300

func _press_pack(studio:Control)->bool:
    var buttons:Array[Button]=[]
    for node in studio._guard_grip_panel.find_children("*","Button",true,false):
        var b:Button=node as Button
        if b.text=="Mochila PBR":buttons.append(b)
    if buttons.size()!=1 or not buttons[0].is_visible_in_tree() or buttons[0].disabled:return false
    buttons[0].pressed.emit()
    return true

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(PACK_OUT))==OK,"output")
    check(Textile.mesh_with_uv(null)==null,"reject absent plate")
    var rows:Array[Dictionary]=[]
    for faction in range(8):
        var actor:Node3D=Models.build("line",faction,true,8)
        root.add_child(actor)
        check(not Textile.select(actor,true),"default excluded")
        if not Grip.apply(actor) or not Shoulder.apply(actor) or not Equipment.apply(actor) or not Face.apply(actor) or not HeadComparison.select(actor,true) or not Lens.select(actor,true) or not Chest.select(actor,true):
            check(false,"certified prerequisites")
            actor.free()
            continue
        var part:MeshInstance3D=actor.find_child(Textile.BODY,true,false) as MeshInstance3D
        var badge:MeshInstance3D=actor.find_child(Textile.ATTACHMENTS[0],true,false) as MeshInstance3D
        var base:Dictionary=_state(actor)
        var budget:int=_visible_triangles(actor)
        var old:ArrayMesh=part.mesh as ArrayMesh
        check(_pack_uv_contract(old),"exact 100-triangle pack and nondegenerate quiet cap UVs")
        var mat:StandardMaterial3D=part.material_override as StandardMaterial3D
        for label in Textile.ATTACHMENTS:
            var attachment:MeshInstance3D=actor.find_child(label,true,false) as MeshInstance3D
            check(is_instance_valid(attachment),"pack attachment exists "+label)
            if not is_instance_valid(attachment):continue
            var was_visible:bool=attachment.visible
            attachment.visible=not was_visible
            var malformed:Dictionary=_state(actor)
            check(not Textile.select(actor,true) and _state(actor)==malformed and not actor.has_meta(Textile.BANK) and not actor.has_meta(Textile.FLAG),"reject malformed initial pack hardware "+label)
            attachment.visible=was_visible
        check(_state(actor)==base,"all initial hardware restored")
        if not Textile.select(actor,true):
            check(false,"actual pack textile candidate")
            actor.free()
            continue
        var active:Dictionary=_state(actor)
        var exact:bool=part.mesh.get_faces()==old.get_faces() and part.mesh.get_aabb()==old.get_aabb() and (part.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]==old.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
        var changed:int=0
        var path:String=str(actor.get_path_to(part))
        for k in base:
            if base[k]==active[k]:continue
            changed+=1
            check(k==path,"only existing pack changes")
            for field in ["parent","transform","visible","bounds"]:check(base[k][field]==active[k][field],"preserve "+field)
        check(exact and changed==1 and _visible_triangles(actor)==budget and base.size()==active.size(),"same closed geometry and budget")
        var maps:Dictionary=_pack_maps(part.material_override as StandardMaterial3D,mat)
        check(not maps.is_empty(),"bounded textile textures and quiet atlas seam")
        var saved:Transform3D=badge.transform
        badge.position.x+=.001
        var bad:Dictionary=_state(actor)
        check(not Textile.select(actor,false) and _state(actor)==bad,"reject late badge mutation")
        badge.transform=saved
        check(Textile.select(actor,false) and _state(actor)==base,"exact restore")
        check(Textile.select(actor,true) and _state(actor)==active,"warm exact resources")
        for label in Textile.ATTACHMENTS:
            var attachment:MeshInstance3D=actor.find_child(label,true,false) as MeshInstance3D
            if not is_instance_valid(attachment):continue
            var was_visible:bool=attachment.visible
            attachment.visible=not was_visible
            var malformed:Dictionary=_state(actor)
            check(not Textile.select(actor,true) and not Textile.select(actor,false) and _state(actor)==malformed and actor.has_meta(Textile.FLAG),"reject malformed warm hardware "+label)
            attachment.visible=was_visible
        actor.set_meta(Textile.FLAG,false)
        check(not Textile.select(actor,false) and not Textile.select(actor,true) and _state(actor)==active,"reject false active marker without changing resources")
        actor.set_meta(Textile.FLAG,true)
        check(Textile.select(actor,false) and _state(actor)==base,"restore after hardware faults")
        check(Textile.select(actor,true) and _state(actor)==active,"reuse after hardware faults")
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
            check(part.mesh.get_instance_id()==active[path]["mesh"] and part.material_override.get_instance_id()==active[path]["material"],"retained armor")
        rows.append({"faction":faction,"poses":poses,"damage":5,"hardware_faults":14,"triangle_delta":0,"exact_geometry":exact,"maps":maps})
        actor.free()
    root.size=Vector2i(1280,720)
    var scene:PackedScene=load("res://scenes/UnitArtStudioWeb.tscn") as PackedScene
    if scene==null:
        quit(1)
        return
    var studio:Control=scene.instantiate() as Control
    root.add_child(studio)
    await process_frame
    await process_frame
    studio.call("_studio_jump_category",0)
    studio.call("_studio_select_tab",1)
    studio.call("_display_role","line")
    check(studio.call("_guard_grip_compare",true,true,true,true,true,true,2),"actual Studio")
    var actor:Node3D=studio.model_root
    check(not actor.has_meta(Equipment.FLAG) and bool(actor.get_meta(Textile.Armor.FLAG,false)) and bool(actor.get_meta(Textile.Pack.FLAG,false)),"actual Studio individual armor and pack flags")
    check(HeadComparison.select(actor,true) and Lens.select(actor,true) and MaskShellReview.select(actor,true) and HelmetDetail.select(actor,true) and EarPanel.select(actor,true) and Chest.select(actor,true),"all existing PBR layers coexist")
    for i in range(3):check(LensModes.cycle(actor),"mask cycle")
    check(LensModes.mode(actor)==3,"manufactured mask active")
    await process_frame
    await process_frame
    check(studio.call("_guard_web_controls_snapshot").get("buttons",{}).get("pack_textile",{}).get("label_fits")==true,"desktop pack label fits")
    studio.set_process(false)
    var part:MeshInstance3D=actor.find_child(Textile.BODY,true,false) as MeshInstance3D
    var view:SubViewport=studio.preview
    var camera:Camera3D=studio.camera
    var views:Dictionary={}
    for spec in [[Vector3(0,.10,1),"rear"],[Vector3(.68,.20,1),"oblique"]]:
        var label:String=spec[1]
        var center:Vector3=part.to_global(part.mesh.get_aabb().get_center())
        var direction:Vector3=(part.global_transform.basis*(spec[0] as Vector3)).normalized()
        camera.projection=Camera3D.PROJECTION_ORTHOGONAL
        camera.size=1.40
        camera.near=.05
        camera.far=100.0
        camera.global_position=center+direction*6.0
        camera.look_at(center,Vector3.UP)
        var original:Dictionary=_state(actor)
        var region:Rect2i=_pack_rect(part,camera,view.size)
        var before:PackedByteArray=await _pack_frame(view,label+"_original")
        var entry:Dictionary=studio.call("_guard_entry_evidence")
        var pose:Transform3D=camera.global_transform
        var zoom:float=camera.size
        check(_press_pack(studio) and actor.has_meta(Textile.FLAG),"actual pack button "+label)
        var current:Dictionary=studio.call("_guard_entry_evidence")
        var pack:Dictionary=current.get("pack_textile",{})
        check(pack.get("active")==true and pack.get("triangles")==100 and pack.get("normal_map")==true and pack.get("attachments")==entry.get("pack_textile",{}).get("attachments") and pack.get("attachments",[]).size()==7,"actual pack evidence")
        for key in entry:
            if key!="pack_textile":check(current.get(key)==entry[key],"independent "+key)
        var after:PackedByteArray=await _pack_frame(view,label+"_candidate")
        var proof:Dictionary=_pixel_proof(before,after,view.size,region)
        check(_pixel_gate(proof),"localized pack raster "+label)
        check(_press_pack(studio) and not actor.has_meta(Textile.FLAG) and _state(actor)==original,"actual restore "+label)
        check(studio.call("_guard_entry_evidence")==entry and camera.global_transform==pose and camera.size==zoom and studio.preview==view and studio.model_root==actor,"same native actor and camera")
        var restored:PackedByteArray=await _pack_frame(view,label+"_restored")
        check(restored==before,"exact raster "+label)
        views[label]=proof
    studio.set_process(true)
    root.size=Vector2i(844,390)
    await process_frame
    await process_frame
    check(studio.call("_guard_web_controls_snapshot").get("buttons",{}).get("pack_textile",{}).get("label_fits")==true,"landscape pack label fits")
    var mobile:Dictionary=_state(actor)
    check(_press_pack(studio) and actor.has_meta(Textile.FLAG),"mobile pack control")
    check(_press_pack(studio) and _state(actor)==mobile,"mobile exact restore")
    check(_press_pack(studio) and actor.has_meta(Textile.FLAG),"active before transition")
    var retired:WeakRef=weakref(actor)
    studio.call("_display_role","infantry_engineer")
    await process_frame
    var other:Node3D=studio.model_root
    studio.call("_guard_pack_textile_button")
    check(studio.model_root==other and not other.has_meta(Textile.FLAG) and studio.call("_guard_pack_textile_evidence").is_empty(),"specialist isolation")
    await process_frame
    await process_frame
    check(retired.get_ref()==null,"retired actor released")
    studio.free()
    var file:FileAccess=FileAccess.open(PACK_OUT+"/receipt.json",FileAccess.WRITE)
    if file==null:check(false,"receipt")
    else:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"views":views,"failures":failures,"native_button":true,"scope":"one existing rucksack, chest and optical coexistence; projected pack region"}, "  "))
        file.close()
    if failures==0:print("PASS GUARD PACK TEXTILE PBR")
    quit(0 if failures==0 else 1)
