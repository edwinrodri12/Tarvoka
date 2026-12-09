extends "res://tests/test_a08_seated_wing_join_review.gd"
const Ventral=preload("res://scripts/ui/A08VentralServiceReview.gd")
const Wing=preload("res://scripts/ui/A08WingJoinFinishReview.gd")
const VENTRAL_OUT:String="res://build/qa/a08-ventral-service"
var max_seat:float=0.0
var min_bay_gap:float=INF
var sweep_pairs:int=0
var active_rebuilds:int=0

func candidate(faction:int,lod:int)->Node3D:
    # Construct the certified seated predecessor, then explicitly apply
    # the sixth finish; do not silently rely on the last boolean default.
    var model:=Art.build(faction,lod,true,true,true,true,true,true,true,true,true,true,true,true,true,false)
    if lod==13:check(Wing.apply(model),"exact textured wing predecessor")
    check(model.has_meta(Wing.FLAG)==(lod==13),"wing predecessor capability")
    return model

func original_state(model:Node3D)->Dictionary:
    var result:Dictionary={}
    for node in model.find_children("*","MeshInstance3D",true,false):
        var part:=node as MeshInstance3D
        if not part.has_meta("a08_ventral_support"):
            result[str(model.get_path_to(part))]=[part.get_instance_id(),part.mesh,part.material_override,part.transform,part.visible]
    return result

func verify_plate(part:MeshInstance3D)->void:
    var support:=part.get_parent() as MeshInstance3D
    check(support!=null and str(support.name)=="Fuselage" and part.transform==Transform3D.IDENTITY,"exact hull child")
    if support==null:return
    var faces:PackedVector3Array=part.mesh.get_faces()
    check(faces.size()==96,"32 closed triangles")
    var edges:Dictionary={}
    var volume:float=0.0
    for i in range(0,faces.size(),3):
        var a:Vector3=faces[i]
        var b:Vector3=faces[i+1]
        var c:Vector3=faces[i+2]
        check((b-a).cross(c-a).length()>0.00000001,"nondegenerate face")
        volume+=a.dot(b.cross(c))/6.0
        for p in [a,b,c]:
            var y:float=Finish.structural_surface_y(support,p.x,p.z,-1.0)
            check(is_finite(y),"support ray")
            if is_finite(y):
                var error:float=minf(absf(p.y-y-Ventral.LOW),absf(p.y-y+Ventral.HIGH))
                max_seat=maxf(max_seat,error)
                check(error<0.0001,"exact seated bottom vertex")
        for pair in [[a,b],[b,c],[c,a]]:
            var u:String=key(pair[0])
            var v:String=key(pair[1])
            var k:String=u+"|"+v if u<v else v+"|"+u
            var count:Vector2i=edges.get(k,Vector2i.ZERO)
            edges[k]=count+Vector2i(1,1 if u<v else -1)
        # All outer cap triangle centroids must actually be exposed beyond
        # the supporting hull, not hidden inside a flat approximation.
        if i%12==0:
            var center:Vector3=(a+b+c)/3.0
            var surface:float=Finish.structural_surface_y(support,center.x,center.z,-1.0)
            check(is_finite(surface) and surface-center.y>0.003,"exposed conformal cap")
    for count in edges.values():check(count==Vector2i(2,0),"closed consistently wound")
    check(volume< -0.00000001,"positive physical volume with clockwise winding")
    var arrays:Array=part.mesh.surface_get_arrays(0)
    var uv:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
    check(uv.size()==96,"mapped every vertex")
    for p in uv:check(p.x>=0.0 and p.x<=1.0 and p.y>=0.0 and p.y<=1.0,"bounded UV")
    var mat:=part.material_override as StandardMaterial3D
    check(mat!=null and mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and mat.albedo_texture==Wing._plate_atlas(false) and mat.roughness_texture==Wing._plate_atlas(true),"opaque existing shared atlases")

