extends SceneTree

const Art = preload("res://scripts/ui/A08BomberV1.gd")
const Style = preload("res://scripts/ui/VisualStyle.gd")
const Finish=preload("res://scripts/ui/A08InspectionFinishV110.gd")
var failures: int=0

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool, message: String) -> void:
    if not ok:
        failures+=1
        push_error("A08: "+message)

func _key(v: Vector3) -> String:
    return "%d,%d,%d"%[roundi(v.x*100000.0),roundi(v.y*100000.0),roundi(v.z*100000.0)]

func closed(part: MeshInstance3D) -> void:
    var faces: PackedVector3Array=part.mesh.get_faces()
    var edges: Dictionary={}
    var volume: float=0.0
    for i in range(0,faces.size(),3):
        var a: Vector3=faces[i]
        var b: Vector3=faces[i+1]
        var c: Vector3=faces[i+2]
        check((b-a).cross(c-a).length()>0.000001,"degenerate "+str(part.name))
        volume+=a.dot(b.cross(c))/6.0
        for pair in [[a,b],[b,c],[c,a]]:
            var u: String=_key(pair[0])
            var v: String=_key(pair[1])
            var key: String=u+"|"+v if u<v else v+"|"+u
            var count: Vector2i=edges.get(key,Vector2i.ZERO)
            edges[key]=count+Vector2i(1,1 if u<v else -1)
    for count in edges.values():
        check(count==Vector2i(2,0),"open or inconsistent "+str(part.name))
    check(volume < -0.000001,"outward volume "+str(part.name))

