extends SceneTree
const Art=preload("res://scripts/ui/A04CombatDroneV1.gd")
const Arsenal=preload("res://scripts/core/ModernArsenal.gd")
const OUT="res://build/qa/a04-v1/"
var failures:int=0
var view:SubViewport
var scene:Node3D
var camera:Camera3D
var actor:Node3D
var variants:Array=[]
var frames:Array[String]=[]
func _initialize()->void:
    call_deferred("_run")
func check(ok:bool,label:String)->void:
    if not ok:
        failures+=1
        push_error("A04 QA: "+label)
func key(p:Vector3)->String:
    return "%d,%d,%d"%[roundi(p.x*100000),roundi(p.y*100000),roundi(p.z*100000)]
func closed(mesh:Mesh)->void:
    var edges:Dictionary={}
    var faces:PackedVector3Array=mesh.get_faces()
    check(faces.size()>0 and faces.size()%3==0,"actual triangles")
    for i in range(0,faces.size(),3):
        var a:=faces[i]
        var b:=faces[i+1]
        var c:=faces[i+2]
        check(a.is_finite() and b.is_finite() and c.is_finite() and (b-a).cross(c-a).length()>0.0000001,"finite nondegenerate triangles")
        for pair in [[a,b],[b,c],[c,a]]:
            var k:Array[String]=[key(pair[0]),key(pair[1])]
            k.sort()
            var edge:String=k[0]+"|"+k[1]
            edges[edge]=int(edges.get(edge,0))+1
    for edge in edges:
        check(edges[edge]==2,"closed edge")
func capture(label:String,direction:Vector3,up:Vector3)->void:
    var focus:=Vector3(0,1,0)
    camera.position=focus+direction.normalized()*12.0
    camera.look_at(focus,up)
    camera.size=5.1
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var image:=view.get_texture().get_image()
    check(image!=null and not image.is_empty() and image.get_size()==view.size,"actual GL frame")
    if image!=null and not image.is_empty():
        check(image.save_png(OUT+label+".png")==OK,"PNG saved")
        frames.append(label+".png")