func compare_pose(a:Node3D,b:Node3D,enabled:bool,full:bool)->void:
    var left:Array[Node]=a.find_children("*","MeshInstance3D",true,false)
    var right:Array[Node]=b.find_children("*","MeshInstance3D",true,false)
    check(right.size()==left.size()+(4 if enabled else 0),"exact mesh inventory")
    for node in left:
        var x:=node as MeshInstance3D
        var y:=b.get_node_or_null(a.get_path_to(x)) as MeshInstance3D
        check(y!=null,"original node present")
        if y==null:continue
        check(x.transform==y.transform and x.visible==y.visible and x.is_visible_in_tree()==y.is_visible_in_tree(),"exact native pose and damage")
        if full:
            check(x.mesh.get_faces()==y.mesh.get_faces() and x.mesh.get_aabb()==y.mesh.get_aabb(),"original geometry")
            var am:=x.material_override as StandardMaterial3D
            var bm:=y.material_override as StandardMaterial3D
            check(am.albedo_color==bm.albedo_color and am.albedo_texture==bm.albedo_texture and am.roughness_texture==bm.roughness_texture and am.normal_texture==bm.normal_texture and am.transparency==bm.transparency,"original material")
    var live:Array[MeshInstance3D]=Ventral.parts(b)
    check(live.size()==(4 if enabled else 0) and b.has_meta(Ventral.FLAG)==enabled,"exact opt-in")
    if not enabled:return
    var span:Vector2=Ventral.bay_span(b.get_node("Airframe") as Node3D)
    var existing:=b.get_node("Airframe/Wing_-1/DorsalShoulder/ReviewShoulderService") as MeshInstance3D
    for part in live:
        var bounds:AABB=part.mesh.get_aabb()
        var gap:float=maxf(span.x-bounds.end.z,bounds.position.z-span.y)
        min_bay_gap=minf(min_bay_gap,gap)
        check(gap>=Ventral.GAP-0.0001,"never overlaps bay or animated doors")
        check(part.material_override==existing.material_override,"zero additional material resources")
        check(part.is_visible_in_tree()==(part.get_parent() as MeshInstance3D).is_visible_in_tree(),"exact inherited visibility")
        if full:verify_plate(part)

func sweep_bay_and_damage(a:Node3D,b:Node3D)->void:
    # Exercise the moving bay over the entire sampled timeline, not only
    # a single animation instant. Every sample compares the real base actor.
    for damage in [0,2,4]:
        for action in ["attack","destroy"]:
            for sample in range(9):
                var phase:float=float(sample)/8.0
                check(Art.pose(a,action,phase,damage) and Art.pose(b,action,phase,damage),"actual swept action")
                compare_pose(a,b,true,false)
                sweep_pairs+=1
    check(Art.pose(a,"attack",0.5,0) and Art.pose(b,"attack",0.5,0),"open bay rebuild pose")
    var before:Dictionary=original_state(b)
    check(Ventral.remove(b) and original_state(b)==before,"remove while bay active")
    check(Ventral.apply(b) and original_state(b)==before,"reapply while bay active")
    compare_pose(a,b,true,true)
    active_rebuilds+=1

