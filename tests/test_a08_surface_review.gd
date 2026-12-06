extends SceneTree
const Art=preload("res://scripts/ui/A08BomberV1.gd")
const Finish=preload("res://scripts/ui/A08InspectionFinishV110.gd")
const Style=preload("res://scripts/ui/VisualStyle.gd")
var failures:int=0

func _initialize() -> void:
    call_deferred("_run")

func check(ok:bool,label:String) -> void:
    if not ok:
        failures+=1
        push_error("A08 surface review: "+label)

func compare(old:Node3D,new:Node3D,enabled:bool) -> void:
    var a:Array[Node]=old.find_children("*","MeshInstance3D",true,false)
    var b:Array[Node]=new.find_children("*","MeshInstance3D",true,false)
    check(a.size()==b.size(),"mesh count unchanged")
    var changed:int=0
    var triangles:int=0
    for i in range(mini(a.size(),b.size())):
        var x:=a[i] as MeshInstance3D
        var y:=b[i] as MeshInstance3D
        var am:=x.material_override as StandardMaterial3D
        var bm:=y.material_override as StandardMaterial3D
        check(old.get_path_to(x)==new.get_path_to(y),"same node path")
        check(x.mesh.get_faces()==y.mesh.get_faces() and x.mesh.get_aabb()==y.mesh.get_aabb(),"identical closed faces and bounds")
        check(x.transform==y.transform and x.visible==y.visible,"same local pose")
        check(am.albedo_color==bm.albedo_color and am.metallic==bm.metallic and am.roughness==bm.roughness and am.transparency==bm.transparency,"same palette and material constants")
        triangles+=int(y.mesh.get_faces().size()/3.0)
        if x.name in ["WingShell","OuterWing"] and enabled:
            changed+=1
            check(not bm.uv1_triplanar and bm.albedo_texture!=null and bm.roughness_texture!=null,"mapped surface material")
            check(bm.albedo_texture.get_image().has_mipmaps() and bm.roughness_texture.get_image().has_mipmaps(),"mipmapped atlas")
            var arr:Array=(y.mesh as ArrayMesh).surface_get_arrays(0)
            var uv:PackedVector2Array=arr[Mesh.ARRAY_TEX_UV]
            var vertices:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
            check(uv.size()==vertices.size(),"all vertices mapped")
            for n in range(uv.size()):
                check(uv[n].is_equal_approx(Vector2(clampf(absf(vertices[n].x)/1.84,0.0,1.0),clampf((vertices[n].z+0.96)/2.14,0.0,1.0))),"exact mirrored span/chord coordinates")
        else:
            check(am.albedo_texture==bm.albedo_texture and am.roughness_texture==bm.roughness_texture and am.uv1_triplanar==bm.uv1_triplanar,"unmodified material")
    check(changed==(4 if enabled else 0),"only four wing shells changed")
    check(triangles<4500,"existing total triangle ceiling")
    check(new.has_meta(Finish.SURFACE_FLAG)==enabled,"inspection-only flag")
    check(old.get_node("Airframe").transform==new.get_node("Airframe").transform,"same airframe pose")

func compare_relief(old:Node3D,new:Node3D,enabled:bool) -> void:
    var a:Array[Node]=old.find_children("*","MeshInstance3D",true,false)
    var b:Array[Node]=new.find_children("*","MeshInstance3D",true,false)
    check(a.size()==b.size(),"relief mesh count unchanged")
    var changed:int=0
    for i in range(mini(a.size(),b.size())):
        var x:=a[i] as MeshInstance3D
        var y:=b[i] as MeshInstance3D
        var am:=x.material_override as StandardMaterial3D
        var bm:=y.material_override as StandardMaterial3D
        check(old.get_path_to(x)==new.get_path_to(y) and x.mesh.get_faces()==y.mesh.get_faces() and x.mesh.get_aabb()==y.mesh.get_aabb(),"relief preserves exact geometry")
        check(x.transform==y.transform and x.visible==y.visible,"relief preserves pose")
        check(am.albedo_color==bm.albedo_color and am.roughness==bm.roughness and am.metallic==bm.metallic and am.transparency==bm.transparency,"relief preserves palette and constants")
        if enabled and x.name in ["WingShell","OuterWing","Fuselage","EngineShell"]:
            changed+=1
            check(bm.normal_enabled and bm.normal_texture!=null and bm.normal_texture.get_image().has_mipmaps(),"normal atlas with mipmaps")
            var arr:Array=(y.mesh as ArrayMesh).surface_get_arrays(0)
            var vertices:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
            var normals:PackedVector3Array=arr[Mesh.ARRAY_NORMAL]
            var uv:PackedVector2Array=arr[Mesh.ARRAY_TEX_UV]
            var tangent:PackedFloat32Array=arr[Mesh.ARRAY_TANGENT]
            check(uv.size()==vertices.size() and tangent.size()==vertices.size()*4,"complete UV and tangent basis")
            for n in range(vertices.size()):
                var v:=Vector3(tangent[n*4],tangent[n*4+1],tangent[n*4+2])
                check(v.is_finite() and absf(v.length()-1.0)<0.001 and absf(v.dot(normals[n]))<0.001 and absf(tangent[n*4+3])==1.0,"orthonormal tangent basis")
        else:
            check(am.albedo_texture==bm.albedo_texture and am.roughness_texture==bm.roughness_texture and am.normal_texture==bm.normal_texture,"unchanged non-target material")
    check(changed==(7 if enabled else 0),"only seven shell materials changed")
    check(new.has_meta(Finish.RELIEF_FLAG)==enabled,"relief opt-in and LOD isolation")
    check(old.get_node("Airframe").transform==new.get_node("Airframe").transform,"same relief body pose")

