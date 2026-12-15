extends SceneTree
const Art=preload("res://scripts/ui/A03LoiteringArtV1.gd")
const Arsenal=preload("res://scripts/core/ModernArsenal.gd")
const OUT:String="res://build/qa/a03-v1/"
const LIMITS:Dictionary={6:512,8:640,13:1280}
var failures:int=0
var view:SubViewport
var world:Node3D
var camera:Camera3D
var actor:Node3D
var frames:Dictionary={}
var inventory:Dictionary={}
var meshes:Dictionary={}

func _initialize()->void:
    call_deferred("_run")

func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("A03 QA: "+label)

func vertex_key(p:Vector3)->String:
    return "%d,%d,%d"%[roundi(p.x*100000),roundi(p.y*100000),roundi(p.z*100000)]

func audit_mesh(mesh:Mesh)->void:
    if meshes.has(mesh):
        return
    meshes[mesh]=true
    var edges:Dictionary={}
    var directions:Dictionary={}
    var faces:PackedVector3Array=mesh.get_faces()
    check(faces.size()>0 and faces.size()%3==0,"actual triangle stream")
    for i in range(0,faces.size(),3):
        var a:Vector3=faces[i]
        var b:Vector3=faces[i+1]
        var c:Vector3=faces[i+2]
        check(a.is_finite() and b.is_finite() and c.is_finite() and (b-a).cross(c-a).length()>0.0000001,"finite nondegenerate triangle")
        for pair in [[a,b],[b,c],[c,a]]:
            var u:String=vertex_key(pair[0])
            var v:String=vertex_key(pair[1])
            var k:String=u+"|"+v if u<v else v+"|"+u
            edges[k]=int(edges.get(k,0))+1
            directions[k]=int(directions.get(k,0))+(1 if u<v else -1)
    for k in edges:
        check(edges[k]==2 and directions[k]==0,"closed oriented edge")
    var arrays:Array=mesh.surface_get_arrays(0)
    var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
    var uv:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
    check(normals.size()==faces.size() and uv.size()==faces.size(),"vertex attributes")
    for n in normals:
        check(n.is_finite() and absf(n.length()-1.0)<0.001,"unit normal")
    for v in uv:
        check(v.is_finite() and v.x>=0 and v.x<=1 and v.y>=0 and v.y<=1,"finite bounded UV")

func capture(tag:String,direction:Vector3)->void:
    var focus:=Vector3(0,0.47,0)
    camera.position=focus+direction.normalized()*8.0
    camera.look_at(focus,Vector3.FORWARD if absf(direction.normalized().y)>0.99 else Vector3.UP)
    camera.size=3.9
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var image:Image=view.get_texture().get_image()
    check(image!=null and not image.is_empty() and image.get_size()==view.size,"real GL capture "+tag)
    if image==null or image.is_empty():
        return
    var path:String=OUT+tag+".png"
    check(image.save_png(path)==OK,"save actual frame "+tag)
    frames[tag]={"width":image.get_width(),"height":image.get_height(),"png_sha256":FileAccess.get_sha256(path)}

