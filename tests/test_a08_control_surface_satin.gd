extends "res://tests/test_a08_dorsal_control_fairings_review.gd"
const Satin=preload("res://scripts/ui/A08ControlSurfaceSatinReview.gd")
const SATIN_OUT:String="res://build/qa/a08-control-surface-satin"

func eleventh(faction:int,lod:int)->Node3D:
    var actor:=tenth(faction,lod)
    check(Dorsal.apply(actor)==(lod==13),"dorsal predecessor")
    return actor

func inventory(actor:Node3D)->Dictionary:
    var result:Dictionary={}
    for node in actor.find_children("*","MeshInstance3D",true,false):
        var part:=node as MeshInstance3D
        result[str(actor.get_path_to(part))]=[part.get_instance_id(),part.mesh,part.material_override,part.transform,part.visible,part.is_visible_in_tree()]
    return result

func compare_satin(a:Node3D,b:Node3D,enabled:bool,full:bool)->void:
    var left:Array[Node]=a.find_children("*","MeshInstance3D",true,false)
    var right:Array[Node]=b.find_children("*","MeshInstance3D",true,false)
    check(left.size()==right.size(),"zero mesh delta")
    for node in left:
        var x:=node as MeshInstance3D
        var y:=b.get_node_or_null(a.get_path_to(x)) as MeshInstance3D
        check(y!=null,"same mesh inventory")
        if y==null:continue
        check(x.transform==y.transform and x.visible==y.visible and x.is_visible_in_tree()==y.is_visible_in_tree(),"identical pose/damage")
        if not full:continue
        check(x.mesh.get_faces()==y.mesh.get_faces() and x.get_aabb()==y.get_aabb(),"exact geometry")
        var am:=x.material_override as StandardMaterial3D
        var bm:=y.material_override as StandardMaterial3D
        var changed:bool=enabled and x.name=="ControlShell"
        if changed:
            var old:Array=x.mesh.surface_get_arrays(0)
            var revised:Array=y.mesh.surface_get_arrays(0)
            for slot in range(Mesh.ARRAY_MAX):
                if slot!=Mesh.ARRAY_TEX_UV:check(old[slot]==revised[slot],"exact non-UV arrays")
            var uv:PackedVector2Array=revised[Mesh.ARRAY_TEX_UV]
            var vertices:PackedVector3Array=revised[Mesh.ARRAY_VERTEX]
            check(uv.size()==vertices.size() and not uv.is_empty(),"actual UV mapping")
            for p in uv:check(p.x>=0.0 and p.x<=1.0 and p.y>=0.0 and p.y<=1.0,"UV bounds")
            check(bm!=am and not bm.uv1_triplanar and bm.albedo_texture==Satin.texture(false) and bm.roughness_texture==Satin.texture(true) and bm.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"neutral opaque satin")
            check(bm.albedo_color==am.albedo_color*Color(0.76,0.79,0.81,1.0),"bounded neutral color")
        else:
            check(am.albedo_color==bm.albedo_color and am.albedo_texture==bm.albedo_texture and am.roughness_texture==bm.roughness_texture and am.normal_texture==bm.normal_texture,"unchanged other materials")
    check(b.has_meta(Satin.FLAG)==enabled,"explicit optional mode")
    if enabled:
        var shells:=Satin.parts(b)
        check(shells.size()==2 and shells[0].material_override==shells[1].material_override,"one private material")

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SATIN_OUT))==OK,"output")
    var denied:=tenth(0,13)
    check(not Satin.apply(denied),"dorsal required")
    denied.free()
    for faction in range(-1,8):
        for lod in [6,8,13]:
            var a:=eleventh(faction,lod)
            var b:=eleventh(faction,lod)
            root.add_child(a)
            root.add_child(b)
            var enabled:bool=lod==13
            var before:=inventory(b)
            var applied:bool=Satin.apply(b)
            check(applied==enabled,"hero only")
            if applied!=enabled:
                a.free()
                b.free()
                continue
            check(not Satin.apply(b),"duplicate rejected")
            if not enabled:check(inventory(b)==before,"exact tactical rejection")
            compare_satin(a,b,enabled,true)
            for damage in range(5):
                for action in ["idle","move","attack","impact","destroy"]:
                    check(Art.pose(a,action,0.35,damage) and Art.pose(b,action,0.35,damage),"action")
                    compare_satin(a,b,enabled,false)
                    poses+=1
            if enabled:
                for phase in range(9):
                    for action in ["move","attack","destroy"]:
                        check(Art.pose(a,action,float(phase)/8.0,0) and Art.pose(b,action,float(phase)/8.0,0),"sweep")
                        compare_satin(a,b,true,false)
                        poses+=1
                var state:=inventory(b)
                check(not Dorsal.remove(b) and inventory(b)==state,"predecessor removal rejected")
                var shells:=Satin.parts(b)
                var live:Material=shells[0].material_override
                shells[0].material_override=null
                state=inventory(b)
                check(not Satin.remove(b) and inventory(b)==state,"atomic corrupt removal rejection")
                shells[0].material_override=live
                var before_mesh:Array[Mesh]=[shells[0].mesh,shells[1].mesh]
                check(Satin.remove(b),"remove same actor")
                compare_satin(a,b,false,true)
                state=inventory(b)
                var original:Material=shells[1].material_override
                shells[1].material_override=null
                var bad:=inventory(b)
                check(not Satin.apply(b) and inventory(b)==bad,"atomic corrupt apply rejection")
                shells[1].material_override=original
                check(inventory(b)==state and Satin.apply(b),"restore and reapply")
                check(shells[0].mesh==before_mesh[0] and shells[1].mesh==before_mesh[1],"cached UV mesh")
                cycles+=1
            check(Art.repaint(a,7) and Art.repaint(b,7),"faction repaint")
            compare_satin(a,b,enabled,true)
            check(Satin.remove(b)==enabled and not Satin.remove(b),"exact reversible flag")
            compare_satin(a,b,false,true)
            a.free()
            b.free()
    check(poses==918 and cycles==9 and Satin._meshes.size()<=Satin.MAX_CACHE,"full matrix")
    for rough in [false,true]:
        var image:Image=Satin.texture(rough).get_image()
        check(image.get_size()==Vector2i(128,128) and image.has_mipmaps() and image.get_mipmap_count()==7,"bounded mipmapped atlas")
        check(image.get_pixel(3,5).a==1.0 and image.get_pixel(64,64).a==1.0,"opaque atlas")
        check(image.save_png(SATIN_OUT+("/roughness.png" if rough else "/albedo.png"))==OK,"atlas evidence")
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
    light.rotation_degrees=Vector3(-40,-35,0)
    light.light_energy=1.2
    view.add_child(light)
    var fill:=DirectionalLight3D.new()
    fill.rotation_degrees=Vector3(22,145,0)
    fill.light_energy=0.38
    view.add_child(fill)
    var camera:=Camera3D.new()
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    view.add_child(camera)
    camera.current=true
    camera.near=0.05
    camera.far=24.0
    var white:=StandardMaterial3D.new()
    white.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
    white.albedo_color=Color.WHITE
    var black:=white.duplicate() as StandardMaterial3D
    black.albedo_color=Color.BLACK
    var eyes:Array[Vector3]=[Vector3(0,6,0),Vector3(3,4,-5),Vector3(0,-6,0),Vector3(1,6,2),Vector3(1.03,6,1.02)]
    for i in range(eyes.size()):
        camera.position=eyes[i]
        camera.size=1.25 if i==4 else 4.35
        camera.look_at(Vector3(1.03,0,1.02) if i==4 else Vector3.ZERO,Vector3.FORWARD if i in [0,2,4] else Vector3.UP)
        var model:=eleventh(0,13)
        view.add_child(model)
        if i==3:check(Art.pose(model,"move",0.25,0),"actual deflection")
        var original:=inventory(model)
        await satin_frame(view,"before_%d"%i)
        await satin_frame(view,"repeat_%d"%i)
        check(Satin.apply(model),"same actor")
        await satin_frame(view,"after_%d"%i)
        var materials:Dictionary={}
        for node in model.find_children("*","MeshInstance3D",true,false):
            var part:=node as MeshInstance3D
            materials[part]=part.material_override
            part.material_override=white if part.name=="ControlShell" else black
        var bg:Color=env.background_color
        env.background_color=Color.BLACK
        await satin_frame(view,"mask_%d"%i)
        env.background_color=bg
        for part in materials:part.material_override=materials[part]
        check(Satin.remove(model) and inventory(model)==original,"exact same actor restore")
        await satin_frame(view,"restored_%d"%i)
        model.free()
    view.queue_free()
    var file:=FileAccess.open(SATIN_OUT+"/receipt.json",FileAccess.WRITE)
    check(file!=null,"receipt")
    if file!=null:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"poses":poses,"cycles":cycles,"new_meshes":0,"new_triangles":0,"new_materials":1,"new_textures":2,"cache_entries":Satin._meshes.size(),"failures":failures},"  "))
        file.close()
    if failures==0:print("PASS A08 CONTROL SATIN: 27 variants, 918 poses, 9 cycles, 0 geometry delta")
    quit(0 if failures==0 else 1)

func satin_frame(view:SubViewport,name:String)->void:
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var image:Image=view.get_texture().get_image()
    check(image!=null and not image.is_empty(),"native framebuffer")
    if image!=null and not image.is_empty():check(image.save_png(SATIN_OUT+"/"+name+".png")==OK,"save frame")