func save_frame(view:SubViewport,name:String)->void:
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var image:Image=view.get_texture().get_image()
    check(image!=null and not image.is_empty(),"actual native framebuffer")
    if image!=null and not image.is_empty():check(image.save_png(VENTRAL_OUT+"/"+name+".png")==OK,"save "+name)

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(VENTRAL_OUT))==OK,"output")
    var denied:=Art.build(0,13)
    check(not Ventral.apply(denied) and Ventral.parts(denied).is_empty(),"requires exact wing predecessor")
    denied.free()
    var incomplete:=candidate(0,13)
    incomplete.get_node("Airframe/Bay").free()
    check(not Ventral.apply(incomplete) and Ventral.parts(incomplete).is_empty(),"atomic missing bay")
    incomplete.free()
    for faction in range(-1,8):
        for lod in [6,8,13]:
            var a:=candidate(faction,lod)
            var b:=candidate(faction,lod)
            root.add_child(a)
            root.add_child(b)
            var enabled:bool=lod==13
            var before:Dictionary=original_state(b)
            var applied:bool=Ventral.apply(b)
            check(applied==enabled,"LOD13 only")
            if applied!=enabled:
                a.free()
                b.free()
                continue
            check(original_state(b)==before,"all original actor resources unchanged")
            check(not Ventral.apply(b),"duplicate denied")
            compare_pose(a,b,enabled,true)
            for damage in range(5):
                for action in ["idle","move","attack","impact","destroy"]:
                    check(Art.pose(a,action,0.35,damage) and Art.pose(b,action,0.35,damage),"actual action")
                    compare_pose(a,b,enabled,false)
                    pairs+=1
            if enabled:sweep_bay_and_damage(a,b)
            check(Art.repaint(a,7) and Art.repaint(b,7),"actual faction repaint")
            compare_pose(a,b,enabled,true)
            before=original_state(b)
            check(Ventral.remove(b)==enabled and not Ventral.remove(b),"exact reversible option")
            check(original_state(b)==before and Ventral.parts(b).is_empty(),"original actor identity restored")
            a.free()
            b.free()
    check(pairs==675 and Ventral._cache.size()<=Ventral.MAX_CACHE,"full bounded test matrix")
    check(sweep_pairs==486 and active_rebuilds==9,"full bay sweep and active reconstruction matrix")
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
    light.rotation_degrees=Vector3(40,-35,0)
    light.light_energy=1.2
    view.add_child(light)
    var fill:=DirectionalLight3D.new()
    fill.rotation_degrees=Vector3(-22,145,0)
    fill.light_energy=0.38
    view.add_child(fill)
    var camera:=Camera3D.new()
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.size=4.35
    view.add_child(camera)
    camera.current=true
    camera.near=0.05
    camera.far=24.0
    var white:=StandardMaterial3D.new()
    white.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
    white.albedo_color=Color.WHITE
    var black:=white.duplicate() as StandardMaterial3D
    black.albedo_color=Color.BLACK
    var eyes:Array[Vector3]=[Vector3(0,-6,0),Vector3(3,-3,-5),Vector3(0,6,0),Vector3(1,-6,2)]
    for i in range(eyes.size()):
        camera.position=eyes[i]
        camera.look_at(Vector3.ZERO,Vector3.FORWARD if i==0 or i==2 else Vector3.UP)
        var model:=candidate(0,13)
        view.add_child(model)
        if i==3:check(Art.pose(model,"attack",0.5,0),"actual open bay")
        var before:Dictionary=original_state(model)
        await save_frame(view,"before_%d"%i)
        await save_frame(view,"repeat_%d"%i)
        check(Ventral.apply(model),"apply to same rendered actor")
        await save_frame(view,"after_%d"%i)
        var materials:Dictionary={}
        for node in model.find_children("*","MeshInstance3D",true,false):
            var part:=node as MeshInstance3D
            materials[part]=part.material_override
            part.material_override=white if part.has_meta("a08_ventral_support") else black
        var bg:Color=env.background_color
        env.background_color=Color.BLACK
        await save_frame(view,"mask_%d"%i)
        env.background_color=bg
        for part in materials:part.material_override=materials[part]
        check(Ventral.remove(model) and original_state(model)==before,"same actor restored")
        await save_frame(view,"restored_%d"%i)
        model.free()
    view.queue_free()
    var file:=FileAccess.open(VENTRAL_OUT+"/receipt.json",FileAccess.WRITE)
    check(file!=null,"receipt")
    if file!=null:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"pairs":pairs,"sweep_pairs":sweep_pairs,"active_rebuilds":active_rebuilds,"new_meshes":4,"new_triangles":128,"new_textures":0,"new_materials":0,"maximum_seat_error":max_seat,"min_bay_gap":min_bay_gap,"cache_entries":Ventral._cache.size(),"failures":failures},"  "))
        file.close()
    if failures==0:print("PASS A08 VENTRAL SERVICE: 27 variants, 675 action pairs, 486 sweep pairs, 9 active rebuilds, four reversible closed plates, 128 triangles, zero new textures/materials, 20 native frames")
    quit(0 if failures==0 else 1)
