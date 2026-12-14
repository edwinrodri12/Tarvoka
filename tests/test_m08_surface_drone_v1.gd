extends SceneTree
const Art=preload("res://scripts/ui/M08SurfaceDroneV1.gd")
const Style=preload("res://scripts/ui/VisualStyle.gd")
const Arsenal=preload("res://scripts/core/ModernArsenal.gd")
var failures:int=0

func check(ok:bool,message:String)->void:
    if not ok:
        failures+=1
        printerr("FAIL M08: "+message)

func closed(mesh:Mesh,expected:int)->void:
    var faces:PackedVector3Array=mesh.get_faces()
    check(faces.size()==expected*3,"closed loft triangle count")
    var edges:Dictionary={}
    var volume:float=0
    for i in range(0,faces.size(),3):
        var a:Vector3=faces[i]
        var b:Vector3=faces[i+1]
        var c:Vector3=faces[i+2]
        check((b-a).cross(c-a).length_squared()>1e-12,"nondegenerate loft face")
        volume+=a.dot(b.cross(c))/6.0
        for j in range(3):
            var p:String=str(faces[i+j])
            var q:String=str(faces[i+(j+1)%3])
            var key:String=p+"|"+q if p<q else q+"|"+p
            var entry:Vector2i=edges.get(key,Vector2i.ZERO)
            edges[key]=entry+Vector2i(1,1 if p<q else -1)
    for key in edges:
        check(edges[key]==Vector2i(2,0),"closed oriented edge")
    check(volume<0,"clockwise outward winding")

# Verify fixture contact independently on a dense sampling of its footprint.
func mounted(ship:Node3D,part:MeshInstance3D)->void:
    var bounds:AABB=part.mesh.get_aabb()
    var base:float=part.position.y+bounds.position.y
    var top:float=base+bounds.size.y
    var is_box:bool=part.mesh is BoxMesh
    var radius:float=bounds.size.x*.5
    var min_surface:float=INF
    var max_surface:float=-INF
    for i in range(9):
        for j in range(9):
            var x:float=bounds.position.x+bounds.size.x*float(i)/8
            var z:float=bounds.position.z+bounds.size.z*float(j)/8
            if not is_box and Vector2(x,z).length()>radius+.00001:
                continue
            var h:float=Art.surface_height(ship,part.position.x+x,part.position.z+z)
            check(is_finite(h),"finite fixture support "+str(part.name))
            min_surface=minf(min_surface,h)
            max_surface=maxf(max_surface,h)
    check(base<=min_surface+.004 and top>max_surface,"fixture not floating or buried "+str(part.name))

func inventory(n:Node)->Vector2i:
    var result:=Vector2i.ZERO
    if n is MeshInstance3D:
        var part:=n as MeshInstance3D
        check(part.mesh!=null and part.material_override is StandardMaterial3D,"valid opaque mesh material")
        if part.mesh!=null:
            result=Vector2i(1,int(part.mesh.get_faces().size()/3.0))
        if part.material_override is StandardMaterial3D:
            var m:=part.material_override as StandardMaterial3D
            var water_fx:bool=part.get_parent().name=="Estela" and str(part.name) in ["Espuma_-1","Espuma_1"] and part.get_meta("m08_water_fx_cutout",false)==true
            check(is_equal_approx(m.albedo_color.a,1.0) and (m.transparency==BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR if water_fx else m.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED),"opaque physical parts; intentional water cutout only")
    for child in n.get_children():
        result+=inventory(child)
    return result

func snapshot(n:Node3D)->Dictionary:
    var data:Dictionary={str(n.name):[n.transform,n.visible]}
    for child in n.get_children():
        if child is Node3D:
            data[str(child.name)+"_children"]=snapshot(child)
    return data

func _initialize()->void:
    call_deferred("run")

