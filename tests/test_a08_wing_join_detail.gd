extends "res://tests/test_a08_seated_wing_join_review.gd"
const Detail=preload("res://scripts/ui/A08WingJoinFinishReview.gd")
const DETAIL_OUT:String="res://build/qa/a08-wing-join-detail"

func build_detail(faction:int,lod:int,enabled:bool)->Node3D:
    return Art.build(faction,lod,true,true,true,true,true,true,true,true,true,true,true,true,true,enabled)

func budget(model:Node3D)->Vector2i:
    var textures:Dictionary={}
    for node in model.find_children("*","MeshInstance3D",true,false):
        var mat:StandardMaterial3D=(node as MeshInstance3D).material_override as StandardMaterial3D
        if mat==null:continue
        for tex in [mat.albedo_texture,mat.roughness_texture,mat.normal_texture]:
            if tex!=null and not textures.has(tex):
                textures[tex]=tex.get_image().get_data().size()
    var bytes:int=0
    for n in textures.values():bytes+=int(n)
    return Vector2i(textures.size(),bytes)

func compare_detail(a:Node3D,b:Node3D,enabled:bool,full:bool)->void:
    var left:Array[Node]=a.find_children("*","MeshInstance3D",true,false)
    var right:Array[Node]=b.find_children("*","MeshInstance3D",true,false)
    check(left.size()==right.size(),"no added geometry")
    check(b.has_meta(Detail.FLAG)==enabled,"exact detail activation")
    var changed:int=0
    for node in left:
        var x:=node as MeshInstance3D
        var y:=b.get_node_or_null(a.get_path_to(x)) as MeshInstance3D
        check(y!=null,"original mesh present")
        if y==null:continue
        check(x.transform==y.transform and x.visible==y.visible,"unchanged local action state")
        if x.is_inside_tree() and y.is_inside_tree():
            check(x.is_visible_in_tree()==y.is_visible_in_tree(),"same damage visibility")
        if not full:continue
        check(x.mesh.get_faces()==y.mesh.get_faces() and x.mesh.get_aabb()==y.mesh.get_aabb(),"exact closed geometry and bounds")
        var am:=x.material_override as StandardMaterial3D
        var bm:=y.material_override as StandardMaterial3D
        check(am!=null and bm!=null,"native material")
        if am==null or bm==null:continue
        check(am.transparency==bm.transparency and am.metallic==bm.metallic and am.roughness==bm.roughness and am.normal_texture==bm.normal_texture,"same opaque material mechanics")
        if enabled and x.has_meta("a08_wing_join_support"):
            changed+=1
            check(bm.albedo_texture==Detail._plate_atlas(false) and bm.roughness_texture==Detail._plate_atlas(true),"exact shared plate atlas")
            check(am.albedo_texture==null and am.roughness_texture==null and not bm.texture_repeat,"only actual fittings textured")
            var aa:Array=x.mesh.surface_get_arrays(0)
            var ba:Array=y.mesh.surface_get_arrays(0)
            for i in range(Mesh.ARRAY_MAX):
                if i==Mesh.ARRAY_TEX_UV:continue
                if aa[i]!=ba[i]:
                    # Preserve the exact gate; report which Godot packed
                    # attribute differs rather than hiding the mismatch.
                    print("A08 ATTRIBUTE DIFF: ",str(a.get_path_to(x))," slot=",i," original_type=",typeof(aa[i])," revised_type=",typeof(ba[i]))
                    if typeof(aa[i])==TYPE_PACKED_VECTOR3_ARRAY and typeof(ba[i])==TYPE_PACKED_VECTOR3_ARRAY:
                        var av:PackedVector3Array=aa[i]
                        var bv:PackedVector3Array=ba[i]
                        var maximum:float=0.0
                        for k in range(mini(av.size(),bv.size())):maximum=maxf(maximum,av[k].distance_to(bv[k]))
                        print("A08 ATTRIBUTE VECTOR DELTA: ",av.size(),"/",bv.size()," max=",maximum)
                    if typeof(aa[i])==TYPE_PACKED_FLOAT32_ARRAY and typeof(ba[i])==TYPE_PACKED_FLOAT32_ARRAY:
                        var af:PackedFloat32Array=aa[i]
                        var bf:PackedFloat32Array=ba[i]
                        var maximum:float=0.0
                        for k in range(mini(af.size(),bf.size())):maximum=maxf(maximum,absf(af[k]-bf[k]))
                        print("A08 ATTRIBUTE FLOAT DELTA: ",af.size(),"/",bf.size()," max=",maximum)
                check(aa[i]==ba[i],"non-UV surface array "+str(i)+" unchanged")
            var original_stored:Variant=x.mesh.get("_surfaces")
            var mapped_stored:Variant=y.mesh.get("_surfaces")
            check(original_stored is Array and mapped_stored is Array and original_stored.size()==1 and mapped_stored.size()==1,"single serialized surface")
            if original_stored is Array and mapped_stored is Array and original_stored.size()==1 and mapped_stored.size()==1:
                var original_surface:Dictionary=original_stored[0]
                var mapped_surface:Dictionary=mapped_stored[0]
                check(original_surface.get("vertex_data")==mapped_surface.get("vertex_data"),"exact packed vertex normal and tangent bytes")
                check(original_surface.get("index_data")==mapped_surface.get("index_data"),"exact packed indices")
                check(int(mapped_surface.get("format",0))==(int(original_surface.get("format",0))|Mesh.ARRAY_FORMAT_TEX_UV),"only UV format bit added")
                for field in original_surface:
                    if field not in ["format","attribute_data"]:
                        check(original_surface[field]==mapped_surface.get(field),"exact serialized field "+str(field))
            check(ba[Mesh.ARRAY_TEX_UV] is PackedVector2Array,"UV buffer exists")
            if not ba[Mesh.ARRAY_TEX_UV] is PackedVector2Array:continue
            var uv:PackedVector2Array=ba[Mesh.ARRAY_TEX_UV]
            var vertices:PackedVector3Array=ba[Mesh.ARRAY_VERTEX]
            check(uv.size()==vertices.size(),"every vertex UV")
            for p in uv:check(p.x>=0.0 and p.x<=1.0 and p.y>=0.0 and p.y<=1.0,"bounded UV")
            check(bm.albedo_color==(am.albedo_color if str(y.name)=="ReviewLeadingJoint" else Color("#657781")),"authored cover finish")
        else:
            check(am.albedo_color==bm.albedo_color and am.albedo_texture==bm.albedo_texture and am.roughness_texture==bm.roughness_texture and am.normal_scale==bm.normal_scale,"all unrelated material data unchanged")
    if full:
        check(changed==(6 if enabled else 0),"six fitting materials only")
        var original:Vector2i=budget(a)
        var revised:Vector2i=budget(b)
        check(revised-original==(Vector2i(2,43688) if enabled else Vector2i.ZERO),"exact bounded texture budget")

