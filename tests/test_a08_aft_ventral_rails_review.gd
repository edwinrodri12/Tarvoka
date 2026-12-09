extends "res://tests/test_a08_ventral_service_review.gd"
const Forward=preload("res://scripts/ui/A08VentralReliefReview.gd")
const Aft=preload("res://scripts/ui/A08AftVentralRailsReview.gd")
const OUT_DIR:String="res://build/qa/a08-aft-ventral-rails"
var poses:int=0
var cycles:int=0
var min_clearance:float=INF
var max_fit:float=0.0

func eighth(faction:int,lod:int)->Node3D:
    var actor:=candidate(faction,lod)
    check(Ventral.apply(actor)==(lod==13),"certified ventral predecessor")
    check(Forward.apply(actor)==(lod==13),"certified forward grille predecessor")
    return actor

func snapshot(actor:Node3D)->Dictionary:
    var result:Dictionary={}
    for node in actor.find_children("*","MeshInstance3D",true,false):
        var m:=node as MeshInstance3D
        if not m.has_meta("a08_aft_rail_support"):
            result[str(actor.get_path_to(m))]=[m.get_instance_id(),m.mesh,m.material_override,m.transform,m.visible]
    return result

func verify_component(faces:PackedVector3Array,start:int,support:MeshInstance3D)->void:
    var edges:Dictionary={}
    var volume:float=0.0
    for i in range(start,start+96,3):
        var a:Vector3=faces[i]
        var b:Vector3=faces[i+1]
        var c:Vector3=faces[i+2]
        check((b-a).cross(c-a).length()>0.00000001,"nondegenerate triangle")
        volume+=a.dot(b.cross(c))/6.0
        for p in [a,b,c]:
            var y:float=Finish.structural_surface_y(support,p.x,p.z,-1.0)
            check(is_finite(y),"real support ray")
            if is_finite(y):
                var error:float=minf(absf(p.y-y-Ventral.LOW),absf(p.y-y+Ventral.HIGH))
                max_fit=maxf(max_fit,error)
                check(error<0.00015,"conformal fitted vertex")
        for edge in [[a,b],[b,c],[c,a]]:
            var u:String=key(edge[0])
            var v:String=key(edge[1])
            var k:String=u+"|"+v if u<v else v+"|"+u
            edges[k]=edges.get(k,Vector2i.ZERO)+Vector2i(1,1 if u<v else -1)
        if (i-start)%12==0:
            var center:Vector3=(a+b+c)/3.0
            var surface:float=Finish.structural_surface_y(support,center.x,center.z,-1.0)
            check(is_finite(surface) and surface-center.y>0.003,"visible exterior cap")
    for count in edges.values():check(count==Vector2i(2,0),"closed oriented edges")
    check(volume< -0.00000001,"nonzero closed clockwise volume")

func verify_rail(part:MeshInstance3D,index:int)->void:
    var hull:=part.get_parent() as MeshInstance3D
    check(hull!=null and str(hull.name)=="Fuselage" and part.transform==Transform3D.IDENTITY,"direct hull attachment")
    var faces:PackedVector3Array=part.mesh.get_faces()
    check(faces.size()==288 and part.mesh.get_surface_count()==1,"96 triangles one surface")
    if faces.size()!=288 or hull==null:return
    verify_component(faces,0,hull)
    var support:=MeshInstance3D.new()
    support.mesh=Ventral._panel(hull,Aft.center_for(index),Aft.SIZE)
    if support.mesh==null:
        check(false,"base support")
        support.free()
        return
    for component in range(1,3):verify_component(faces,component*96,support)
    support.free()
    var arrays:Array=part.mesh.surface_get_arrays(0)
    var uv:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
    check(uv.size()==288,"mapped vertices")
    for p in uv:check(p.x>=0.0 and p.x<=1.0 and p.y>=0.0 and p.y<=1.0,"UV bounds")

