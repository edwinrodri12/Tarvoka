extends "res://tests/test_guard_visor_laminate_review.gd"
const Chest=preload("res://scripts/ui/InfantryGuardChestPanelReview.gd")
const CHEST_OUT:String="res://build/qa/guard-chest-panel"

func _chest_maps(mat:StandardMaterial3D,source:StandardMaterial3D)->Dictionary:
    if not mat.normal_enabled or mat.albedo_color!=source.albedo_color or mat.metallic!=source.metallic:return {}
    var images:Array[Image]=[]
    var bytes:int=0
    for tex in [mat.albedo_texture,mat.roughness_texture,mat.normal_texture]:
        if tex==null:return {}
        var im:Image=tex.get_image()
        if im==null or im.get_size()!=Chest.SIZE or not im.has_mipmaps():return {}
        images.append(im)
        bytes+=im.get_data().size()
    if images[0].get_format()!=Image.FORMAT_RGB8 or images[1].get_format()!=Image.FORMAT_R8 or images[2].get_format()!=Image.FORMAT_RGB8 or bytes!=152915:return {}
    var relief:int=0
    var dark:int=0
    for y in range(Chest.SIZE.y):
        for x in range(Chest.SIZE.x):
            var a:Color=images[0].get_pixel(x,y)
            var r:Color=images[1].get_pixel(x,y)
            var n:Color=images[2].get_pixel(x,y)
            if a.r<.95:dark+=1
            if absf(n.r-.5)>.02 or absf(n.g-.5)>.02:relief+=1
            if x>=105 or y<40:
                if a!=Color.WHITE or absf(r.r-source.roughness)>.004 or absf(n.r-.5)>.005 or absf(n.g-.5)>.005:return {}
    if dark<100 or relief<100:return {}
    return {"bytes":bytes,"dark":dark,"relief":relief,"roughness_format":"R8"}

func _chest_rect(part:MeshInstance3D,camera:Camera3D,size:Vector2i)->Rect2i:
    var lo:=Vector2(INF,INF)
    var hi:=Vector2(-INF,-INF)
    for i in range(8):
        var p:Vector2=camera.unproject_position(part.to_global(part.mesh.get_aabb().get_endpoint(i)))
        lo=lo.min(p)
        hi=hi.max(p)
    var a:=Vector2i(int(floor(lo.x))-8,int(floor(lo.y))-8)
    var b:=Vector2i(int(ceil(hi.x))+9,int(ceil(hi.y))+9)
    return Rect2i(a,b-a).intersection(Rect2i(Vector2i.ZERO,size))

func _chest_frame(view:SubViewport,label:String)->PackedByteArray:
    for i in range(2):
        await process_frame
        await RenderingServer.frame_post_draw
    var im:Image=view.get_texture().get_image()
    if im==null or im.is_empty():return PackedByteArray()
    im.convert(Image.FORMAT_RGBA8)
    check(im.save_png(CHEST_OUT+"/"+label+".png")==OK,"capture "+label)
    return im.get_data()

