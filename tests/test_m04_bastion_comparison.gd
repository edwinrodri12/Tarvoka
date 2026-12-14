extends "res://tests/test_m03_bastion_comparison.gd"
# Native framebuffer comparison using the same proven Bastion model,
# lighting and projected framing. No commercial-quality score is implied.
const Frigate=preload("res://scripts/ui/M04FrigateV1.gd")
const FOLDER:="res://build/qa/m04-bastion"

func damage_points(model:Node3D)->PackedVector3Array:
    var points:PackedVector3Array=corners(model)
    for item in model.find_children("*","Sprite3D",true,false):
        var sprite:=item as Sprite3D
        if not sprite.is_visible_in_tree() or sprite.texture==null:
            continue
        var size:Vector2=Vector2(sprite.texture.get_size())*sprite.pixel_size
        var basis:Basis=sprite.global_transform.basis
        var radius:float=size.length()*0.5*maxf(basis.x.length(),maxf(basis.y.length(),basis.z.length()))
        for i in range(8):
            points.append(sprite.global_position+Vector3(1 if (i & 1)!=0 else -1,1 if (i & 2)!=0 else -1,1 if (i & 4)!=0 else -1)*radius)
    return points

func finish_metrics(model:Node3D)->Dictionary:
    var normal_mapped:int=0
    for item in model.find_children("*","MeshInstance3D",true,false):
        var part:=item as MeshInstance3D
        if not part.is_visible_in_tree() or part.mesh==null:
            continue
        var mat:=part.get_active_material(0) as StandardMaterial3D
        if mat!=null and mat.normal_enabled and mat.normal_texture!=null:
            normal_mapped+=1
    var sprites:int=0
    for item in model.find_children("*","Sprite3D",true,false):
        if (item as Sprite3D).is_visible_in_tree():
            sprites+=1
    return {"normal_mapped_meshes":normal_mapped,"visible_sprite_quads":sprites}

func _run()->void:
    var folder:String=ProjectSettings.globalize_path(FOLDER)
    check(DirAccess.dir_exists_absolute(folder) or DirAccess.make_dir_recursive_absolute(folder)==OK,"M04 comparison folder")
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
    for tag in ["bastion","frigate"]:
        var model:Node3D=Models.build("apc",0,true,14) if tag=="bastion" else Frigate.build(0,13)
        check(model!=null,"actual model "+tag)
        if model==null:
            continue
        if tag=="bastion":
            check(model.get_meta(Bastion.FLAG,false)==true,"actual Bastion V25")
        else:
            check(model.get_meta("m04_art_revision","")=="1.3","exact M04 finish revision")
        view.add_child(model)
        for stage in [0,3]:
            check(bastion_stage(model,stage) if tag=="bastion" else Frigate.set_damage(model,stage),"damage stage "+tag)
            if tag=="frigate" and stage==3:
                check(Frigate.animate(model,0.75),"actual animated damage")
            var label:String="%s_D%d"%[tag,stage]
            var points:PackedVector3Array=detail_points(model) if stage==0 else damage_points(model)
            var m:Dictionary=await capture(view,cam,model,label,folder,points,true)
            m.merge(finish_metrics(model),true)
            report[label]=m
        if tag=="frigate":
            check(int(report["frigate_D0"].get("normal_mapped_meshes",0))>=75,"actual mapped finish")
            check(report["frigate_D0"]["visible_sprite_quads"]==0 and report["frigate_D3"]["visible_sprite_quads"]==4,"only intentional smoke alpha")
            check(Frigate.set_damage(model,0),"clean")
            var envelope:PackedVector3Array=corners(model)
            check(Frigate.set_damage(model,3),"critical")
            for phase in [0.0,0.75,1.5,2.25,3.0]:
                check(Frigate.animate(model,phase),"damage envelope")
                envelope.append_array(damage_points(model))
            for label in ["healthy","damaged","repaired"]:
                check(Frigate.set_damage(model,3 if label=="damaged" else 0),"fixed state")
                if label=="damaged":
                    check(Frigate.animate(model,0.75),"animated fixed damage")
                report[label]=await capture(view,cam,model,label,folder,envelope)
            for i in range(3):
                var healthy:=Image.load_from_file(folder+"/healthy_%d.png"%i)
                var damaged:=Image.load_from_file(folder+"/damaged_%d.png"%i)
                var repaired:=Image.load_from_file(folder+"/repaired_%d.png"%i)
                check(healthy!=null and damaged!=null and repaired!=null,"actual damage sequence")
                if healthy!=null and damaged!=null and repaired!=null:
                    check(healthy.get_data()!=damaged.get_data(),"visible damage "+str(i))
                    check(healthy.get_data()==repaired.get_data(),"pixel exact repair "+str(i))
        model.free()
    var f:=FileAccess.open(folder+"/comparison.json",FileAccess.WRITE)
    check(f!=null,"comparison report")
    if f!=null:
        f.store_string(JSON.stringify({"schema":1,"scope":"native comparison and fixed-camera reversible damage, not commercial approval","models":report,"failures":failures},"  "))
        f.close()
    view.free()
    if failures==0:
        print("PASS M04 V1.3 comparison: 21 native frames, actual Bastion, equal projected framing and exact repair")
    quit(0 if failures==0 else 1)
