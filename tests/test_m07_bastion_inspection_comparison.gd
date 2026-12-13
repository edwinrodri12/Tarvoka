extends "res://tests/test_m03_bastion_comparison.gd"
# Reuse the exact proven Bastion factory, lighting, framing and framebuffer
# checks. M07 baseline, candidate and Bastion are independently centered at
# the same projected coverage. This is evidence for visual review, not a score.
const Landing=preload("res://scripts/ui/M07LandingShipV1.gd")
const Finish=preload("res://scripts/ui/M07InspectionFinishV16.gd")
const FOLDER:="res://build/qa/m07-v16-bastion"

func damage_points(model:Node3D)->PackedVector3Array:
    var points:PackedVector3Array=corners(model)
    for item in model.find_children("*","Sprite3D",true,false):
        var sprite:=item as Sprite3D
        if not sprite.is_visible_in_tree() or sprite.texture==null:
            continue
        var size:Vector2=sprite.texture.get_size()*sprite.pixel_size
        var basis:Basis=sprite.global_transform.basis
        var radius:float=size.length()*0.5*maxf(basis.x.length(),maxf(basis.y.length(),basis.z.length()))
        var center:Vector3=sprite.global_position
        for i in range(8):
            points.append(center+Vector3(1 if (i & 1)!=0 else -1,1 if (i & 2)!=0 else -1,1 if (i & 4)!=0 else -1)*radius)
    return points

func supplemental_metrics(model:Node3D)->Dictionary:
    var normal_mapped:int=0
    var sprites:int=0
    for item in model.find_children("*","MeshInstance3D",true,false):
        var part:=item as MeshInstance3D
        if not part.is_visible_in_tree() or part.mesh==null:
            continue
        var mapped:bool=false
        for surface in range(part.mesh.get_surface_count()):
            var mat:=part.get_active_material(surface) as StandardMaterial3D
            mapped=mapped or (mat!=null and mat.normal_enabled and mat.normal_texture!=null)
        normal_mapped+=1 if mapped else 0
    for item in model.find_children("*","Sprite3D",true,false):
        if (item as Sprite3D).is_visible_in_tree():
            sprites+=1
    return {"normal_mapped_meshes":normal_mapped,"visible_sprite_quads":sprites,"sprite_triangles":2*sprites}

func _run()->void:
    var folder:String=ProjectSettings.globalize_path(FOLDER)
    check(DirAccess.dir_exists_absolute(folder) or DirAccess.make_dir_recursive_absolute(folder)==OK,"M07 comparison folder")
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
    var report:Dictionary={}
    for tag in ["bastion","baseline","candidate"]:
        var model:Node3D
        if tag=="bastion":
            model=Models.build("apc",0,true,14)
            check(model!=null and model.get_meta(Bastion.FLAG,false)==true,"actual Bastion V25")
        elif tag=="baseline":
            model=Landing.build(0,13)
        else:
            model=Finish.build(0,13)
            check(model.get_meta("m07_mechanism_finish_candidate","")=="1.6" and model.get_meta("m07_damage_finish_candidate","")=="1.6" and model.get_meta("m07_uv_finish_candidate","")=="1.6","exact mechanism, damage and UV candidate")
        if model==null:
            continue
        view.add_child(model)
        for stage in [0,3]:
            if tag=="bastion":
                check(bastion_stage(model,stage),"actual Bastion state")
            else:
                check(Landing.set_damage(model,stage),"actual landing ship state")
                if stage==3:
                    Landing.animate_damage(model,0.25)
            var points:PackedVector3Array=detail_points(model) if stage==0 else damage_points(model)
            var label:String="%s_D%d"%[tag,stage]
            var metrics_result:Dictionary=await capture(view,cam,model,label,folder,points,true)
            metrics_result.merge(supplemental_metrics(model),true)
            report[label]=metrics_result
        model.free()
    var f:=FileAccess.open(folder+"/comparison.json",FileAccess.WRITE)
    check(f!=null,"comparison report")
    if f!=null:
        f.store_string(JSON.stringify({"schema":1,"scope":"actual native rendered inspection comparison, equal projected coverage; not artistic certification","models":report,"failures":failures},"  "))
        f.close()
    view.free()
    if failures==0:
        print("PASS M07 Bastion comparison: 18 native D0/D3 frames, three real models, equal projected framing")
    quit(0 if failures==0 else 1)
