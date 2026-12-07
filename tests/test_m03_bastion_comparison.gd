extends SceneTree
# Actual authored models under identical neutral lighting. Metrics are
# inspectable evidence, NOT a commercial art approval or a quality score.
const Models=preload("res://scripts/ui/UnitModels3D.gd")
const Bastion=preload("res://scripts/ui/APCClosedTiresV25.gd")
const Art=preload("res://scripts/ui/M03CorvetteV1.gd")
const P06Finish = preload("res://scripts/ui/APCFinishV3.gd")
const P06V6 = preload("res://scripts/ui/APCFinishV6.gd")
const P06Wreck = preload("res://scripts/ui/APCDamageV7.gd")
const P06RearV10 = preload("res://scripts/ui/APCRearDesignV10.gd")
const P06ExteriorV11 = preload("res://scripts/ui/APCExteriorV11.gd")
const P06TurretV12 = preload("res://scripts/ui/APCTurretV12.gd")
const P06SurfaceV13 = preload("res://scripts/ui/APCSurfaceV13.gd")
const P06WheelsV14 = preload("res://scripts/ui/APCWheelV14.gd")
const P06UnderV15 = preload("res://scripts/ui/APCUndercarriageV15.gd")
const P06JointV16 = preload("res://scripts/ui/APCJointFinishV16.gd")
const P06ContourV17 = preload("res://scripts/ui/APCContourV17.gd")
const P06WheelwellV18 = preload("res://scripts/ui/APCWheelwellV18.gd")
const P06FlankV19 = preload("res://scripts/ui/APCUnifiedFlankV19.gd")
const P06MicroV20 = preload("res://scripts/ui/APCMicrodetailV20.gd")
const P06MaterialV21 = preload("res://scripts/ui/APCMaterialFinishV21.gd")
const P06WeatherV22 = preload("res://scripts/ui/APCWeatherFinishV22.gd")
const P06TireV23 = preload("res://scripts/ui/APCTireFinishV23.gd")
const P06RubberV24 = preload("res://scripts/ui/APCRubberArchV24.gd")
const P06ClosedV25 = preload("res://scripts/ui/APCClosedTiresV25.gd")
var failures:int=0

func _initialize()->void:
    call_deferred("_run")

func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("M03 BASTION REVIEW: "+label)

# Same staged surface/damage stack as the actual Bastion Studio adapter.
func bastion_stage(model:Node3D,stage:int)->bool:
    if not P06Finish.apply_stage(model,stage):
        return false
    P06V6.set_stage(model,stage)
    P06Wreck.set_stage(model,stage)
    P06RearV10.set_stage(model,stage)
    P06ExteriorV11.set_stage(model,stage)
    P06TurretV12.set_stage(model,stage)
    P06SurfaceV13.set_stage(model,stage)
    P06WheelsV14.set_stage(model,stage)
    P06UnderV15.set_stage(model,stage)
    P06JointV16.set_stage(model,stage)
    P06ContourV17.set_stage(model,stage)
    P06WheelwellV18.set_stage(model,stage)
    P06FlankV19.set_stage(model,stage)
    P06MicroV20.set_stage(model,stage)
    P06MaterialV21.set_stage(model,stage)
    P06WeatherV22.set_stage(model,stage)
    P06TireV23.set_stage(model,stage)
    P06RubberV24.set_stage(model,stage)
    P06ClosedV25.set_stage(model,stage)
    return true

func corners(model:Node3D)->PackedVector3Array:
    var points:=PackedVector3Array()
    for item in model.find_children("*","MeshInstance3D",true,false):
        var part:=item as MeshInstance3D
        if not part.is_visible_in_tree() or part.mesh==null:
            continue
        var box:AABB=part.get_aabb()
        if part.get_meta("m03_smoke_billboard",false) or part.get_meta("m03_flame_billboard",false) or part.get_meta("m03_impact_billboard",false):
            var radius:float=box.size.length()*0.5
            box=AABB(Vector3.ONE*(-radius),Vector3.ONE*(2.0*radius))
        for i in range(8):
            points.append(part.to_global(box.get_endpoint(i)))
    return points

# Use actual visible D0 vertices, not the AABB of a future smoke
# envelope. This is a separate close inspection, never used for the
# fixed-camera healthy/damaged/repaired pixel equality proof.
func detail_points(model:Node3D)->PackedVector3Array:
    var points:=PackedVector3Array()
    for item in model.find_children("*","MeshInstance3D",true,false):
        var part:=item as MeshInstance3D
        if not part.is_visible_in_tree() or part.mesh==null:
            continue
        var faces:PackedVector3Array=part.mesh.get_faces()
        var xf:Transform3D=part.global_transform
        for point in faces:
            points.append(xf*point)
    return points