func capture_detail(view:SubViewport,name:String)->void:
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var image:Image=view.get_texture().get_image()
    check(image!=null and not image.is_empty(),"actual framebuffer")
    if image!=null and not image.is_empty():check(image.save_png(DETAIL_OUT+"/"+name+".png")==OK,"save "+name)

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DETAIL_OUT))==OK,"output")
    var rejected:=Art.build(0,13,true,true,true,true,true,true,true,true,true,true,true,true,false,true)
    check(not rejected.has_meta(Detail.FLAG) and not Detail.apply(rejected),"requires seated fittings")
    rejected.free()
    var incomplete:=build_detail(0,13,false)
    incomplete.get_node("Airframe/Wing_1/OuterWing/ReviewOuterService").free()
    check(not Detail.apply(incomplete) and not incomplete.has_meta(Detail.FLAG),"atomic missing fitting")
    for node in details(incomplete):
        var mat:=((node as MeshInstance3D).material_override as StandardMaterial3D)
        check(mat!=null and mat.albedo_texture==null,"no partial application")
    incomplete.free()
    var budgets:Dictionary={}
    for faction in range(-1,8):
        for lod in [6,8,13]:
            var a:=build_detail(faction,lod,false)
            var b:=build_detail(faction,lod,true)
            root.add_child(a)
            root.add_child(b)
            var enabled:bool=lod==13
            compare_detail(a,b,enabled,true)
            check(not Detail.apply(b),"no double or tactical application")
            var delta:Vector2i=budget(b)-budget(a)
            budgets[str(lod)]=[delta.x,delta.y]
            for damage in range(5):
                for action in ["idle","move","attack","impact","destroy"]:
                    check(Art.pose(a,action,0.35,damage) and Art.pose(b,action,0.35,damage),"pose accepted")
                    compare_detail(a,b,enabled,false)
                    pairs+=1
            check(Art.repaint(a,7) and Art.repaint(b,7),"repaint")
            compare_detail(a,b,enabled,true)
            a.free()
            b.free()
    for rough in [false,true]:
        var tex:=Detail._plate_atlas(rough)
        var im:Image=tex.get_image()
        check(tex==Detail._plate_atlas(rough) and im.get_size()==Vector2i(64,64) and im.has_mipmaps() and im.get_data().size()==21844,"shared 64x64 mipmapped atlas")
        for y in range(64):
            for x in range(64):
                var p:Color=im.get_pixel(x,y)
                check(p.a==1.0 and is_equal_approx(p.r,p.g) and is_equal_approx(p.g,p.b),"opaque neutral texel")
    check(Detail._meshes.size()<=Detail.MAX_MESH_CACHE,"bounded cached mesh resources")
    var view:=SubViewport.new()
    view.size=Vector2i(900,650)
    view.own_world_3d=true
    view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    root.add_child(view)
    var world:=WorldEnvironment.new()
    var env:=Environment.new()
    env.background_mode=Environment.BG_COLOR
    env.background_color=Color("#253743")
    env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color=Color("#d6e5ef")
    env.ambient_light_energy=0.76
    world.environment=env
    view.add_child(world)
    var light:=DirectionalLight3D.new()
    light.rotation_degrees=Vector3(-40,140,0)
    light.light_energy=1.2
    view.add_child(light)
    var fill:=DirectionalLight3D.new()
    fill.rotation_degrees=Vector3(20,0,0)
    fill.light_energy=0.6
    view.add_child(fill)
    var camera:=Camera3D.new()
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    view.add_child(camera)
    camera.current=true
    camera.near=0.5
    camera.far=24.0
    var mask_material:=StandardMaterial3D.new()
    mask_material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
    mask_material.albedo_color=Color.WHITE
    mask_material.transparency=BaseMaterial3D.TRANSPARENCY_DISABLED
    var mask_occluder:=mask_material.duplicate() as StandardMaterial3D
    mask_occluder.albedo_color=Color.BLACK
    var eyes:Array[Vector3]=[Vector3(4,3,-5),Vector3(0,6,0.01),Vector3(3,3,2),Vector3(0,4,0.01)]
    var centers:Array[Vector3]=[Vector3.ZERO,Vector3.ZERO,Vector3(1.1,0,0.30),Vector3.ZERO]
    for i in range(4):
        camera.position=eyes[i]
        camera.look_at(centers[i])
        camera.size=2.1 if i==2 else 4.35
        var model:=build_detail(0,13,false)
        view.add_child(model)
        if i==3:check(Art.pose(model,"destroy",0.8,4),"D4 frame")
        # Compare the same actor, not two separately submitted sets of draw
        # calls. Check repeated color frames before and after material masks.
        var owner_id:int=model.get_instance_id()
        var control_ids:Dictionary={}
        for node in model.find_children("*","MeshInstance3D",true,false):
            var part:=node as MeshInstance3D
            if part.mesh!=null and not part.has_meta("a08_wing_join_support"):
                control_ids[part.get_instance_id()]=[part.mesh,part.material_override,part.transform,part.visible]
        for enabled in [false,true]:
            if enabled:check(Detail.apply(model),"live six-fitting activation")
            check(model.get_instance_id()==owner_id,"same live actor")
            for node in model.find_children("*","MeshInstance3D",true,false):
                var part:=node as MeshInstance3D
                if part.mesh!=null and not part.has_meta("a08_wing_join_support"):
                    check(control_ids.get(part.get_instance_id(),[])==[part.mesh,part.material_override,part.transform,part.visible],"unrelated live resources unchanged")
            var label:String=("detail" if enabled else "plain")+"_%d"%i
            await capture_detail(view,label)
            await capture_detail(view,"repeat_"+label)
            # Independently rasterize actual occupied geometry. A dark metal
            # texel can match the background without any silhouette motion.
            var saved:Array[Dictionary]=[]
            for node in model.find_children("*","MeshInstance3D",true,false):
                var part:=node as MeshInstance3D
                if part.mesh==null:continue
                saved.append({"node":part,"material":part.material_override})
                part.material_override=mask_material
            await capture_detail(view,"mask_"+label)
            # Separate visible-fitting ID mask. Non-fittings still occlude
            # with black, so hidden triangles cannot authorize color changes.
            var original_background:Color=env.background_color
            env.background_color=Color.BLACK
            for row in saved:
                var part:MeshInstance3D=row["node"]
                part.material_override=mask_material if part.has_meta("a08_wing_join_support") else mask_occluder
            await capture_detail(view,"fittings_"+label)
            env.background_color=original_background
            for row in saved:
                var part:MeshInstance3D=row["node"]
                part.material_override=row["material"]
            await capture_detail(view,"restored_"+label)
        model.free()
    view.queue_free()
    check(pairs==675,"675 action pairs")
    var file:=FileAccess.open(DETAIL_OUT+"/receipt.json",FileAccess.WRITE)
    check(file!=null,"receipt")
    if file!=null:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"pairs":pairs,"texture_deltas":budgets,"cache_entries":Detail._meshes.size(),"failures":failures},"  "))
        file.close()
    if failures==0:print("PASS A08 WING JOIN DETAIL: 27 variants, 675 action pairs, exact closed geometry, two shared atlases, eight color frames, sixteen control frames, eight geometry masks and eight fitting masks")
    quit(0 if failures==0 else 1)
