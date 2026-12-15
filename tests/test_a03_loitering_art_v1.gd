extends SceneTree
const Art=preload("res://scripts/ui/A03LoiteringArtV1.gd")
const Arsenal=preload("res://scripts/core/ModernArsenal.gd")
const OUT:String="res://build/qa/a03-v1/"
const LIMITS:Dictionary={6:512,8:640,13:2016}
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
    var shell_atlas:Texture2D
    var wing_atlas:Texture2D
    var trim_atlas:Texture2D
    var roughness_atlas:Texture2D
    var normal_atlas:Texture2D
    var tangent_meshes:Dictionary={}
    var emblem_maps:Dictionary={}
    var emblem_hashes:Dictionary={}
    var reference:Dictionary={}
    var effect_materials:Dictionary={}
    var effect_meshes:Dictionary={}
    var hero_checked:bool=false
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
                if lod==13 and str(p.name).begins_with("Ornament"):
                    check(p.mesh.get_faces().size()==144 and m.albedo_texture!=null and m.metallic_texture==null and not m.normal_enabled,"closed decorative relief and local material")
                    var emblem:Texture2D=m.albedo_texture
                    if emblem==null:
                        check(false,"approved crest texture missing")
                    elif emblem_maps.has(faction):
                        check(emblem_maps[faction]==emblem,"shared faction plaque cache")
                    else:
                        emblem_maps[faction]=emblem
                        var crest_image:Image=emblem.get_image()
                        check(crest_image!=null and crest_image.get_size()==Vector2i(64,64) and crest_image.get_format()==Image.FORMAT_RGB8 and crest_image.has_mipmaps(),"bounded opaque faction crest")
                        if crest_image!=null:
                            check(crest_image.get_pixel(24,47).is_equal_approx(Color("#d0d7dc")),"identity printed on local plaque")
                            var hash:HashingContext=HashingContext.new()
                            hash.start(HashingContext.HASH_SHA256)
                            hash.update(crest_image.get_data())
                            emblem_hashes[hash.finish().hex_encode()]=true
                elif lod==13:
                    check(m.albedo_texture!=null,"hero atlas")
                    if p.name in ["WingL","WingR"]:
                        if wing_atlas==null:
                            wing_atlas=m.albedo_texture
                        check(wing_atlas==m.albedo_texture,"shared faction atlas")
                    elif p.name in ["DorsalTrim","TipL","TipR"]:
                        if trim_atlas==null:
                            trim_atlas=m.albedo_texture
                        check(trim_atlas==m.albedo_texture,"shared satin trim atlas")
                    else:
                        if shell_atlas==null:
                            shell_atlas=m.albedo_texture
                        check(shell_atlas==m.albedo_texture,"shared shell atlas")
                    if roughness_atlas==null:
                        roughness_atlas=m.roughness_texture
                    check(roughness_atlas!=null and roughness_atlas==m.roughness_texture,"shared roughness atlas")
                    check(m.albedo_texture.get_width()==256 and m.albedo_texture.get_height()==256,"bounded hero atlas")
                    check(m.metallic_texture==roughness_atlas and m.roughness_texture_channel==BaseMaterial3D.TEXTURE_CHANNEL_RED and m.metallic_texture_channel==BaseMaterial3D.TEXTURE_CHANNEL_GREEN,"packed shared PBR channels")
                    if normal_atlas==null:
                        normal_atlas=m.normal_texture
                    check(normal_atlas!=null and m.normal_texture==normal_atlas and m.normal_enabled and is_equal_approx(m.normal_scale,0.55),"shared inspection normal detail")
                    if not tangent_meshes.has(p.mesh):
                        tangent_meshes[p.mesh]=true
                        var attrs:Array=p.mesh.surface_get_arrays(0)
                        var normals:PackedVector3Array=attrs[Mesh.ARRAY_NORMAL]
                        var tangents:PackedFloat32Array=attrs[Mesh.ARRAY_TANGENT]
                        check(tangents.size()==normals.size()*4,"complete native tangent channel")
                        if tangents.size()==normals.size()*4:
                            for t in range(normals.size()):
                                var direction:=Vector3(tangents[t*4],tangents[t*4+1],tangents[t*4+2])
                                check(direction.is_finite() and absf(direction.length()-1.0)<0.002 and absf(direction.dot(normals[t]))<0.002 and absf(absf(tangents[t*4+3])-1.0)<0.001,"native tangent basis")
                elif lod!=13:
                    check(m.albedo_texture==null and m.roughness_texture==null and m.metallic_texture==null and not m.normal_enabled and m.normal_texture==null,"no tactical atlas")
            var fx_root:=model.get_node("Effects") as Node3D
            check(fx_root.get_child_count()==4,"unchanged effect node budget")
            for fx_node in fx_root.get_children():
                var fx:=fx_node as MeshInstance3D
                var mat:=fx.material_override as StandardMaterial3D
                var flash:bool=fx.name=="Flash"
                var material_key:String=("hero" if lod==13 else "tactical")+(":flash" if flash else ":smoke")
                var mesh_key:String="%d:%s"%[lod,"flash" if flash else "smoke"]
                check(fx.mesh!=null and mat!=null and not fx.visible,"initially hidden effect")
                check(fx.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"no effect shadow draws")
                check(mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and is_equal_approx(mat.albedo_color.a,1.0),"opaque effect finish")
                if effect_materials.has(material_key):
                    check(effect_materials[material_key]==mat,"immutable shared effect material")
                else:
                    effect_materials[material_key]=mat
                if effect_meshes.has(mesh_key):
                    check(effect_meshes[mesh_key]==fx.mesh,"shared effect mesh")
                else:
                    effect_meshes[mesh_key]=fx.mesh
                if lod==13 and not flash:
                    check(fx.mesh is ArrayMesh and mat.vertex_color_use_as_albedo,"sculpted hero smoke")
                    if not hero_checked:
                        var arrays:Array=fx.mesh.surface_get_arrays(0)
                        var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
                        var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
                        var colors:PackedColorArray=arrays[Mesh.ARRAY_COLOR]
                        check(vertices.size()>0 and normals.size()==vertices.size() and colors.size()==vertices.size(),"hero smoke vertex channels")
                        check(fx.mesh.get_faces().size()/3<=192,"bounded hero smoke geometry")
                        var min_radius:float=INF
                        var max_radius:float=0.0
                        for i in range(vertices.size()):
                            var p:Vector3=vertices[i]
                            var n:Vector3=normals[i]
                            var radius:float=p.length()
                            min_radius=minf(min_radius,radius)
                            max_radius=maxf(max_radius,radius)
                            check(p.is_finite() and radius>=0.43 and radius<=0.57,"bounded smoke surface")
                            check(n.is_finite() and absf(n.length()-1.0)<0.001 and n.dot(p.normalized())>0.95,"finite outward smoke normals")
                            check(colors[i].a==1.0 and colors[i].r>=0.55 and colors[i].r<=1.0,"opaque bounded vertex tone")
                        check(max_radius-min_radius>0.07,"non-spherical silhouette")
                        hero_checked=true
                else:
                    check(fx.mesh is SphereMesh and not mat.vertex_color_use_as_albedo,"unchanged tactical primitives and flash")
                check(mat.emission_enabled==flash,"emission only on flash")
            check(triangles==LIMITS[lod] and body.get_child_count()==(10 if lod==13 else 6),"exact body budget "+str(lod))
            inventory[str(lod)]={"triangles":triangles,"parts":body.get_child_count()}
            var left:=model.get_node("Airframe/WingL") as MeshInstance3D
            var right:=model.get_node("Airframe/WingR") as MeshInstance3D
            var paint:=left.material_override as StandardMaterial3D
            check(paint==right.material_override,"one local faction material")
            var old_color:Color=paint.albedo_color
            check(Art.repaint(model,(faction+2)%8),"repaint")
            check(Art.repaint(model,faction) and paint.albedo_color==old_color,"exact repaint restore")
            if lod==13:
                var plaque:=body.get_node("OrnamentL") as MeshInstance3D
                check((plaque.material_override as StandardMaterial3D).albedo_texture==emblem_maps.get(faction),"exact crest repaint restore")
            var damage_colors:Dictionary={}
            var damage_roughness:float=0.0
            for stage in range(5):
                check(Art.pose(model,"idle",0.5,stage),"damage stage")
                check(body.visible==(stage<4),"retired stage visibility")
                damage_colors[paint.albedo_color]=true
                check(paint.roughness>damage_roughness,"progressive wear")
                damage_roughness=paint.roughness
                var visible_fx:int=0
                for fx in model.get_node("Effects").get_children():
                    if (fx as MeshInstance3D).visible:
                        visible_fx+=1
                check(visible_fx==([0,0,2,3,0][stage]),"damage smoke and retirement")
            check(damage_colors.size()==5,"five distinct damage colors")
            check(Art.pose(model,"idle",0.5,2),"damaged repaint fixture")
            var damaged_color:Color=paint.albedo_color
            var next_faction:int=(faction+2)%8
            check(Art.repaint(model,next_faction),"damaged repaint")
            check(model.get_meta("a03_stage")==2 and paint.albedo_color!=damaged_color and is_equal_approx(paint.roughness,lerpf(0.69,0.98,0.30)),"repaint preserves damage")
            check(Art.repaint(model,faction) and paint.albedo_color==damaged_color,"exact damaged repaint restoration")
            check(Art.pose(model,"move",0.5,0) and body.position.y>0.1,"motion")
            check(Art.pose(model,"destroy",0.5,4) and not body.visible and (model.get_node("Effects/Flash") as MeshInstance3D).visible,"destruction presentation")
            check(Art.pose(model,"idle",0.0,0) and body.visible and body.transform==Transform3D.IDENTITY,"restoration")
            check(paint.albedo_color==old_color and is_equal_approx(paint.roughness,0.69),"exact original paint and wear restored")
            check(Art.pose(model,"destroy",1.0,4) and not body.visible,"consumed at animation completion")
            for fx in model.get_node("Effects").get_children():
                check(not (fx as MeshInstance3D).visible,"no lingering consumed actor effect")
            check(Art.pose(model,"idle",0.0,0),"restore after consumption")
            for fx in model.get_node("Effects").get_children():
                check(not (fx as MeshInstance3D).visible,"restored effects hidden")
            check(not Art.pose(model,"unsupported",0.5,0) and not Art.pose(model,"move",-0.1,0) and not Art.pose(model,"idle",0,5),"invalid pose rejection")
            check(body.transform==Transform3D.IDENTITY and body.visible,"invalid pose cannot mutate")
            model.free()
    check(meshes.size()==22,"22 cached structure meshes")
    check(effect_materials.size()==4 and hero_checked,"four immutable materials for all 27 variants")
    check(effect_meshes.size()==6,"six LOD/effect keys")
    check(effect_meshes["6:flash"]==effect_meshes["6:smoke"] and effect_meshes["8:flash"]==effect_meshes["8:smoke"] and effect_meshes["13:flash"]!=effect_meshes["13:smoke"],"four distinct actual effect meshes")
    check(tangent_meshes.size()==8,"eight hero surfaces with tangent channels")
    check(emblem_maps.size()==9 and emblem_hashes.size()==9,"all eight approved crest textures plus neutral are distinct")
    var finish_maps:Array[Texture2D]=[shell_atlas,wing_atlas,trim_atlas,roughness_atlas,normal_atlas]
    var unique_maps:Dictionary={}
    for map in finish_maps:
        check(map!=null,"inspection texture exists")
        if map==null:
            continue
        unique_maps[map]=true
    check(unique_maps.size()==5,"five distinct shared inspection maps")
    for map in finish_maps:
        if map==null:
            continue
        var image:Image=map.get_image()
        check(image.get_size()==Vector2i(256,256) and image.get_format()==Image.FORMAT_RGB8 and image.has_mipmaps(),"opaque mipmapped finish")
    if normal_atlas!=null:
        var normal_image:Image=normal_atlas.get_image()
        if normal_image!=null:
            # Compare the entire production atlas (including the edge halo)
            # against the original independent four-height implementation.
            var normal_reference:=Image.create(256,256,false,Image.FORMAT_RGB8)
            for y in range(256):
                for x in range(256):
                    var p:=Vector2((float(x)+0.5)*0.5,(float(y)+0.5)*0.5)
                    var dx:float=Art._finish_height(p+Vector2(0.5,0))-Art._finish_height(p-Vector2(0.5,0))
                    var dy:float=Art._finish_height(p+Vector2(0,0.5))-Art._finish_height(p-Vector2(0,0.5))
                    var n:=Vector3(-dx,-dy,1.0).normalized()
                    normal_reference.set_pixel(x,y,Color(n.x*0.5+0.5,n.y*0.5+0.5,n.z*0.5+0.5,1.0))
            normal_reference.generate_mipmaps(true)
            check(normal_reference.get_data()==normal_image.get_data(),"optimized normal atlas and mipmaps match reference bytes")
            var tilted:int=0
            for y in range(0,256,4):
                for x in range(0,256,4):
                    var pixel:Color=normal_image.get_pixel(x,y)
                    var n:=Vector3(pixel.r*2.0-1.0,pixel.g*2.0-1.0,pixel.b*2.0-1.0)
                    check(n.is_finite() and absf(n.length()-1.0)<0.02 and n.z>0.85,"native normal map unit vector")
                    if n.z<0.995:
                        tilted+=1
            check(tilted>20,"non-flat normal map")
        else:
            check(false,"normal map image readback")
    var a:Node3D=Art.build(0,13)
    var b:Node3D=Art.build(0,13)
    var am:= (a.get_node("Airframe/WingL") as MeshInstance3D).material_override as StandardMaterial3D
    var bm:= (b.get_node("Airframe/WingL") as MeshInstance3D).material_override as StandardMaterial3D
    check(am!=bm,"per-actor paint isolation")
    var ornament_a:StandardMaterial3D=(a.get_node("Airframe/OrnamentL") as MeshInstance3D).material_override as StandardMaterial3D
    var ornament_b:StandardMaterial3D=(b.get_node("Airframe/OrnamentL") as MeshInstance3D).material_override as StandardMaterial3D
    check(ornament_a!=ornament_b and ornament_a==(a.get_node("Airframe/OrnamentR") as MeshInstance3D).material_override and ornament_a.albedo_texture==ornament_b.albedo_texture,"ornament material isolation and shared faction texture")
    var ornament_original:Color=ornament_a.albedo_color
    check(Art.pose(a,"idle",0.0,3) and ornament_a.albedo_color!=ornament_original and ornament_b.albedo_color==ornament_original,"localized decorative finish follows damage without leaking")
    check(Art.pose(a,"idle",0.0,0) and ornament_a.albedo_color==ornament_original,"ornament restored exactly")
    check((a.get_node("Effects/Puff_0") as MeshInstance3D).mesh==(b.get_node("Effects/Puff_0") as MeshInstance3D).mesh,"shared effect mesh")
    Art.repaint(a,1)
    check(b.get_meta("a03_faction")==0 and am.albedo_color!=bm.albedo_color and ornament_a.albedo_texture!=ornament_b.albedo_texture,"no other-actor repaint or crest leak")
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
    # Keep the same LOD13 actor throughout the repaint and damage cycle.
    # Recreating its meshes changes draw order at subpixel depth ties.
    # Fixed camera for the surface finish close-ups.
    for item in [["move",0],["impact",1],["idle",0],["idle",1],["idle",2],["idle",3],["destroy",4]]:
        Art.pose(actor,item[0],0.5,item[1])
        await capture("%s_d%d"%[item[0],item[1]],dirs["three_quarter"])
    Art.pose(actor,"destroy",0.12,4)
    await capture("destroy_early",dirs["three_quarter"])
    Art.pose(actor,"destroy",0.75,4)
    await capture("destroy_late",dirs["three_quarter"])
    var original:String=frames.get("faction_0",{}).get("png_sha256","")
    check(not original.is_empty() and original==frames.get("faction_restored",{}).get("png_sha256","") and original==frames.get("idle_d0",{}).get("png_sha256",""),"same-actor paint and damage restoration")
    for lod in [6,8,13]:
        actor.free()
        actor=Art.build(0,lod)
        world.add_child(actor)
        await capture("lod_%d"%lod,dirs["three_quarter"])
    check(frames.size()==28,"complete native capture set")
    var receipt:=FileAccess.open(OUT+"receipt.json",FileAccess.WRITE)
    check(receipt!=null,"write receipt")
    if receipt!=null:
        receipt.store_string(JSON.stringify({"source_commit":source,"revision":Art.REVISION,"variants":27,"inventory":inventory,"frames":frames,"failures":failures,"artistic_approval":false}, "  "))
        receipt.close()
    view.queue_free()
    await process_frame
    if failures==0:
        print("PASS A03 NATIVE ART: 27 variants, 22 structure meshes, 28 real GL frames")
    quit(0 if failures==0 else 1)
