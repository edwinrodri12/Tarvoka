extends SceneTree
const Art=preload("res://scripts/ui/A08BomberV1.gd")
const Finish=preload("res://scripts/ui/A08InspectionFinishV110.gd")
const Exhaust=preload("res://scripts/ui/A08ExhaustInspectionReview.gd")
const Review=preload("res://scripts/ui/A08NeutralPanelFinishReview.gd")
const OUT:String="res://build/qa/a08-neutral-panel-finish"
const TARGETS:Array[String]=["Wing_-1/WingShell","Wing_-1/OuterWing","Wing_1/WingShell","Wing_1/OuterWing","Fuselage","Nacelle_-1/EngineShell","Nacelle_1/EngineShell","Fin_-1/FinShell","Fin_1/FinShell"]
var failures:int=0
var pairs:int=0

func _initialize()->void:
    call_deferred("_run")

func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        if failures<=40: push_error("A08 neutral panel finish: "+label)

func build(faction:int,lod:int,enabled:bool)->Node3D:
    return Art.build(faction,lod,true,true,true,true,true,true,true,true,true,true,true,enabled)

func texture_budget(model:Node3D)->Vector2i:
    var textures:Dictionary={}
    for node in model.find_children("*","MeshInstance3D",true,false):
        var mat:StandardMaterial3D=(node as MeshInstance3D).material_override as StandardMaterial3D
        if mat==null:continue
        for tex in [mat.albedo_texture,mat.roughness_texture,mat.normal_texture]:
            if tex!=null and not textures.has(tex.get_instance_id()):
                textures[tex.get_instance_id()]=tex.get_image().get_data().size()
    var bytes:int=0
    for count in textures.values(): bytes+=int(count)
    return Vector2i(textures.size(),bytes)

func compare_geometry(a:Node3D,b:Node3D,full:bool)->void:
    var x_nodes:Array[Node]=a.find_children("*","MeshInstance3D",true,false)
    var y_nodes:Array[Node]=b.find_children("*","MeshInstance3D",true,false)
    check(x_nodes.size()==y_nodes.size(),"same mesh inventory")
    for node in x_nodes:
        var x:=node as MeshInstance3D
        var y:=b.get_node_or_null(a.get_path_to(x)) as MeshInstance3D
        check(y!=null,"same model hierarchy")
        if y==null:continue
        check(x.transform==y.transform and x.visible==y.visible and x.global_transform.is_equal_approx(y.global_transform) if x.is_inside_tree() and y.is_inside_tree() else x.transform==y.transform and x.visible==y.visible,"same mesh transforms/visibility")
        if full:
            check(x.mesh.get_faces()==y.mesh.get_faces() and x.mesh.get_aabb()==y.mesh.get_aabb(),"same exact geometry")
        var am:=x.material_override as StandardMaterial3D
        var bm:=y.material_override as StandardMaterial3D
        check(am!=null and bm!=null,"native opaque materials")
        if am==null or bm==null:continue
        check(am.albedo_color==bm.albedo_color and is_equal_approx(am.roughness,bm.roughness) and is_equal_approx(am.metallic,bm.metallic) and am.transparency==bm.transparency,"same faction and scalar material")
        if full:
            var path:String=str(a.get_path_to(x))
            var affected:bool=b.has_meta(Review.FLAG) and path.begins_with("Airframe/") and path.trim_prefix("Airframe/") in TARGETS
            if affected:
                check(am.albedo_texture!=bm.albedo_texture and am.roughness_texture!=bm.roughness_texture and am.normal_texture==bm.normal_texture,"only opted-in maps changed")
                check(am.normal_enabled==bm.normal_enabled and am.uv1_triplanar==bm.uv1_triplanar and am.uv1_scale==bm.uv1_scale and am.uv1_offset==bm.uv1_offset,"same UV interpretation")
                for tex in [bm.albedo_texture,bm.roughness_texture]:
                    check(tex.get_width()==256 and tex.get_height()==256 and tex.get_image().has_mipmaps(),"same mipmapped texture dimensions")
            else:
                check(am.albedo_texture==bm.albedo_texture and am.roughness_texture==bm.roughness_texture and am.normal_texture==bm.normal_texture and is_equal_approx(am.normal_scale,bm.normal_scale),"all unrelated materials unchanged")

