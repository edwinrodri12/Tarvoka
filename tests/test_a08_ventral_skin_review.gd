extends "res://tests/test_a08_aft_ventral_rails_review.gd"
const VentralSkin=preload("res://scripts/ui/A08VentralSkinDetailReview.gd")
const SKIN_OUT:String="res://build/qa/a08-ventral-skin"
var skin_pairs:int=0
var skin_cycles:int=0
var texels:Array[int]=[]

func ninth(faction:int,lod:int)->Node3D:
    var actor:=eighth(faction,lod)
    check(Aft.apply(actor)==(lod==13),"certified aft predecessor")
    return actor

func skin_state(actor:Node3D,skip_material:bool=false)->Dictionary:
    var out:Dictionary={}
    for node in actor.find_children("*","MeshInstance3D",true,false):
        var p:=node as MeshInstance3D
        var mat:Material=p.material_override if not (skip_material and str(actor.get_path_to(p))=="Airframe/Fuselage") else null
        out[str(actor.get_path_to(p))]=[p.get_instance_id(),p.mesh,mat,p.transform,p.visible,p.is_visible_in_tree()]
    return out

func compare_skin(a:Node3D,b:Node3D,active:bool)->void:
    var left:=a.find_children("*","MeshInstance3D",true,false)
    var right:=b.find_children("*","MeshInstance3D",true,false)
    check(left.size()==right.size(),"zero mesh delta")
    for node in left:
        var p:=node as MeshInstance3D
        var path:NodePath=a.get_path_to(p)
        var q:=b.get_node_or_null(path) as MeshInstance3D
        check(q!=null,"same mesh path")
        if q==null:continue
        check(p.mesh.get_faces()==q.mesh.get_faces() and p.transform==q.transform and p.visible==q.visible and p.is_visible_in_tree()==q.is_visible_in_tree(),"same geometry and pose")
        var pm:=p.material_override as StandardMaterial3D
        var qm:=q.material_override as StandardMaterial3D
        check(pm!=null and qm!=null,"material family")
        if pm==null or qm==null:continue
        check(pm.albedo_color==qm.albedo_color and pm.normal_texture==qm.normal_texture and pm.normal_scale==qm.normal_scale and pm.roughness==qm.roughness and pm.metallic==qm.metallic and pm.transparency==qm.transparency,"same physical properties and faction")
        var changed:bool=active and str(path)=="Airframe/Fuselage"
        check(qm.albedo_texture==(VentralSkin.texture(false) if changed else pm.albedo_texture) and qm.roughness_texture==(VentralSkin.texture(true) if changed else pm.roughness_texture),"only intended hull texture")
    check(b.has_meta(VentralSkin.FLAG)==active,"hero-only activation")

func verify_textures()->void:
    for rough in [false,true]:
        var original:=VentralSkin.Neutral._texture(true,rough)
        var before:Image=original.get_image()
        var bytes:PackedByteArray=before.get_data()
        var result:=VentralSkin.texture(rough)
        check(result!=null and result==VentralSkin.texture(rough),"immutable shared cached texture")
        if result==null:continue
        var after:Image=result.get_image()
        check(after.get_size()==Vector2i(256,256) and after.has_mipmaps(),"same bounded atlas with mipmaps")
        check(original.get_image().get_data()==bytes,"source bytes preserved")
        var count:int=0
        for y in range(256):
            for x in range(256):
                var p:=Vector2i(x,y)
                var allowed:bool=false
                for area in VentralSkin.regions():
                    if area.has_point(p):allowed=true
                var c:Color=after.get_pixelv(p)
                if c!=before.get_pixelv(p):
                    count+=1
                    check(allowed,"exact base-level texture locality")
                check(c.a==1.0,"opaque atlas")
        check(count>1000 and count<3000,"bounded nontrivial engraved panel pixels")
        texels.append(count)

