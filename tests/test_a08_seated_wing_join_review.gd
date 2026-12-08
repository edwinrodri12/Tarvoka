extends SceneTree
const Art=preload("res://scripts/ui/A08BomberV1.gd")
const Finish=preload("res://scripts/ui/A08InspectionFinishV110.gd")
const Neutral=preload("res://scripts/ui/A08NeutralPanelFinishReview.gd")
const Join=preload("res://scripts/ui/A08SeatedWingJoinReview.gd")
const OUT:String="res://build/qa/a08-seated-wing-join"
var failures:int=0
var pairs:int=0
var maximum_seat_error:Dictionary={}
var missed_surface_rays:int=0

func _initialize()->void:
    call_deferred("_run")

func check(ok:bool,message:String)->void:
    if not ok:
        failures+=1
        if failures<=40:push_error("A08 wing join: "+message)

func build(faction:int,lod:int,enabled:bool)->Node3D:
    return Art.build(faction,lod,true,true,true,true,true,true,true,true,true,true,true,true,enabled)

func key(p:Vector3)->String:
    return "%d,%d,%d"%[roundi(p.x*1000000),roundi(p.y*1000000),roundi(p.z*1000000)]

func geometry(part:MeshInstance3D)->void:
    var support:=part.get_parent() as MeshInstance3D
    check(support!=null and part.get_meta("a08_wing_join_support","")==str(support.name),"exact parent")
    if support==null:return
    var faces:PackedVector3Array=part.mesh.get_faces()
    check(faces.size()==84,"28 triangles")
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
            if not is_finite(y):
                missed_surface_rays+=1
                check(false,"missing support ray "+str(support.name)+" "+str(p))
            else:
                var error:float=minf(absf(p.y-y+0.004),absf(p.y-y-0.016))
                var label:String=str(support.name)
                maximum_seat_error[label]=maxf(float(maximum_seat_error.get(label,0.0)),error)
                # Match the existing certified structural panel test's
                # 0.0001 model-unit tolerance after SurfaceTool storage.
                check(error<0.0001,"conformal seat "+label+" vertex="+str(p)+" measured="+str(p.y-y)+" error="+str(error))
        for pair in [[a,b],[b,c],[c,a]]:
            var u:String=key(pair[0])
            var v:String=key(pair[1])
            var k:String=u+"|"+v if u<v else v+"|"+u
            var count:Vector2i=edges.get(k,Vector2i.ZERO)
            edges[k]=count+Vector2i(1,1 if u<v else -1)
    for count in edges.values():check(count==Vector2i(2,0),"closed consistently wound")
    check(volume < -0.00000001,"physical clockwise volume")
    var mat:=part.material_override as StandardMaterial3D
    check(mat!=null and mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and mat.albedo_texture==null,"opaque shared material without additional texture")

func details(root:Node3D)->Array[Node]:
    var parts:Array[Node]=[]
    for node in root.find_children("*","MeshInstance3D",true,false):
        if node.has_meta("a08_wing_join_support"):parts.append(node)
    return parts

func compare(a:Node3D,b:Node3D,enabled:bool,full:bool)->void:
    var left:Array[Node]=a.find_children("*","MeshInstance3D",true,false)
    var right:Array[Node]=b.find_children("*","MeshInstance3D",true,false)
    check(right.size()==left.size()+(6 if enabled else 0),"exact mesh inventory")
    for node in left:
        var x:=node as MeshInstance3D
        var y:=b.get_node_or_null(a.get_path_to(x)) as MeshInstance3D
        check(y!=null,"original node retained")
        if y==null:continue
        check(x.transform==y.transform and x.visible==y.visible,"exact original pose")
        if full:
            check(x.mesh.get_faces()==y.mesh.get_faces() and x.mesh.get_aabb()==y.mesh.get_aabb(),"original geometry exact")
            var am:=x.material_override as StandardMaterial3D
            var bm:=y.material_override as StandardMaterial3D
            check(am.albedo_color==bm.albedo_color and am.albedo_texture==bm.albedo_texture and am.roughness_texture==bm.roughness_texture and am.normal_texture==bm.normal_texture and is_equal_approx(am.normal_scale,bm.normal_scale),"all original material data retained")
    var parts:=details(b)
    check(parts.size()==(6 if enabled else 0) and b.has_meta(Join.FLAG)==enabled,"candidate activation")
    var total:int=0
    for node in parts:
        var part:=node as MeshInstance3D
        var support:=part.get_parent() as MeshInstance3D
        total+=int(part.mesh.get_faces().size()/3.0)
        check(part.transform==Transform3D.IDENTITY and part.visible,"native child inheritance")
        if part.is_inside_tree():check(part.is_visible_in_tree()==support.is_visible_in_tree(),"damage visibility inherits supporting mesh")
        if full:geometry(part)
    check(total==(Join.TRIANGLE_BUDGET if enabled else 0),"exact candidate geometry budget")