func check_maps()->void:
    for axial in [false,true]:
        for rough in [false,true]:
            var original:Image=Review._source(axial,rough).get_image()
            var tex:ImageTexture=Review._texture(axial,rough)
            check(tex!=null and tex==Review._texture(axial,rough),"bounded shared resource identity")
            if tex==null:continue
            var actual:Image=tex.get_image()
            check(actual.get_format()==original.get_format() and actual.get_data().size()==original.get_data().size(),"unchanged texture allocation")
            check(actual.get_data()!=original.get_data(),"real neutral finish")
            if axial:
                var strip:=Rect2i(0,192,256,64)
                check(actual.get_region(strip).get_data()==original.get_region(strip).get_data(),"unchanged end-cap and fin base-level atlas islands")
            for y in range(0,256,7):
                for x in range(0,256,7):
                    var p:Color=actual.get_pixel(x,y)
                    check(absf(p.r-p.g)<0.00001 and absf(p.r-p.b)<0.00001 and is_equal_approx(p.a,1.0),"opaque neutral texture")

func capture(view:SubViewport,filename:String)->void:
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var image:Image=view.get_texture().get_image()
    check(image!=null and not image.is_empty(),"real rendered framebuffer")
    if image!=null and not image.is_empty():
        check(image.save_png(OUT+"/"+filename+".png")==OK,"capture "+filename)

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))==OK,"output")
    var denied:=Art.build(0,13,true,true,true,true,true,true,true,true,true,true,false,true)
    check(not denied.has_meta(Review.FLAG) and not Review.apply(denied),"requires exact exhaust predecessor")
    denied.free()
    var incomplete:=build(0,13,false)
    var left:=incomplete.get_node("Airframe/Wing_-1/WingShell") as MeshInstance3D
    var before:Material=left.material_override
    incomplete.get_node("Airframe/Wing_1/WingShell").free()
    check(not Review.apply(incomplete) and left.material_override==before and not incomplete.has_meta(Review.FLAG),"atomic missing support")
    incomplete.free()
    check_maps()
    var budgets:Dictionary={}
    for faction in range(-1,8):
        for lod in [6,8,13]:
            var a:=build(faction,lod,false)
            var b:=build(faction,lod,true)
            check(not a.has_meta(Review.FLAG) and b.has_meta(Review.FLAG)==(lod==13),"explicit LOD13 only")
            check(not Review.apply(b),"no repeated activation or tactical mutation")
            compare_geometry(a,b,true)
            var budget:Vector2i=texture_budget(a)
            check(texture_budget(b)==budget,"same number of textures and bytes per model")
            budgets[str(lod)]=[budget.x,budget.y]
            for damage in range(5):
                for action in ["idle","move","attack","impact","destroy"]:
                    check(Art.pose(a,action,0.35,damage) and Art.pose(b,action,0.35,damage),"pose accepted")
                    compare_geometry(a,b,false)
                    pairs+=1
            var original_color:Color=(a.get_meta("a08_enamel") as StandardMaterial3D).albedo_color
            check(Art.repaint(b,7),"candidate repaint")
            check((a.get_meta("a08_enamel") as StandardMaterial3D).albedo_color==original_color,"other model repaint isolation")
            check(Art.repaint(a,7),"control repaint")
            compare_geometry(a,b,false)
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
    camera.size=4.35
    view.add_child(camera)
    camera.current=true
    var eyes:Array[Vector3]=[Vector3(4,3,-5),Vector3(0,6,0.01),Vector3(-4,2.8,5)]
    for i in range(3):
        camera.position=eyes[i]
        camera.look_at(Vector3.ZERO)
        for enabled in [false,true]:
            var model:=build(0,13,enabled)
            check(model.has_meta(Review.FLAG)==enabled,"capture exact material mode")
            view.add_child(model)
            await capture(view,("finish" if enabled else "exhaust")+"_%d"%i)
            model.free()
    view.queue_free()
    check(pairs==675,"all 675 pose pairs")
    var file:FileAccess=FileAccess.open(OUT+"/receipt.json",FileAccess.WRITE)
    if file==null:
        check(false,"receipt")
    else:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"pairs":pairs,"budgets":budgets,"failures":failures},"  "))
        file.close()
    if failures==0:
        print("PASS A08 NEUTRAL PANEL FINISH: 27 variants, 675 action pairs, unchanged geometry and texture budget, six native frames")
    quit(0 if failures==0 else 1)