func _run()->void:
    var source:String=OS.get_environment("TARVOKA_QA_SOURCE")
    check(source.length()==40,"exact source")
    check(Arsenal.valid("loitering") and Arsenal.profile("loitering").get("code")=="A03","existing catalog")
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))==OK,"output directory")
    var atlas:Texture2D
    var reference:Dictionary={}
    for lod in [6,8,13]:
        for faction in range(-1,8):
            var model:Node3D=Art.build(faction,lod)
            check(Art.has_model(model),"native model")
            if model==null:
                quit(1)
                return
            check(model.get_meta("a03_faction")==faction and model.get_meta("a03_lod")==lod,"faction LOD identity")
            var body:=model.get_node("Airframe") as Node3D
            var triangles:int=0
            for child in body.get_children():
                var p:=child as MeshInstance3D
                check(p!=null and p.mesh!=null,"native mesh")
                audit_mesh(p.mesh)
                triangles+=p.mesh.get_faces().size()/3
                var m:=p.material_override as StandardMaterial3D
                check(m.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and is_equal_approx(m.albedo_color.a,1.0),"opaque finish")
                var key:String="%d:%s"%[lod,p.name]
                if reference.has(key):
                    check(reference[key]==p.mesh,"shared mesh cache")
                else:
                    reference[key]=p.mesh
                if p.name in ["Shell","WingL","WingR","TailL","TailR"] and lod==13:
                    check(m.albedo_texture!=null,"hero atlas")
                    if atlas==null:
                        atlas=m.albedo_texture
                    check(atlas==m.albedo_texture and atlas.get_width()==64 and atlas.get_height()==64,"shared small atlas")
                elif lod!=13:
                    check(m.albedo_texture==null,"no tactical atlas")
            check(triangles==LIMITS[lod],"exact body budget "+str(lod))
            inventory[str(lod)]={"triangles":triangles,"parts":body.get_child_count()}
            var left:=model.get_node("Airframe/WingL") as MeshInstance3D
            var right:=model.get_node("Airframe/WingR") as MeshInstance3D
            var paint:=left.material_override as StandardMaterial3D
            check(paint==right.material_override,"one local faction material")
            var old_color:Color=paint.albedo_color
            check(Art.repaint(model,(faction+2)%8),"repaint")
            check(Art.repaint(model,faction) and paint.albedo_color==old_color,"exact repaint restore")
            for stage in range(5):
                check(Art.pose(model,"idle",0.5,stage),"damage stage")
                check(body.visible==(stage<4),"retired stage visibility")
            check(Art.pose(model,"move",0.5,0) and body.position.y>0.1,"motion")
            check(Art.pose(model,"destroy",0.5,4) and not body.visible and (model.get_node("Effects/Flash") as MeshInstance3D).visible,"destruction presentation")
            check(Art.pose(model,"idle",0.0,0) and body.visible and body.transform==Transform3D.IDENTITY,"restoration")
            for fx in model.get_node("Effects").get_children():
                check(not (fx as MeshInstance3D).visible,"restored effects hidden")
            check(not Art.pose(model,"unsupported",0.5,0) and not Art.pose(model,"move",-0.1,0) and not Art.pose(model,"idle",0,5),"invalid pose rejection")
            check(body.transform==Transform3D.IDENTITY and body.visible,"invalid pose cannot mutate")
            model.free()
    check(meshes.size()==20,"20 cached structure meshes")
    var a:Node3D=Art.build(0,13)
    var b:Node3D=Art.build(0,13)
    var am:= (a.get_node("Airframe/WingL") as MeshInstance3D).material_override as StandardMaterial3D
    var bm:= (b.get_node("Airframe/WingL") as MeshInstance3D).material_override as StandardMaterial3D
    check(am!=bm,"per-actor paint isolation")
    check((a.get_node("Effects/Puff_0") as MeshInstance3D).mesh==(b.get_node("Effects/Puff_0") as MeshInstance3D).mesh,"shared effect mesh")
    Art.repaint(a,1)
    check(b.get_meta("a03_faction")==0 and am.albedo_color!=bm.albedo_color,"no other-actor repaint")
    a.free()
    b.free()
    view=SubViewport.new()
    view.size=Vector2i(960,720)
    view.own_world_3d=true
    view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    root.add_child(view)
    world=Node3D.new()
    view.add_child(world)
    var env:=WorldEnvironment.new()
    env.environment=Environment.new()
    env.environment.background_mode=Environment.BG_COLOR
    env.environment.background_color=Color("#293541")
    env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.environment.ambient_light_color=Color.WHITE
    env.environment.ambient_light_energy=0.65
    world.add_child(env)
    for angle in [Vector3(-45,-35,0),Vector3(-35,145,0)]:
        var light:=DirectionalLight3D.new()
        light.rotation_degrees=angle
        light.light_energy=0.85
        world.add_child(light)
    camera=Camera3D.new()
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    world.add_child(camera)
    camera.current=true
    actor=Art.build(0,13)
    world.add_child(actor)
    var dirs:Dictionary={"front":Vector3(0,0,-1),"rear":Vector3(0,0,1),"left":Vector3(-1,0,0),"right":Vector3(1,0,0),"top":Vector3.UP,"bottom":Vector3.DOWN,"three_quarter":Vector3(4,3,-5)}
    for tag in dirs:
        await capture(tag,dirs[tag])
    for faction in range(8):
        Art.repaint(actor,faction)
        await capture("faction_%d"%faction,dirs["three_quarter"])
    Art.repaint(actor,0)
    await capture("faction_restored",dirs["three_quarter"])
    for lod in [6,8,13]:
        actor.free()
        actor=Art.build(0,lod)
        world.add_child(actor)
        await capture("lod_%d"%lod,dirs["three_quarter"])
    for item in [["move",0],["impact",1],["idle",3],["destroy",4]]:
        Art.pose(actor,item[0],0.5,item[1])
        await capture("%s_d%d"%[item[0],item[1]],dirs["three_quarter"])
    check(frames.size()==23,"complete native capture set")
    var receipt:=FileAccess.open(OUT+"receipt.json",FileAccess.WRITE)
    check(receipt!=null,"write receipt")
    if receipt!=null:
        receipt.store_string(JSON.stringify({"source_commit":source,"revision":Art.REVISION,"variants":27,"inventory":inventory,"frames":frames,"failures":failures,"artistic_approval":false}, "  "))
        receipt.close()
    view.queue_free()
    await process_frame
    if failures==0:
        print("PASS A03 NATIVE ART: 27 variants, 20 structure meshes, 23 real GL frames")
    quit(0 if failures==0 else 1)