func compare_end(old:Node3D,new:Node3D,enabled:bool) -> void:
    var a:Array[Node]=old.find_children("*","MeshInstance3D",true,false)
    var b:Array[Node]=new.find_children("*","MeshInstance3D",true,false)
    check(a.size()==b.size(),"end finish node count")
    var changed:int=0
    for i in range(mini(a.size(),b.size())):
        var x:=a[i] as MeshInstance3D
        var y:=b[i] as MeshInstance3D
        var am:=x.material_override as StandardMaterial3D
        var bm:=y.material_override as StandardMaterial3D
        check(old.get_path_to(x)==new.get_path_to(y) and x.mesh.get_faces()==y.mesh.get_faces() and x.mesh.get_aabb()==y.mesh.get_aabb(),"end finish geometry unchanged")
        check(x.transform==y.transform and x.visible==y.visible,"end finish pose unchanged")
        check(am.albedo_color==bm.albedo_color and am.roughness==bm.roughness and am.metallic==bm.metallic and am.transparency==bm.transparency,"end finish palette/constants")
        if enabled and x.name in ["Fuselage","EngineShell","FinShell"]:
            changed+=1
            check(bm.normal_enabled and bm.normal_texture!=null and bm.normal_texture.get_image().has_mipmaps(),"end finish normal")
            var arr:Array=(y.mesh as ArrayMesh).surface_get_arrays(0)
            var vertices:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
            var normals:PackedVector3Array=arr[Mesh.ARRAY_NORMAL]
            var uv:PackedVector2Array=arr[Mesh.ARRAY_TEX_UV]
            var tangent:PackedFloat32Array=arr[Mesh.ARRAY_TANGENT]
            check(uv.size()==vertices.size() and tangent.size()==vertices.size()*4,"end finish complete UV")
            var caps:int=0
            for n in range(vertices.size()):
                var v:=Vector3(tangent[n*4],tangent[n*4+1],tangent[n*4+2])
                check(uv[n].is_finite() and v.is_finite() and absf(v.length()-1.0)<0.001 and absf(v.dot(normals[n]))<0.001,"end finish tangent/UV finite")
                if uv[n].y>0.75: caps+=1
            if x.name!="FinShell": check(caps>0,"separate cap UV island")
        else:
            check(am.albedo_texture==bm.albedo_texture and am.normal_texture==bm.normal_texture and am.roughness_texture==bm.roughness_texture,"end finish non-target unchanged")
    check(changed==(5 if enabled else 0),"five target shells only")
    check(new.has_meta(Finish.END_FINISH_FLAG)==enabled,"end finish isolation")