func variant(faction: int, lod: int) -> int:
    var model: Node3D=Art.build(faction,lod)
    check(model.has_meta(Finish.FLAG)==(lod==13),"inspection refinement isolated")
    check(model.has_meta(Finish.SATIN_FLAG)==(lod==13),"satin inspection isolation")
    check(model.has_meta(Finish.PANEL_FLAG)==(lod==13),"panel inspection isolation")
    var shell := model.get_node("Airframe/Wing_1/WingShell") as MeshInstance3D
    var paint := shell.material_override as StandardMaterial3D
    check(paint.albedo_color.is_equal_approx(Style.faction_color(faction) if faction>=0 else Art.STEEL),"official paint")
    check((paint.albedo_texture!=null)==(lod==13) and (paint.roughness_texture!=null)==(lod==13),"inspection PBR isolation")
    if lod==13:
        check(is_equal_approx(paint.roughness,0.76) and paint.albedo_texture.get_image().has_mipmaps() and paint.roughness_texture.get_image().has_mipmaps(),"satin roughness and mipmaps")
    else:
        check(is_equal_approx(paint.roughness,0.52),"tactical roughness unchanged")
    var triangles: int=0
    for item in model.find_children("*","MeshInstance3D",true,false):
        var mesh := item as MeshInstance3D
        var mat := mesh.material_override as StandardMaterial3D
        check(mat!=null and mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"opaque material")
        if mesh.mesh is ArrayMesh:
            closed(mesh)
        triangles+=int(mesh.mesh.get_faces().size()/3.0)
    var body := model.get_node("Airframe") as Node3D
    for name in ["DorsalSpine","NoseCap","Wing_1/LeadingEdgeArmor","Wing_1/DorsalShoulder","Nacelle_1/IntakeLip","Nacelle_1/OpaqueIntakeDepth","Nacelle_1/AftCowl"]:
        check(body.has_node(name),"physical finish "+name)
    check(body.has_node("Nacelle_1/ExhaustCollar")==(lod>=8),"LOD collar")
    check(body.has_node("Wing_1/AccessCover")==(lod>=13),"LOD access cover")
    var canopy:=body.get_node("OpaqueCanopy") as MeshInstance3D
    var glazing:=canopy.material_override as StandardMaterial3D
    check(is_equal_approx(glazing.roughness,0.43 if lod>=13 else 0.30),"inspection-only glare finish")
    check(shell.mesh.get_faces().size()/3==(100 if lod>=13 else 36),"airfoil face budget")
    check((body.get_node("Wing_1/OuterWing") as MeshInstance3D).mesh.get_faces().size()/3==(80 if lod>=13 else 36),"outer airfoil budget")
    check(body.has_node("CanopyFrame_1")==(lod>=13),"contoured sill inspection only")
    if lod>=13:
        check((body.get_node("CanopyFrame_1") as MeshInstance3D).mesh is ArrayMesh,"physical closed sill")
    var bounds:AABB=shell.mesh.get_aabb()
    check(is_equal_approx(bounds.position.x,0.0) and is_equal_approx(bounds.end.x,1.12) and is_equal_approx(bounds.position.z,-0.96) and is_equal_approx(bounds.end.z,1.18),"original airfoil footprint")
    var smoke := model.get_node("Effects/Smoke") as Node3D
    var fire := model.get_node("Effects/Fire") as Node3D
    var flash := model.get_node("Effects/Impact") as Node3D
    var flame_core := model.get_node("Effects/FireCore") as Node3D
    var critical:=body.get_node_or_null("Wing_1/CriticalScorch") as Node3D
    check((critical!=null)==(lod>=13),"critical burn inspection only")
    var aft_heat:=body.get_node_or_null("Nacelle_-1/CriticalAftHeat") as Node3D
    var ventral_char:=body.get_node_or_null("Nacelle_1/CriticalVentralChar") as Node3D
    var left_char:=body.get_node_or_null("Wing_-1/CriticalLeftChar") as Node3D
    check((aft_heat!=null)==(lod>=13) and (ventral_char!=null)==(lod>=13) and (left_char!=null)==(lod>=13),"critical heat coverage inspection only")
    check((fire.position.x>0.9)==(lod>=13),"critical plume outboard only in inspection")
    var door := body.get_node("Bay/Door_1") as Node3D
    var control := body.get_node("Wing_1/Control") as Node3D
    var outer := body.get_node("Wing_1/OuterWing") as Node3D
    var scar := body.get_node("Nacelle_1/Scorch") as Node3D
    for stage in range(5):
        check(Art.pose(model,"idle",0.0,stage),"damage stage")
        check(smoke.visible==(stage>=2) and fire.visible==(stage>=3) and flame_core.visible==(stage>=3),"damage effect threshold")
        check(scar.visible==(stage>=1) and outer.visible==(stage<4),"physical damage progression")
        if critical!=null:
            check(critical.visible==(stage>=3),"critical scorch threshold")
            check(aft_heat!=null and ventral_char!=null and left_char!=null and aft_heat.visible==(stage>=3) and ventral_char.visible==(stage>=3) and left_char.visible==(stage>=3),"all heat marks follow damage stage")
    check(Art.pose(model,"attack",0.5,0) and absf(door.rotation.z)>0.8,"open bay")
    for side in [-1,1]:
        var leaf := body.get_node("Bay/Door_%d"%side) as Node3D
        check((leaf.transform*Vector3(-float(side)*0.30,0,0)).y < -0.20,"door opens downward, outside hull")
    check(Art.pose(model,"attack",1.0,0) and absf(door.rotation.z)<0.0001,"close bay")
    check(Art.pose(model,"move",0.25,0) and absf(control.rotation.x)>0.1,"flight control")
    check(Art.pose(model,"impact",0.3,1) and flash.visible,"impact visible")
    check(not Art.pose(model,"idle",NAN,0) and flash.visible,"reject nonfinite phase without mutation")
    check(not Art.pose(model,"idle",0.0,5) and flash.visible,"reject invalid stage without mutation")
    check(Art.pose(model,"destroy",1.0,4) and body.position.y<0 and smoke.visible,"destruction")
    check(Art.pose(model,"idle",0.0,0) and body.position.is_zero_approx() and body.rotation.is_zero_approx(),"restore body")
    check(not smoke.visible and not fire.visible and not flash.visible and absf(door.rotation.z)<0.0001,"restore effects")
    check(outer.visible and not scar.visible,"restore physical damage")
    if critical!=null:
        check(not critical.visible,"critical scorch restored")
        check(not aft_heat.visible and not ventral_char.visible and not left_char.visible,"heat coverage restored")
    check(Art.pose(model,"idle",0.0,2),"ambient stage")
    var stable: Transform3D=body.transform
    var initial_smoke: Vector3=smoke.scale
    check(Art.ambient(model,0.3) and not smoke.scale.is_equal_approx(initial_smoke) and body.transform==stable,"ambient isolation")
    model.free()
    return triangles

