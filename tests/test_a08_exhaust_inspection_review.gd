extends SceneTree
const Art=preload("res://scripts/ui/A08BomberV1.gd")
const Exhaust=preload("res://scripts/ui/A08ExhaustInspectionReview.gd")
var failures:int=0
var pairs:int=0
func _initialize() -> void:
    call_deferred("_run")
func check(ok:bool,label:String) -> void:
    if not ok:
        failures+=1
        push_error("A08 exhaust: "+label)
func build(faction:int,lod:int,cockpit:bool=true) -> Node3D:
    return Art.build(faction,lod,true,true,true,true,true,true,true,true,true,cockpit)
func vertex_key(p:Vector3) -> String:
    return "%d,%d,%d"%[roundi(p.x*1000000),roundi(p.y*1000000),roundi(p.z*1000000)]
func geometry(part:MeshInstance3D) -> void:
    var support:=part.get_parent().get_node("RecessedExhaust") as MeshInstance3D
    var liner:=part.get_parent().get_node("V1101_ExhaustLiner") as MeshInstance3D
    var faces:PackedVector3Array=part.mesh.get_faces()
    var edges:Dictionary={}
    var volume:float=0.0
    var depth:float=float(part.get_meta("a08_exhaust_depth"))
    check(part.mesh.get_aabb().end.z<=liner.get_aabb().end.z+0.00001,"within original rear silhouette")
    for i in range(0,faces.size(),3):
        var a:Vector3=faces[i]
        var b:Vector3=faces[i+1]
        var c:Vector3=faces[i+2]
        check((b-a).cross(c-a).length()>0.00000001,"nondegenerate")
        volume+=a.dot(b.cross(c))/6.0
        for p in [a,b,c]:
            var ray:float=Exhaust.back_surface(support,Vector2(p.x,p.y))
            check(is_finite(ray),"actual closed support")
            if is_finite(ray):
                check(absf(p.z-ray+0.002)<0.00001 or absf(p.z-ray-depth)<0.00001,"seated surface")
            check(Vector2(p.x/0.081,p.y/0.060).length()<0.95,"inside liner opening")
        for pair in [[a,b],[b,c],[c,a]]:
            var u:String=vertex_key(pair[0])
            var v:String=vertex_key(pair[1])
            var k:String=u+"|"+v if u<v else v+"|"+u
            var count:Vector2i=edges.get(k,Vector2i.ZERO)
            edges[k]=count+Vector2i(1,1 if u<v else -1)
    for count in edges.values():
        check(count==Vector2i(2,0),"closed consistently wound edges")
    check(volume < -0.00000001,"positive physical volume in clockwise winding")
func compare(a:Node3D,b:Node3D,enabled:bool,full:bool=false) -> void:
    var originals:Array[Node]=a.find_children("*","MeshInstance3D",true,false)
    var actual:Array[Node]=b.find_children("*","MeshInstance3D",true,false)
    for node in originals:
        var x:=node as MeshInstance3D
        var y:=b.get_node_or_null(a.get_path_to(x)) as MeshInstance3D
        check(y!=null,"existing node preserved")
        if y==null:continue
        check(x.mesh.get_faces()==y.mesh.get_faces() and x.transform==y.transform and x.visible==y.visible,"original geometry and pose exact")
        var am:=x.material_override as StandardMaterial3D
        var bm:=y.material_override as StandardMaterial3D
        check(am.albedo_color==bm.albedo_color and am.roughness==bm.roughness and am.metallic==bm.metallic and am.transparency==bm.transparency,"original materials exact")
    var count:int=0
    var triangles:int=0
    for node in actual:
        var part:=node as MeshInstance3D
        if not part.has_meta("a08_exhaust_support"):continue
        count+=1
        triangles+=int(part.mesh.get_faces().size()/3.0)
        var support:=part.get_parent().get_node("RecessedExhaust") as MeshInstance3D
        check(part.visible==support.visible and part.get_parent()==support.get_parent(),"native attachment")
        check((part.material_override as StandardMaterial3D).transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"opaque")
        if full:geometry(part)
    check(count==(4 if enabled else 0) and triangles==(248 if enabled else 0),"exact optional budget")
    check(actual.size()==originals.size()+count and b.has_meta(Exhaust.FLAG)==enabled,"exact inventory")