func capture(view:SubViewport,name:String)->void:
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var image:Image=view.get_texture().get_image()
    check(image!=null and not image.is_empty(),"actual framebuffer")
    if image!=null and not image.is_empty():check(image.save_png(OUT+"/"+name+".png")==OK,"PNG saved")

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))==OK,"output directory")
    var denied:=Art.build(0,13,true,true,true,true,true,true,true,true,true,true,true,false,true)
    check(not denied.has_meta(Join.FLAG) and not Join.apply(denied),"requires neutral finish")
    denied.free()
    var incomplete:=build(0,13,false)
    incomplete.get_node("Airframe/Wing_1/OuterWing").free()
    check(not Join.apply(incomplete) and details(incomplete).is_empty(),"atomic missing support")
    incomplete.free()
    for faction in range(-1,8):
        for lod in [6,8,13]:
            var a:=build(faction,lod,false)
            var b:=build(faction,lod,true)
            var enabled:bool=lod==13
            root.add_child(a)
            root.add_child(b)
            check(not Join.apply(b),"duplicate or tactical activation denied")
            compare(a,b,enabled,true)
            for damage in range(5):
                for action in ["idle","move","attack","impact","destroy"]:
                    check(Art.pose(a,action,0.35,damage) and Art.pose(b,action,0.35,damage),"pose accepted")
                    compare(a,b,enabled,false)
                    if enabled:
                        var tip:=b.get_node("Airframe/Wing_1/OuterWing/ReviewOuterService") as MeshInstance3D
                        check(tip.is_visible_in_tree()==(damage!=4 and action!="destroy"),"destroyed right outer detail disappears")
                    pairs+=1
            check(Art.repaint(a,7) and Art.repaint(b,7),"repaint")
            compare(a,b,enabled,true)
            a.free()
            b.free()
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
    var eyes:Array[Vector3]=[Vector3(4,3,-5),Vector3(0,6,0.01),Vector3(3,3,2),Vector3(0,4,0.01)]
    var centers:Array[Vector3]=[Vector3.ZERO,Vector3.ZERO,Vector3(1.1,0,0.30),Vector3.ZERO]
    for i in range(4):
        camera.position=eyes[i]
        camera.look_at(centers[i])
        camera.size=2.1 if i==2 else 4.35
        for enabled in [false,true]:
            var model:=build(0,13,enabled)
            view.add_child(model)
            if i==3:check(Art.pose(model,"destroy",0.8,4),"D4 frame")
            await capture(view,("joins" if enabled else "neutral")+"_%d"%i)
            model.free()
    view.queue_free()
    check(pairs==675,"675 action pairs")
    print("A08 WING SEAT DIAGNOSTIC ",JSON.stringify({"maximum_seat_error":maximum_seat_error,"missed_rays":missed_surface_rays}))
    var file:=FileAccess.open(OUT+"/receipt.json",FileAccess.WRITE)
    check(file!=null,"receipt")
    if file!=null:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"pairs":pairs,"new_triangles":Join.TRIANGLE_BUDGET,"new_nodes":6,"maximum_seat_error":maximum_seat_error,"missed_surface_rays":missed_surface_rays,"failures":failures},"  "))
        file.close()
    if failures==0:print("PASS A08 SEATED WING JOINS: 27 variants, 675 action pairs, six closed attachments, 168 inspection triangles, eight native frames")
    quit(0 if failures==0 else 1)