func metrics(model:Node3D)->Dictionary:
    var meshes:int=0
    var triangles:int=0
    var textured:int=0
    var rough:int=0
    var materials:Dictionary={}
    for item in model.find_children("*","MeshInstance3D",true,false):
        var part:=item as MeshInstance3D
        if not part.is_visible_in_tree() or part.mesh==null:
            continue
        meshes+=1
        triangles+=int(part.mesh.get_faces().size()/3.0)
        var has_texture:bool=false
        var has_roughness:bool=false
        for surface in range(part.mesh.get_surface_count()):
            var material:=part.get_active_material(surface) as StandardMaterial3D
            if material==null:
                continue
            materials[material.get_instance_id()]=true
            has_texture=has_texture or material.albedo_texture!=null
            has_roughness=has_roughness or material.roughness_texture!=null
        textured+=1 if has_texture else 0
        rough+=1 if has_roughness else 0
    return {"visible_meshes":meshes,"triangles":triangles,"distinct_materials":materials.size(),"textured_meshes":textured,"roughness_mapped_meshes":rough}

func capture(view:SubViewport,cam:Camera3D,model:Node3D,tag:String,folder:String,points:PackedVector3Array,detail:bool=false)->Dictionary:
    check(points.size()>8,"actual visible geometry "+tag)
    if points.is_empty():
        return {}
    var bounds:=AABB(points[0],Vector3.ZERO)
    for point in points:
        bounds=bounds.expand(point)
    var center:Vector3=bounds.get_center()
    var distance:float=maxf(8.0,bounds.size.length()*3.0)
    var aspect:float=float(view.size.x)/float(view.size.y)
    var directions:Array[Vector3]=[Vector3(-5.3,4.2,-6.3),Vector3(5.3,3.8,6.3),Vector3(3.0,8.0,-2.0)]
    var frame_evidence:Array=[]
    for i in range(directions.size()):
        cam.global_position=center+directions[i].normalized()*distance
        cam.look_at(center,Vector3.UP)
        var half_x:float=0.0
        var half_y:float=0.0
        var min_x:float=INF
        var max_x:float=-INF
        var min_y:float=INF
        var max_y:float=-INF
        var inverse:Transform3D=cam.global_transform.affine_inverse()
        for point in points:
            var local:Vector3=inverse*point
            half_x=maxf(half_x,absf(local.x))
            half_y=maxf(half_y,absf(local.y))
            min_x=minf(min_x,local.x)
            max_x=maxf(max_x,local.x)
            min_y=minf(min_y,local.y)
            max_y=maxf(max_y,local.y)
        if detail:
            # Projected centering eliminates the unused D3 margin without
            # changing the view direction or enlarging a saved PNG.
            cam.global_position+=cam.global_transform.basis.x*((min_x+max_x)*0.5)+cam.global_transform.basis.y*((min_y+max_y)*0.5)
            cam.size=maxf(max_y-min_y,(max_x-min_x)/aspect)*1.25
            var coverage:float=maxf((max_y-min_y)/cam.size,(max_x-min_x)/(cam.size*aspect))
            check(absf(coverage-1.0/1.25)<0.001,"equal projected D0 framing "+tag)
            frame_evidence.append({"angle":i,"coverage":coverage,"camera_size":cam.size,"vertices":points.size()})
        else:
            cam.size=2.0*maxf(half_y,half_x/aspect)*1.25
        await process_frame
        await process_frame
        await RenderingServer.frame_post_draw
        var image:Image=view.get_texture().get_image()
        check(image!=null and not image.is_empty() and image.get_size()==view.size,"actual framebuffer "+tag)
        if image==null or image.is_empty():
            continue
        var bg:Color=image.get_pixel(0,0)
        var foreground:int=0
        var clipped:bool=false
        for y in range(0,view.size.y,4):
            for x in range(0,view.size.x,4):
                var pixel:Color=image.get_pixel(x,y)
                if absf(pixel.r-bg.r)+absf(pixel.g-bg.g)+absf(pixel.b-bg.b)>0.06:
                    foreground+=1
                    if x<8 or y<8 or x>=view.size.x-8 or y>=view.size.y-8:
                        clipped=true
        check(foreground>300 and not clipped,"framed actual model "+tag)
        check(image.save_png(folder+"/%s_%d.png"%[tag,i])==OK,"saved "+tag)
    var result:Dictionary=metrics(model)
    result["draw_calls"]=view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
    if detail:
        result["detail_frame"]=frame_evidence
    return result