func compare_hardware(old:Node3D,new:Node3D,enabled:bool) -> void:
    var a:Array[Node]=old.find_children("*","MeshInstance3D",true,false)
    var b:Array[Node]=new.find_children("*","MeshInstance3D",true,false)
    check(a.size()==b.size(),"hardware node count")
    var changed:int=0
    for i in range(mini(a.size(),b.size())):
        var x:=a[i] as MeshInstance3D
        var y:=b[i] as MeshInstance3D
        var am:=x.material_override as StandardMaterial3D
        var bm:=y.material_override as StandardMaterial3D
        check(old.get_path_to(x)==new.get_path_to(y) and x.mesh.get_faces()==y.mesh.get_faces() and x.mesh.get_aabb()==y.mesh.get_aabb(),"hardware exact shared mesh")
        check(x.transform==y.transform and x.visible==y.visible,"hardware pose unchanged")
        check(am.albedo_color==bm.albedo_color and am.transparency==bm.transparency,"hardware exact paint and opacity")
        if enabled and x.name in ["DorsalSpine","NoseCap","LeadingEdgeArmor","DorsalShoulder","FinRootFairing","IntakeLip","AftCowl","ControlShell","DoorShell"]:
            changed+=1
            check(bm.albedo_texture!=null and bm.roughness_texture!=null and bm.uv1_triplanar,"hardware grain")
            check(bm.albedo_texture.get_image().has_mipmaps() and bm.roughness_texture.get_image().has_mipmaps(),"hardware mipmaps")
            # Material scalar properties are stored at engine float precision.
            # Verify the authored value for each role, not a relaxed global range.
            var expected:Dictionary={
                "DorsalSpine":Vector2(0.58,0.46),"NoseCap":Vector2(0.48,0.37),
                "LeadingEdgeArmor":Vector2(0.58,0.46),"DorsalShoulder":Vector2(0.66,0.38),
                "FinRootFairing":Vector2(0.58,0.46),"IntakeLip":Vector2(0.44,0.57),
                "AftCowl":Vector2(0.52,0.50),"ControlShell":Vector2(0.43,0.55),
                "DoorShell":Vector2(0.64,0.24)}
            var value:Vector2=expected[str(x.name)]
            check(absf(bm.roughness-value.x)<=0.000001 and absf(bm.metallic-value.y)<=0.000001,
                "exact hardware role constants "+str(x.name)+" "+str(Vector2(bm.roughness,bm.metallic)))
        else:
            check(am.albedo_texture==bm.albedo_texture and am.roughness_texture==bm.roughness_texture and am.normal_texture==bm.normal_texture and am.roughness==bm.roughness and am.metallic==bm.metallic,"hardware non-target unchanged")
    check(changed==(16 if enabled else 0),"sixteen hardware targets")
    check(new.has_meta(Finish.HARDWARE_FLAG)==enabled,"hardware opt-in isolation")

