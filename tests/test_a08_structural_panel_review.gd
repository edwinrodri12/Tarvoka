extends SceneTree
const Art=preload("res://scripts/ui/A08BomberV1.gd")
const Finish=preload("res://scripts/ui/A08InspectionFinishV110.gd")
var failures:int=0
func _initialize() -> void:
    call_deferred("_run")
func check(ok:bool,label:String) -> void:
    if not ok:
        failures+=1
        push_error("A08 structure: "+label)
func key(p:Vector3) -> String:
    return "%d,%d,%d"%[roundi(p.x*100000),roundi(p.y*100000),roundi(p.z*100000)]
func verify_panel(part:MeshInstance3D) -> void:
    var faces:PackedVector3Array=part.mesh.get_faces()
    check(faces.size()==84,"28 triangles per panel")
    var support:=part.get_parent().get_node_or_null(NodePath(str(part.get_meta("a08_structure_support")))) as MeshInstance3D
    var side:float=float(part.get_meta("a08_structure_side"))
    check(support!=null and absf(side)==1.0,"valid support")
    if support==null: return
    var edges:Dictionary={}
    var volume:float=0
    for i in range(0,faces.size(),3):
        var a:Vector3=faces[i]
        var b:Vector3=faces[i+1]
        var c:Vector3=faces[i+2]
        check((b-a).cross(c-a).length()>0.0000001,"nondegenerate panel face")
        volume+=a.dot(b.cross(c))/6.0
        for v in [a,b,c]:
            var p:Vector3=part.transform*v
            var y:float=Finish.structural_surface_y(support,p.x,p.z,side)
            check(is_finite(y),"support ray hits")
            if is_finite(y):
                var d:float=(p.y-y)*side
                check(absf(d+0.004)<0.0001 or absf(d-0.016)<0.0001,"seated panel vertices")
        for pair in [[a,b],[b,c],[c,a]]:
            var u:String=key(pair[0])
            var v:String=key(pair[1])
            var k:String=u+"|"+v if u<v else v+"|"+u
            var count:Vector2i=edges.get(k,Vector2i.ZERO)
            edges[k]=count+Vector2i(1,1 if u<v else -1)
    for count in edges.values(): check(count==Vector2i(2,0),"closed consistent edges")
    check(volume< -0.0000001,"outward winding")
    var mat:=part.material_override as StandardMaterial3D
    check(mat!=null and mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"opaque panel")
func compare(a:Node3D,b:Node3D,enabled:bool,full:bool=false) -> void:
    var count:int=0
    var triangles:int=0
    var old_nodes:Array[Node]=a.find_children("*","MeshInstance3D",true,false)
    var new_nodes:Array[Node]=b.find_children("*","MeshInstance3D",true,false)
    for node in old_nodes:
        var x:=node as MeshInstance3D
        var y:=b.get_node_or_null(a.get_path_to(x)) as MeshInstance3D
        check(y!=null,"original node preserved")
        if y==null: continue
        check(x.mesh.get_faces()==y.mesh.get_faces() and x.mesh.get_aabb()==y.mesh.get_aabb() and x.transform==y.transform and x.visible==y.visible,"original geometry/pose")
        var am:=x.material_override as StandardMaterial3D
        var bm:=y.material_override as StandardMaterial3D
        check(am.albedo_color==bm.albedo_color and am.roughness==bm.roughness and am.metallic==bm.metallic and am.albedo_texture==bm.albedo_texture and am.normal_texture==bm.normal_texture and am.transparency==bm.transparency,"original material")
    for node in new_nodes:
        var part:=node as MeshInstance3D
        if part.has_meta("a08_structure_support"):
            count+=1
            triangles+=int(part.mesh.get_faces().size()/3.0)
            var support:=part.get_parent().get_node_or_null(NodePath(str(part.get_meta("a08_structure_support")))) as MeshInstance3D
            check(support!=null and part.visible==support.visible,"attached visibility")
            if full: verify_panel(part)
    check(count==(17 if enabled else 0) and triangles==(476 if enabled else 0),"bounded detail")
    check(new_nodes.size()==old_nodes.size()+count,"only authored pieces")
    check(b.has_meta(Finish.STRUCTURE_FLAG)==enabled,"inspection isolation")
func build(faction:int,lod:int,enabled:bool) -> Node3D:
    return Art.build(faction,lod,true,true,true,true,true,true,true,true,enabled)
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
    fill.rotation_degrees=Vector3(65,25,0)
    fill.light_energy=0.8
    view.add_child(fill)
    var camera:=Camera3D.new()
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    view.add_child(camera)
    camera.current=true
    var folder:String=ProjectSettings.globalize_path("res://build/qa/a08-structural-review")
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"capture directory")
    for i in range(4):
        var eyes:Array[Vector3]=[Vector3(4,4,-6),Vector3(2,4,2),Vector3(2,-4,3),Vector3(0,-4,-0.7)]
        var centers:Array[Vector3]=[Vector3.ZERO,Vector3(0,0.15,0.45),Vector3(0,-0.18,0.3),Vector3(0,-0.27,0.12)]
        camera.position=eyes[i]
        camera.look_at(centers[i])
        camera.size=4.45 if i==0 else 2.4
        for enabled in [false,true]:
            var model:=build(0,13,enabled)
            view.add_child(model)
            if i==3: Art.pose(model,"attack",0.5,0)
            await process_frame
            await process_frame
            await RenderingServer.frame_post_draw
            var image:Image=view.get_texture().get_image()
            check(image!=null and not image.is_empty(),"actual framebuffer")
            if image!=null and not image.is_empty(): check(image.save_png(folder+"/structure_%d_%s.png"%[i,"new" if enabled else "old"])==OK,"save")
            model.free()
    view.queue_free()
    if failures==0: print("PASS A08 STRUCTURAL REVIEW: 27 variants, 675 action pairs, 17 closed panels, 476 added inspection triangles, 8 real frames")
    quit(0 if failures==0 else 1)