func _run()->void:
    var folder:String=ProjectSettings.globalize_path("res://build/qa/m03-bastion")
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"evidence folder")
    var view:=SubViewport.new()
    view.size=Vector2i(1000,750)
    view.own_world_3d=true
    view.transparent_bg=false
    view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    root.add_child(view)
    var environment:=Environment.new()
    environment.background_mode=Environment.BG_COLOR
    environment.background_color=Color("#253743")
    environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    environment.ambient_light_color=Color("#d6e5ef")
    environment.ambient_light_energy=0.76
    var world:=WorldEnvironment.new()
    world.environment=environment
    view.add_child(world)
    var key:=DirectionalLight3D.new()
    key.light_energy=1.20
    key.rotation_degrees=Vector3(-52,-35,0)
    view.add_child(key)
    var fill:=DirectionalLight3D.new()
    fill.light_energy=0.38
    fill.rotation_degrees=Vector3(-22,145,0)
    view.add_child(fill)
    var cam:=Camera3D.new()
    cam.projection=Camera3D.PROJECTION_ORTHOGONAL
    cam.keep_aspect=Camera3D.KEEP_HEIGHT
    view.add_child(cam)
    cam.current=true
    var reference:Node3D=Models.build("apc",0,true,14)
    var candidate:Node3D=Art.build(0,13)
    check(reference!=null and reference.get_meta(Bastion.FLAG,false)==true,"actual Bastion V25")
    check(candidate!=null and candidate.get_meta("m03_art_revision")=="1.27" and candidate.has_node("Buque/AcabadoNavalV16"),"actual M03 V1.27")
    if failures>0:
        if reference!=null:
            reference.free()
        if candidate!=null:
            candidate.free()
        view.free()
        quit(1)
        return
    var result:Dictionary={}
    var detail_result:Dictionary={}
    var detail_folder:String=folder+"/detail"
    check(DirAccess.make_dir_recursive_absolute(detail_folder)==OK,"native close inspection folder")
    view.add_child(reference)
    check(bastion_stage(reference,0),"actual reference clean finish")
    detail_result["Bastion_V25"]=await capture(view,cam,reference,"bastion_detail",detail_folder,detail_points(reference),true)
    var reference_bounds:=corners(reference)
    check(bastion_stage(reference,3),"actual reference D3 finish")
    reference_bounds.append_array(corners(reference))
    check(bastion_stage(reference,0),"actual reference repair")
    result["Bastion_V25_D0"]=await capture(view,cam,reference,"bastion_D0",folder,reference_bounds)
    check(bastion_stage(reference,3),"reference critical state")
    result["Bastion_V25_D3"]=await capture(view,cam,reference,"bastion_D3",folder,reference_bounds)
    check(bastion_stage(reference,0),"reference restored")
    result["Bastion_V25_repaired"]=await capture(view,cam,reference,"bastion_repaired",folder,reference_bounds)
    reference.free()
    view.add_child(candidate)
    detail_result["M03_V1.27"]=await capture(view,cam,candidate,"corvette_detail",detail_folder,detail_points(candidate),true)
    var candidate_bounds:=corners(candidate)
    check(Art.set_damage(candidate,3),"M03 critical state")
    for phase in [0.0,0.25,0.5,0.75]:
        Art.animate_damage(candidate,phase)
        candidate_bounds.append_array(corners(candidate))
    check(Art.set_damage(candidate,0),"M03 clean state")
    result["M03_V1.27_D0"]=await capture(view,cam,candidate,"corvette_D0",folder,candidate_bounds)
    check(Art.set_damage(candidate,3) and Art.animate_damage(candidate,0.25),"M03 critical animated pose")
    result["M03_V1.27_D3"]=await capture(view,cam,candidate,"corvette_D3",folder,candidate_bounds)
    check(Art.set_damage(candidate,0),"M03 repair")
    result["M03_V1.27_repaired"]=await capture(view,cam,candidate,"corvette_repaired",folder,candidate_bounds)
    candidate.free()
    # Same camera and same physical geometry, independent native images.
    var compact:Node3D=Art.build(0,13,true)
    view.add_child(compact)
    var compact_folder:String=folder+"/compact"
    check(DirAccess.make_dir_recursive_absolute(compact_folder)==OK,"compaction evidence folder")
    var compact_result:Dictionary={}
    for stage in [0,3,0]:
        var tag:String="D3" if stage==3 else ("repaired" if compact_result.has("D0") else "D0")
        check(Art.set_damage(compact,stage),"compacted state")
        if stage==3:
            check(Art.animate_damage(compact,0.25),"compacted animated damage")
        compact_result[tag]=await capture(view,cam,compact,"corvette_"+tag,compact_folder,candidate_bounds)
        var original:Dictionary=result["M03_V1.27_"+tag]
        var batched:Dictionary=compact_result[tag]
        check(batched["triangles"]==original["triangles"] and batched["visible_meshes"]<=original["visible_meshes"]-20,"exact geometry and reduced meshes "+tag)
        check(batched["draw_calls"]<original["draw_calls"],"actual visible draw-call reduction "+tag)
        for angle in range(3):
            var baseline:=Image.load_from_file(folder+"/corvette_%s_%d.png"%[tag,angle])
            var optimized:=Image.load_from_file(compact_folder+"/corvette_%s_%d.png"%[tag,angle])
            check(baseline!=null and optimized!=null,"actual compact comparison images")
            if baseline!=null and optimized!=null:
                var a:PackedByteArray=baseline.get_data()
                var b:PackedByteArray=optimized.get_data()
                check(a.size()==b.size() and baseline.get_format()==optimized.get_format(),"same raster format")
                var channels:int=4 if baseline.get_format()==Image.FORMAT_RGBA8 else 3
                var changed:int=0
                for i in range(0,a.size(),channels):
                    if maxi(absi(int(a[i])-int(b[i])),maxi(absi(int(a[i+1])-int(b[i+1])),absi(int(a[i+2])-int(b[i+2]))))>3:
                        changed+=1
                check(changed<=750,"compaction visual parity >3 channel levels "+tag+"/"+str(angle)+": "+str(changed))
                print("M03 COMPACT PARITY ",tag,"/",angle,": ",changed," pixels >3/255")
    var compact_file:=FileAccess.open(compact_folder+"/metrics.json",FileAccess.WRITE)
    check(compact_file!=null,"compaction metrics")
    if compact_file!=null:
        compact_file.store_string(JSON.stringify(compact_result,"  "))
        compact_file.close()
    for angle in range(3):
        var clean:=Image.load_from_file(compact_folder+"/corvette_D0_%d.png"%angle)
        var restored:=Image.load_from_file(compact_folder+"/corvette_repaired_%d.png"%angle)
        check(clean!=null and restored!=null and clean.get_data()==restored.get_data(),"compacted exact repair "+str(angle))
    compact.free()
    for role in ["bastion","corvette"]:
        for angle in range(3):
            var healthy:=Image.load_from_file(folder+"/%s_D0_%d.png"%[role,angle])
            var damaged:=Image.load_from_file(folder+"/%s_D3_%d.png"%[role,angle])
            var restored:=Image.load_from_file(folder+"/%s_repaired_%d.png"%[role,angle])
            check(healthy!=null and damaged!=null and restored!=null,"same-camera comparison images")
            if healthy!=null and damaged!=null and restored!=null:
                check(healthy.get_data()!=damaged.get_data(),"real visual damage at angle %s/%d"%[role,angle])
                if role=="corvette":
                    check(healthy.get_data()==restored.get_data(),"M03 pixel-exact repair at angle %d"%angle)
    for role in result:
        check(int(result[role].get("triangles",0))>0 and int(result[role].get("textured_meshes",0))>0 and int(result[role].get("roughness_mapped_meshes",0))>0,"physical mesh and PBR metrics "+role)
    var file:=FileAccess.open(folder+"/metrics.json",FileAccess.WRITE)
    check(file!=null,"metrics output")
    if file!=null:
        file.store_string(JSON.stringify(result,"  "))
        file.close()
    var close_file:=FileAccess.open(detail_folder+"/metrics.json",FileAccess.WRITE)
    check(close_file!=null,"native close inspection metrics")
    if close_file!=null:
        close_file.store_string(JSON.stringify(detail_result,"  "))
        close_file.close()
    view.free()
    if failures==0:
        print("PASS M03 BASTION DAMAGE COMPARISON: 18 real D0/D3/repaired rasters; M03 repair exact; artistic approval pending")
        print("PASS M03 BASTION DETAIL: six native D0 frames, equal projected framing without damage margin")
        print("PASS M03 COMPACTION: 9 fixed-camera rasters, equal triangles and reduced actual draw calls")
    quit(0 if failures==0 else 1)
