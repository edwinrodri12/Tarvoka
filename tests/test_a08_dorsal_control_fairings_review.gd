extends "res://tests/test_a08_aft_ventral_rails_review.gd"
const VentralSkin=preload("res://scripts/ui/A08VentralSkinDetailReview.gd")
const Dorsal=preload("res://scripts/ui/A08DorsalControlFairingsReview.gd")
const DORSAL_OUT:String="res://build/qa/a08-dorsal-control-fairings"

func tenth(faction:int,lod:int)->Node3D:
    var actor:=eighth(faction,lod)
    check(Aft.apply(actor)==(lod==13),"aft predecessor")
    check(VentralSkin.apply(actor)==(lod==13),"skin predecessor")
    return actor

func dorsal_state(actor:Node3D)->Dictionary:
    var result:Dictionary={}
    for node in actor.find_children("*","MeshInstance3D",true,false):
        var part:=node as MeshInstance3D
        if not part.has_meta(Dorsal.META):
            result[str(actor.get_path_to(part))]=[part.get_instance_id(),part.mesh,part.material_override,part.transform,part.visible]
    return result

func verify_fairing(part:MeshInstance3D)->void:
    var support:=part.get_parent() as MeshInstance3D
    var faces:PackedVector3Array=part.mesh.get_faces()
    check(support!=null and part.transform==Transform3D.IDENTITY and faces.size()==144 and part.mesh.get_surface_count()==1,"48 triangles one surface on real support")
    if support==null or faces.size()!=144:return
    var edges:Dictionary={}
    var volume:float=0.0
    for i in range(0,faces.size(),3):
        var a:Vector3=faces[i]
        var b:Vector3=faces[i+1]
        var c:Vector3=faces[i+2]
        check((b-a).cross(c-a).length()>0.00000001,"nondegenerate triangle")
        volume+=a.dot(b.cross(c))/6.0
        for p in [a,b,c]:
            var y:float=Finish.structural_surface_y(support,p.x,p.z,1.0)
            check(is_finite(y),"real supporting surface")
            if is_finite(y):
                var error:float=INF
                for offset in Dorsal.OFFSETS:error=minf(error,absf(p.y-y-offset))
                max_fit=maxf(max_fit,error)
                check(error<0.00015,"exact fitted vertex")
        for edge in [[a,b],[b,c],[c,a]]:
            var u:String=key(edge[0])
            var v:String=key(edge[1])
            var k:String=u+"|"+v if u<v else v+"|"+u
            edges[k]=edges.get(k,Vector2i.ZERO)+Vector2i(1,1 if u<v else -1)
        if i%18==3:
            var center:Vector3=(a+b+c)/3.0
            var y:float=Finish.structural_surface_y(support,center.x,center.z,1.0)
            check(is_finite(y) and center.y-y>0.008,"visible crown")
    for count in edges.values():check(count==Vector2i(2,0),"closed oriented edges")
    check(volume< -0.00000001,"closed clockwise volume")
    var arrays:Array=part.mesh.surface_get_arrays(0)
    var uv:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
    check(uv.size()==144,"mapped vertices")
    for p in uv:check(p.x>=0.0 and p.x<=1.0 and p.y>=0.0 and p.y<=1.0,"UV bounds")