func _surface_fit(model:Node3D) -> void:
    var fitted:int=0
    for node in model.find_children("*","MeshInstance3D",true,false):
        var part:=node as MeshInstance3D
        if not part.has_meta("a08_v110_support"):
            continue
        fitted+=1
        var support:=part.get_parent().get_node_or_null(NodePath(str(part.get_meta("a08_v110_support")))) as MeshInstance3D
        check(support!=null,"exact supporting mesh "+str(part.name))
        if support==null:
            continue
        var top_count:int=0
        var bottom_count:int=0
        for v in part.mesh.get_faces():
            var p:Vector3=part.transform*v
            var y:float=Finish.surface_y(support,p.x,p.z)
            check(is_finite(y),"finite actual surface "+str(part.name))
            if is_finite(y):
                var delta:float=p.y-y
                check(absf(delta+0.003)<0.0001 or absf(delta-0.011)<0.0001,"seated conformal geometry "+str(part.name))
                if delta>0.0:
                    top_count+=1
                else:
                    bottom_count+=1
        check(top_count>0 and bottom_count>0,"physical overlap and exposed face "+str(part.name))
    var expected:int=10 if model.has_meta(Finish.REAR_FLAG) else 6
    if model.has_meta(Finish.PANEL_FLAG):
        expected+=8
    check(fitted==expected,"all conformal joints and catches")

func _tactical_parity() -> void:
    for lod in [6,8]:
        for faction in range(-1,8):
            var before:Node3D=Art.build(faction,lod,false)
            var after:Node3D=Art.build(faction,lod,true)
            for action in ["idle","move","attack","impact","destroy"]:
                var phase:float=0.5
                var damage:int=4 if action=="destroy" else (1 if action=="impact" else 0)
                check(Art.pose(before,action,phase,damage) and Art.pose(after,action,phase,damage),"tactical pose parity")
                var aa:Array[Node]=before.find_children("*","MeshInstance3D",true,false)
                var bb:Array[Node]=after.find_children("*","MeshInstance3D",true,false)
                check(aa.size()==bb.size(),"tactical mesh inventory parity")
                for j in range(mini(aa.size(),bb.size())):
                    var x:=aa[j] as MeshInstance3D
                    var y:=bb[j] as MeshInstance3D
                    check(before.get_path_to(x)==after.get_path_to(y) and x.transform==y.transform and x.visible==y.visible and x.mesh.get_faces()==y.mesh.get_faces(),"unchanged tactical mesh and pose")
                    var xm:=x.material_override as StandardMaterial3D
                    var ym:=y.material_override as StandardMaterial3D
                    check(xm.albedo_color==ym.albedo_color and xm.roughness==ym.roughness and xm.metallic==ym.metallic and xm.albedo_texture==ym.albedo_texture and xm.roughness_texture==ym.roughness_texture,"unchanged tactical material")
            before.free()
            after.free()