func _press_chest(studio:Control)->bool:
    var buttons:Array[Button]=[]
    for node in studio._guard_grip_panel.find_children("*","Button",true,false):
        var b:Button=node as Button
        if b.text=="Coraza PBR":buttons.append(b)
    if buttons.size()!=1 or not buttons[0].is_visible_in_tree() or buttons[0].disabled:return false
    buttons[0].pressed.emit()
    return true

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CHEST_OUT))==OK,"output")
    check(Chest.mesh_with_uv(null)==null,"reject absent plate")
    var rows:Array[Dictionary]=[]
    for faction in range(8):
        var actor:Node3D=Models.build("line",faction,true,8)
        root.add_child(actor)
        check(not Chest.select(actor,true),"default excluded")
        if not Grip.apply(actor) or not Shoulder.apply(actor) or not Equipment.apply(actor) or not Face.apply(actor) or not HeadComparison.select(actor,true) or not Lens.select(actor,true):
            check(false,"certified prerequisites")
            actor.free()
            continue
        var part:MeshInstance3D=actor.find_child(Chest.PLATE,true,false) as MeshInstance3D
        var badge:MeshInstance3D=actor.find_child(Chest.BADGES[1],true,false) as MeshInstance3D
        var base:Dictionary=_state(actor)
        var budget:int=_visible_triangles(actor)
        var old:ArrayMesh=part.mesh as ArrayMesh
        var mat:StandardMaterial3D=part.material_override as StandardMaterial3D
        badge.hide()
        var malformed:Dictionary=_state(actor)
        check(not Chest.select(actor,true) and _state(actor)==malformed and not actor.has_meta(Chest.BANK),"reject missing faction identity atomically")
        badge.show()
        if not Chest.select(actor,true):
            check(false,"actual chest candidate")
            actor.free()
            continue
        var active:Dictionary=_state(actor)
        var exact:bool=part.mesh.get_faces()==old.get_faces() and part.mesh.get_aabb()==old.get_aabb() and (part.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]==old.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
        var changed:int=0
        var path:String=str(actor.get_path_to(part))
        for k in base:
            if base[k]==active[k]:continue
            changed+=1
            check(k==path,"only existing chest changes")
            for field in ["parent","transform","visible","bounds"]:check(base[k][field]==active[k][field],"preserve "+field)
        check(exact and changed==1 and _visible_triangles(actor)==budget and base.size()==active.size(),"same closed geometry and budget")
        var maps:Dictionary=_chest_maps(part.material_override as StandardMaterial3D,mat)
        check(not maps.is_empty(),"bounded texture channels and quiet badge island")
        var saved:Transform3D=badge.transform
        badge.position.x+=.001
        var bad:Dictionary=_state(actor)
        check(not Chest.select(actor,false) and _state(actor)==bad,"reject late badge mutation")
        badge.transform=saved
        check(Chest.select(actor,false) and _state(actor)==base,"exact restore")
        check(Chest.select(actor,true) and _state(actor)==active,"warm exact resources")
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
        rows.append({"faction":faction,"poses":poses,"damage":5,"triangle_delta":0,"exact_geometry":exact,"maps":maps})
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
    check(not actor.has_meta(Equipment.FLAG) and bool(actor.get_meta(Chest.Armor.FLAG,false)) and bool(actor.get_meta(Chest.Pack.FLAG,false)),"actual Studio individual armor and pack flags")
    check(HeadComparison.select(actor,true) and Lens.select(actor,true) and MaskShellReview.select(actor,true) and HelmetDetail.select(actor,true) and EarPanel.select(actor,true),"optical, helmet and ear coexistence")
    for i in range(3):check(LensModes.cycle(actor),"mask cycle")
    check(LensModes.mode(actor)==3,"manufactured mask active")
    await process_frame
    await process_frame
    check(studio.call("_guard_web_controls_snapshot").get("buttons",{}).get("chest_panel",{}).get("label_fits")==true,"desktop chest label fits")
    studio.set_process(false)
    var part:MeshInstance3D=actor.find_child(Chest.PLATE,true,false) as MeshInstance3D
    var view:SubViewport=studio.preview
    var camera:Camera3D=studio.camera
    var views:Dictionary={}
    for spec in [[Vector3(0,.10,-1),"front"],[Vector3(.68,.20,-1),"oblique"]]:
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
        var region:Rect2i=_chest_rect(part,camera,view.size)
        var before:PackedByteArray=await _chest_frame(view,label+"_original")
        var entry:Dictionary=studio.call("_guard_entry_evidence")
        var pose:Transform3D=camera.global_transform
        var zoom:float=camera.size
        check(_press_chest(studio) and actor.has_meta(Chest.FLAG),"actual chest button "+label)
        var current:Dictionary=studio.call("_guard_entry_evidence")
        var chest:Dictionary=current.get("chest_panel",{})
        check(chest.get("active")==true and chest.get("triangles")==48 and chest.get("normal_map")==true and chest.get("badges")==entry.get("chest_panel",{}).get("badges"),"actual chest evidence")
        for key in ["visor_laminate","helmet_panel","ear_panel","mask_studio_mode","visible_triangles","transparent_surfaces"]:check(current.get(key)==entry.get(key),"independent "+key)
        var after:PackedByteArray=await _chest_frame(view,label+"_candidate")
        var proof:Dictionary=_pixel_proof(before,after,view.size,region)
        check(_pixel_gate(proof),"localized chest raster "+label)
        check(_press_chest(studio) and not actor.has_meta(Chest.FLAG) and _state(actor)==original,"actual restore "+label)
        check(studio.call("_guard_entry_evidence")==entry and camera.global_transform==pose and camera.size==zoom and studio.preview==view and studio.model_root==actor,"same native actor and camera")
        var restored:PackedByteArray=await _chest_frame(view,label+"_restored")
        check(restored==before,"exact raster "+label)
        views[label]=proof
    studio.set_process(true)
    root.size=Vector2i(844,390)
    await process_frame
    await process_frame
    check(studio.call("_guard_web_controls_snapshot").get("buttons",{}).get("chest_panel",{}).get("label_fits")==true,"landscape chest label fits")
    var mobile:Dictionary=_state(actor)
    check(_press_chest(studio) and actor.has_meta(Chest.FLAG),"mobile chest control")
    check(_press_chest(studio) and _state(actor)==mobile,"mobile exact restore")
    check(_press_chest(studio) and actor.has_meta(Chest.FLAG),"active before transition")
    var retired:WeakRef=weakref(actor)
    studio.call("_display_role","infantry_engineer")
    await process_frame
    var other:Node3D=studio.model_root
    studio.call("_guard_chest_panel_button")
    check(studio.model_root==other and not other.has_meta(Chest.FLAG) and studio.call("_guard_chest_panel_evidence").is_empty(),"specialist isolation")
    await process_frame
    await process_frame
    check(retired.get_ref()==null,"retired actor released")
    studio.free()
    var file:FileAccess=FileAccess.open(CHEST_OUT+"/receipt.json",FileAccess.WRITE)
    if file==null:check(false,"receipt")
    else:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"rows":rows,"views":views,"failures":failures,"native_button":true,"scope":"one existing chest plate, optical coexistence; projected chest region"}, "  "))
        file.close()
    if failures==0:print("PASS GUARD CHEST PANEL PBR")
    quit(0 if failures==0 else 1)
