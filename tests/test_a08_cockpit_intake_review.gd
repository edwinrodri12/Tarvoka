extends SceneTree
const Art=preload("res://scripts/ui/A08BomberV1.gd")
const Finish=preload("res://scripts/ui/A08InspectionFinishV110.gd")
var failures:int=0
func _initialize() -> void:
    call_deferred("_run")
func check(ok:bool,label:String) -> void:
    if not ok:
        failures+=1
        push_error("A08 cockpit review: "+label)
func build(faction:int,lod:int,enabled:bool) -> Node3D:
    return Art.build(faction,lod,true,true,true,true,true,true,true,true,true,enabled)
func key(p:Vector3) -> String:
    return "%d,%d,%d"%[roundi(p.x*1000000),roundi(p.y*1000000),roundi(p.z*1000000)]
func geometry(part:MeshInstance3D) -> void:
    var support:=part.get_parent().get_node_or_null(NodePath(str(part.get_meta("a08_cockpit_support")))) as MeshInstance3D
    check(support!=null,"actual supporting mesh")
    if support==null:return
    var front:bool=part.get_meta("a08_cockpit_axis")=="front"
    var radial:bool=part.get_meta("a08_cockpit_axis")=="radial"
    var faces:PackedVector3Array=part.mesh.get_faces()
    check(faces.size()==(372 if front else (204 if radial else 84)),"exact component budget")
    if radial:
        var bound:AABB=part.mesh.get_aabb()
        check(bound.position.x< -0.15 and bound.end.x>0.15,"frame reaches both canopy shoulders")
    var edges:Dictionary={}
    var volume:float=0
    for i in range(0,faces.size(),3):
        var a:Vector3=faces[i]
        var b:Vector3=faces[i+1]
        var c:Vector3=faces[i+2]
        check((b-a).cross(c-a).length()>0.00000001,"nondegenerate")
        volume+=a.dot(b.cross(c))/6.0
        for p in [a,b,c]:
            var v:Vector3=part.transform*p
            if radial:
                var displacement:Vector3=v-Finish.canopy_center(v.z)
                var radius:float=Finish.canopy_radius(support,v.z,displacement.normalized())
                check(is_finite(radius),"radial canopy contact")
                if is_finite(radius):
                    var d:float=displacement.length()-radius
                    check(absf(d+0.003)<0.0001 or absf(d-0.009)<0.0001,"radial frame seated")
            else:
                var hit:float=Finish._front_surface(support,v.x,v.y) if front else Finish.structural_surface_y(support,v.x,v.z,1)
                check(is_finite(hit),"contact ray")
                if is_finite(hit):
                    var d:float=v.z-hit if front else v.y-hit
                    check(absf(d-0.002)<0.0001 or absf(d+0.009)<0.0001 if front else absf(d+0.004)<0.0001 or absf(d-0.016)<0.0001,"seated detail")
        for pair in [[a,b],[b,c],[c,a]]:
            var u:String=key(pair[0])
            var v:String=key(pair[1])
            var k:String=u+"|"+v if u<v else v+"|"+u
            var count:Vector2i=edges.get(k,Vector2i.ZERO)
            edges[k]=count+Vector2i(1,1 if u<v else -1)
    for count in edges.values():check(count==Vector2i(2,0),"closed consistently wound solids")
    check(volume < -0.00000001,"outward winding")
func compare(a:Node3D,b:Node3D,enabled:bool,full:bool=false) -> void:
    var original:Array[Node]=a.find_children("*","MeshInstance3D",true,false)
    var actual:Array[Node]=b.find_children("*","MeshInstance3D",true,false)
    var count:int=0
    var triangles:int=0
    for node in original:
        var x:=node as MeshInstance3D
        var y:=b.get_node_or_null(a.get_path_to(x)) as MeshInstance3D
        check(y!=null,"original nodes")
        if y==null:continue
        check(x.mesh.get_faces()==y.mesh.get_faces() and x.mesh.get_aabb()==y.mesh.get_aabb() and x.transform==y.transform and x.visible==y.visible,"original geometry and pose")
        var am:=x.material_override as StandardMaterial3D
        var bm:=y.material_override as StandardMaterial3D
        check(am.albedo_color==bm.albedo_color and am.roughness==bm.roughness and am.metallic==bm.metallic and am.albedo_texture==bm.albedo_texture and am.normal_texture==bm.normal_texture and am.transparency==bm.transparency,"original materials")
    for node in actual:
        var part:=node as MeshInstance3D
        if part.has_meta("a08_cockpit_support"):
            count+=1
            triangles+=int(part.mesh.get_faces().size()/3.0)
            var support:=part.get_parent().get_node_or_null(NodePath(str(part.get_meta("a08_cockpit_support")))) as MeshInstance3D
            check(support!=null and part.visible==support.visible,"attached visibility")
            check((part.material_override as StandardMaterial3D).transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"opaque")
            if full:geometry(part)
    check(count==(6 if enabled else 0) and triangles==(440 if enabled else 0),"exact six detail meshes and triangle count")
    check(actual.size()==original.size()+count and b.has_meta(Finish.COCKPIT_FLAG)==enabled,"LOD isolation")
func _run() -> void:
    for faction in range(-1,8):
        for lod in [6,8,13]:
            var a:Node3D=build(faction,lod,false)
            var b:Node3D=build(faction,lod,true)
            compare(a,b,lod==13,true)
            for damage in range(5):
                for action in ["idle","move","attack","impact","destroy"]:
                    check(Art.pose(a,action,0.35,damage) and Art.pose(b,action,0.35,damage),"pose accepted")
                    compare(a,b,lod==13)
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
    light.rotation_degrees=Vector3(-52,-35,0)
    light.light_energy=1.2
    view.add_child(light)
    var fill:=DirectionalLight3D.new()
    fill.rotation_degrees=Vector3(20,160,0)
    fill.light_energy=0.6
    view.add_child(fill)
    var camera:=Camera3D.new()
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    view.add_child(camera)
    camera.current=true
    var folder:String=ProjectSettings.globalize_path("res://build/qa/a08-cockpit-review")
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"capture directory")
    for i in range(4):
        var eyes:Array[Vector3]=[Vector3(4,4,-6),Vector3(1.5,2.5,-3.6),Vector3(0,0.1,-4),Vector3(2.2,0.4,-3)]
        var centers:Array[Vector3]=[Vector3.ZERO,Vector3(0,0.19,-1.06),Vector3(0,-0.10,-0.45),Vector3(0.61,-0.10,-0.45)]
        camera.position=eyes[i]
        camera.look_at(centers[i])
        camera.size=[4.45,1.65,2.1,0.95][i]
        for enabled in [false,true]:
            var model:=build(0,13,enabled)
            view.add_child(model)
            await process_frame
            await process_frame
            await RenderingServer.frame_post_draw
            var img:Image=view.get_texture().get_image()
            check(img!=null and not img.is_empty(),"real framebuffer")
            if img!=null and not img.is_empty():check(img.save_png(folder+"/cockpit_%d_%s.png"%[i,"new" if enabled else "old"])==OK,"save")
            model.free()
    view.queue_free()
    if failures==0:print("PASS A08 COCKPIT REVIEW: 27 variants, 675 action pairs, six detail meshes, 440 inspection triangles, eight frames")
    quit(0 if failures==0 else 1)