func _satin_parity() -> void:
    for faction in range(-1,8):
        var old:Node3D=Art.build(faction,13,true,true,false)
        var new:Node3D=Art.build(faction,13,true,true,true,false)
        check(not old.has_meta(Finish.SATIN_FLAG) and new.has_meta(Finish.SATIN_FLAG),"independent satin switch")
        var old_meshes:Array[Node]=old.find_children("*","MeshInstance3D",true,false)
        var new_meshes:Array[Node]=new.find_children("*","MeshInstance3D",true,false)
        check(old_meshes.size()==new_meshes.size(),"satin adds no geometry")
        for i in range(mini(old_meshes.size(),new_meshes.size())):
            var a:=old_meshes[i] as MeshInstance3D
            var b:=new_meshes[i] as MeshInstance3D
            var am:=a.material_override as StandardMaterial3D
            var bm:=b.material_override as StandardMaterial3D
            check(old.get_path_to(a)==new.get_path_to(b) and a.mesh.get_faces()==b.mesh.get_faces() and a.transform==b.transform and a.visible==b.visible,"satin geometry exact")
            check(am.albedo_color==bm.albedo_color and am.metallic==bm.metallic and am.transparency==bm.transparency,"satin keeps palette, metal and opacity")
        var paint:=new.get_meta("a08_enamel") as StandardMaterial3D
        var source:Texture2D=paint.albedo_texture
        check(is_equal_approx((old.get_meta("a08_enamel") as StandardMaterial3D).roughness,0.52),"exact V1.10.1 paint baseline")
        check(Art.repaint(new,5) and paint.albedo_color==Style.faction_color(5) and paint.albedo_texture==source,"satin survives repaint")
        old.free()
        new.free()

func _panel_parity() -> void:
    for faction in range(-1,8):
        var before:Node3D=Art.build(faction,13,true,true,true,false)
        var after:Node3D=Art.build(faction,13,true,true,true,true)
        check(not before.has_meta(Finish.PANEL_FLAG) and after.has_meta(Finish.PANEL_FLAG),"independent V1.10.3 switch")
        var old_parts:Array[Node]=before.find_children("*","MeshInstance3D",true,false)
        var new_parts:Array[Node]=after.find_children("*","MeshInstance3D",true,false)
        check(new_parts.size()==old_parts.size()+8,"eight additional seated details")
        var count:int=0
        var triangles:int=0
        for node in new_parts:
            var item:=node as MeshInstance3D
            var relative:NodePath=after.get_path_to(item)
            var baseline:=before.get_node_or_null(relative) as MeshInstance3D
            if baseline==null:
                check(str(item.name).begins_with("V1103_") and item.has_meta("a08_v110_support"),"new conformal detail only")
                closed(item)
                count+=1
                triangles+=int(item.mesh.get_faces().size()/3.0)
                continue
            check(item.mesh.get_faces()==baseline.mesh.get_faces() and item.transform==baseline.transform and item.visible==baseline.visible,"exact V1.10.2 geometry and pose")
            var a:=item.material_override as StandardMaterial3D
            var b:=baseline.material_override as StandardMaterial3D
            check(a.albedo_color==b.albedo_color and a.roughness==b.roughness and a.metallic==b.metallic and a.albedo_texture==b.albedo_texture and a.roughness_texture==b.roughness_texture and a.transparency==b.transparency,"preserve original materials")
        check(count==8 and triangles==136,"bounded high-detail geometry cost")
        _surface_fit(after)
        var hatch:=after.get_node("Airframe/Wing_1/V1103_ServiceHatch") as MeshInstance3D
        check(hatch.mesh.get_faces().size()/3==32,"closed economical ring")
        var wing:=hatch.get_parent() as Node3D
        check(Art.pose(after,"destroy",1.0,4) and not (wing.get_node("OuterWing") as Node3D).visible and hatch.visible,"hatch stays on surviving inner wing")
        check(Art.pose(after,"idle",0.0,0) and (wing.get_node("OuterWing") as Node3D).visible and wing.rotation.is_zero_approx(),"reversible damage with new details")
        before.free()
        after.free()