func compare_actors(a:Node3D,b:Node3D,enabled:bool,full:bool)->void:
    var left:Array[Node]=a.find_children("*","MeshInstance3D",true,false)
    var right:Array[Node]=b.find_children("*","MeshInstance3D",true,false)
    check(right.size()==left.size()+(2 if enabled else 0),"exact mesh delta")
    for node in left:
        var x:=node as MeshInstance3D
        var y:=b.get_node_or_null(a.get_path_to(x)) as MeshInstance3D
        check(y!=null,"original mesh present")
        if y==null:continue
        check(x.transform==y.transform and x.visible==y.visible and x.is_visible_in_tree()==y.is_visible_in_tree(),"exact action and damage")
        if full:
            check(x.mesh.get_faces()==y.mesh.get_faces(),"original geometry")
            var am:=x.material_override as StandardMaterial3D
            var bm:=y.material_override as StandardMaterial3D
            check(am.albedo_color==bm.albedo_color and am.albedo_texture==bm.albedo_texture and am.roughness_texture==bm.roughness_texture and am.normal_texture==bm.normal_texture and am.transparency==bm.transparency,"original material")
    var live:=Aft.parts(b)
    check(live.size()==(2 if enabled else 0) and b.has_meta(Aft.FLAG)==enabled,"exact opt in")
    if not enabled:return
    var plates:=Ventral.parts(b)
    var span:=Ventral.bay_span(b.get_node("Airframe") as Node3D)
    for i in range(live.size()):
        var part:=live[i]
        var bounds:=part.mesh.get_aabb()
        var gap:float=bounds.position.z-span.y
        min_clearance=minf(min_clearance,gap)
        check(gap>=Ventral.GAP-0.0001,"bay sweep clearance")
        check(part.material_override==plates[0].material_override and part.is_visible_in_tree()==part.get_parent().is_visible_in_tree(),"shared material and inherited visibility")
        if full:verify_rail(part,i)

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))==OK,"output")
    var denied:=candidate(0,13)
    check(Ventral.apply(denied),"plate predecessor present")
    check(not Aft.apply(denied) and Aft.parts(denied).is_empty(),"requires forward grille predecessor")
    denied.free()
    var incomplete:=eighth(0,13)
    Forward.parts(incomplete)[0].free()
    check(not Aft.apply(incomplete) and Aft.parts(incomplete).is_empty(),"atomic missing predecessor")
    incomplete.free()
    for faction in range(-1,8):
        for lod in [6,8,13]:
            var a:=eighth(faction,lod)
            var b:=eighth(faction,lod)
            root.add_child(a)
            root.add_child(b)
            var enabled:bool=lod==13
            var before:=snapshot(b)
            var applied:bool=Aft.apply(b)
            check(applied==enabled,"LOD13 only")
            if applied!=enabled:
                a.free()
                b.free()
                continue
            check(snapshot(b)==before and not Aft.apply(b),"unchanged original actor and duplicate rejection")
            compare_actors(a,b,enabled,true)
            for damage in range(5):
                for action in ["idle","move","attack","impact","destroy"]:
                    check(Art.pose(a,action,0.35,damage) and Art.pose(b,action,0.35,damage),"action")
                    compare_actors(a,b,enabled,false)
                    poses+=1
            if enabled:
                for phase in range(9):
                    for action in ["attack","destroy"]:
                        check(Art.pose(a,action,float(phase)/8.0,0) and Art.pose(b,action,float(phase)/8.0,0),"sweep action")
                        compare_actors(a,b,true,false)
                        poses+=1
                check(Art.pose(a,"attack",0.5,0) and Art.pose(b,"attack",0.5,0),"active bay")
                before=snapshot(b)
                check(not Ventral.remove(b) and not Forward.remove(b) and snapshot(b)==before and Aft.parts(b).size()==2,"atomic out-of-order predecessor removal rejection")
                var old:=Aft.parts(b)
                var ids:Array[int]=[]
                var meshes:Array[Mesh]=[]
                for part in old:
                    ids.append(part.get_instance_id())
                    meshes.append(part.mesh)
                check(Aft.remove(b) and snapshot(b)==before,"same actor removal")
                for id in ids:check(not is_instance_id_valid(id),"retired mesh node")
                check(Aft.apply(b) and snapshot(b)==before,"active rebuild")
                for i in range(2):check(Aft.parts(b)[i].mesh==meshes[i],"bounded exact mesh reuse")
                cycles+=1
            check(Art.repaint(a,7) and Art.repaint(b,7),"faction repaint")
            compare_actors(a,b,enabled,true)
            before=snapshot(b)
            check(Aft.remove(b)==enabled and not Aft.remove(b),"reversible")
            check(snapshot(b)==before and Aft.parts(b).is_empty(),"original actor exact")
            a.free()
            b.free()
    check(poses==837 and cycles==9 and Aft._cache.size()<=Aft.MAX_CACHE,"complete matrix")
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
    var eyes:Array[Vector3]=[Vector3(0,-6,0),Vector3(3,-3,-5),Vector3(0,6,0),Vector3(1,-6,2),Vector3(0,-6,0.93)]
    for i in range(eyes.size()):
        camera.position=eyes[i]
        camera.size=1.25 if i==4 else 4.35
        camera.look_at(Vector3(0,0,0.93) if i==4 else Vector3.ZERO,Vector3.FORWARD if i in [0,2,4] else Vector3.UP)
        var model:=eighth(0,13)
        view.add_child(model)
        if i==3:check(Art.pose(model,"attack",0.5,0),"open bay")
        var before:=snapshot(model)
        await aft_frame(view,"before_%d"%i)
        await aft_frame(view,"repeat_%d"%i)
        check(Aft.apply(model),"same actor application")
        await aft_frame(view,"after_%d"%i)
        var materials:Dictionary={}
        for node in model.find_children("*","MeshInstance3D",true,false):
            var part:=node as MeshInstance3D
            materials[part]=part.material_override
            part.material_override=white if part.has_meta("a08_aft_rail_support") else black
        var bg:Color=env.background_color
        env.background_color=Color.BLACK
        await aft_frame(view,"mask_%d"%i)
        env.background_color=bg
        for part in materials:part.material_override=materials[part]
        check(Aft.remove(model) and snapshot(model)==before,"same actor restored")
        await aft_frame(view,"restored_%d"%i)
        model.free()
    view.queue_free()
    var file:=FileAccess.open(OUT_DIR+"/receipt.json",FileAccess.WRITE)
    check(file!=null,"receipt")
    if file!=null:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"poses":poses,"cycles":cycles,"new_meshes":2,"new_triangles":192,"new_materials":0,"new_textures":0,"max_fit":max_fit,"min_clearance":min_clearance,"cache_entries":Aft._cache.size(),"failures":failures},"  "))
        file.close()
    if failures==0:print("PASS A08 AFT VENTRAL RAILS: 27 variants, 837 poses, 9 rebuilds, 2 meshes / 192 triangles, 25 frames")
    quit(0 if failures==0 else 1)

func aft_frame(view:SubViewport,name:String)->void:
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var image:Image=view.get_texture().get_image()
    check(image!=null and not image.is_empty(),"native framebuffer")
    if image!=null and not image.is_empty():check(image.save_png(OUT_DIR+"/"+name+".png")==OK,"save frame")