func run()->void:
    var profile:Dictionary=Arsenal.profile("usv")
    check(profile.get("code")=="M08" and profile.get("domain")=="naval","existing catalog role")
    var counts:Dictionary={}
    var shared:Mesh
    for faction in range(-1,8):
        for lod in [6,8,13]:
            var model:Node3D=Art.build(faction,lod)
            root.add_child(model)
            check(model.get_meta("m08_art_revision","")==("1.7" if lod==13 else "1.3"),"exact M08 inspection/tactical revision")
            var hull:=model.get_node("Buque/Casco") as MeshInstance3D
            if shared==null:
                shared=hull.mesh
                closed(shared,76)
                closed((model.get_node("Buque/CubiertaCarenada") as MeshInstance3D).mesh,60)
                closed((model.get_node("Buque/ModuloSensores") as MeshInstance3D).mesh,60)
            check(hull.mesh==shared,"immutable hull reused")
            if faction==-1:
                var ship:=model.get_node("Buque") as Node3D
                var mounted_count:int=0
                for child in ship.get_children():
                    if child is MeshInstance3D and child.has_meta("m08_surface_mounted"):
                        mounted(ship,child)
                        mounted_count+=1
                mounted(ship,ship.get_node("Dano/Marca") as MeshInstance3D)
                check(mounted_count==(6 if lod==6 else (14 if lod==8 else 42)),"mounted fixture inventory")
                var duct:=ship.get_node("Propulsor_1/Carenado") as MeshInstance3D
                closed(duct.mesh,480 if lod==13 else 144)
                var rotor:=ship.get_node("Propulsor_1/Rotor") as Node3D
                var tip:float=0.0
                for child in rotor.get_children():
                    if child is MeshInstance3D:
                        for point in child.mesh.get_faces():
                            var v:Vector3=child.transform*point
                            tip=maxf(tip,Vector2(v.x,v.y).length())
                check(tip<.125*cos(PI/float(24 if lod==13 else 12)),"visible rotor clears faceted opening")
                if lod==13:
                    check(is_equal_approx(rotor.position.z,.032),"recessed inspection rotor")
                    check(rotor.get_child_count()==6,"spinner and five swept blades")
                    closed((rotor.get_node("Eje") as MeshInstance3D).mesh,44)
                    for blade_index in range(5):
                        var blade:=rotor.get_node("Pala%d"%blade_index) as MeshInstance3D
                        closed(blade.mesh,12)
                        check(absf(angle_difference(blade.rotation.z,TAU*float(blade_index)/5.0))<.00001,"even rotor spacing")
                        check(blade.position.is_zero_approx(),"blade rooted in spinner")
                    check((rotor.get_node("Pala0") as MeshInstance3D).mesh==(rotor.get_node("Pala4") as MeshInstance3D).mesh,"shared swept mesh")
                    var dm:=duct.material_override as StandardMaterial3D
                    var colors:PackedColorArray=(duct.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_COLOR]
                    var inner:bool=false
                    var lip:bool=false
                    for c in colors:
                        inner=inner or c.is_equal_approx(Color("#596a73"))
                        lip=lip or c.is_equal_approx(Color("#eef2f3"))
                    check(dm.vertex_color_use_as_albedo and inner and lip,"distinct inner duct and machined lip")
                var smoke:=ship.get_node("Dano/Humo") as Node3D
                var flame:=ship.get_node("Dano/Fuego") as Node3D
                if lod!=13:
                    closed((smoke.get_node("Penacho") as MeshInstance3D).mesh,76)
                closed((flame.get_node("Lengua") as MeshInstance3D).mesh,116 if lod==13 else 60)
                for effect in [smoke,flame]:
                    check(absf(effect.position.y-Art.surface_height(ship,effect.position.x,effect.position.z)+.006)<.00001,"anchored damage pivot")
                if lod==13:
                    check(smoke.position.distance_to(flame.position)>.25,"separate visible fire and smoke")
                    check(smoke.get_child_count()==4,"four intentional smoke billboards")
                    for sprite in smoke.get_children():
                        check(sprite is Sprite3D and sprite.texture!=null and sprite.texture.get_width()==128 and sprite.billboard==BaseMaterial3D.BILLBOARD_ENABLED,"valid soft smoke texture and facing mode")
                        var pixels:Image=sprite.texture.get_image()
                        check(pixels.get_pixel(0,0).a<.01 and pixels.get_pixel(64,64).a>.35,"intentional alpha envelope")
                    for side in [-1,1]:
                        for prefix in ["PanelProa","PanelPopa","BordeProa","BordePopa"]:
                            var plate:=ship.get_node("%s_%d"%[prefix,side]) as MeshInstance3D
                            closed(plate.mesh,28)
                            for v in plate.mesh.get_faces():
                                var delta:float=absf(v.x)-Art.flank_x(ship,v.y,v.z)
                                check(is_finite(delta) and delta>=-.0031 and delta<=.0231,"flank relief follows actual hull")
                    closed((ship.get_node("Dano/Restos/Quemadura") as MeshInstance3D).mesh,28)
                    closed((ship.get_node("Dano/Restos/QuemaduraOpuesta") as MeshInstance3D).mesh,28)
                    for i in range(2):
                        closed((flame.get_node("Llama_%d"%i) as MeshInstance3D).mesh,76)
                    for label in ["TapaServicioProa","TapaServicioCentral","TapaServicioPopa_-1","TapaServicioPopa_1"]:
                        closed((ship.get_node(label) as MeshInstance3D).mesh,60)
                    var normals:PackedVector3Array=(duct.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_NORMAL]
                    check(not normals.is_empty(),"inspection duct normals")
                    for n in normals:
                        check(n.is_finite() and absf(n.length()-1.0)<.001,"finite unit duct normal")
                    closed((ship.get_node("SensorGiratorio/Cabezal") as MeshInstance3D).mesh,60)
                    for label in ["Casco","CubiertaCarenada","ModuloSensores"]:
                        var part:=ship.get_node(label) as MeshInstance3D
                        var material:=part.material_override as StandardMaterial3D
                        check(material.albedo_texture!=null and material.albedo_texture.get_width()==256 and material.uv1_triplanar,"inspection coating "+label)
                        check(material.normal_enabled and material.normal_texture!=null and material.normal_texture.get_width()==256 and material.roughness_texture!=null and material.roughness_texture.get_width()==256,"inspection material channels "+label)
                        var normal_image:Image=material.normal_texture.get_image()
                        check(normal_image.has_mipmaps() and normal_image.get_pixel(64,64).b>.85,"normal map mipmaps and positive normal Z")
                else:
                    check(smoke.position==flame.position and not ship.has_meta("m08_inspection_finish"),"tactical FX unchanged")
                for side in [-1,1]:
                    var ribbon:=model.get_node("Estela/Espuma_%d"%side) as MeshInstance3D
                    closed(ribbon.mesh,68 if lod==13 else 36)
                    var foam_mat:=ribbon.material_override as StandardMaterial3D
                    check(foam_mat.albedo_texture!=null and foam_mat.albedo_texture.get_width()==128 and foam_mat.albedo_texture.get_height()==128,"shared textured foam")
                    check(ribbon.get_meta("m08_water_fx_cutout",false)==true and foam_mat.vertex_color_use_as_albedo and foam_mat.transparency==BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR and is_equal_approx(foam_mat.alpha_scissor_threshold,.32),"intentional water cutout")
                    var uv:PackedVector2Array=(ribbon.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
                    check(uv.size()==ribbon.mesh.get_faces().size(),"complete foam UVs")
                    for p in uv:
                        check(p.is_finite() and p.x>=0.0 and p.x<=1.0 and p.y>=0.0 and p.y<=1.0,"finite in-atlas foam coordinates")
                    var bounds:AABB=ribbon.mesh.get_aabb()
                    check(is_equal_approx(bounds.position.z,1.18) and is_equal_approx(bounds.end.z,1.96),"stable foam attachment and length")
                    check(is_equal_approx(bounds.position.y,-.068),"preserve water clearance")
                    var pixels:Image=foam_mat.albedo_texture.get_image()
                    check(pixels.has_mipmaps() and pixels.get_pixel(32,32)!=pixels.get_pixel(86,84),"nonuniform mipmapped foam")
                    check(pixels.get_pixel(0,50).a<.01 and pixels.get_pixel(127,50).a<.01 and pixels.get_pixel(64,127).a<.01,"water edge and tail cutout")
                    check(pixels.get_pixel(64,32).a>.32,"foam center visible")
                var hatch:=ship.get_node("EscotillaPopa") as MeshInstance3D
                if lod==13:
                    for side in [-1,1]:
                        for i in range(2):
                            var bolt:=ship.get_node("Fijacion_%d_%d"%[side,i]) as MeshInstance3D
                            check(bolt.position.y+bolt.mesh.get_aabb().position.y<hatch.position.y+(hatch.mesh as BoxMesh).size.y*.5,"fastener seated on hatch")
            var stats:Vector2i=inventory(model)
            if not counts.has(lod):
                counts[lod]=stats
            check(counts[lod]==stats and stats.y<3500,"faction parity and allocated budget")
            var panel:=model.get_node("Buque/Pigmento_1") as MeshInstance3D
            check((panel.material_override as StandardMaterial3D).albedo_color.is_equal_approx(Style.faction_color(faction)),"official faction pigment")
            var baseline:Dictionary=snapshot(model)
            check(Art.pose(model,"move",.25) and model.get_node("Estela").visible,"navigation wake")
            var foam:=model.get_node("Estela") as Node3D
            check(absf(foam.position.z+foam.scale.z*1.18-1.18)<.00001,"wake attachment preserved during animation")
            check(Art.pose(model,"scan",.25) and not model.get_node("Estela").visible,"sensor scan")
            for stage in range(5):
                check(Art.set_damage(model,stage,.5),"damage transition")
                check(model.get_node("Buque/Dano/Humo").visible==(stage>=2),"smoke state")
                check(model.get_node("Buque/Dano/Fuego").visible==(stage>=3),"fire state")
                if lod==13:
                    check(model.get_node("Buque/Dano/Restos").visible==(stage>=3),"structural damage state")
                if stage in [2,3]:
                    check(Art.animate_damage(model,.2),"damage animation")
            check(Art.set_damage(model,4,1) and not model.get_node("Buque").visible,"complete destruction")
            check(not Art.pose(model,"move",.5),"destroyed motion rejected")
            check(Art.set_damage(model,0) and Art.pose_impact(model,.4),"impact")
            check(Art.set_damage(model,0) and snapshot(model)==baseline,"exact pose repair")
            check(not Art.pose(model,"unknown",.5) and not Art.pose(model,"move",NAN) and not Art.set_damage(model,5) and not Art.pose_impact(model,INF),"invalid input rejected")
            model.free()
    check(counts[6].y==1096 and counts[8].y==1232 and counts[13].y==3228,"preserve validated tactical budgets, bound new inspection")
    var view:=SubViewport.new()
    view.size=Vector2i(1000,750)
    view.own_world_3d=true
    view.transparent_bg=false
    view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    root.add_child(view)
    var env:=WorldEnvironment.new()
    env.environment=Environment.new()
    env.environment.background_mode=Environment.BG_COLOR
    env.environment.background_color=Color("#172732")
    env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.environment.ambient_light_color=Color("#a9c4d6")
    env.environment.ambient_light_energy=.7
    view.add_child(env)
    var light:=DirectionalLight3D.new()
    light.rotation_degrees=Vector3(-45,-35,0)
    light.light_energy=1.3
    view.add_child(light)
    var camera:=Camera3D.new()
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.size=3.25
    view.add_child(camera)
    camera.current=true
    var ship:Node3D=Art.build(2,13)
    view.add_child(ship)
    var folder:String="res://build/qa/m08-native"
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))==OK,"capture folder")
    var poses:Array[Vector3]=[Vector3(3,2.1,-3),Vector3(-3,1.8,-2),Vector3(2.8,1.9,3),Vector3(0,4,1),Vector3(3,2.1,-3),Vector3(3,2.1,-3)]
    var hashes:Dictionary={}
    poses.append_array([Vector3(1.2,1.15,-1.5),Vector3(1.2,1.05,1.65),Vector3(0,2.0,-.8),Vector3(-1.6,1.35,1.4)])
    for i in range(poses.size()):
        camera.position=poses[i]
        camera.size=3.25 if i<6 else 1.35
        var focus:Vector3=Vector3(0,.25,0)
        if i==6:
            focus=Vector3(0,.52,-.15)
        elif i==7:
            focus=Vector3(0,.23,.77)
        elif i==8:
            focus=Vector3(0,.38,-.47)
        elif i==9:
            focus=Vector3(0,.53,.43)
        camera.look_at(focus,Vector3.UP)
        Art.set_damage(ship,3 if i in [4,9] else 0)
        if i==5:
            Art.pose(ship,"move",.25)
        await process_frame
        await RenderingServer.frame_post_draw
        await process_frame
        await RenderingServer.frame_post_draw
        var image:Image=view.get_texture().get_image()
        check(image!=null and not image.is_empty() and image.get_size()==Vector2i(1000,750),"native framebuffer")
        if image!=null and not image.is_empty():
            var file:String="m08-%d.png"%i
            check(image.save_png(folder+"/"+file)==OK,"save native frame")
            hashes[file]=FileAccess.get_sha256(folder+"/"+file)
    var receipt:=FileAccess.open(folder+"/receipt.json",FileAccess.WRITE)
    if receipt!=null:
        receipt.store_string(JSON.stringify({"revision":"1.7","tactical_revision":"1.3","variants":27,"counts":{"6":counts[6].y,"8":counts[8].y,"13":counts[13].y},"frames":hashes,"failures":failures},"  "))
        receipt.close()
    else:
        check(false,"receipt saved")
    view.free()
    if failures==0:
        print("PASS M08 V1.7: 27 variants, ten native frames, closed lofts and reversible visual lifecycle")
    quit(0 if failures==0 else 1)