func compare_dorsal(a:Node3D,b:Node3D,enabled:bool,full:bool)->void:
    var left:Array[Node]=a.find_children("*","MeshInstance3D",true,false)
    var right:Array[Node]=b.find_children("*","MeshInstance3D",true,false)
    check(right.size()==left.size()+(4 if enabled else 0),"exact mesh delta")
    for node in left:
        var x:=node as MeshInstance3D
        var y:=b.get_node_or_null(a.get_path_to(x)) as MeshInstance3D
        check(y!=null,"original mesh present")
        if y==null:continue
        check(x.transform==y.transform and x.visible==y.visible and x.is_visible_in_tree()==y.is_visible_in_tree(),"exact damage and action")
        if full:
            check(x.mesh.get_faces()==y.mesh.get_faces(),"original geometry")
            var am:=x.material_override as StandardMaterial3D
            var bm:=y.material_override as StandardMaterial3D
            check(am.albedo_color==bm.albedo_color and am.albedo_texture==bm.albedo_texture and am.roughness_texture==bm.roughness_texture and am.normal_texture==bm.normal_texture and am.transparency==bm.transparency,"original material")
    var live:=Dorsal.parts(b)
    check(live.size()==(4 if enabled else 0) and b.has_meta(Dorsal.FLAG)==enabled,"explicit hero layer")
    if not enabled:return
    var shared:=b.get_node("Airframe/Wing_-1/DorsalShoulder/ReviewShoulderService") as MeshInstance3D
    for part in live:
        var support:=part.get_parent() as MeshInstance3D
        var wing:=support.get_parent() as Node3D
        var control:=wing.get_node("Control") as Node3D
        var shell:=control.get_node("ControlShell") as MeshInstance3D
        var swept:AABB=control.transform*shell.transform*shell.get_aabb()
        var fairing:AABB=support.transform*part.transform*part.get_aabb()
        var gap:float=swept.position.z-fairing.end.z
        min_clearance=minf(min_clearance,gap)
        check(gap>=0.008,"actual animated control clearance")
        check(part.material_override==shared.material_override and part.is_visible_in_tree()==support.is_visible_in_tree(),"shared material and inherited wreck visibility")
        if full:verify_fairing(part)

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DORSAL_OUT))==OK,"output")
    var denied:=eighth(0,13)
    check(Aft.apply(denied),"aft predecessor")
    check(not Dorsal.apply(denied) and Dorsal.parts(denied).is_empty(),"skin required")
    denied.free()
    for faction in range(-1,8):
        for lod in [6,8,13]:
            var a:=tenth(faction,lod)
            var b:=tenth(faction,lod)
            root.add_child(a)
            root.add_child(b)
            var enabled:bool=lod==13
            var before:=dorsal_state(b)
            var applied:bool=Dorsal.apply(b)
            check(applied==enabled,"LOD13 only")
            if applied!=enabled:
                a.free()
                b.free()
                continue
            check(dorsal_state(b)==before and not Dorsal.apply(b),"original actor and duplicate rejection")
            compare_dorsal(a,b,enabled,true)
            for damage in range(5):
                for action in ["idle","move","attack","impact","destroy"]:
                    check(Art.pose(a,action,0.35,damage) and Art.pose(b,action,0.35,damage),"action")
                    compare_dorsal(a,b,enabled,false)
                    poses+=1
            if enabled:
                for phase in range(9):
                    for action in ["move","attack","destroy"]:
                        check(Art.pose(a,action,float(phase)/8.0,0) and Art.pose(b,action,float(phase)/8.0,0),"sweep")
                        compare_dorsal(a,b,true,false)
                        poses+=1
                check(Art.pose(a,"move",0.25,0) and Art.pose(b,"move",0.25,0),"active control deflection")
                before=dorsal_state(b)
                check(not VentralSkin.remove(b) and dorsal_state(b)==before,"dependency removal rejected")
                var meshes:Array[Mesh]=[]
                var ids:Array[int]=[]
                for part in Dorsal.parts(b):
                    meshes.append(part.mesh)
                    ids.append(part.get_instance_id())
                check(Dorsal.remove(b) and dorsal_state(b)==before,"same actor remove")
                for id in ids:check(not is_instance_id_valid(id),"retired fairing")
                check(Dorsal.apply(b) and dorsal_state(b)==before,"active rebuild")
                for i in range(4):check(Dorsal.parts(b)[i].mesh==meshes[i],"bounded geometry cache")
                cycles+=1
            check(Art.repaint(a,7) and Art.repaint(b,7),"faction")
            compare_dorsal(a,b,enabled,true)
            before=dorsal_state(b)
            check(Dorsal.remove(b)==enabled and not Dorsal.remove(b),"reversible")
            check(dorsal_state(b)==before and Dorsal.parts(b).is_empty(),"exact actor")
            a.free()
            b.free()
    check(poses==918 and cycles==9 and Dorsal._cache.size()<=Dorsal.MAX_CACHE,"complete matrix")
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
    light.rotation_degrees=Vector3(-40,-35,0)
    light.light_energy=1.2
    view.add_child(light)
    var fill:=DirectionalLight3D.new()
    fill.rotation_degrees=Vector3(22,145,0)
    fill.light_energy=0.38
    view.add_child(fill)
    var camera:=Camera3D.new()
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    view.add_child(camera)
    camera.current=true
    camera.near=0.05
    camera.far=24.0
    var white:=StandardMaterial3D.new()
    white.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
    white.albedo_color=Color.WHITE
    var black:=white.duplicate() as StandardMaterial3D
    black.albedo_color=Color.BLACK
    var eyes:Array[Vector3]=[Vector3(0,6,0),Vector3(3,4,-5),Vector3(0,-6,0),Vector3(1,6,2),Vector3(1.25,6,0.775)]
    for i in range(eyes.size()):
        camera.position=eyes[i]
        camera.size=1.25 if i==4 else 4.35
        camera.look_at(Vector3(1.25,0,0.775) if i==4 else Vector3.ZERO,Vector3.FORWARD if i in [0,2,4] else Vector3.UP)
        var model:=tenth(0,13)
        view.add_child(model)
        if i==3:check(Art.pose(model,"move",0.25,0),"active control")
        var before:=dorsal_state(model)
        await dorsal_frame(view,"before_%d"%i)
        await dorsal_frame(view,"repeat_%d"%i)
        check(Dorsal.apply(model),"same actor application")
        await dorsal_frame(view,"after_%d"%i)
        var materials:Dictionary={}
        for node in model.find_children("*","MeshInstance3D",true,false):
            var part:=node as MeshInstance3D
            materials[part]=part.material_override
            part.material_override=white if part.has_meta(Dorsal.META) else black
        var bg:Color=env.background_color
        env.background_color=Color.BLACK
        await dorsal_frame(view,"mask_%d"%i)
        env.background_color=bg
        for part in materials:part.material_override=materials[part]
        check(Dorsal.remove(model) and dorsal_state(model)==before,"same actor restored")
        await dorsal_frame(view,"restored_%d"%i)
        model.free()
    view.queue_free()
    var file:=FileAccess.open(DORSAL_OUT+"/receipt.json",FileAccess.WRITE)
    check(file!=null,"receipt")
    if file!=null:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"poses":poses,"cycles":cycles,"new_meshes":4,"new_triangles":192,"new_materials":0,"new_textures":0,"max_fit":max_fit,"min_clearance":min_clearance,"cache_entries":Dorsal._cache.size(),"failures":failures},"  "))
        file.close()
    if failures==0:print("PASS A08 DORSAL FAIRINGS: 27 variants, 918 poses, 9 rebuilds, 4 meshes / 192 triangles, 25 frames")
    quit(0 if failures==0 else 1)

func dorsal_frame(view:SubViewport,name:String)->void:
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var image:Image=view.get_texture().get_image()
    check(image!=null and not image.is_empty(),"native framebuffer")
    if image!=null and not image.is_empty():check(image.save_png(DORSAL_OUT+"/"+name+".png")==OK,"save frame")