func _run() -> void:
    _tactical_parity()
    _satin_parity()
    _panel_parity()
    for faction in range(-1,8):
        var low: int=variant(faction,6)
        var medium: int=variant(faction,8)
        var high: int=variant(faction,13)
        print("A08 TOTAL TRIANGLES faction=",faction," low=",low," medium=",medium," high=",high)
        check(low<medium and medium<high and high<4500,"LOD budget order")
    var legacy:Node3D=Art.build(0,13,false)
    var refined:Node3D=Art.build(0,13,true,true,true,false)
    var legacy_count:int=legacy.find_children("*","MeshInstance3D",true,false).size()
    var previous:Node3D=Art.build(0,13,true,false)
    check(previous.find_children("*","MeshInstance3D",true,false).size()==legacy_count+13,"preserve thirteen V1.10 parts")
    check(refined.find_children("*","MeshInstance3D",true,false).size()==legacy_count+19,"bounded six additional V1.10.1 parts")
    check(not previous.has_meta(Finish.REAR_FLAG) and refined.has_meta(Finish.REAR_FLAG),"independent rear finish switch")
    _surface_fit(previous)
    for side in [-1,1]:
        var liner:=refined.get_node("Airframe/Nacelle_%d/V1101_ExhaustLiner"%side) as MeshInstance3D
        check(liner.mesh.get_faces().size()/3==96 and liner.mesh.get_aabb().size.z<=0.021,"closed shallow exhaust liner budget")
        check(liner.mesh.get_aabb().position.z<0.89 and liner.mesh.get_aabb().end.z>0.89,"liner overlaps original exhaust face")
    previous.free()
    check(not legacy.has_meta(Finish.FLAG) and refined.has_meta(Finish.FLAG),"actual baseline and revised model")
    _surface_fit(refined)
    legacy.free()
    refined.free()
    var a: Node3D=Art.build(0,13)
    var b: Node3D=Art.build(1,13)
    var am := a.get_node("Airframe/Wing_1/WingShell") as MeshInstance3D
    var bm := b.get_node("Airframe/Wing_1/WingShell") as MeshInstance3D
    check(am.mesh==bm.mesh and am.material_override!=bm.material_override,"shared mesh, isolated material")
    check(Art.repaint(a,5) and (bm.material_override as StandardMaterial3D).albedo_color.is_equal_approx(Style.faction_color(1)),"isolated repaint")
    check(Art.cached_lofts()<=Art.MAX_SHARED_LOFTS,"bounded cache")
    a.free()
    b.free()
    var view := SubViewport.new()
    view.size=Vector2i(900,650)
    view.own_world_3d=true
    view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    root.add_child(view)
    var world := WorldEnvironment.new()
    var env := Environment.new()
    env.background_mode=Environment.BG_COLOR
    env.background_color=Color("#253743")
    env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color=Color("#d6e5ef")
    env.ambient_light_energy=0.76
    world.environment=env
    view.add_child(world)
    var light := DirectionalLight3D.new()
    light.rotation_degrees=Vector3(-52,-35,0)
    light.light_energy=1.2
    view.add_child(light)
    var camera := Camera3D.new()
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.size=4.45
    view.add_child(camera)
    camera.current=true
    var folder: String=ProjectSettings.globalize_path("res://build/qa/a08-v1")
    check(DirAccess.make_dir_recursive_absolute(folder)==OK,"capture directory")
    var model: Node3D=Art.build(0,13)
    view.add_child(model)
    for i in range(6):
        var yaw: float=PI*0.25+TAU*float(i%4)/4.0
        camera.position=Vector3(sin(yaw)*6.0,-3.8 if i==4 else (6.3 if i==5 else 3.4),cos(yaw)*6.0)
        camera.look_at(Vector3.ZERO)
        await capture(view,folder+"/a08_view_%d.png"%i)
    camera.position=Vector3(4.4,5.0,5.0)
    camera.look_at(Vector3.ZERO)
    await capture(view,folder+"/a08_damage_0.png")
    for stage in [1,2,3,4]:
        Art.pose(model,"idle",0.35,stage)
        await capture(view,folder+"/a08_damage_%d.png"%stage)
    camera.position=Vector3(3,-4,-5)
    camera.look_at(Vector3.ZERO)
    Art.pose(model,"attack",0.5,0)
    await capture(view,folder+"/a08_bay_open.png")
    camera.position=Vector3(-4.0,4.0,-5.0)
    camera.look_at(Vector3.ZERO)
    Art.pose(model,"idle",0.0,1)
    await capture(view,folder+"/a08_impact_rest.png")
    Art.pose(model,"impact",0.3,1)
    await capture(view,folder+"/a08_impact.png")
    # Close-up on genuine surfaces, not a separately built inspection model.
    Art.pose(model,"idle",0.0,0)
    camera.position=Vector3(2.5,1.8,-4.0)
    camera.look_at(Vector3(0,0.13,-0.70))
    camera.size=2.25
    await capture(view,folder+"/a08_macro_nose.png")
    camera.position=Vector3(2.6,1.5,4.0)
    camera.look_at(Vector3(0,0.0,0.80))
    camera.size=2.4
    await capture(view,folder+"/a08_macro_engine.png")
    camera.position=Vector3(0,-4.0,-0.7)
    camera.look_at(Vector3(0,-0.27,0.12),Vector3.FORWARD)
    camera.size=2.0
    var under := DirectionalLight3D.new()
    under.rotation_degrees=Vector3(65,25,0)
    under.light_energy=0.8
    view.add_child(under)
    Art.pose(model,"attack",0.5,0)
    await capture(view,folder+"/a08_macro_bay.png")
    under.free()
    model.free()
    camera.size=4.45
    camera.position=Vector3(4,4,-6)
    camera.look_at(Vector3.ZERO)
    for faction in range(8):
        model=Art.build(faction,8)
        view.add_child(model)
        await capture(view,folder+"/a08_faction_%d.png"%faction)
        model.free()
    # Same lighting/camera: baseline and candidate on actual model build.
    for i in range(4):
        var points:Array[Vector3]=[Vector3(4,4,-6),Vector3(2.5,1.8,-4),Vector3(2.6,1.5,4),Vector3(3.5,5.0,2)]
        var centers:Array[Vector3]=[Vector3.ZERO,Vector3(0,0.13,-0.70),Vector3(0,0,0.80),Vector3(0,0.12,0.1)]
        camera.position=points[i]
        camera.look_at(centers[i])
        camera.size=4.45 if i==0 else 2.4
        for enabled in [false,true]:
            model=Art.build(0,13,enabled,true,false)
            view.add_child(model)
            await capture(view,folder+"/a08_finish_%d_%s.png"%[i,"new" if enabled else "old"])
            model.free()
    for i in range(2):
        camera.position=Vector3(-3.1,1.8,5.0) if i==0 else Vector3(3.0,8.0,-2.0)
        camera.look_at(Vector3(0,0,0.8) if i==0 else Vector3.ZERO)
        camera.size=2.6 if i==0 else 4.45
        for enabled in [false,true]:
            model=Art.build(0,13,true,enabled,false)
            view.add_child(model)
            await capture(view,folder+"/a08_rear_%d_%s.png"%[i,"new" if enabled else "old"])
            model.free()
    # Compare exact V1.10.1 and V1.10.2 material-only finish.
    for i in range(2):
        camera.position=Vector3(4,4,-6) if i==0 else Vector3(3,8,-2)
        camera.look_at(Vector3.ZERO)
        camera.size=4.45
        for enabled in [false,true]:
            model=Art.build(0,13,true,true,enabled,false)
            view.add_child(model)
            await capture(view,folder+"/a08_satin_%d_%s.png"%[i,"new" if enabled else "old"])
            model.free()
    # Same view and lighting: exact V1.10.2 versus V1.10.3.
    for i in range(3):
        var eyes:Array[Vector3]=[Vector3(4,4,-6),Vector3(2.4,4.2,1.0),Vector3(3,8,-2)]
        camera.position=eyes[i]
        camera.look_at(Vector3(0.9,0.08,0.44) if i==1 else Vector3.ZERO)
        camera.size=2.25 if i==1 else 4.45
        for enabled in [false,true]:
            model=Art.build(0,13,true,true,true,enabled)
            view.add_child(model)
            await capture(view,folder+"/a08_panel_%d_%s.png"%[i,"new" if enabled else "old"])
            model.free()
    view.queue_free()
    if failures==0:
        print("PASS A08 V1: 27 variants, closed meshes, reversible actions and 47 native renders")
    quit(0 if failures==0 else 1)

func capture(view: SubViewport, path: String) -> void:
    await process_frame
    await process_frame
    await RenderingServer.frame_post_draw
    var img: Image=view.get_texture().get_image()
    check(img!=null and not img.is_empty(),"real framebuffer")
    if img!=null and not img.is_empty():
        check(img.save_png(path)==OK,"save framebuffer")