func _run()->void:
    check(Arsenal.valid("ucav") and Arsenal.profile("ucav").get("code")=="A04","existing A04 profile")
    check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))==OK,"output directory")
    view=SubViewport.new()
    view.size=Vector2i(960,720)
    view.own_world_3d=true
    view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    root.add_child(view)
    scene=Node3D.new()
    view.add_child(scene)
    var env:=WorldEnvironment.new()
    env.environment=Environment.new()
    env.environment.background_mode=Environment.BG_COLOR
    env.environment.background_color=Color("#293541")
    env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.environment.ambient_light_color=Color.WHITE
    env.environment.ambient_light_energy=0.65
    scene.add_child(env)
    for angle in [Vector3(-45,-35,0),Vector3(-35,145,0)]:
        var light:=DirectionalLight3D.new()
        light.rotation_degrees=angle
        light.light_energy=0.85
        scene.add_child(light)
    camera=Camera3D.new()
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    scene.add_child(camera)
    camera.current=true
    var seen:Dictionary={}
    var totals:Dictionary={}
    var atlas:ImageTexture
    var roughness:Texture2D
    var labels:Texture2D
    var panel_atlas:Texture2D
    var seen_panels:Dictionary={}
    for lod in [6,8,13]:
        for faction in range(-1,8):
            var model:=Art.build(faction,lod)
            check(Art.has_model(model),"actual dedicated role")
            check(model.get_meta("a04_lod")==lod and model.get_meta("a04_faction")==faction,"LOD/faction identity")
            var triangles:int=0
            var parts:int=0
            for node in model.get_node("Airframe").get_children():
                if not node is MeshInstance3D:
                    continue
                var part:=node as MeshInstance3D
                check(part.mesh!=null,"mesh present")
                if not seen.has(part.mesh):
                    closed(part.mesh)
                    for index in range(part.mesh.get_surface_count()):
                        var arrays:Array=part.mesh.surface_get_arrays(index)
                        var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
                        var uv:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
                        var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
                        check(normals.size()==vertices.size() and uv.size()==vertices.size(),"complete normals and UV")
                        for n in normals:
                            check(n.is_finite() and absf(n.length()-1.0)<0.002,"unit finite normal")
                        for point in uv:
                            check(point.is_finite() and point.x>=0.0 and point.x<=1.0 and point.y>=0.0 and point.y<=1.0,"bounded UV")
                    seen[part.mesh]=true
                for i in range(part.mesh.get_surface_count()):
                    var mat:=part.get_surface_override_material(i) as StandardMaterial3D
                    check(mat!=null and mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and mat.albedo_color.a==1.0,"opaque material")
                if str(part.name) in ["left","right"]:
                    var accent_indices:PackedInt32Array=part.mesh.surface_get_arrays(1)[Mesh.ARRAY_INDEX]
                    var wing_segments:int=12 if lod==13 else (10 if lod==8 else 8)
                    check(accent_indices.size()==15*wing_segments,"faction region visible at every LOD")
                triangles+=int(part.mesh.get_faces().size()/3)
                parts+=1
            check(parts==6 and triangles>0 and triangles<2500,"bounded main model")
            var shell:=model.get_node("Airframe/body").get_surface_override_material(0) as StandardMaterial3D
            if lod==13:
                check(shell.albedo_texture!=null,"hero atlas")
                if atlas==null:
                    atlas=shell.albedo_texture
                    check(atlas.get_width()==256 and atlas.get_height()==256 and atlas.get_image().has_mipmaps(),"bounded mipmapped atlas")
                check(shell.albedo_texture==atlas,"one shared hero atlas")
                check(shell.roughness_texture!=null,"hero roughness map")
                if roughness==null:
                    roughness=shell.roughness_texture
                check(shell.roughness_texture==roughness,"shared PBR roughness")
            else:
                check(shell.albedo_texture==null and shell.roughness_texture==null,"no tactical texture")
            var panel_count:int=0
            var panel_triangles:int=0
            for node in model.find_children("*","MeshInstance3D",true,false):
                var panel:=node as MeshInstance3D
                if not bool(panel.get_meta("a04_panel",false)):
                    continue
                panel_count+=1
                panel_triangles+=int(panel.mesh.get_faces().size()/3)
                var paint:=panel.get_surface_override_material(0) as StandardMaterial3D
                check(paint!=null and paint.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"opaque fitted plate")
                if bool(panel.get_meta("a04_identity",false)):
                    check(paint.albedo_texture!=null,"actual catalog label")
                    if labels==null:
                        labels=paint.albedo_texture
                    check(paint.albedo_texture==labels,"one shared identity texture")
                if str(panel.name) in ["ShoulderLeft","ShoulderRight","RearHatch","InnerRight","InnerLeft","RearRight","RearLeft","BellyHatch"]:
                    check(paint.albedo_texture!=null,"inspection detail atlas")
                    if panel_atlas==null:
                        panel_atlas=paint.albedo_texture
                        check(panel_atlas.get_width()==128 and panel_atlas.get_height()==128 and panel_atlas.get_image().has_mipmaps(),"bounded panel atlas")
                    check(paint.albedo_texture==panel_atlas,"shared panel atlas")
                if not seen_panels.has(panel.mesh):
                    seen_panels[panel.mesh]=true
                    closed(panel.mesh)
                    var support:=panel.get_parent() as MeshInstance3D
                    var side:int=int(panel.get_meta("a04_panel_side"))
                    var depth:Vector2=panel.get_meta("a04_panel_depth")
                    var points:PackedVector3Array=panel.mesh.get_faces()
                    var offsets:PackedFloat32Array=PackedFloat32Array()
                    for point in points:
                        var surface:Vector3=Art._surface(support.mesh,point.x,point.z,side)
                        var clearance:float=(point.y-surface.y)*float(side)
                        check(surface.is_finite() and (absf(clearance-depth.x)<0.0002 or absf(clearance+depth.y)<0.0002),"exact projected panel vertex")
                        offsets.append(clearance)
                    for i in range(0,points.size(),3):
                        var top:bool=offsets[i]>0.0 and offsets[i+1]>0.0 and offsets[i+2]>0.0
                        var bottom:bool=offsets[i]<0.0 and offsets[i+1]<0.0 and offsets[i+2]<0.0
                        if top or bottom:
                            var midpoint:Vector3=(points[i]+points[i+1]+points[i+2])/3.0
                            var surface:Vector3=Art._surface(support.mesh,midpoint.x,midpoint.z,side)
                            var clearance:float=(midpoint.y-surface.y)*float(side)
                            check(surface.is_finite() and (clearance>0.006 if top else clearance< -0.01),"no visible intersection or floating back")
            check(panel_count==(12 if lod==13 else 0) and panel_triangles==(1392 if lod==13 else 0),"hero-only panel budget")
            var other:=Art.build(faction,lod)
            var other_mat:=other.get_node("Airframe/body").get_surface_override_material(0) as StandardMaterial3D
            var color:Color=shell.albedo_color
            for stage in range(5):
                check(Art.pose(model,"idle",0.5,stage),"damage stage")
                check(model.get_meta("a04_damage")==stage,"damage receipt")
                check(other_mat.albedo_color==color,"independent actor materials")
                check(model.get_node("Airframe/Effects/Smoke").visible==(stage>=2),"smoke stage")
                check(model.get_node("Airframe/Effects/Flame").visible==(stage>=3),"flame stage")
                var fx:=model.get_node("Airframe/Effects")
                var other_fx:=other.get_node("Airframe/Effects")
                var count:int=0
                for child in fx.get_children():
                    var effect:=child as MeshInstance3D
                    var peer:=other_fx.get_node(str(effect.name)) as MeshInstance3D
                    check(effect.mesh==peer.mesh and not peer.visible,"shared FX geometry, isolated visibility")
                    check(effect.position.is_finite() and effect.scale.is_finite(),"finite FX transforms")
                    if str(effect.name).begins_with("Puff"):
                        check(effect.visible==(stage>=2),"layered smoke stage")
                        if effect.visible:
                            check(effect.scale.x>effect.scale.y and effect.scale.y>0.0 and effect.scale.z>0.0,"non-spherical opaque puff")
                            check(effect.position.y>=1.40 and effect.position.y<=2.22,"bounded smoke rise")
                            var paint:=effect.material_override as StandardMaterial3D
                            check(paint!=null and paint.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and paint.albedo_color.a==1.0,"opaque smoke material")
                    if str(effect.name).begins_with("WreckDetail"):
                        check(effect.visible==(stage==4),"wreck detail stage")
                    if str(effect.name).begins_with("Glint"):
                        check(not effect.visible,"no stale flash")
                    if effect.visible:
                        count+=1
                check(count<=11 if lod==13 else count<=6,"visible FX budget")
                check(fx.get_node("FlameCore").visible==(stage>=3),"layered flame stage")
            check(not Art.pose(model,"attack",0.5,4) and model.get_meta("a04_damage")==4,"wreck rejects attack")
            check(not Art.pose(model,"idle",0.5,5) and model.get_meta("a04_damage")==4,"invalid damage does not mutate")
            check(Art.pose(model,"idle",0.0,0),"restore damage")
            check(shell.albedo_color==color and model.get_node("Airframe/left").position==Vector3.ZERO,"restore material and wing")
            other.free()
            totals[lod]=triangles
            variants.append({"lod":lod,"faction":faction,"triangles":triangles,"parts":parts,"detail_triangles":panel_triangles,"detail_parts":panel_count})
            model.free()
    # Compare the optimized ambient path against a full pose on an independent
    # actor for all three LODs, both living smoke stages and phase boundaries.
    for lod in [6,8,13]:
        var fast:=Art.build(0,lod)
        var full:=Art.build(0,lod)
        for stage in [2,3]:
            check(Art.pose(fast,"idle",0.0,stage),"ambient initial pose")
            var fx:=fast.get_node("Airframe/Effects") as Node3D
            var reference_fx:=full.get_node("Airframe/Effects") as Node3D
            var ids:Array[int]=[]
            for child in fx.get_children():
                ids.append(child.get_instance_id())
            var shell:=fast.get_node("Airframe/body").get_surface_override_material(0) as StandardMaterial3D
            var paint:Color=shell.albedo_color
            for phase in [0.0,0.125,0.25,0.5,0.875,1.0]:
                check(Art.animate_ambient(fast,phase) and Art.pose(full,"idle",phase,stage),"ambient and full pose valid")
                check(fast.get_meta("a04_damage")==stage and shell.albedo_color==paint,"ambient retains damage and material")
                check(fx.get_child_count()==ids.size(),"ambient node count unchanged")
                for i in range(ids.size()):
                    var effect:=fx.get_child(i) as MeshInstance3D
                    var peer:=reference_fx.get_node(str(effect.name)) as MeshInstance3D
                    check(effect.get_instance_id()==ids[i] and effect.mesh==peer.mesh and effect.visible==peer.visible and effect.transform.is_equal_approx(peer.transform),"ambient full-pose equivalence %s LOD%d D%d"%[effect.name,lod,stage])
                check((fast.get_node("Airframe") as Node3D).transform.is_equal_approx((full.get_node("Airframe") as Node3D).transform),"ambient airframe unchanged")
            check(not Art.animate_ambient(fast,NAN) and not Art.animate_ambient(fast,1.1),"invalid ambient phase denied")
            check(Art.pose(fast,"attack",0.5,stage),"action before ambient")
            var flash:=fx.get_node("Flash") as Node3D
            var flash_transform:Transform3D=flash.transform
            check(not Art.animate_ambient(fast,0.4) and flash.visible and flash.transform==flash_transform,"ambient cannot overwrite active pose")
        check(Art.pose(fast,"wreck",0.5,4) and not Art.animate_ambient(fast,0.5),"ambient cannot overwrite wreck")
        check(Art.pose(fast,"idle",0.0,0) and not Art.animate_ambient(fast,0.5),"ambient cannot animate intact model")
        fast.free()
        full.free()
    # Native smoke and flame geometry must stay within the old FX budgets.
    # The original reference sphere is rebuilt only inside the test.
    for lod in [6,8,13]:
        var actor_fx:=Art.build(0,lod)
        var peer_fx:=Art.build(1,lod)
        var puff:=actor_fx.get_node("Airframe/Effects/Puff0") as MeshInstance3D
        var flame:=actor_fx.get_node("Airframe/Effects/Flame") as MeshInstance3D
        var flame_core:=actor_fx.get_node("Airframe/Effects/FlameCore") as MeshInstance3D
        var sphere:=SphereMesh.new()
        sphere.radius=0.5
        sphere.height=1.0
        sphere.radial_segments=12 if lod==13 else 8
        sphere.rings=5 if lod==13 else 3
        check(puff.mesh.get_faces().size()==sphere.get_faces().size(),"smoke retains original triangle count")
        check(flame.mesh.get_faces().size()==Art._mesh("effect",13 if lod==13 else 6).get_faces().size() and flame_core.mesh.get_faces().size()==Art._mesh("effect",6).get_faces().size(),"flame retains original triangle count")
        check(puff.mesh==peer_fx.get_node("Airframe/Effects/Puff0").mesh and flame.mesh==peer_fx.get_node("Airframe/Effects/Flame").mesh,"refined meshes shared between factions")
        for effect in [puff,flame,flame_core]:
            var arrays:Array=effect.mesh.surface_get_arrays(0)
            var verts:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
            var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
            var colors:PackedColorArray=arrays[Mesh.ARRAY_COLOR]
            check(verts.size()>0 and normals.size()==verts.size() and colors.size()==verts.size(),"complete FX vertex attributes")
            var unique:Dictionary={}
            for i in range(verts.size()):
                check(verts[i].is_finite() and normals[i].is_finite() and absf(normals[i].length()-1.0)<0.002,"finite normalized FX mesh")
                check(colors[i].a==1.0,"opaque vertex color")
                unique[colors[i]]=true
                if effect==puff:
                    check(verts[i].length()>=0.429 and verts[i].length()<=0.571,"bounded radial deformation")
            check(unique.size()>3,"varied vertex shading")
            var mat:=effect.material_override as StandardMaterial3D
            check(mat.vertex_color_use_as_albedo and mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and mat.albedo_texture==null,"opaque textureless FX material")
        check(Art.pose(actor_fx,"idle",0.0,3),"refined damage pose")
        var start_flame:Transform3D=flame.transform
        check((flame.transform.basis*Vector3.BACK).y>0.0,"tapered flame points upward")
        check(Art.animate_ambient(actor_fx,0.25) and not flame.transform.is_equal_approx(start_flame),"real flicker changes transform")
        check(Art.pose(actor_fx,"idle",0.0,0) and not puff.visible and not flame.visible and not flame_core.visible,"refined FX fully reset")
        actor_fx.free()
        peer_fx.free()
    check(totals[6]<totals[8] and totals[8]<totals[13],"increasing real LOD budgets")
    check(seen.size()==18 and seen_panels.size()==12,"shared main and fitted meshes across all factions")
    actor=Art.build(-1,13)
    scene.add_child(actor)
    for item in [
        ["front_quarter",Vector3(6,4,-7),Vector3.UP],
        ["rear_quarter",Vector3(-6,4,7),Vector3.UP],
        ["port",Vector3(-8,0.5,0),Vector3.UP],
        ["starboard",Vector3(8,0.5,0),Vector3.UP],
        ["top",Vector3(0,8,0),Vector3.FORWARD],
        ["bottom",Vector3(0,-8,0),Vector3.FORWARD]
    ]:
        await capture(item[0],item[1],item[2])
    check(Art.pose(actor,"move",0.25),"move pose")
    await capture("move",Vector3(6,4,-7),Vector3.UP)
    check(Art.pose(actor,"impact",0.5),"impact pose")
    await capture("impact",Vector3(6,4,-7),Vector3.UP)
    check(Art.pose(actor,"attack",0.5),"visual attack pose")
    await capture("attack",Vector3(6,4,-7),Vector3.UP)
    for stage in range(1,5):
        check(Art.pose(actor,"idle",0.5,stage),"capture damage")
        await capture("damage_%d"%stage,Vector3(6,4,-7),Vector3.UP)
    check(Art.pose(actor,"impact",0.8),"late impact")
    await capture("impact_late",Vector3(6,4,-7),Vector3.UP)
    check(Art.pose(actor,"idle",0.9,3),"late smoke")
    await capture("damage_3_late",Vector3(6,4,-7),Vector3.UP)
    check(Art.pose(actor,"wreck",0.9,4),"late wreck")
    await capture("wreck_late",Vector3(6,4,-7),Vector3.UP)
    check(not Art.pose(actor,"unknown",0.5),"reject unknown pose")
    check(not Art.pose(actor,"idle",-0.1),"reject phase")
    check(Art.pose(actor,"idle",0.0),"restore pose")
    var body:=actor.get_node("Airframe") as Node3D
    check(body.position==Vector3.ZERO and body.rotation==Vector3.ZERO,"exact restoration")
    for child in actor.get_node("Airframe/Effects").get_children():
        var effect:=child as MeshInstance3D
        check(not effect.visible and effect.position==Vector3.ZERO and effect.rotation==Vector3.ZERO and effect.scale==Vector3.ONE,"all effects exactly reset")
    await capture("restored",Vector3(6,4,-7),Vector3.UP)
    actor.free()
    for faction in range(8):
        actor=Art.build(faction,13)
        scene.add_child(actor)
        await capture("faction_%d"%faction,Vector3(6,4,-7),Vector3.UP)
        actor.free()
    var file:=FileAccess.open(OUT+"receipt.json",FileAccess.WRITE)
    check(file!=null,"receipt")
    if file!=null:
        file.store_string(JSON.stringify({"source_commit":OS.get_environment("TARVOKA_QA_SOURCE"),"revision":Art.REVISION,"variants":variants,"frames":frames,"failures":failures}, "  "))
        file.close()
    if failures==0:
        print("PASS A04 NATIVE V1: 27 variants, closed native geometry, UV, shared atlas and reversible damage")
    quit(0 if failures==0 else 1)