func _run() -> void:
    # Exercise the real constructor, preserving explicit prerequisites and defaults.
    for lod in [6,8,13]:
        var direct:=Art.build(0,lod,true,true,true,true,true,true,true,true,true,true,true)
        var original:=build(0,lod)
        compare(original,direct,lod==13,true)
        var manual:=build(0,lod)
        check(Exhaust.apply(manual)==(lod==13),"manual candidate")
        var direct_nodes:Array[Node]=direct.find_children("*","MeshInstance3D",true,false)
        var manual_nodes:Array[Node]=manual.find_children("*","MeshInstance3D",true,false)
        check(direct_nodes.size()==manual_nodes.size(),"constructor inventory identical to explicit apply")
        for node in manual_nodes:
            var x:=node as MeshInstance3D
            var y:=direct.get_node_or_null(manual.get_path_to(x)) as MeshInstance3D
            check(y!=null,"constructor exact path")
            if y!=null:
                check(x.mesh.get_faces()==y.mesh.get_faces() and x.transform==y.transform and x.visible==y.visible,"constructor exact geometry")
        original.free()
        manual.free()
        direct.free()
    var no_predecessor:=Art.build(0,13,true,true,true,true,true,true,true,true,true,false,true)
    check(not no_predecessor.has_meta(Exhaust.FLAG),"constructor requires cockpit predecessor")
    no_predecessor.free()
    var denied:=build(0,13,false)
    check(not Exhaust.apply(denied) and not denied.has_meta(Exhaust.FLAG),"requires exact optional predecessor")
    denied.free()
    var incomplete:=build(0,13)
    incomplete.get_node("Airframe/Nacelle_1/RecessedExhaust").free()
    check(not Exhaust.apply(incomplete) and not incomplete.has_meta(Exhaust.FLAG),"missing right support denied")
    check(not incomplete.get_node("Airframe/Nacelle_-1").has_node("ReviewExhaustSegments"),"failed application atomic")
    incomplete.free()
    for faction in range(-1,8):
        for lod in [6,8,13]:
            var a:=build(faction,lod)
            var b:=build(faction,lod)
            check(Exhaust.apply(b)==(lod==13),"LOD13 only")
            compare(a,b,lod==13,true)
            check(not Exhaust.apply(b),"no duplicate details")
            for damage in range(5):
                for action in ["idle","move","attack","impact","destroy"]:
                    check(Art.pose(a,action,0.35,damage) and Art.pose(b,action,0.35,damage),"pose accepted")
                    compare(a,b,lod==13)
                    pairs+=1
            check(Art.repaint(a,7) and Art.repaint(b,7),"repaint")
            compare(a,b,lod==13)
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
    var folder:String=ProjectSettings.globalize_path("res://build/qa/a08-exhaust-review")
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"capture directory")
    for i in range(3):
        var eyes:Array[Vector3]=[Vector3(0,0.1,4),Vector3(2.2,0.7,3.5),Vector3(0.61,-0.10,3)]
        var centers:Array[Vector3]=[Vector3(0,-0.1,1.0),Vector3(0,0,0.6),Vector3(0.61,-0.1,1.05)]
        camera.position=eyes[i]
        camera.look_at(centers[i])
        camera.size=[2.2,4.45,0.65][i]
        for enabled in [false,true]:
            var model:=build(0,13)
            if enabled:check(Exhaust.apply(model),"capture candidate")
            view.add_child(model)
            await process_frame
            await process_frame
            await RenderingServer.frame_post_draw
            var img:Image=view.get_texture().get_image()
            check(img!=null and not img.is_empty(),"real framebuffer")
            if img!=null and not img.is_empty():
                check(img.save_png(folder+"/rear_%d_%s.png"%[i,"new" if enabled else "old"])==OK,"capture")
            model.free()
    view.queue_free()
    check(pairs==675,"all action pairs")
    if failures==0:print("PASS A08 EXHAUST REVIEW: 27 variants, 675 action pairs, four closed meshes, 248 inspection triangles, six frames")
    quit(0 if failures==0 else 1)