func _run()->void:
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SKIN_OUT))==OK,"output")
    verify_textures()
    var denied:=eighth(0,13)
    check(not VentralSkin.apply(denied),"aft predecessor mandatory")
    denied.free()
    for faction in range(-1,8):
        for lod in [6,8,13]:
            var a:=ninth(faction,lod)
            var b:=ninth(faction,lod)
            root.add_child(a)
            root.add_child(b)
            var enabled:bool=lod==13
            var original:=skin_state(b)
            var geometry:=skin_state(b,true)
            check(VentralSkin.apply(b)==enabled and not VentralSkin.apply(b),"explicit hero activation")
            check(skin_state(b,true)==geometry,"same actor geometry/resources")
            compare_skin(a,b,enabled)
            if not enabled:check(skin_state(b)==original,"tactical exact identity")
            for damage in range(5):
                for action in ["idle","move","attack","impact","destroy"]:
                    check(Art.pose(a,action,0.35,damage) and Art.pose(b,action,0.35,damage),"action")
                    compare_skin(a,b,enabled)
                    skin_pairs+=1
            if enabled:
                for phase in range(9):
                    for action in ["attack","destroy"]:
                        check(Art.pose(a,action,float(phase)/8.0,0) and Art.pose(b,action,float(phase)/8.0,0),"sweep")
                        compare_skin(a,b,true)
                        skin_pairs+=1
                check(Art.pose(a,"attack",0.5,0) and Art.pose(b,"attack",0.5,0),"active bay")
                geometry=skin_state(b,true)
                var old_material:Material=(b.get_node("Airframe/Fuselage") as MeshInstance3D).material_override
                check(not Aft.remove(b) and not Forward.remove(b) and not Ventral.remove(b),"dependent removal blocked")
                check(VentralSkin.remove(b) and skin_state(b,true)==geometry,"active removal")
                compare_skin(a,b,false)
                check(VentralSkin.apply(b) and skin_state(b,true)==geometry,"active rebuild")
                check((b.get_node("Airframe/Fuselage") as MeshInstance3D).material_override!=old_material,"new instance material")
                skin_cycles+=1
            check(Art.repaint(a,7) and Art.repaint(b,7),"repaint")
            compare_skin(a,b,enabled)
            check(VentralSkin.remove(b)==enabled and not VentralSkin.remove(b),"exact reversible mode")
            compare_skin(a,b,false)
            a.free()
            b.free()
    check(skin_pairs==837 and skin_cycles==9,"full variant matrix")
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
    light.rotation_degrees=Vector3(40,-35,0)
    light.light_energy=1.2
    view.add_child(light)
    var fill:=DirectionalLight3D.new()
    fill.rotation_degrees=Vector3(-22,145,0)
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
    var eyes:Array[Vector3]=[Vector3(0,-6,0),Vector3(3,-3,-5),Vector3(0,6,0),Vector3(1,-6,2),Vector3(0,-6,0.93)]
    for i in range(eyes.size()):
        camera.position=eyes[i]
        camera.size=1.25 if i==4 else 4.35
        camera.look_at(Vector3(0,0,0.93) if i==4 else Vector3.ZERO,Vector3.FORWARD if i in [0,2,4] else Vector3.UP)
        var model:=ninth(0,13)
        view.add_child(model)
        if i==3:check(Art.pose(model,"attack",0.5,0),"open bay")
        var before:=skin_state(model)
        await skin_frame(view,"before_%d"%i)
        await skin_frame(view,"repeat_%d"%i)
        check(VentralSkin.apply(model),"same actor application")
        await skin_frame(view,"after_%d"%i)
        var materials:Dictionary={}
        for node in model.find_children("*","MeshInstance3D",true,false):
            var part:=node as MeshInstance3D
            materials[part]=part.material_override
            part.material_override=white if str(model.get_path_to(part))=="Airframe/Fuselage" else black
        var bg:Color=env.background_color
        env.background_color=Color.BLACK
        await skin_frame(view,"mask_%d"%i)
        env.background_color=bg
        for part in materials:part.material_override=materials[part]
        check(VentralSkin.remove(model) and skin_state(model)==before,"same actor exact original material")
        await skin_frame(view,"restored_%d"%i)
        model.free()
    view.queue_free()
    var file:=FileAccess.open(SKIN_OUT+"/receipt.json",FileAccess.WRITE)
    check(file!=null,"receipt")
    if file!=null:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"pairs":skin_pairs,"cycles":skin_cycles,"texels":texels,"new_meshes":0,"new_triangles":0,"new_materials":1,"new_textures":2,"failures":failures},"  "))
        file.close()
    if failures==0:print("PASS A08 VENTRAL SKIN: 27 variants, 837 poses, 9 rebuilds, zero geometry delta, 25 frames")
    quit(0 if failures==0 else 1)

func skin_frame(view:SubViewport,name:String)->void:
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var image:Image=view.get_texture().get_image()
    check(image!=null and not image.is_empty(),"native framebuffer")
    if image!=null and not image.is_empty():check(image.save_png(SKIN_OUT+"/"+name+".png")==OK,"save frame")