func _run() -> void:
    var shared:Texture2D
    for faction in range(-1,8):
        for lod in [6,8,13]:
            var old:Node3D=Art.build(faction,lod)
            var new:Node3D=Art.build(faction,lod,true,true,true,true,true)
            compare(old,new,lod==13)
            var relief:Node3D=Art.build(faction,lod,true,true,true,true,true,true)
            compare_relief(new,relief,lod==13)
            var end_model:Node3D=Art.build(faction,lod,true,true,true,true,true,true,true)
            compare_end(relief,end_model,lod==13)
            var hardware:Node3D=Art.build(faction,lod,true,true,true,true,true,true,true,true)
            compare_hardware(end_model,hardware,lod==13)
            for stage in range(5):
                for action in ["idle","move","attack","impact","destroy"]:
                    check(Art.pose(old,action,0.35,stage) and Art.pose(new,action,0.35,stage),"same action acceptance")
                    compare(old,new,lod==13)
                    check(Art.pose(relief,action,0.35,stage),"relief action")
                    compare_relief(new,relief,lod==13)
                    check(Art.pose(end_model,action,0.35,stage),"end finish action")
                    compare_end(relief,end_model,lod==13)
                    check(Art.pose(hardware,action,0.35,stage),"hardware action")
                    compare_hardware(end_model,hardware,lod==13)
            check(Art.repaint(old,7) and Art.repaint(new,7),"repaint")
            compare(old,new,lod==13)
            check(Art.repaint(relief,7),"relief repaint")
            compare_relief(new,relief,lod==13)
            check(Art.repaint(end_model,7),"end finish repaint")
            compare_end(relief,end_model,lod==13)
            check(Art.repaint(hardware,7),"hardware repaint")
            compare_hardware(end_model,hardware,lod==13)
            hardware.free()
            end_model.free()
            relief.free()
            if lod==13:
                var surface:=new.get_meta("a08_surface_enamel") as StandardMaterial3D
                check(surface.albedo_color==Style.faction_color(7),"faction repaint reaches atlas")
                if shared==null: shared=surface.albedo_texture
                check(surface.albedo_texture==shared,"immutable atlas shared")
            old.free()
            new.free()
    var incomplete:Node3D=Art.build(0,13,true,true,true,false,true)
    check(not incomplete.has_meta(Finish.SURFACE_FLAG),"requires existing panel finish")
    incomplete.free()
    var view:=SubViewport.new()
    view.size=Vector2i(900,650)
    view.own_world_3d=true
    view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    root.add_child(view)
    var world:=WorldEnvironment.new()
    var environment:=Environment.new()
    environment.background_mode=Environment.BG_COLOR
    environment.background_color=Color("#253743")
    environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    environment.ambient_light_color=Color("#d6e5ef")
    environment.ambient_light_energy=0.76
    world.environment=environment
    view.add_child(world)
    var light:=DirectionalLight3D.new()
    light.rotation_degrees=Vector3(-52,-35,0)
    light.light_energy=1.2
    view.add_child(light)
    var camera:=Camera3D.new()
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    view.add_child(camera)
    camera.current=true
    var folder:String=ProjectSettings.globalize_path("res://build/qa/a08-surface-review")
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"capture directory")
    for i in range(4):
        var eyes:Array[Vector3]=[Vector3(4,4,-6),Vector3(3,8,-2),Vector3(2.4,4.2,1),Vector3(-4,3,5)]
        camera.position=eyes[i]
        camera.look_at(Vector3(0.9,0.08,0.44) if i==2 else Vector3.ZERO)
        camera.size=2.25 if i==2 else 4.45
        for enabled in [false,true]:
            var model:Node3D=Art.build(0,13,true,true,true,true,enabled)
            view.add_child(model)
            await process_frame
            await process_frame
            await RenderingServer.frame_post_draw
            var img:Image=view.get_texture().get_image()
            check(img!=null and not img.is_empty(),"actual frame")
            if img!=null and not img.is_empty():
                check(img.save_png(folder+"/surface_%d_%s.png"%[i,"new" if enabled else "old"])==OK,"save frame")
            model.free()
    # Compare the already validated wing atlas against relief/axial upgrade.
    for i in range(4):
        var eyes:Array[Vector3]=[Vector3(4,4,-6),Vector3(3,8,-2),Vector3(2.4,2.7,-2.8),Vector3(-2.6,1.5,4.0)]
        var targets:Array[Vector3]=[Vector3.ZERO,Vector3.ZERO,Vector3(0,0.13,-0.7),Vector3(0,0.0,0.8)]
        camera.position=eyes[i]
        camera.look_at(targets[i])
        camera.size=4.45 if i<2 else 2.4
        for enabled in [false,true]:
            var model:Node3D=Art.build(0,13,true,true,true,true,true,enabled)
            view.add_child(model)
            await process_frame
            await process_frame
            await RenderingServer.frame_post_draw
            var img:Image=view.get_texture().get_image()
            check(img!=null and not img.is_empty(),"actual relief frame")
            if img!=null and not img.is_empty():
                check(img.save_png(folder+"/relief_%d_%s.png"%[i,"new" if enabled else "old"])==OK,"save relief frame")
            model.free()
    for i in range(4):
        var eyes:Array[Vector3]=[Vector3(0,0.7,5.0),Vector3(-2.6,1.5,4.0),Vector3(2,3,2),Vector3(3,8,-2)]
        camera.position=eyes[i]
        camera.look_at(Vector3(0,0.1,0.8) if i<2 else Vector3.ZERO)
        camera.size=2.4 if i<2 else 4.45
        for enabled in [false,true]:
            var model:Node3D=Art.build(0,13,true,true,true,true,true,true,enabled)
            view.add_child(model)
            await process_frame
            await process_frame
            await RenderingServer.frame_post_draw
            var img:Image=view.get_texture().get_image()
            check(img!=null and not img.is_empty(),"actual end finish frame")
            if img!=null and not img.is_empty():
                check(img.save_png(folder+"/end_%d_%s.png"%[i,"new" if enabled else "old"])==OK,"save end frame")
            model.free()
    var under:=DirectionalLight3D.new()
    under.rotation_degrees=Vector3(65,25,0)
    under.light_energy=0.8
    view.add_child(under)
    for i in range(4):
        var eyes:Array[Vector3]=[Vector3(4,4,-6),Vector3(2.5,1.8,-4),Vector3(-2.6,1.5,4),Vector3(0,-4,-0.7)]
        var targets:Array[Vector3]=[Vector3.ZERO,Vector3(0,0.13,-0.7),Vector3(0,0,0.8),Vector3(0,-0.27,0.12)]
        camera.position=eyes[i]
        camera.look_at(targets[i])
        camera.size=4.45 if i==0 else 2.4
        for enabled in [false,true]:
            var model:Node3D=Art.build(0,13,true,true,true,true,true,true,true,enabled)
            view.add_child(model)
            if i==3: Art.pose(model,"attack",0.5,0)
            await process_frame
            await process_frame
            await RenderingServer.frame_post_draw
            var img:Image=view.get_texture().get_image()
            check(img!=null and not img.is_empty(),"actual hardware frame")
            if img!=null and not img.is_empty():
                check(img.save_png(folder+"/hardware_%d_%s.png"%[i,"new" if enabled else "old"])==OK,"save hardware frame")
            model.free()
    view.queue_free()
    if failures==0: print("PASS A08 SURFACE REVIEW: 27 variants, 2700 action pairs, 32 real frames; geometry and defaults preserved")
    quit(0 if failures==0 else 1)
