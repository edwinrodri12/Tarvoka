extends SceneTree

const Models = preload("res://scripts/ui/UnitModels3D.gd")
const Arsenal = preload("res://scripts/core/ModernArsenal.gd")
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Identity = preload("res://scripts/ui/FactionIdentity.gd")
const OUT = "res://build/qa/a07-v3"
var failures: int = 0
var captures: int = 0

func check(ok: bool, message: String) -> void:
    if not ok:
        failures += 1
        push_error("A07 QA: "+message)

func _initialize() -> void:
    call_deferred("_run")

# Exact snapped edge inventory plus consistently exterior-facing Godot triangles.
func _closed_clockwise(mesh: Mesh) -> bool:
    var vertices: PackedVector3Array = mesh.get_faces()
    if vertices.size()<12 or vertices.size()%3!=0:
        return false
    var edges: Dictionary = {}
    var volume: float = 0.0
    for i in range(0,vertices.size(),3):
        var a: Vector3 = vertices[i]
        var b: Vector3 = vertices[i+1]
        var c: Vector3 = vertices[i+2]
        if (b-a).cross(c-a).length_squared()<0.000000000001:
            return false
        volume += a.dot(b.cross(c))/6.0
        for pair in [[a,b],[b,c],[c,a]]:
            var u: Vector3 = pair[0]
            var v: Vector3 = pair[1]
            var su: String = str(u.snapped(Vector3.ONE*0.00001))
            var sv: String = str(v.snapped(Vector3.ONE*0.00001))
            var key: String = su+"|"+sv if su<sv else sv+"|"+su
            var orientation: int = 1 if su<sv else -1
            var previous: Vector2i = edges.get(key,Vector2i.ZERO)
            edges[key] = previous+Vector2i(1,orientation)
    if volume>=-0.000001:
        return false
    for count in edges.values():
        if count!=Vector2i(2,0):
            return false
    return true

# Read the highest actual fracture triangle above the plume pole in XZ.
# Vertical side triangles are ignored, and the top is interpolated.
func _fracture_top_at(mesh: Mesh, point: Vector3) -> float:
    var vertices: PackedVector3Array=mesh.get_faces()
    var highest: float=-INF
    var p:=Vector2(point.x,point.z)
    for i in range(0,vertices.size(),3):
        var a:=Vector2(vertices[i].x,vertices[i].z)
        var b:=Vector2(vertices[i+1].x,vertices[i+1].z)
        var c:=Vector2(vertices[i+2].x,vertices[i+2].z)
        var det: float=(b-a).cross(c-a)
        if absf(det)<0.000001:
            continue
        var u: float=(p-a).cross(c-a)/det
        var v: float=(b-a).cross(p-a)/det
        if u>=-0.00001 and v>=-0.00001 and u+v<=1.00001:
            highest=maxf(highest,vertices[i].y+u*(vertices[i+1].y-vertices[i].y)+v*(vertices[i+2].y-vertices[i].y))
    return highest

# Flat-base effects at every LOD must intersect the actual surviving
# wing without extending below it. At least one cap vertex contacts the
# wing; other vertices can be above the uneven fracture surface.
func _fracture_base_contact(effect: MeshInstance3D, fracture: Mesh) -> bool:
    if effect==null or effect.mesh==null:
        return false
    var contact: bool=false
    for vertex in effect.mesh.get_faces():
        if vertex.z > -0.49:
            continue
        var point: Vector3=effect.transform*vertex
        if point.y<0.649:
            return false
        var surface: float=_fracture_top_at(fracture,point)
        contact=contact or (is_finite(surface) and point.y<=surface+0.001)
    return contact

# Sample the actual sealed mesh in local coordinates, not its AABB.
# A skew ray avoids regular ring edges; accept both face orientations.
func _smoke_contains(vertices: PackedVector3Array, point: Vector3) -> bool:
    var ray:=Vector3(1.0,0.123,0.067)
    var hits: int=0
    for i in range(0,vertices.size(),3):
        var a: Vector3=vertices[i]
        var e: Vector3=vertices[i+1]-a
        var f: Vector3=vertices[i+2]-a
        var v: Vector3=ray.cross(f)
        var det: float=e.dot(v)
        if absf(det)<0.0000001:
            continue
        var q: Vector3=point-a
        var u: float=q.dot(v)/det
        if u<0.0 or u>1.0:
            continue
        var w: Vector3=q.cross(e)
        var b: float=ray.dot(w)/det
        if b<0.0 or u+b>1.0:
            continue
        if f.dot(w)/det>0.0000001:
            hits+=1
    return hits%2==1

func _smoke_shared_probes(first: MeshInstance3D, second: MeshInstance3D) -> int:
    var faces: PackedVector3Array=first.mesh.get_faces()
    var inv_a: Transform3D=first.transform.affine_inverse()
    var inv_b: Transform3D=second.transform.affine_inverse()
    var shared: int=0
    for i in range(1,10):
        var probe: Vector3=first.position.lerp(second.position,float(i)/10.0)
        if _smoke_contains(faces,inv_a*probe) and _smoke_contains(faces,inv_b*probe):
            shared+=1
    return shared

func _visible(rig: Node3D, name_: String) -> bool:
    var part := rig.get_node_or_null(name_) as Node3D
    return part!=null and part.visible

func _render(vp: SubViewport, filename: String) -> Image:
    await process_frame
    await process_frame
    await process_frame
    var shot: Image = vp.get_texture().get_image()
    check(shot!=null and not shot.is_empty(),"render exists: "+filename)
    if shot==null or shot.is_empty():
        return null
    var background: Color = shot.get_pixel(10,10)
    var colors: Dictionary = {}
    var foreground: int = 0
    for y in range(40,shot.get_height()-40,12):
        for x in range(40,shot.get_width()-40,12):
            var px: Color = shot.get_pixel(x,y)
            if absf(px.r-background.r)+absf(px.g-background.g)+absf(px.b-background.b)>0.18:
                foreground += 1
                colors["%d-%d-%d"%[int(px.r*12.0),int(px.g*12.0),int(px.b*12.0)]]=true
    check(foreground>35 and colors.size()>5,"real nonblank shaded geometry: "+filename)
    if shot.save_png(OUT+"/"+filename+".png")==OK:
        captures+=1
    else:
        check(false,"save render "+filename)
    return shot

# A visible state cannot be certified solely from MeshInstance.visible.
# V3.1 D2 and D3 produced byte-identical real captures despite passing
# geometry checks; require distinct actual pixels and visible fire.
func _changed_pixels(previous: Image, current: Image) -> int:
    if previous==null or current==null or previous.get_size()!=current.get_size():
        return 0
    var count: int=0
    for y in range(0,current.get_height(),2):
        for x in range(0,current.get_width(),2):
            var a: Color=previous.get_pixel(x,y)
            var b: Color=current.get_pixel(x,y)
            if maxf(absf(a.r-b.r),maxf(absf(a.g-b.g),absf(a.b-b.b)))>0.04:
                count+=1
    return count

func _patch_luminance(image: Image, center: Vector2i) -> float:
    if image==null:
        return 0.0
    var sum: float=0.0
    var count: int=0
    for y in range(center.y-3,center.y+4):
        for x in range(center.x-3,center.x+4):
            if x<0 or y<0 or x>=image.get_width() or y>=image.get_height():
                continue
            var p: Color=image.get_pixel(x,y)
            sum+=p.r*0.2126+p.g*0.7152+p.b*0.0722
            count+=1
    return sum/maxf(1.0,float(count))

func _warm_pixels(image: Image) -> int:
    if image==null:
        return 0
    var count: int=0
    for y in range(0,image.get_height(),2):
        for x in range(0,image.get_width(),2):
            var p: Color=image.get_pixel(x,y)
            if p.r>0.45 and p.r>p.g*1.2 and p.g>p.b*1.15:
                count+=1
    return count

func _visible_triangles(model: Node3D) -> int:
    var triangles: int=0
    for node in model.find_children("*","MeshInstance3D",true,false):
        var part:=node as MeshInstance3D
        if part.mesh!=null and part.visible:
            triangles+=int(part.mesh.get_faces().size()/3.0)
    return triangles

func _check_live_battle() -> void:
    var parent:=Node3D.new()
    var state: Dictionary={"units":[]}
    state[Identity.STATE_FIELD]={"0":"dominio_turquesa","1":"orden_onix"}
    var cells: Dictionary={}
    for i in range(12):
        var cell:=Vector2i(i,0)
        var unit: Dictionary=Roles.make_unit("A07-%d"%i,0,cell,"fighter")
        if i==10:
            unit["hp"]=2
        state["units"].append(unit)
        cells[cell]={"kind":"plain","seen":true,"visible":true}
    # A ground unit may coexist on the same cell without changing air altitude.
    state["units"].append(Roles.make_unit("A07-ground",0,Vector2i.ZERO,"line"))
    var hidden_cell:=Vector2i(12,0)
    state["units"].append(Roles.make_unit("A07-hidden",1,hidden_cell,"fighter"))
    cells[hidden_cell]={"kind":"plain","seen":true,"visible":false}
    var dead_cell:=Vector2i(13,0)
    var dead: Dictionary=Roles.make_unit("A07-dead",0,dead_cell,"fighter")
    dead["hp"]=0
    state["units"].append(dead)
    cells[dead_cell]={"kind":"plain","seen":true,"visible":true}
    var original: Dictionary=state.duplicate(true)
    var stats: Dictionary=Terrain._make_units(parent,state,cells,"A07-0",0)
    check(int(stats.get("fighter_visible",0))==12 and int(stats.get("fighter_lod8",0))==8,
        "all visible fighters use native geometry with exactly eight LOD8 slots")
    check(int(stats.get("hidden_enemies",0))==1,"hidden air enemy excluded")
    check(not parent.has_node("Unidad3D_A07-hidden") and not parent.has_node("Unidad3D_A07-dead"),
        "hidden and destroyed units never instantiated")
    var hero:=parent.get_node_or_null("Unidad3D_A07-0") as Node3D
    var fleet:=parent.get_node_or_null("Unidad3D_A07-10") as Node3D
    var ground:=parent.get_node_or_null("Unidad3D_A07-ground") as Node3D
    check(hero!=null and fleet!=null and ground!=null,"real air and ground geometry")
    if hero!=null and fleet!=null and ground!=null:
        check(int(hero.get_meta("fighter_art_lod",0))==8 and int(fleet.get_meta("fighter_art_lod",0))==6,
            "real factory LOD8/6 mapping")
        check(Models.fighter_damage_stage(fleet)==3,"HP2 maps to D3, not destroyed")
        Models.set_fighter_damage(fleet,0)
        check(_visible_triangles(fleet)<_visible_triangles(hero),"fleet lower geometry at equal D0")
        Models.set_fighter_damage(fleet,3)
        check(int(hero.get_meta("tarvoka_fighter_visual_faction",-1))==6 and
            int(hero.get_meta("faction",-1))==0,"selected art faction distinct from logical side")
        check(bool(hero.get_meta("selected",false)) and str(hero.get_meta("visual_layer",""))=="air",
            "selection and air layer preserved")
        check(hero.scale.is_equal_approx(Vector3.ONE*0.50) and
            hero.position.y>ground.position.y+1.5,"fits grid and remains above ground layer")
        check(hero.position.is_equal_approx(Terrain.world_at(Vector2i.ZERO)+
            Vector3(0,Terrain.height_at(cells,Vector2i.ZERO)+2.45,0)),"existing altitude contract")
        print("A07 tactical triangle count: LOD8=",_visible_triangles(hero)," LOD6 D3=",_visible_triangles(fleet))
    check(state==original,"read-only tactical state")
    parent.free()

func _check_immutable_cache() -> void:
    for lod in [6,8,13]:
        var first: Node3D=Models.build("fighter",0,true,lod)
        var second: Node3D=Models.build("fighter",7,true,lod)
        check(first!=null and second!=null,"cache test real aircraft")
        if first==null or second==null:
            if first!=null:
                first.free()
            if second!=null:
                second.free()
            continue
        var first_hull:=first.find_child("FighterV1_Fuselaje",true,false) as MeshInstance3D
        var second_hull:=second.find_child("FighterV1_Fuselaje",true,false) as MeshInstance3D
        var first_mark:=first.find_child("FaccionFighterFranja1",true,false) as MeshInstance3D
        var second_mark:=second.find_child("FaccionFighterFranja1",true,false) as MeshInstance3D
        check(first_hull!=null and second_hull!=null and first_mark!=null and second_mark!=null,
            "cached real hull and paint surfaces")
        if first_hull!=null and second_hull!=null and first_mark!=null and second_mark!=null:
            check(first_hull.mesh==second_hull.mesh and first_mark.mesh==second_mark.mesh,
                "same immutable GPU geometry, separate aircraft")
            var a:=first_hull.material_override as StandardMaterial3D
            var b:=second_hull.material_override as StandardMaterial3D
            var paint:=second_mark.material_override as StandardMaterial3D
            var before: Color=b.albedo_color
            var original_livery: Color=paint.albedo_color
            check(a!=b and first_mark.material_override!=second_mark.material_override,
                "never share mutable materials")
            check(a.albedo_texture==b.albedo_texture and (a.albedo_texture!=null)==(lod>=8),
                "one shared immutable surface texture for detailed LODs only")
            if a.albedo_texture!=null:
                var grain: Image=a.albedo_texture.get_image()
                check(grain!=null and grain.get_size()==Vector2i(64,64) and grain.has_mipmaps() and
                    a.uv1_triplanar and a.texture_filter==BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS,
                    "bounded mipmapped PBR texture")
            Models.set_fighter_damage(first,4)
            Models.apply_faction_palette(first,3)
            check(b.albedo_color.is_equal_approx(before) and paint.albedo_color.is_equal_approx(original_livery) and
                Models.fighter_damage_stage(second)==0,"damage and faction cannot leak to second plane")
            Models.set_fighter_damage(first,0)
            check(first_hull.mesh==second_hull.mesh and a.albedo_color.is_equal_approx(before),
                "repair keeps shared immutable geometry")
        var cache_size: int=Models.fighter_cached_mesh_count()
        for faction in range(8):
            var again: Node3D=Models.build("fighter",faction,true,lod)
            check(again!=null,"repeated faction build")
            if again!=null:
                again.free()
        check(Models.fighter_cached_mesh_count()==cache_size,"repeated rebuilds do not grow cache")
        first.free()
        second.free()
    check(Models.fighter_cached_mesh_count()>0 and Models.fighter_cached_mesh_count()<=Models.FIGHTER_MESH_CACHE_LIMIT,
        "finite A07 immutable mesh resource budget")
    print("A07 immutable ArrayMesh cache count: ",Models.fighter_cached_mesh_count())

func _run() -> void:
    _check_live_battle()
    _check_immutable_cache()
    check(Arsenal.code("fighter")=="A07" and Arsenal.code("uav_recon")=="A01",
        "existing tactical identities remain distinct")
    var profile: Dictionary=Arsenal.profile("fighter")
    check(str(profile.get("domain",""))=="air" and int(profile.get("cost",0))==1000 and
        int(profile.get("attack",0))==9,"existing A07 tactical values unchanged")
    var render: bool=DisplayServer.get_name()!="headless"
    var vp: SubViewport = null
    var camera: Camera3D = null
    if render:
        check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))==OK,
            "render directory")
        vp=SubViewport.new()
        vp.size=Vector2i(960,680)
        vp.own_world_3d=true
        vp.render_target_update_mode=SubViewport.UPDATE_ALWAYS
        root.add_child(vp)
        var world:=WorldEnvironment.new()
        var env:=Environment.new()
        env.background_mode=Environment.BG_COLOR
        env.background_color=Color("#172b3a")
        env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
        env.ambient_light_color=Color("#e9f2fa")
        env.ambient_light_energy=0.72
        world.environment=env
        vp.add_child(world)
        var sun:=DirectionalLight3D.new()
        sun.rotation_degrees=Vector3(-45,-35,0)
        sun.light_energy=2.0
        vp.add_child(sun)
        camera=Camera3D.new()
        camera.projection=Camera3D.PROJECTION_ORTHOGONAL
        camera.size=4.6
        camera.position=Vector3(4.8,3.4,-5.5)
        vp.add_child(camera)
        camera.look_at(Vector3(0,0.48,0),Vector3.UP)
        camera.current=true
    var paint_colors: Dictionary={}
    var flat_wing_meshes: Dictionary={}
    var legacy_smoke_mesh: Mesh=null
    var legacy_impact_mesh: Mesh=null
    var legacy_wreck_mesh: Mesh=null
    for faction in range(8):
        var counts: Array[int] = []
        for lod in [6,8,13]:
            var model: Node3D = Models.build("fighter",faction,true,lod)
            check(model!=null,"factory must return a model")
            if model==null:
                continue
            if render:
                vp.add_child(model)
            check(model.get_meta("fighter_art_revision","")=="V3 candidate" and
                model.get_meta("fighter_fx_revision","")=="3.1" and
                model.get_meta("fighter_surface_revision","")=="3.2","native V3.2 candidate selected")
            var rig := model.get_node_or_null("FighterAirframe") as Node3D
            check(rig!=null,"independent visual rig")
            if rig==null:
                model.free()
                continue
            var base_transform: Transform3D = model.transform
            var paint: int = 0
            var triangles: int = 0
            var visible_triangles: int = 0
            for node in model.find_children("*","MeshInstance3D",true,false):
                var part := node as MeshInstance3D
                if part.mesh==null:
                    check(false,"missing mesh "+str(part.name))
                    continue
                var count: int = int(part.mesh.get_faces().size()/3.0)
                triangles += count
                if part.visible:
                    visible_triangles+=count
                var mat := part.material_override as StandardMaterial3D
                check(mat!=null and mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"opaque material "+str(part.name))
                if part.mesh is ArrayMesh:
                    check(_closed_clockwise(part.mesh),"closed exterior "+str(part.name))
                if str(part.name).begins_with("Faccion"):
                    paint += 1
                    check(part.mesh is ArrayMesh,"conformal solid faction panel")
                    if mat!=null:
                        var secondary: bool=str(part.name).begins_with("FaccionFighterVentral") or str(part.name).begins_with("FaccionFighterDerivaInterior") or str(part.name).begins_with("FaccionFighterEspina")
                        var pigment: Color=Models.faction_paint_color(faction)
                        check(mat.albedo_color.is_equal_approx(pigment.darkened(0.31) if secondary else pigment),"hierarchical faction pigment")
                        check(is_equal_approx(mat.metallic,0.16 if secondary else 0.22) and
                            is_equal_approx(mat.roughness,0.79 if secondary else 0.74) and
                            is_equal_approx(mat.metallic_specular,0.28),"satin enamel PBR preserved through repaint")
                        check((mat.albedo_texture!=null)==(lod>=8) and mat.albedo_texture==mat.roughness_texture,
                            "shared mipmapped enamel finish at detailed LOD")
                        if not secondary:
                            paint_colors[mat.albedo_color.to_html()]=true
            check(paint==(14 if lod>=8 else 8),"broad body livery plus detailed existing enamel")
            check(model.get_meta("fighter_ventral_finish_revision","")=="3.7","V3.7 ventral finish selected")
            check(model.get_meta("fighter_dorsal_finish_revision","")=="3.8","V3.8 dorsal finish selected")
            check(model.get_meta("fighter_optical_finish_revision","")=="3.9","V3.9 optical finish selected")
            check(model.get_meta("fighter_microfinish_revision","")=="3.10","V3.10 microfinish selected")
            check(model.get_meta("fighter_smoke_finish_revision","")=="3.11","V3.11 smoke finish selected")
            check(model.get_meta("fighter_damage_finish_revision","")=="3.12","V3.12 damage finish selected")
            check(model.get_meta("fighter_livery_finish_revision","")=="3.13","V3.13 readable livery selected")
            check(model.get_meta("fighter_faction_art_revision","")=="3.14","V3.14 faction art selected")
            check(model.get_meta("fighter_satin_art_revision","")=="3.15","V3.15 satin art selected")
            check(model.get_meta("fighter_mechanical_finish_revision","")=="3.16","V3.16 mechanical finish selected")
            check(model.get_meta("fighter_dorsal_identity_revision","")=="3.17","V3.17 body livery selected")
            check(model.get_meta("fighter_wing_service_revision","")=="3.18","V3.18 fitted wing service selected")
            check(model.get_meta("fighter_radome_fin_revision","")=="3.19","V3.19 radome and fin edges selected")
            check(model.get_meta("fighter_aft_spine_revision","")=="3.20","V3.20 aft service spine selected")
            check(model.get_meta("fighter_flap_finish_revision","")=="3.21","V3.21 segmented moving control surfaces selected")
            check(model.get_meta("fighter_exhaust_finish_revision","")=="3.22","V3.22 recessed throttle lining selected")
            check(model.get_meta("fighter_canopy_finish_revision","")=="3.23","V3.23 two-tone fitted canopy finish selected")
            check(model.get_meta("fighter_wing_profile_revision","")=="3.24","V3.24 tapered wing edge selected")
            for spec in [["FighterAftSpineSeal",0.12,0.90,1.027,0.985],["FighterAftSpineLid",0.22,0.78,1.065,1.019]]:
                var aft:=rig.get_node_or_null(str(spec[0])) as MeshInstance3D
                check((aft!=null)==(lod>=8),"aft service spine follows detailed LOD")
                if aft!=null:
                    check(aft.mesh is ArrayMesh and aft.mesh.get_faces().size()==(20 if lod==13 else 12)*3,
                        "closed aft service skin")
                    # Compare actual mesh positions directly against independently
                    # reconstructed polygon stations, not a derived ellipse ratio.
                    # Both directions must match; no missing/extra ring vertices.
                    var ring_sides: int=16 if lod==13 else 10
                    var expected: Array[Vector3]=[]
                    for scale_ in [float(spec[3]),float(spec[4])]:
                        for t_ in [float(spec[1]),float(spec[2])]:
                            var t: float=t_
                            for j in range(int(floor(float(ring_sides)*0.25-0.5)),int(ceil(float(ring_sides)*0.25+0.5))+1):
                                var theta: float=TAU*float(j)/float(ring_sides)
                                expected.append(Vector3(cos(theta)*lerpf(0.35,0.27,t)*float(scale_),
                                    0.67+sin(theta)*lerpf(0.19,0.15,t)*float(scale_),lerpf(1.53,1.88,t)))
                    var actual: PackedVector3Array=aft.mesh.get_faces()
                    var max_error: float=0.0
                    for vertex in actual:
                        var nearest: float=INF
                        for point in expected:
                            nearest=minf(nearest,vertex.distance_to(point))
                        max_error=maxf(max_error,nearest)
                    for point in expected:
                        var nearest: float=INF
                        for vertex in actual:
                            nearest=minf(nearest,point.distance_to(vertex))
                        max_error=maxf(max_error,nearest)
                    print("A07 aft fit lod%d %s max position error: %.8f"%[lod,spec[0],max_error])
                    check(max_error<0.001,"aft skin vertices match both authored ring layers: %s LOD%d max error %.8f"%[spec[0],lod,max_error])
                    var bounds: AABB=aft.mesh.get_aabb()
                    check(bounds.position.x> -0.14 and bounds.end.x<0.14 and bounds.position.y>0.80 and
                        bounds.end.z<1.846 and bounds.position.z>1.571,"aft skin remains inside twin fin clearance")
            var radome:=rig.get_node_or_null("FighterRadome") as MeshInstance3D
            check(radome!=null and radome.mesh is ArrayMesh,"closed forward ceramic radome")
            if radome!=null:
                var radome_mat:=radome.material_override as StandardMaterial3D
                check(radome.mesh.get_faces().size()==(4*(16 if lod==13 else (10 if lod>=8 else 8))-4)*3 and
                    radome_mat!=null and radome_mat.albedo_color.is_equal_approx(Color("#35434b")) and
                    is_equal_approx(radome_mat.metallic,0.06) and is_equal_approx(radome_mat.roughness,0.89),
                    "actual separate matte radome mesh and finish")
                for vertex in radome.mesh.get_faces():
                    check(vertex.z>=-2.4321 and vertex.z<=-2.0199,"radome ends before broad nose enamel")
            var hull:=rig.get_node_or_null("FighterV1_Fuselaje") as MeshInstance3D
            var glazing:=rig.get_node_or_null("FighterV1_Cabina") as MeshInstance3D
            var band:=rig.get_node_or_null("FighterCanopyFrameFront") as MeshInstance3D
            check(hull!=null and glazing!=null and band!=null and band.mesh is ArrayMesh,
                "sealed conformal canopy frame")
            check((rig.get_node_or_null("FighterCanopyFrameRear")!=null)==(lod==13),"extra hero canopy frame only")
            for label in ["FighterWindshield","FighterCanopyFairing"]:
                var optical:=rig.get_node_or_null(label) as MeshInstance3D
                check((optical!=null)==(lod>=8),"canopy finish follows detailed LOD")
                if optical!=null:
                    var optical_sides: int=16 if lod==13 else 10
                    var is_fairing: bool=label=="FighterCanopyFairing"
                    var actual: PackedVector3Array=optical.mesh.get_faces()
                    var expected_triangles: int=6*optical_sides-4 if is_fairing else 4*optical_sides+4
                    check(optical.mesh is ArrayMesh and actual.size()==expected_triangles*3,
                        "closed fitted canopy volume")
                    var optical_mat:=optical.material_override as StandardMaterial3D
                    check(optical_mat!=null and optical_mat.albedo_color.is_equal_approx(Color("#78858e" if is_fairing else "#42677b")) and
                        is_equal_approx(optical_mat.roughness,0.71 if is_fairing else 0.36) and not optical_mat.emission_enabled,
                        "separate optical or satin fairing material")
                    var expected: Array[Vector3]=[]
                    if is_fairing:
                        # Test both the authored closed volume and its actual
                        # clearance above the polygonal fuselage crown.
                        for section in [Vector4(-0.216,0.20,0.953,0.101),Vector4(-0.075,0.22,0.948,0.110),Vector4(0.12,0.145,0.920,0.075)]:
                            var crown: float=-INF
                            var floor_y: float=INF
                            for j in range(optical_sides):
                                var theta: float=TAU*float(j)/float(optical_sides)
                                expected.append(Vector3(cos(theta)*section.y,section.z+sin(theta)*section.w,section.x))
                            for vertex in actual:
                                if absf(vertex.z-section.x)<0.001:
                                    crown=maxf(crown,vertex.y)
                                    floor_y=minf(floor_y,vertex.y)
                            var hull_t: float=(section.x+0.68)/0.83
                            var hull_crown: float=lerpf(0.75,0.71,hull_t)+lerpf(0.29,0.27,hull_t)
                            check(crown>hull_crown+0.006 and floor_y<hull_crown-0.08,
                                "fairing crown exposed and base embedded at every station")
                    else:
                        var front:=Vector4(-1.34,0.075,0.93,0.035)
                        var rear:=Vector4(-1.03,0.21,0.98,0.15)
                        for scale_ in [1.025,0.985]:
                            for t in [0.04,0.82]:
                                for j in range(int(optical_sides/2.0)+1):
                                    var theta: float=TAU*float(j)/float(optical_sides)
                                    expected.append(Vector3(cos(theta)*lerpf(front.y,rear.y,t)*float(scale_),
                                        lerpf(front.z,rear.z,t)+sin(theta)*lerpf(front.w,rear.w,t)*float(scale_),lerpf(front.x,rear.x,t)))
                    var max_fit: float=0.0
                    for vertex in actual:
                        var nearest: float=INF
                        for point in expected:
                            nearest=minf(nearest,vertex.distance_to(point))
                        max_fit=maxf(max_fit,nearest)
                    for point in expected:
                        var nearest: float=INF
                        for vertex in actual:
                            nearest=minf(nearest,point.distance_to(vertex))
                        max_fit=maxf(max_fit,nearest)
                    print("A07 canopy fit lod%d %s max position error: %.8f"%[lod,label,max_fit])
                    check(max_fit<0.001,"canopy vertices match authored geometry")
            var belly:=rig.get_node_or_null("FighterBellyAccess") as MeshInstance3D
            check(belly!=null and belly.mesh is ArrayMesh,"sealed underside detail")
            if belly!=null and belly.material_override is StandardMaterial3D:
                var belly_mat:=belly.material_override as StandardMaterial3D
                check(belly_mat.albedo_color.is_equal_approx(Color("#59666e")) and
                    is_equal_approx(belly_mat.metallic,0.20) and is_equal_approx(belly_mat.roughness,0.68),
                    "ventral access uses readable non-emissive satin finish")
            if hull!=null and glazing!=null and band!=null:
                var metal:=hull.material_override as StandardMaterial3D
                var glass:=glazing.material_override as StandardMaterial3D
                var frame_mat:=band.material_override as StandardMaterial3D
                check(metal!=null and glass!=null and frame_mat!=null and
                    metal.metallic>0.3 and glass.roughness<metal.roughness and
                    frame_mat.metallic>metal.metallic,"separate native PBR materials")
                check(metal!=glass and frame_mat!=glass and frame_mat!=metal,"materials not shared between surfaces")
                check(glass.albedo_color.is_equal_approx(Color("#345263")) and
                    is_equal_approx(glass.metallic,0.18) and is_equal_approx(glass.roughness,0.29) and
                    is_equal_approx(glass.metallic_specular,0.62),"opaque optical coating distinct from painted metal")
            # Art-first phase: record mesh cost, but do not reject a richer sculpt
            # using the previous provisional per-unit performance ceiling.
            check(triangles>0 and visible_triangles>0 and visible_triangles<=triangles,"valid actual geometry counts")
            for label in ["FaccionFighterProa","FaccionFighterLomo"]:
                var crown:=rig.get_node_or_null(label) as MeshInstance3D
                check(crown!=null and crown.mesh is ArrayMesh,"broad curved factory-painted body panel")
                if crown!=null:
                    var area: float=0.0
                    var vertices: PackedVector3Array=crown.mesh.get_faces()
                    for k in range(0,vertices.size(),3):
                        var ab: Vector3=vertices[k+1]-vertices[k]
                        var ac: Vector3=vertices[k+2]-vertices[k]
                        area+=absf(ab.x*ac.z-ab.z*ac.x)*0.25
                    check(area>(0.17 if label=="FaccionFighterLomo" else 0.07),"substantial dorsal paint coverage")
            counts.append(visible_triangles)
            var wing: Node3D=rig.get_node("FighterV1_Ala1") as Node3D
            var flap: Node3D=rig.get_node("FighterFlap1") as Node3D
            var opposite: Node3D=rig.get_node("FighterFlap-1") as Node3D
            check(flap!=null and opposite!=null,"two real hinged control surfaces")
            for side in [-1,1]:
                for spec in [["FighterFinLeading",0.85,1.19],["FighterFinTrailing",1.73,1.51]]:
                    var strip:=rig.get_node_or_null("%s%s"%[spec[0],side]) as MeshInstance3D
                    check((strip!=null)==(lod>=8),"fin edge geometry follows detailed LOD")
                    if strip!=null:
                        check(strip.mesh is ArrayMesh and strip.mesh.get_faces().size()==36,"closed physical fin edge")
                        for vertex in strip.mesh.get_faces():
                            var t: float=(vertex.y-0.66)/0.85
                            var expected_z: float=lerpf(float(spec[1]),float(spec[2]),t)
                            check(t>0.07 and t<0.96 and absf(vertex.z-expected_z)<0.012,
                                "metal fin edge follows actual swept face")
                var sill:=rig.get_node_or_null("FighterCanopySill%s"%side) as MeshInstance3D
                var petals:=rig.get_node_or_null("FighterNozzlePetals%s"%side) as MeshInstance3D
                check((sill!=null)==(lod>=8) and (petals!=null)==(lod>=8),"new optical and exhaust detailing")
                if petals!=null:
                    var sides: int=16 if lod==13 else 10
                    check(petals.mesh.get_faces().size()==36*int(sides/2.0),"separate closed exhaust plates")
                    for vertex in petals.mesh.get_faces():
                        var radius: float=Vector2(vertex.x-float(side)*0.24,vertex.y-0.64).length()
                        check(radius>0.12 and radius<0.16 and vertex.z>=1.834 and vertex.z<=1.949,"exhaust plates leave central aperture open")
                var nose_mark:=rig.get_node_or_null("FaccionFighterMorro%s"%side) as MeshInstance3D
                check(nose_mark!=null and nose_mark.mesh is ArrayMesh,"conformal forward side enamel")
                if nose_mark!=null:
                    check(nose_mark.mesh.get_faces().size()==36,"one closed low-cost nose panel")
                    var nose_sides: int=16 if lod==13 else (10 if lod>=8 else 8)
                    var nose_index: int=1 if nose_sides>=16 else 0
                    if side<0:
                        nose_index=int(nose_sides/2.0)-1-nose_index
                    for vertex in nose_mark.mesh.get_faces():
                        var t: float=(vertex.z+1.35)/0.67
                        var section:=Vector4(-1.35,0.30,0.75,0.22).lerp(Vector4(-0.68,0.43,0.75,0.29),t)
                        var a:=Vector2(cos(TAU*nose_index/nose_sides)*section.y,section.z+sin(TAU*nose_index/nose_sides)*section.w)
                        var b:=Vector2(cos(TAU*(nose_index+1)/nose_sides)*section.y,section.z+sin(TAU*(nose_index+1)/nose_sides)*section.w)
                        var point:=Vector2(vertex.x,vertex.y)
                        var u: float=clampf((point-a).dot(b-a)/(b-a).length_squared(),0.0,1.0)
                        check(t>0.04 and t<0.86 and point.distance_to(a.lerp(b,u))<0.013,
                            "nose stripe follows actual fuselage surface")
                var cover:=rig.get_node_or_null("FighterV1_PanelServicio%s"%side) as MeshInstance3D
                check((cover!=null)==(lod==13),"dorsal service cover only at hero LOD")
                if cover!=null:
                    check(cover.mesh is ArrayMesh and int(cover.mesh.get_faces().size()/3.0)==12,
                        "closed conformal cover replaces box within original triangle budget")
                    var start_angle: float=TAU*float(2 if side>0 else 5)/16.0
                    var end_angle: float=start_angle+TAU/16.0
                    for vertex in cover.mesh.get_faces():
                        var t: float=(vertex.z-0.15)/0.77
                        var section:=Vector4(0.15,0.48,0.71,0.27).lerp(Vector4(0.92,0.44,0.68,0.24),t)
                        var a:=Vector2(cos(start_angle)*section.y,section.z+sin(start_angle)*section.w)
                        var b:=Vector2(cos(end_angle)*section.y,section.z+sin(end_angle)*section.w)
                        var point:=Vector2(vertex.x,vertex.y)
                        var u: float=clampf((point-a).dot(b-a)/(b-a).length_squared(),0.0,1.0)
                        check(t>=0.18 and t<=0.74 and point.distance_to(a.lerp(b,u))<0.015,
                            "cover remains on actual fuselage polygon skin")
                    var cover_mat:=cover.material_override as StandardMaterial3D
                    check(cover_mat!=null and is_equal_approx(cover_mat.metallic,0.26) and
                        is_equal_approx(cover_mat.roughness,0.62),"distinct service cover finish")
                var inner:=rig.get_node_or_null("FaccionFighterDerivaInterior%s"%side) as MeshInstance3D
                var spine:=rig.get_node_or_null("FaccionFighterEspina%s"%side) as MeshInstance3D
                check((inner!=null)==(lod>=8) and (spine!=null)==(lod>=8),"secondary livery only on detailed LODs")
                if inner!=null and spine!=null:
                    check(inner.mesh.get_faces().size()==24 and spine.mesh.get_faces().size()==36,
                        "closed inboard and dorsal details within triangle budget")
                    var fin_a:=Vector3(float(side)*0.27,0.66,0.85)
                    var fin_b:=Vector3(float(side)*0.25,0.66,1.73)
                    var fin_c:=Vector3(float(side)*0.52,1.51,1.51)
                    var fin_u: Vector3=fin_b-fin_a
                    var fin_v: Vector3=fin_c-fin_a
                    var fin_normal: Vector3=fin_u.cross(fin_v).normalized()
                    var denom: float=fin_u.length_squared()*fin_v.length_squared()-pow(fin_u.dot(fin_v),2)
                    for vertex in inner.mesh.get_faces():
                        var relative: Vector3=vertex-fin_a
                        var bu: float=(relative.dot(fin_u)*fin_v.length_squared()-relative.dot(fin_v)*fin_u.dot(fin_v))/denom
                        var bv: float=(relative.dot(fin_v)*fin_u.length_squared()-relative.dot(fin_u)*fin_u.dot(fin_v))/denom
                        check(absf(relative.dot(fin_normal))<0.009 and bu>0.0 and bv>0.0 and bu+bv<1.0,
                            "inboard insignia stays inside actual fin triangle")
                    var ring_sides: int=16 if lod==13 else 10
                    var ring_index: int=int(ring_sides/4.0)-1
                    if side<0:
                        ring_index=int(ring_sides/2.0)-1-ring_index
                    for vertex in spine.mesh.get_faces():
                        var t: float=(vertex.z-0.92)/0.61
                        var section:=Vector4(0.92,0.44,0.68,0.24).lerp(Vector4(1.53,0.35,0.67,0.19),t)
                        var a:=Vector2(cos(TAU*ring_index/ring_sides)*section.y,section.z+sin(TAU*ring_index/ring_sides)*section.w)
                        var b:=Vector2(cos(TAU*(ring_index+1)/ring_sides)*section.y,section.z+sin(TAU*(ring_index+1)/ring_sides)*section.w)
                        var point:=Vector2(vertex.x,vertex.y)
                        var u: float=clampf((point-a).dot(b-a)/(b-a).length_squared(),0.0,1.0)
                        check(t>0.04 and t<0.86 and point.distance_to(a.lerp(b,u))<0.013,
                            "aft dorsal stripe conforms to real hull")
                var main_wing:=rig.get_node_or_null("FighterV1_Ala%s"%side) as MeshInstance3D
                var flap_skin:=rig.get_node_or_null("FighterFlap%s/FighterV3_FlapSkin"%side) as MeshInstance3D
                var hinge:=rig.get_node_or_null("FighterHinge%s"%side) as MeshInstance3D
                if main_wing!=null:
                    var actual: PackedVector3Array=main_wing.mesh.get_faces()
                    check(actual.size()==(60 if lod>=8 else 36),"wing profile mesh triangle contract")
                    if lod==6 and faction==0:
                        flat_wing_meshes[side]=main_wing.mesh
                    var leading_x: float=0.28
                    var inner_x: float=0.28+0.06*1.57/1.83
                    var outer_x: float=1.92-0.12*0.23/0.38
                    var plan: Array[Vector2]=[Vector2(leading_x,-0.79),Vector2(1.92,0.55),
                        Vector2(outer_x,0.78),Vector2(inner_x,0.78)]
                    var expected: Array[Vector3]=[]
                    for layer in range(3):
                        if lod==6 and layer==1:
                            continue
                        for k in range(4):
                            var p: Vector2=plan[k]
                            if lod>=8 and layer!=1 and k<2:
                                var inset: float=(0.10 if k==0 else 0.22) if layer==0 else (0.045 if k==0 else 0.12)
                                p=p.lerp(plan[3-k],inset)
                            var bottom: float=0.65-(p.x-0.28)*0.01/1.64
                            var top: float=0.80-(p.x-0.28)*0.12/1.64
                            expected.append(Vector3(float(side)*p.x,lerpf(bottom,top,float(layer)*0.5),p.y))
                    var max_fit: float=0.0
                    for vertex in actual:
                        var nearest: float=INF
                        for point in expected:
                            nearest=minf(nearest,vertex.distance_to(point))
                        max_fit=maxf(max_fit,nearest)
                    for point in expected:
                        var nearest: float=INF
                        for vertex in actual:
                            nearest=minf(nearest,point.distance_to(vertex))
                        max_fit=maxf(max_fit,nearest)
                    print("A07 wing profile fit lod%d side%d max position error: %.8f"%[lod,side,max_fit])
                    check(max_fit<0.001,"actual wing profile retains exact ring and hinge coordinates")
                for prefix in ["FighterFlapInner","FighterFlapOuter"]:
                    var joint:=rig.get_node_or_null("FighterFlap%s"%side) as Node3D
                    var panel:=rig.get_node_or_null("FighterFlap%s/%s%s"%[side,prefix,side]) as MeshInstance3D
                    check((panel!=null)==(lod>=8),"segmented flap finish follows detailed LOD")
                    if panel!=null:
                        check(panel.get_parent()==joint and panel.mesh is ArrayMesh and panel.mesh.get_faces().size()==36 and
                            panel.position.is_equal_approx(-joint.position),"closed skin belongs to moving flap joint")
                        for vertex in panel.mesh.get_faces():
                            var x: float=absf(vertex.x)
                            var top_y: float=0.80-(x-0.28)*0.12/1.64
                            var rear_z: float=lerpf(1.04,0.93,(x-0.34)/1.46)
                            check(x>=0.47 and x<=1.70 and vertex.z>0.798 and vertex.z<rear_z-0.02 and
                                absf(vertex.y-top_y)<0.0091,"skin stays inside actual flap plan and surface")
                if main_wing!=null and flap_skin!=null and hinge!=null:
                    var wing_mat:=main_wing.material_override as StandardMaterial3D
                    var flap_mat:=flap_skin.material_override as StandardMaterial3D
                    var hinge_mat:=hinge.material_override as StandardMaterial3D
                    check(wing_mat!=null and flap_mat!=null and hinge_mat!=null and
                        hinge_mat.metallic>wing_mat.metallic and wing_mat.metallic>flap_mat.metallic and
                        flap_mat.roughness>wing_mat.roughness and is_equal_approx(wing_mat.metallic_specular,0.27),"distinct satin wing, flap and hinge materials")
                    var shell_color: Color=Color("#56636d").lerp(Models.faction_paint_color(faction),0.58)
                    check(wing_mat.albedo_color.is_equal_approx(shell_color) and
                        flap_mat.albedo_color.is_equal_approx(Color("#56636d").darkened(0.08)),
                        "broad structural color with neutral movable surface")
                    check((wing_mat.roughness_texture!=null)==(lod>=8) and wing_mat.albedo_texture==wing_mat.roughness_texture,
                        "structural paint shares bounded detailed finish")
                else:
                    check(false,"physical wing, flap and hinge required")
                var edge_panel:=rig.get_node_or_null("FighterV35_WingEdge%s"%side) as MeshInstance3D
                var upper_panel:=rig.get_node_or_null("FighterV35_WingAccess%s"%side) as MeshInstance3D
                var lower_panel:=rig.get_node_or_null("FighterV35_LowerAccess%s"%side) as MeshInstance3D
                check(edge_panel!=null and (upper_panel!=null)==(lod>=8) and (lower_panel!=null)==(lod==13),
                    "surface details follow actual LOD")
                var service_lid:=rig.get_node_or_null("FighterWingAccessLid%s"%side) as MeshInstance3D
                var service_latch:=rig.get_node_or_null("FighterWingAccessLatch%s"%side) as MeshInstance3D
                var service_seam:=rig.get_node_or_null("FighterWingSeam%s"%side) as MeshInstance3D
                check((service_lid!=null)==(lod>=8) and (service_seam!=null)==(lod>=8) and
                    (service_latch!=null)==(lod==13),"actual wing service detail follows LOD")
                for spec in [[upper_panel,28,-0.009,0.009],[service_lid,28,0.006,0.017],
                        [service_latch,12,0.016,0.0225],[service_seam,12,-0.002,0.0035]]:
                    var detail:=spec[0] as MeshInstance3D
                    if detail==null:
                        continue
                    check(detail.mesh is ArrayMesh and detail.mesh.get_faces().size()==int(spec[1])*3,
                        "closed chamfered service geometry "+str(detail.name))
                    for vertex in detail.mesh.get_faces():
                        var vx: float=absf(vertex.x)
                        var offset: float=vertex.y-(0.80-(vx-0.28)*0.12/1.64)
                        check(vx>=0.34 and vx<=1.84 and vertex.z>=-0.79+(vx-0.28)*1.34/1.64 and vertex.z<=0.78 and
                            offset>=float(spec[2])-0.0001 and offset<=float(spec[3])+0.0001,
                            "service piece fitted to physical wing "+str(detail.name))
                var ventral:=rig.get_node_or_null("FaccionFighterVentral%s"%side) as MeshInstance3D
                check((ventral!=null)==(lod>=8),"ventral enamel respects mobile LOD")
                if ventral!=null:
                    check(ventral.mesh is ArrayMesh and int(ventral.mesh.get_faces().size()/3.0)==12,
                        "low-cost closed ventral enamel")
                var dorsal_mark:=rig.get_node_or_null("FaccionFighterFranja%s"%side) as MeshInstance3D
                check(dorsal_mark!=null,"dorsal livery on all LODs")
                for marking in [dorsal_mark,ventral]:
                    if marking==null:
                        continue
                    var vertices: PackedVector3Array=marking.mesh.get_faces()
                    var projected_area: float=0.0
                    for k in range(0,vertices.size(),3):
                        var ab: Vector3=vertices[k+1]-vertices[k]
                        var ac: Vector3=vertices[k+2]-vertices[k]
                        projected_area+=absf(ab.x*ac.z-ab.z*ac.x)*0.25
                    check(vertices.size()==36 and projected_area>0.085,
                        "swept enamel coverage increased without extra triangles")
                for panel in [edge_panel,upper_panel,lower_panel,ventral,dorsal_mark]:
                    if panel==null:
                        continue
                    for point in panel.mesh.get_faces():
                        var x: float=absf(point.x)
                        var leading: float=-0.79+(x-0.28)*1.34/1.64
                        var upper: float=0.80-(x-0.28)*0.12/1.64
                        var lower: float=0.65-(x-0.28)*0.01/1.64
                        var skin: float=lower if panel==lower_panel or panel==ventral else upper
                        check(x>=0.34 and x<=1.84 and point.z>=leading and point.z<=0.78 and
                            absf(point.y-skin)<=0.0091,"panel conforms to actual wing skin")
                var intake:=rig.get_node_or_null("FighterV35_Intake%s"%side) as MeshInstance3D
                var recess:=rig.get_node_or_null("FighterV35_IntakeRecess%s"%side) as MeshInstance3D
                check(intake!=null and recess!=null and intake.mesh is ArrayMesh and recess.mesh is ArrayMesh,
                    "physical intake with separate recessed interior")
                if intake!=null and intake.mesh!=null:
                    var points: PackedVector3Array=intake.mesh.get_faces()
                    for k in range(0,points.size(),3):
                        var center: Vector3=(points[k]+points[k+1]+points[k+2])/3.0
                        var z_ratio: float=clampf((center.z+0.59)/0.32,0.0,1.0)
                        var inner_x: float=lerpf(0.105,0.086,z_ratio)
                        var inner_y: float=lerpf(0.072,0.056,z_ratio)
                        var axis_x: float=float(side)*lerpf(0.42,0.36,z_ratio)
                        var radial:=Vector2((center.x-axis_x)/inner_x,(center.y-0.60)/inner_y)
                        check(radial.length()>0.80,"intake collar does not cover aperture")
                var outlet:=rig.get_node_or_null("FighterV1_Salida%s"%side) as MeshInstance3D
                check(outlet!=null and outlet.mesh is ArrayMesh,"closed fitted dark exhaust termination")
                if outlet!=null and outlet.mesh!=null:
                    var outlet_mat:=outlet.material_override as StandardMaterial3D
                    check(outlet_mat!=null and outlet_mat.albedo_color.is_equal_approx(Color("#202428")) and
                        is_zero_approx(outlet_mat.metallic) and outlet_mat.roughness>0.9,"matte outlet interior")
                    for vertex in outlet.mesh.get_faces():
                        check(vertex.z>1.88 and vertex.z<1.925,"outlet behind solid airframe, recessed from rear lip")
                var liner:=rig.get_node_or_null("FighterExhaustLiner%s"%side) as MeshInstance3D
                check((liner!=null)==(lod>=8),"recessed liner follows detailed LOD")
                if liner!=null:
                    check(liner.mesh is ArrayMesh and liner.mesh.get_faces().size()==(128 if lod==13 else 80)*3,
                        "actual closed annular liner")
                    for vertex in liner.mesh.get_faces():
                        var radius: float=Vector2(vertex.x-float(side)*0.24,vertex.y-0.64).length()
                        check(vertex.z>1.906 and vertex.z<1.926 and radius>=0.0638 and radius<=0.0942,
                            "liner fits inside nozzle aperture and behind rear lip")
                    var liner_mat:=liner.material_override as StandardMaterial3D
                    check(liner_mat!=null and liner_mat.albedo_color.is_equal_approx(Color("#717b80")) and
                        is_equal_approx(liner_mat.metallic,0.58) and not liner_mat.emission_enabled,
                        "separate satin liner material, dark at idle")
                var shoulder_seal:=rig.get_node_or_null("FighterShoulderSeal%s"%side) as MeshInstance3D
                var shoulder_cover:=rig.get_node_or_null("FighterShoulderCover%s"%side) as MeshInstance3D
                check((shoulder_seal!=null)==(lod>=8) and (shoulder_cover!=null)==(lod>=8),"cockpit shoulder details only in detailed LODs")
                if shoulder_seal!=null and shoulder_cover!=null:
                    var shoulder_sides: int=16 if lod==13 else 10
                    for panel in [shoulder_seal,shoulder_cover]:
                        check(panel.mesh is ArrayMesh and panel.mesh.get_faces().size()==36,
                            "closed shoulder access layer costs exactly 12 triangles")
                        for vertex in panel.mesh.get_faces():
                            var t: float=(vertex.z+0.68)/0.83
                            var section:=Vector4(-0.68,0.43,0.75,0.29).lerp(Vector4(0.15,0.48,0.71,0.27),t)
                            var a:=Vector2(cos(TAU/shoulder_sides)*section.y,section.z+sin(TAU/shoulder_sides)*section.w)
                            var b:=Vector2(cos(2.0*TAU/shoulder_sides)*section.y,section.z+sin(2.0*TAU/shoulder_sides)*section.w)
                            var point:=Vector2(absf(vertex.x),vertex.y)
                            var u: float=clampf((point-a).dot(b-a)/(b-a).length_squared(),0.0,1.0)
                            check(t>0.12 and t<0.85 and point.distance_to(a.lerp(b,u))<0.013 and vertex.y>0.81,
                                "shoulder layer follows fuselage above wing")
                            var glass_stations: Array=[Vector4(-0.62,0.23,1.00,0.19),Vector4(-0.22,0.18,0.94,0.10),Vector4(-0.04,0.07,0.91,0.035)]
                            for k in range(glass_stations.size()-1):
                                var ga: Vector4=glass_stations[k]
                                var gb: Vector4=glass_stations[k+1]
                                if vertex.z<ga.x or vertex.z>gb.x:
                                    continue
                                var glass_section: Vector4=ga.lerp(gb,(vertex.z-ga.x)/(gb.x-ga.x))
                                var glass_radius: float=pow(vertex.x/glass_section.y,2)+pow((vertex.y-glass_section.z)/glass_section.w,2)
                                check(glass_radius>1.08,"shoulder panel clears conservative canopy envelope")
                    var s_mat:=shoulder_seal.material_override as StandardMaterial3D
                    var c_mat:=shoulder_cover.material_override as StandardMaterial3D
                    check(s_mat.albedo_color.is_equal_approx(Color("#303d46")) and c_mat.albedo_color.is_equal_approx(Color("#65717a")) and
                        s_mat.albedo_texture!=null and s_mat.albedo_texture==c_mat.albedo_texture and s_mat.metallic<c_mat.metallic,
                        "distinct shoulder gasket and access metal share bounded microfinish")
                var seal:=rig.get_node_or_null("FighterNacelleSeal%s"%side) as MeshInstance3D
                var hatch:=rig.get_node_or_null("FighterNacelleCover%s"%side) as MeshInstance3D
                check((seal!=null)==(lod>=8) and (hatch!=null)==(lod>=8),"mechanical access only at detailed LODs")
                if seal!=null and hatch!=null:
                    var nacelle_sides: int=16 if lod==13 else 10
                    var index: int=0 if side>0 else int(nacelle_sides/2.0)-1
                    for panel in [seal,hatch]:
                        check(panel.mesh is ArrayMesh and panel.mesh.get_faces().size()==36,
                            "each closed access layer costs exactly 12 triangles")
                        for vertex in panel.mesh.get_faces():
                            var t: float=(vertex.z-0.98)/0.55
                            var section:=Vector4(0.98,0.23,0.64,0.17).lerp(Vector4(1.53,0.18,0.64,0.14),t)
                            var a:=Vector2(float(side)*0.24+cos(TAU*index/nacelle_sides)*section.y,
                                section.z+sin(TAU*index/nacelle_sides)*section.w)
                            var b:=Vector2(float(side)*0.24+cos(TAU*(index+1)/nacelle_sides)*section.y,
                                section.z+sin(TAU*(index+1)/nacelle_sides)*section.w)
                            var point:=Vector2(vertex.x,vertex.y)
                            var u: float=clampf((point-a).dot(b-a)/(b-a).length_squared(),0.0,1.0)
                            check(t>0.18 and t<0.90 and point.distance_to(a.lerp(b,u))<0.016,
                                "access layer follows actual engine polygon face")
                            # Conservative continuous ellipse encloses the polygonal central hull.
                            # Values above one ensure neither layer disappears inside it.
                            var body_t: float=(vertex.z-0.92)/0.61
                            var body:=Vector4(0.92,0.44,0.68,0.24).lerp(Vector4(1.53,0.35,0.67,0.19),body_t)
                            var radius_squared: float=pow(vertex.x/body.y,2)+pow((vertex.y-body.z)/body.w,2)
                            check(radius_squared>1.04,"engine cover remains outside central fuselage")
                    var seal_mat:=seal.material_override as StandardMaterial3D
                    var hatch_mat:=hatch.material_override as StandardMaterial3D
                    check(seal_mat.albedo_color.is_equal_approx(Color("#2f3940")) and
                        hatch_mat.albedo_color.is_equal_approx(Color("#68747a")) and
                        seal_mat.albedo_texture!=null and seal_mat.albedo_texture==hatch_mat.albedo_texture and
                        seal_mat.metallic<hatch_mat.metallic and seal_mat.roughness>hatch_mat.roughness,
                        "dark gasket and satin hatch share bounded grain but distinct materials")
                var nozzle:=rig.get_node_or_null("FighterV1_Tobera%s"%side) as MeshInstance3D
                check(nozzle!=null and nozzle.mesh is ArrayMesh,"closed annular engine geometry")
                if nozzle!=null and nozzle.mesh!=null:
                    var nozzle_mat:=nozzle.material_override as StandardMaterial3D
                    check(nozzle_mat!=null and is_equal_approx(nozzle_mat.metallic,0.64) and
                        is_equal_approx(nozzle_mat.roughness,0.43),"distinct satin engine rim")
                    var vertices: PackedVector3Array=nozzle.mesh.get_faces()
                    for i in range(0,vertices.size(),3):
                        var centroid: Vector3=(vertices[i]+vertices[i+1]+vertices[i+2])/3.0
                        var radial: Vector2=Vector2(centroid.x-float(side)*0.24,centroid.y-0.64)
                        check(radial.length()>0.09,"annular nozzle does not cap the opening")
            var moving_skin:=rig.get_node_or_null("FighterFlap1/FighterFlapInner1") as MeshInstance3D
            var skin_rest: Transform3D=flap.transform*moving_skin.transform if moving_skin!=null else Transform3D.IDENTITY
            check(Models.pose_model("fighter",model,"move",0.3),"flight pose")
            for side in [-1,1]:
                var throttle:=rig.get_node_or_null(("FighterExhaustLiner%s" if lod>=8 else "FighterV1_Salida%s")%side) as MeshInstance3D
                if throttle!=null:
                    var mat:=throttle.material_override as StandardMaterial3D
                    check(mat.emission_enabled and is_equal_approx(mat.emission_energy_multiplier,0.30+0.72*sin(PI*0.3)),
                        "actual per-instance visual throttle during flight")
            if moving_skin!=null:
                check(not (flap.transform*moving_skin.transform).is_equal_approx(skin_rest),
                    "segmented skin moves with physical flap")
            check(flap!=null and opposite!=null and not flap.basis.is_equal_approx(Basis.IDENTITY) and
                not opposite.basis.is_equal_approx(Basis.IDENTITY),"both physical flaps articulate")
            check(not rig.rotation_degrees.is_zero_approx() and model.transform.is_equal_approx(base_transform),
                "pose affects child rig, never tactical root")
            check(Models.pose_model("fighter",model,"hit",0.2) and
                _visible(rig,"FighterImpactFlash"),"actual impact flash")
            var flash:=rig.get_node("FighterImpactFlash") as MeshInstance3D
            var light_scale: Vector3=flash.scale
            var bullet_mesh: Mesh=flash.mesh
            if faction==0 and lod==6:
                legacy_impact_mesh=bullet_mesh
            if lod>=8:
                check(bullet_mesh is ArrayMesh and bullet_mesh.get_faces().size()==72 and _closed_clockwise(bullet_mesh),
                    "closed six-spoke bullet impact")
            else:
                check(bullet_mesh is SphereMesh,"compact legacy impact at LOD6")
            check(Models.pose_model("fighter",model,"hit_explosive",0.2) and
                flash.visible and flash.scale.length()>light_scale.length(),"separate explosive response")
            if lod>=8:
                check(flash.mesh is ArrayMesh and flash.mesh!=bullet_mesh and flash.mesh.get_faces().size()==108 and _closed_clockwise(flash.mesh),
                    "closed nine-spoke explosive impact")
            else:
                check(flash.mesh==bullet_mesh,"LOD6 retains compact impact mesh")
            var blast_mesh: Mesh=flash.mesh
            var impact_mat:=flash.material_override as StandardMaterial3D
            var expected_blast_color: Color=Color("#f4a64e") if lod>=8 else Color("#f4c56a")
            for frame in range(61):
                var phase: float=float(frame)/60.0
                Models.pose_model("fighter",model,"hit_explosive",phase)
                check(flash.mesh==blast_mesh and flash.material_override==impact_mat and
                    flash.visible==(phase>0.04 and phase<0.55) and
                    flash.position.is_equal_approx(Vector3(0.24,0.85,0.95)) and
                    flash.scale.is_equal_approx(Vector3.ONE*(0.36+0.24*sin(PI*phase))) and
                    impact_mat.albedo_color.is_equal_approx(expected_blast_color) and
                    impact_mat.emission.is_equal_approx(expected_blast_color),
                    "heavy impact retains exact resource, color, pose and visibility across frames")
            check(Models.pose_model("fighter",model,"hit_bullet",0.2) and flash.mesh==bullet_mesh and
                impact_mat.albedo_color.is_equal_approx(Color("#f4c56a")) and
                impact_mat.emission.is_equal_approx(Color("#f4c56a")) and flash.visible,
                "bullet mesh and pigment restored after explosive impact")
            check(Models.pose_model("fighter",model,"attack",0.2) and
                _visible(rig,"FighterAttackFlash") and not flash.visible,"attack flash distinct from impact")
            var muzzle:=rig.get_node("FighterAttackFlash") as MeshInstance3D
            check(muzzle.scale.is_equal_approx(Vector3(0.15,0.15,0.22)),
                "inspection attack retains original flash size")
            model.set_meta("visual_layer","air")
            model.set_meta("tarvoka_a07_live_action","attack")
            for phase in [0.0,0.1,0.2,0.3,1.0]:
                Models.pose_model("fighter",model,"attack",float(phase))
                check(muzzle.scale.is_equal_approx(Vector3(0.30,0.30,0.44)) and
                    muzzle.visible==(phase>0.14 and phase<0.28) and not flash.visible,
                    "confirmed tactical muzzle boost preserves timing")
            Models.restore_model_pose("fighter",model)
            check(not muzzle.visible and muzzle.scale.is_equal_approx(Vector3(0.15,0.15,0.22)),
                "tactical muzzle scale resets even before live marker clears")
            model.remove_meta("tarvoka_a07_live_action")
            for action in ["hit_bullet","hit_explosive"]:
                model.set_meta("tarvoka_a07_live_hit",action)
                for phase in [0.0,0.02,0.2,0.42,0.56,1.0]:
                    Models.pose_model("fighter",model,action,float(phase))
                    var heavy: bool=action=="hit_explosive"
                    var expected_size: float=(0.36+0.24*sin(PI*float(phase)))*1.25 if heavy else 0.28*1.6
                    check(flash.scale.is_equal_approx(Vector3.ONE*expected_size) and
                        flash.visible==(phase>0.04 and phase<(0.55 if heavy else 0.38)) and
                        flash.mesh==(blast_mesh if heavy else bullet_mesh),
                        "confirmed tactical impact boost preserves mesh and timing")
                Models.restore_model_pose("fighter",model)
                check(not flash.visible and flash.scale.is_equal_approx(Vector3.ONE*0.28) and
                    flash.mesh==bullet_mesh,"tactical impact restores original inspection pose")
            model.remove_meta("tarvoka_a07_live_hit")
            model.remove_meta("visual_layer")
            Models.restore_model_pose("fighter",model)
            check(not _visible(rig,"FighterAttackFlash"),"attack effect clears on stop")
            for side in [-1,1]:
                var throttle:=rig.get_node_or_null(("FighterExhaustLiner%s" if lod>=8 else "FighterV1_Salida%s")%side) as MeshInstance3D
                if throttle!=null:
                    var mat:=throttle.material_override as StandardMaterial3D
                    check(not mat.emission_enabled and is_zero_approx(mat.emission_energy_multiplier),"Stop extinguishes exhaust")
            check(rig.position.is_zero_approx() and rig.rotation_degrees.is_zero_approx() and
                not _visible(rig,"FighterImpactFlash"),"stop restores flight pose and flash")
            check(flap!=null and flap.basis.is_equal_approx(Basis.IDENTITY),"flap resets exactly")
            if moving_skin!=null:
                check((flap.transform*moving_skin.transform).is_equal_approx(skin_rest),"flap detail returns exactly")
            if render:
                await _render(vp,"a07-f%d-lod%d"%[faction,lod])
                if faction==0 and lod==13:
                    var views: Dictionary={
                        "front":Vector3(0,2.2,-6),
                        "rear":Vector3(0,2.2,6),
                        "side":Vector3(6,1.8,0),
                        "top":Vector3(0,6,0),
                        "underside":Vector3(0,-5,0)
                    }
                    for key in views:
                        camera.position=views[key]
                        camera.look_at(Vector3(0,0.48,0),Vector3.FORWARD if key=="top" else (Vector3.BACK if key=="underside" else Vector3.UP))
                        var inspection: Image=await _render(vp,"a07-view-"+str(key))
                        if key=="side":
                            for label in ["FaccionFighterMorro1","FaccionFighterDeriva1"]:
                                var marking:=rig.get_node_or_null(label) as MeshInstance3D
                                if marking==null:
                                    check(false,"missing side livery control")
                                    continue
                                marking.hide()
                                var without: Image=await _render(vp,"a07-side-without-"+label)
                                marking.show()
                                var changed: int=_changed_pixels(inspection,without)
                                print("A07 side livery %s visible sampled pixels: %d"%[label,changed])
                                check(changed>20,"new side color visible in real render")
                        if key=="rear":
                            var strips: Array[MeshInstance3D]=[]
                            for side in [-1,1]:
                                var strip:=rig.get_node_or_null("FighterFinTrailing%s"%side) as MeshInstance3D
                                if strip!=null:
                                    strips.append(strip)
                                    strip.hide()
                            var bare_tail: Image=await _render(vp,"a07-rear-no-fin-edges")
                            for strip in strips:
                                strip.show()
                            check(strips.size()==2 and _changed_pixels(inspection,bare_tail)>20,
                                "rear fin metal is visible in real render")
                        if key=="top":
                            if radome!=null:
                                radome.hide()
                                var bare_nose: Image=await _render(vp,"a07-top-no-radome")
                                radome.show()
                                check(_changed_pixels(inspection,bare_nose)>20,"matte radome visible in real render")
                            var flap_parts: Array[MeshInstance3D]=[]
                            for side in [-1,1]:
                                for prefix in ["FighterFlapInner","FighterFlapOuter"]:
                                    var panel:=rig.get_node_or_null("FighterFlap%s/%s%s"%[side,prefix,side]) as MeshInstance3D
                                    if panel!=null:
                                        flap_parts.append(panel)
                                        panel.hide()
                            var bare_flaps: Image=await _render(vp,"a07-top-no-flap-skins")
                            for panel in flap_parts:
                                panel.show()
                            check(flap_parts.size()==4 and _changed_pixels(inspection,bare_flaps)>20,
                                "actual segmented control surfaces visible")
                            var aft_parts: Array[MeshInstance3D]=[]
                            for label in ["FighterAftSpineSeal","FighterAftSpineLid"]:
                                var aft:=rig.get_node_or_null(label) as MeshInstance3D
                                if aft!=null:
                                    aft_parts.append(aft)
                                    aft.hide()
                            var bare_aft: Image=await _render(vp,"a07-top-no-aft-spine")
                            for aft in aft_parts:
                                aft.show()
                            check(aft_parts.size()==2 and _changed_pixels(inspection,bare_aft)>20,
                                "actual aft spine mechanical layers visible")
                            var crown_parts: Array[MeshInstance3D]=[]
                            for label in ["FaccionFighterProa","FaccionFighterLomo"]:
                                var crown:=rig.get_node_or_null(label) as MeshInstance3D
                                if crown!=null:
                                    crown_parts.append(crown)
                                    crown.hide()
                            var bare_crown: Image=await _render(vp,"a07-top-no-body-livery")
                            for crown in crown_parts:
                                crown.show()
                            var crown_pixels: int=_changed_pixels(inspection,bare_crown)
                            print("A07 broad dorsal livery sampled pixels: ",crown_pixels)
                            check(crown_parts.size()==2 and crown_pixels>80,"broad body paint visibly changes actual render")
                            for label in ["FaccionFighterEspina-1","FaccionFighterEspina1"]:
                                var marking:=rig.get_node_or_null(label) as MeshInstance3D
                                if marking==null:
                                    check(false,"missing aft dorsal livery")
                                    continue
                                marking.hide()
                                var without: Image=await _render(vp,"a07-top-without-"+label)
                                marking.show()
                                var changed: int=_changed_pixels(inspection,without)
                                print("A07 aft dorsal livery %s sampled pixels: %d"%[label,changed])
                                check(changed>15,"actual aft dorsal color visible")
                            for side in [-1,1]:
                                var marking:=rig.get_node_or_null("FaccionFighterFranja%s"%side) as MeshInstance3D
                                if marking==null:
                                    check(false,"missing dorsal livery control")
                                    continue
                                marking.hide()
                                var without: Image=await _render(vp,"a07-top-without-%s"%side)
                                marking.show()
                                var changed: int=_changed_pixels(inspection,without)
                                print("A07 dorsal livery %s visible sampled pixels: %d"%[side,changed])
                                check(changed>60,"enlarged dorsal livery visible in real render")
                        if key=="underside":
                            # Prove the visible paint itself changes native pixels, not just
                            # that two nodes exist. Hide one at a time at the identical pose.
                            for side in [-1,1]:
                                var marking:=rig.get_node_or_null("FaccionFighterVentral%s"%side) as MeshInstance3D
                                if marking==null:
                                    check(false,"missing ventral render control")
                                    continue
                                marking.hide()
                                var without: Image=await _render(vp,"a07-underside-without-%s"%side)
                                marking.show()
                                var changed: int=_changed_pixels(inspection,without)
                                print("A07 ventral enamel %s visible sampled pixels: %d"%[side,changed])
                                check(changed>20,"real underside enamel contributes visible pixels")
                    var old_frame: float=camera.size
                    camera.size=1.65
                    camera.position=Vector3(1.35,-0.05,-4.25)
                    camera.look_at(Vector3(0,0.60,-0.45),Vector3.UP)
                    await _render(vp,"a07-view-intakes")
                    camera.size=2.95
                    camera.position=Vector3(3.5,1.5,-4.6)
                    camera.look_at(Vector3(0.80,0.71,0.10),Vector3.UP)
                    var profiled: Image=await _render(vp,"a07-wing-profile")
                    var saved_wings: Dictionary={}
                    for side in [-1,1]:
                        var part:=rig.get_node_or_null("FighterV1_Ala%s"%side) as MeshInstance3D
                        if part==null or not flat_wing_meshes.has(side):
                            check(false,"missing actual low-LOD slab reference")
                            continue
                        saved_wings[side]=part.mesh
                        part.mesh=flat_wing_meshes[side] as Mesh
                    var slab: Image=await _render(vp,"a07-wing-profile-flat")
                    for side in saved_wings:
                        var part:=rig.get_node_or_null("FighterV1_Ala%s"%side) as MeshInstance3D
                        part.mesh=saved_wings[side] as Mesh
                    var profile_pixels: int=_changed_pixels(profiled,slab)
                    print("A07 wing profile visual delta: %d"%profile_pixels)
                    check(saved_wings.size()==2 and profile_pixels>20,
                        "actual beveled edge visible with identical material and camera")
                    camera.size=3.95
                    camera.position=Vector3(0,5.77,0.35)
                    camera.look_at(Vector3(0,0.77,0.35),Vector3.FORWARD)
                    var service_view: Image=await _render(vp,"a07-view-wing-panels")
                    var service_pieces: Array[MeshInstance3D]=[]
                    for side in [-1,1]:
                        for prefix in ["FighterWingAccessLid","FighterWingAccessLatch","FighterWingSeam"]:
                            var piece:=rig.get_node_or_null("%s%s"%[prefix,side]) as MeshInstance3D
                            if piece!=null:
                                service_pieces.append(piece)
                                piece.hide()
                    var bare_service: Image=await _render(vp,"a07-view-wing-no-service")
                    for piece in service_pieces:
                        piece.show()
                    check(service_pieces.size()==6 and _changed_pixels(service_view,bare_service)>20,
                        "actual layered wing service visible in real render")
                    camera.size=2.1
                    camera.position=Vector3(0,5.8,0.35)
                    camera.look_at(Vector3(0,0.86,0.50),Vector3.FORWARD)
                    var dorsal: Image=await _render(vp,"a07-view-dorsal-covers")
                    for side in [-1,1]:
                        var cover:=rig.get_node_or_null("FighterV1_PanelServicio%s"%side) as MeshInstance3D
                        if cover==null:
                            check(false,"missing dorsal render control")
                            continue
                        cover.hide()
                        var without: Image=await _render(vp,"a07-dorsal-without-%s"%side)
                        cover.show()
                        var changed: int=_changed_pixels(dorsal,without)
                        print("A07 dorsal cover %s visible sampled pixels: %d"%[side,changed])
                        check(changed>20,"real dorsal cover contributes visible pixels")
                    for side in [-1,1]:
                        camera.size=1.45
                        camera.position=Vector3(-float(side)*1.7,4.5,2.9)
                        camera.look_at(Vector3(float(side)*0.39,1.1,1.35),Vector3.UP)
                        var fin_view: Image=await _render(vp,"a07-inboard-fin-%s"%side)
                        var fin_mark:=rig.get_node_or_null("FaccionFighterDerivaInterior%s"%side) as MeshInstance3D
                        if fin_mark==null:
                            check(false,"missing inner fin render control")
                            continue
                        fin_mark.hide()
                        var bare_fin: Image=await _render(vp,"a07-inboard-fin-no-mark-%s"%side)
                        fin_mark.show()
                        var fin_pixels: int=_changed_pixels(fin_view,bare_fin)
                        print("A07 inner fin %s changed sampled pixels: %d"%[side,fin_pixels])
                        check(fin_pixels>20,"inner faction insignia visibly contributes from inspection angle")
                    camera.size=1.8
                    camera.position=Vector3(2.7,2.2,-3.75)
                    camera.look_at(Vector3(0,1.02,-0.75),Vector3.UP)
                    var textured: Image=await _render(vp,"a07-view-optical-coating")
                    for label in ["FighterWindshield","FighterCanopyFairing"]:
                        var pane:=rig.get_node_or_null(label) as MeshInstance3D
                        if pane==null:
                            check(false,"missing optical comparison mesh "+label)
                            continue
                        pane.hide()
                        var bare_pane: Image=await _render(vp,"a07-optical-no-"+label)
                        pane.show()
                        var pane_pixels: int=_changed_pixels(textured,bare_pane)
                        print("A07 canopy visual delta %s: %d"%[label,pane_pixels])
                        check(pane_pixels>20,"actual fitted canopy finish visible "+label)
                    var hull_finish:=hull.material_override as StandardMaterial3D
                    var saved_texture: Texture2D=hull_finish.albedo_texture
                    hull_finish.albedo_texture=null
                    var untextured: Image=await _render(vp,"a07-view-optical-coating-no-grain")
                    hull_finish.albedo_texture=saved_texture
                    var grain_pixels: int=_changed_pixels(textured,untextured)
                    print("A07 actual grain changed sampled pixels: ",grain_pixels)
                    check(grain_pixels>20,"surface finish actually affects native pixels")
                    camera.size=1.95
                    camera.position=Vector3(1.8,1.68,5.35)
                    camera.look_at(Vector3(0,0.68,1.65),Vector3.UP)
                    var engine_view: Image=await _render(vp,"a07-view-engine-finish")
                    var engine_parts: Array[MeshInstance3D]=[]
                    for side in [-1,1]:
                        var petals:=rig.get_node_or_null("FighterNozzlePetals%s"%side) as MeshInstance3D
                        if petals!=null:
                            engine_parts.append(petals)
                            petals.hide()
                    var plain_engine: Image=await _render(vp,"a07-view-engine-no-petals")
                    for part in engine_parts:
                        part.show()
                    check(engine_parts.size()==2 and _changed_pixels(engine_view,plain_engine)>20,"actual segmented exhaust finish visible")
                    for side in [-1,1]:
                        camera.size=1.35
                        camera.position=Vector3(float(side)*3.5,2.7,-1.85)
                        camera.look_at(Vector3(float(side)*0.34,0.90,-0.29),Vector3.UP)
                        var shoulder_view: Image=await _render(vp,"a07-shoulder-access-%s"%side)
                        var seal:=rig.get_node_or_null("FighterShoulderSeal%s"%side) as MeshInstance3D
                        var cover:=rig.get_node_or_null("FighterShoulderCover%s"%side) as MeshInstance3D
                        if seal==null or cover==null:
                            check(false,"missing shoulder render control")
                            continue
                        seal.hide()
                        cover.hide()
                        var bare_shoulder: Image=await _render(vp,"a07-shoulder-access-no-panels-%s"%side)
                        seal.show()
                        cover.show()
                        var shoulder_pixels: int=_changed_pixels(shoulder_view,bare_shoulder)
                        print("A07 shoulder access %s changed sampled pixels: %d"%[side,shoulder_pixels])
                        check(shoulder_pixels>30,"actual cockpit shoulder detail visible on both sides")
                    for side in [-1,1]:
                        camera.size=0.95
                        camera.position=Vector3(float(side)*3.3,1.6,4.0)
                        camera.look_at(Vector3(float(side)*0.38,0.68,1.28),Vector3.UP)
                        var intact: Image=await _render(vp,"a07-engine-access-%s"%side)
                        var seal:=rig.get_node_or_null("FighterNacelleSeal%s"%side) as MeshInstance3D
                        var hatch:=rig.get_node_or_null("FighterNacelleCover%s"%side) as MeshInstance3D
                        if seal==null or hatch==null:
                            check(false,"missing access visual control")
                            continue
                        seal.hide()
                        hatch.hide()
                        var bare: Image=await _render(vp,"a07-engine-access-no-panels-%s"%side)
                        seal.show()
                        hatch.show()
                        var access_pixels: int=_changed_pixels(intact,bare)
                        print("A07 engine access %s changed sampled pixels: %d"%[side,access_pixels])
                        check(access_pixels>30,"actual nacelle detail visible on both sides")
                    camera.size=1.25
                    camera.position=Vector3(0,0.64,6.0)
                    camera.look_at(Vector3(0,0.64,1.9),Vector3.UP)
                    var dark_outlets: Image=await _render(vp,"a07-view-exhaust-recess")
                    var outlets: Array[MeshInstance3D]=[]
                    for side in [-1,1]:
                        var outlet:=rig.get_node_or_null("FighterV1_Salida%s"%side) as MeshInstance3D
                        if outlet!=null:
                            outlets.append(outlet)
                            outlet.hide()
                    var exposed_hull: Image=await _render(vp,"a07-view-exhaust-no-termination")
                    for outlet in outlets:
                        outlet.show()
                        var center:=Vector2i(camera.unproject_position(outlet.to_global(Vector3(0,0.64,1.91))))
                        var delta: float=_patch_luminance(exposed_hull,center)-_patch_luminance(dark_outlets,center)
                        print("A07 actual exhaust recess luminance delta: ",delta)
                        check(delta>0.035,"each outlet visibly darkens solid hull behind rim")
                    check(outlets.size()==2,"both recessed outlets inspected")
                    var liners: Array[MeshInstance3D]=[]
                    for side in [-1,1]:
                        var liner:=rig.get_node_or_null("FighterExhaustLiner%s"%side) as MeshInstance3D
                        if liner!=null:
                            liners.append(liner)
                            liner.hide()
                    var bare_liners: Image=await _render(vp,"a07-exhaust-no-liners")
                    for liner in liners:
                        liner.show()
                    check(liners.size()==2 and _changed_pixels(dark_outlets,bare_liners)>20,
                        "actual recessed metallic liners visible")
                    Models.pose_model("fighter",model,"move",0.3)
                    var powered: Image=await _render(vp,"a07-exhaust-throttle")
                    for liner in liners:
                        (liner.material_override as StandardMaterial3D).emission_enabled=false
                    var unpowered: Image=await _render(vp,"a07-exhaust-throttle-off")
                    check(_changed_pixels(powered,unpowered)>20,"actual emission visible at identical flight pose")
                    Models.restore_model_pose("fighter",model)
                    camera.size=old_frame
                    camera.position=Vector3(4.8,3.4,-5.5)
                    camera.look_at(Vector3(0,0.48,0),Vector3.UP)
                    Models.pose_model("fighter",model,"attack",0.2)
                    await _render(vp,"a07-action-attack")
                    Models.pose_model("fighter",model,"hit_explosive",0.2)
                    var explosive_shot: Image=await _render(vp,"a07-action-impact")
                    if legacy_impact_mesh!=null:
                        var actual_blast: Mesh=flash.mesh
                        flash.mesh=legacy_impact_mesh
                        var legacy_shot: Image=await _render(vp,"a07-action-impact-legacy")
                        flash.mesh=actual_blast
                        var blast_delta: int=_changed_pixels(explosive_shot,legacy_shot)
                        print("A07 sculpted blast visual delta: ",blast_delta)
                        check(blast_delta>20,"sculpted blast visibly differs from legacy sphere")
                    else:
                        check(false,"missing legacy impact reference")
                    Models.pose_model("fighter",model,"hit_bullet",0.2)
                    await _render(vp,"a07-action-bullet")
                    Models.restore_model_pose("fighter",model)
            var smoke:=rig.get_node("FighterDamageSmoke") as MeshInstance3D
            var flame:=rig.get_node("FighterDamageFlame") as MeshInstance3D
            check(smoke.mesh is ArrayMesh and flame.mesh is ArrayMesh,
                "closed sculpted smoke and flame, no sphere placeholders")
            check(int(smoke.mesh.get_faces().size()/3.0)==(140 if lod>=8 else 76),
                "closed smoke volume follows detailed LOD")
            if lod==6 and faction==0:
                legacy_smoke_mesh=smoke.mesh
            if lod>=8:
                var arrays: Array=smoke.mesh.surface_get_arrays(0)
                var vertices: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
                var normals: PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
                var pigment: PackedColorArray=arrays[Mesh.ARRAY_COLOR]
                var indices: PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
                check(vertices.size()==72 and normals.size()==72 and pigment.size()==72 and indices.size()==420,
                    "indexed smooth organic smoke geometry")
                check(_closed_clockwise(smoke.mesh),"organic smoke remains a closed exterior")
                var min_shade: float=1.0
                var max_shade: float=0.0
                for i in range(vertices.size()):
                    check(absf(normals[i].length()-1.0)<0.002 and normals[i].is_finite(),"unit finite smooth normals")
                    min_shade=minf(min_shade,pigment[i].r)
                    max_shade=maxf(max_shade,pigment[i].r)
                    check(absf(pigment[i].a-1.0)<0.001,"opaque smoke pigment")
                check(max_shade-min_shade>0.25 and (smoke.material_override as StandardMaterial3D).vertex_color_use_as_albedo,
                    "real graded vertex pigment enabled")
            var smoke_rest: Transform3D=smoke.transform
            check(smoke_rest.origin.y-smoke.scale.z*0.5<0.81,"first puff anchored to wing-root scorch")
            var flame_mat:=flame.material_override as StandardMaterial3D
            var wreck_wing:=rig.get_node("FighterWreckWing") as MeshInstance3D
            if lod==6 and faction==0:
                legacy_wreck_mesh=wreck_wing.mesh
            check(_closed_clockwise(wreck_wing.mesh),"fractured wing is a sealed clockwise volume")
            check(wreck_wing.mesh.get_faces().size()==(108 if lod>=8 else 36),
                "detailed torn outline and compact LOD6 fracture")
            if lod>=8:
                var flame_arrays: Array=flame.mesh.surface_get_arrays(0)
                var flame_points: PackedVector3Array=flame_arrays[Mesh.ARRAY_VERTEX]
                var flame_colors: PackedColorArray=flame_arrays[Mesh.ARRAY_COLOR]
                check(flame_colors.size()==flame_points.size() and flame_mat.vertex_color_use_as_albedo,
                    "actual flame vertex pigment is enabled")
                var base_count: int=0
                var tip_count: int=0
                for i in range(flame_colors.size()):
                    if flame_points[i].z < -0.49:
                        base_count+=1
                        check(flame_colors[i].g>0.9 and flame_colors[i].a==1.0,"hot opaque flame base")
                    if flame_points[i].z > 0.49:
                        tip_count+=1
                        check(flame_colors[i].g<0.25 and flame_colors[i].a==1.0,"darker opaque flame tip")
                check(base_count>0 and tip_count>0,"real gradient covers both ends of flame")
            else:
                check(not flame_mat.vertex_color_use_as_albedo,"LOD6 retains legacy flame")
            var flame_rest: Transform3D=flame.transform
            var flame_bounds: AABB=flame.mesh.get_aabb()
            check(flame_bounds.end.x>0.35 and flame_bounds.position.x< -0.35,"curved asymmetric flame spans visible volume")
            for name_ in ["FighterDamageScar","FighterDamageScorch"]:
                var mark:=rig.get_node_or_null(name_) as MeshInstance3D
                check(mark!=null and mark.mesh is ArrayMesh,"closed conformal damage mark")
                if mark!=null and mark.mesh!=null:
                    check(int(mark.mesh.get_faces().size()/3.0)==12,"bounded damage mark geometry")
                    for vertex in mark.mesh.get_faces():
                        var top: float=0.80-(vertex.x-0.28)*0.12/1.64
                        check(absf(vertex.y-top)<0.011 and vertex.z<0.78,"mark stays on intact wing skin")
            var lobe:=rig.get_node_or_null("FighterSmokeLobe") as MeshInstance3D
            var tongue:=rig.get_node_or_null("FighterFlameTongue") as MeshInstance3D
            var crown:=rig.get_node_or_null("FighterSmokeCrown") as MeshInstance3D
            check((crown!=null)==(lod==13),"third plume puff reserved for inspection LOD")
            var crown_rest: Transform3D=crown.transform if crown!=null else Transform3D.IDENTITY
            if crown!=null:
                check(crown.mesh==smoke.mesh and crown.material_override!=smoke.material_override,
                    "third puff shares geometry, not mutable material")
            check((lobe!=null)==(lod>=8) and (tongue!=null)==(lod>=8),"layered effects only on detailed LODs")
            var lobe_rest: Transform3D=lobe.transform if lobe!=null else Transform3D.IDENTITY
            var tongue_rest: Transform3D=tongue.transform if tongue!=null else Transform3D.IDENTITY
            if lobe!=null and tongue!=null:
                check(lobe.mesh==smoke.mesh and tongue.mesh==flame.mesh,"layered effects reuse immutable meshes")
                check(lobe.material_override!=smoke.material_override and tongue.material_override!=flame.material_override,"distinct layer colors and emission")
                check((tongue.material_override as StandardMaterial3D).vertex_color_use_as_albedo,
                    "second flame tongue uses shared gradient")
            var debris:=rig.get_node_or_null("FighterWreckDebris") as MeshInstance3D
            check(debris!=null,"all LODs include physical wreck fragment")
            var debris_rest: Transform3D=debris.transform if debris!=null else Transform3D.IDENTITY
            var hull_mat:=hull.material_override as StandardMaterial3D
            var hull_rest: Color=hull_mat.albedo_color
            var previous_damage: Image=null
            for stage in range(5):
                check(Models.set_fighter_damage(model,stage) and Models.fighter_damage_stage(model)==stage,"state D%d"%stage)
                for side in [-1,1]:
                    var throttle:=rig.get_node_or_null(("FighterExhaustLiner%s" if lod>=8 else "FighterV1_Salida%s")%side) as MeshInstance3D
                    if throttle!=null:
                        var mat:=throttle.material_override as StandardMaterial3D
                        check(not mat.emission_enabled,"damage transition clears powered exhaust")
                        Models.pose_model("fighter",model,"move",0.3)
                        check(mat.emission_enabled==(stage<4) and is_equal_approx(mat.emission_energy_multiplier,
                            (0.30+0.72*sin(PI*0.3))*(0.60 if stage==3 else 1.0) if stage<4 else 0.0),
                            "throttle follows damage stage, destroyed engines stay dark")
                        Models.restore_model_pose("fighter",model)
                check(_visible(rig,"FighterDamageScar")== (stage>=1 and stage<4),"scar follows intact wing D%d"%stage)
                check(_visible(rig,"FighterDamageScorch")== (stage>=2 and stage<4),"scorch follows intact wing D%d"%stage)
                check(_visible(rig,"FighterDamageSmoke")== (stage>=2),"smoke D%d"%stage)
                check(_visible(rig,"FighterDamageFlame")== (stage>=3),"fire D%d"%stage)
                check(_visible(rig,"FighterSmokeLobe")== (lod>=8 and stage>=2),"second smoke lobe D%d"%stage)
                check(_visible(rig,"FighterSmokeCrown")== (lod==13 and stage>=2),"third smoke puff D%d"%stage)
                check(_visible(rig,"FighterFlameTongue")== (lod>=8 and stage>=3),"second flame tongue D%d"%stage)
                check(_visible(rig,"FighterWreckDebris")== (stage==4),"wreck fragment D%d"%stage)
                check(_visible(rig,"FighterV1_Ala1")== (stage<4),"intact wing D%d"%stage)
                check(_visible(rig,"FighterFlap1")== (stage<4) and _visible(rig,"FighterHinge1")== (stage<4),"fractured wing joint D%d"%stage)
                check(_visible(rig,"FighterWreckWing")== (stage==4),"physical wing fracture D%d"%stage)
                if moving_skin!=null:
                    check(moving_skin.visible and flap.visible==(stage<4),"fractured flap hides attached surface skin")
                    if render:
                        check(moving_skin.is_visible_in_tree()==(stage<4),"actual scene-tree visibility follows fractured joint")
                check(_visible(rig,"FighterV35_WingEdge1")== (stage<4) and
                    _visible(rig,"FighterV35_WingAccess1")== (lod>=8 and stage<4) and
                    _visible(rig,"FighterWingAccessLid1")== (lod>=8 and stage<4) and
                    _visible(rig,"FighterWingSeam1")== (lod>=8 and stage<4) and
                    _visible(rig,"FighterWingAccessLatch1")== (lod==13 and stage<4) and
                    _visible(rig,"FighterV35_LowerAccess1")== (lod==13 and stage<4),
                    "fracture removes attached right wing panels without floating geometry")
                check(_visible(rig,"FighterV35_WingEdge-1"),"opposite wing finish remains")
                check(_visible(rig,"FaccionFighterVentral1")== (lod>=8 and stage<4) and
                    _visible(rig,"FaccionFighterVentral-1")== (lod>=8),
                    "ventral marking follows its own wing through destruction")

                if stage==4:
                    var smoke_offset_y: float=-0.065 if lod==6 else -0.05
                    check(smoke.position.is_equal_approx(smoke_rest.origin+Vector3(-0.17,smoke_offset_y,-0.44)),
                        "D4 relocates intact-wing smoke at every LOD")
                    check(flame.position.is_equal_approx(flame_rest.origin+Vector3(-0.17,-0.025,-0.44)),
                        "D4 outer flame uses independent vertical clearance")
                    if faction==0:
                        for sample in range(121):
                            Models.animate_fighter_damage(model,float(sample)*0.5)
                            check(_fracture_base_contact(smoke,wreck_wing.mesh),
                                "animated D4 smoke contacts actual fracture at every LOD")
                            check(_fracture_base_contact(flame,wreck_wing.mesh),
                                "animated D4 outer flame contacts fracture above underside at every LOD")
                            if lod>=8:
                                check(_fracture_base_contact(tongue,wreck_wing.mesh),
                                    "animated D4 inner flame contacts actual fracture above underside")
                else:
                    check(smoke.transform.is_equal_approx(smoke_rest),"nonwreck stages preserve intact effect anchor")
                if faction==0 and lod>=8 and stage in [2,4]:
                    for sample in range(121):
                        Models.animate_fighter_damage(model,float(sample)*0.5)
                        check(_smoke_shared_probes(smoke,lobe)>=8,
                            "V3.28 base and middle smoke volumes remain deeply overlapped")
                        if crown!=null:
                            check(_smoke_shared_probes(lobe,crown)>=6,
                                "V3.28 middle and crown remain connected through animation")
                check(Models.animate_fighter_damage(model,0.3),"damage animation")
                if stage>=2:
                    var moved: Transform3D=smoke.transform
                    check(not moved.is_equal_approx(smoke_rest),"smoke moves")
                    Models.animate_fighter_damage(model,0.3)
                    check(smoke.transform.is_equal_approx(moved),"no ambient animation drift")
                if crown!=null and stage>=2:
                    var crown_moved: Transform3D=crown.transform
                    check(not crown_moved.is_equal_approx(crown_rest),"crown moves independently")
                    Models.animate_fighter_damage(model,0.3)
                    check(crown.transform.is_equal_approx(crown_moved),"crown animation has no drift")
                if lobe!=null and tongue!=null and stage>=3:
                    var lobe_moved: Transform3D=lobe.transform
                    var tongue_moved: Transform3D=tongue.transform
                    check(not lobe_moved.is_equal_approx(lobe_rest) and not tongue_moved.is_equal_approx(tongue_rest),"layered effects move independently")
                    Models.animate_fighter_damage(model,0.3)
                    check(lobe.transform.is_equal_approx(lobe_moved) and tongue.transform.is_equal_approx(tongue_moved),"layered animation has no cumulative drift")
                if lod==13:
                    for side in [-1,1]:
                        var cover:=rig.get_node_or_null("FighterV1_PanelServicio%s"%side) as MeshInstance3D
                        if cover!=null:
                            var base: Color=cover.get_meta("fighter_base_albedo",Color.BLACK)
                            var cover_mat:=cover.material_override as StandardMaterial3D
                            check(cover_mat.albedo_color.is_equal_approx(base.darkened(0.0 if stage<3 else (0.15 if stage==3 else 0.43))),
                                "dorsal service finish follows reversible damage")
                if lod>=8:
                    for label in ["FighterNacelleSeal-1","FighterNacelleSeal1","FighterNacelleCover-1","FighterNacelleCover1","FighterShoulderSeal-1","FighterShoulderSeal1","FighterShoulderCover-1","FighterShoulderCover1","FighterCanopySill-1","FighterCanopySill1","FighterNozzlePetals-1","FighterNozzlePetals1","FighterFinLeading-1","FighterFinLeading1","FighterFinTrailing-1","FighterFinTrailing1",
                            "FighterAftSpineSeal","FighterAftSpineLid","FighterV35_WingAccess-1","FighterV35_WingAccess1",
                            "FighterWingAccessLid-1","FighterWingAccessLid1","FighterWingAccessLatch-1","FighterWingAccessLatch1",
                            "FighterWingSeam-1","FighterWingSeam1",
                            "FighterFlap-1/FighterFlapInner-1","FighterFlap1/FighterFlapInner1",
                            "FighterFlap-1/FighterFlapOuter-1","FighterFlap1/FighterFlapOuter1",
                            "FighterFlap-1/FighterV3_FlapSkin","FighterFlap1/FighterV3_FlapSkin",
                            "FighterHinge-1","FighterHinge1","FighterExhaustLiner-1","FighterExhaustLiner1",
                            "FighterWindshield","FighterCanopyFairing","FighterCanopyFrameFront","FighterCanopyFrameRear"]:
                        var panel:=rig.get_node_or_null(label) as MeshInstance3D
                        if panel!=null:
                            var panel_base: Color=panel.get_meta("fighter_base_albedo",Color.BLACK)
                            var panel_mat:=panel.material_override as StandardMaterial3D
                            check(panel_mat.albedo_color.is_equal_approx(panel_base.darkened(0.0 if stage<3 else (0.15 if stage==3 else 0.43))),
                                "engine access follows reversible heat damage")
                if radome!=null:
                    var radome_base: Color=radome.get_meta("fighter_base_albedo",Color.BLACK)
                    check((radome.material_override as StandardMaterial3D).albedo_color.is_equal_approx(radome_base.darkened(0.0 if stage<3 else (0.15 if stage==3 else 0.43))),
                        "radome follows reversible damage")
                check(hull_mat.albedo_color.is_equal_approx(hull_rest.darkened(0.0 if stage<3 else (0.15 if stage==3 else 0.43))),
                    "deterministic material damage D%d"%stage)
                if render and faction==0 and lod==13:
                    var current_damage: Image=await _render(vp,"a07-damage-d%d"%stage)
                    if stage>0:
                        var changed: int=_changed_pixels(previous_damage,current_damage)
                        print("A07 D%d to D%d sampled changed pixels: %d"%[stage-1,stage,changed])
                        check(changed>20,"distinct actual damage pixels D%d"%stage)
                    if stage==3:
                        var warm_delta: int=_warm_pixels(current_damage)-_warm_pixels(previous_damage)
                        print("A07 D3 added warm flame pixels: %d"%warm_delta)
                        check(warm_delta>12,"D3 flame actually appears in rendered frame")
                        var tongue_mat:=tongue.material_override as StandardMaterial3D
                        flame_mat.vertex_color_use_as_albedo=false
                        tongue_mat.vertex_color_use_as_albedo=false
                        var flat_fire: Image=await _render(vp,"a07-damage-d3-flat-flame")
                        flame_mat.vertex_color_use_as_albedo=true
                        tongue_mat.vertex_color_use_as_albedo=true
                        var flame_delta: int=_changed_pixels(current_damage,flat_fire)
                        print("A07 graded flame visual delta: ",flame_delta)
                        check(flame_delta>20,"graded flame differs at identical pose")
                    if stage==4:
                        if legacy_wreck_mesh!=null:
                            var torn_mesh: Mesh=wreck_wing.mesh
                            wreck_wing.mesh=legacy_wreck_mesh
                            var flat_wreck: Image=await _render(vp,"a07-damage-d4-legacy-fracture")
                            wreck_wing.mesh=torn_mesh
                            var fracture_delta: int=_changed_pixels(current_damage,flat_wreck)
                            print("A07 torn wing visual delta: ",fracture_delta)
                            check(fracture_delta>20,"torn wing differs at identical pose")
                        else:
                            check(false,"missing legacy fracture reference")
                    if stage==1:
                        var scar_node:=rig.get_node("FighterDamageScar") as MeshInstance3D
                        scar_node.hide()
                        var no_scar: Image=await _render(vp,"a07-damage-d1-no-scar")
                        scar_node.show()
                        var scar_pixels: int=_changed_pixels(current_damage,no_scar)
                        print("A07 D1 actual conformal scar pixels: ",scar_pixels)
                        check(scar_pixels>50,"D1 scar exceeds previous 37 sampled pixels at standard review distance")
                    if stage==2 and crown!=null:
                        # Compare the real V3.27 plume at the identical D2 pose.
                        var new_lobe: Transform3D=lobe.transform
                        var new_crown: Transform3D=crown.transform
                        var lobe_mat:=lobe.material_override as StandardMaterial3D
                        var crown_mat:=crown.material_override as StandardMaterial3D
                        var new_lobe_color: Color=lobe_mat.albedo_color
                        var new_crown_color: Color=crown_mat.albedo_color
                        const T: float=0.3
                        lobe.position=Vector3(0.78,1.32,0.88)+Vector3(0.04*sin(T*2.4),0.035*sin(T*3.1),0.035*cos(T*2.0))
                        lobe.rotation_degrees=Vector3(-70,0,-14)
                        lobe.scale=Vector3(0.64,0.58,0.62)*(1.0+0.10*sin(T*2.7+1.1))
                        lobe_mat.albedo_color=Color("#5d646a")
                        crown.position=Vector3(0.90,1.54,1.03)+Vector3(0.04*sin(T*1.9+0.8),0.035*sin(T*2.5+0.4),0.04*sin(T*2.1))
                        crown.rotation_degrees=Vector3(-60,0,18+6.0*sin(T*1.7))
                        crown.scale=Vector3(0.57,0.52,0.55)*(1.0+0.10*sin(T*2.2+1.4))
                        crown_mat.albedo_color=Color("#626970")
                        var spaced_smoke: Image=await _render(vp,"a07-damage-d2-spaced-smoke")
                        lobe.transform=new_lobe
                        crown.transform=new_crown
                        lobe_mat.albedo_color=new_lobe_color
                        crown_mat.albedo_color=new_crown_color
                        var cohesion_delta: int=_changed_pixels(current_damage,spaced_smoke)
                        print("A07 cohesive smoke visual delta: ",cohesion_delta)
                        check(cohesion_delta>20,"compact plume changes actual pixels at identical D2 pose")
                        crown.hide()
                        var without_crown: Image=await _render(vp,"a07-damage-d2-no-crown")
                        crown.show()
                        var crown_pixels: int=_changed_pixels(current_damage,without_crown)
                        print("A07 visible crown sampled pixels: ",crown_pixels)
                        check(crown_pixels>20,"third puff contributes actual native pixels")
                        if legacy_smoke_mesh!=null:
                            var saved: Array[Mesh]=[]
                            var puffs: Array[MeshInstance3D]=[smoke,lobe,crown]
                            for puff in puffs:
                                saved.append(puff.mesh)
                                puff.mesh=legacy_smoke_mesh
                                (puff.material_override as StandardMaterial3D).vertex_color_use_as_albedo=false
                            var flat_smoke: Image=await _render(vp,"a07-damage-d2-legacy-smoke")
                            for i in range(puffs.size()):
                                puffs[i].mesh=saved[i]
                                (puffs[i].material_override as StandardMaterial3D).vertex_color_use_as_albedo=true
                            var smoke_pixels: int=_changed_pixels(current_damage,flat_smoke)
                            print("A07 organic smoke visual delta: %d"%smoke_pixels)
                            check(smoke_pixels>20,"actual smoke geometry and pigment differ at identical pose")
                        else:
                            check(false,"missing actual legacy smoke reference")
                    previous_damage=current_damage
            check(Models.pose_model("fighter",model,"destroy",0.3) and rig.position.y<0.0,"crash pose")
            if debris!=null:
                check(not debris.transform.is_equal_approx(debris_rest),"fragment moves during crash")
            if render and faction==0 and lod==13:
                await _render(vp,"a07-action-crash")
            Models.restore_model_pose("fighter",model)
            check(Models.fighter_damage_stage(model)==4 and rig.rotation_degrees.z>20.0,
                "Stop settles wreck without repairing")
            check(Models.set_fighter_damage(model,0) and rig.get_node("FighterV1_Ala1")==wing and
                wing.visible and flap!=null and rig.get_node("FighterFlap1")==flap and flap.visible and
                not _visible(rig,"FighterWreckWing") and rig.position.is_zero_approx(),
                "exact D0 restoration of original wing instance")
            check(hull_mat.albedo_color.is_equal_approx(hull_rest),"D0 restores original airframe color")
            if radome!=null:
                check((radome.material_override as StandardMaterial3D).albedo_color.is_equal_approx(Color("#35434b")),"repair restores original radome")
            if lod>=8:
                for label in ["FighterNacelleSeal-1","FighterNacelleSeal1","FighterNacelleCover-1","FighterNacelleCover1","FighterShoulderSeal-1","FighterShoulderSeal1","FighterShoulderCover-1","FighterShoulderCover1","FighterCanopySill-1","FighterCanopySill1","FighterNozzlePetals-1","FighterNozzlePetals1","FighterFinLeading-1","FighterFinLeading1","FighterFinTrailing-1","FighterFinTrailing1",
                            "FighterAftSpineSeal","FighterAftSpineLid","FighterV35_WingAccess-1","FighterV35_WingAccess1",
                            "FighterWingAccessLid-1","FighterWingAccessLid1","FighterWingAccessLatch-1","FighterWingAccessLatch1",
                            "FighterWingSeam-1","FighterWingSeam1",
                            "FighterFlap-1/FighterFlapInner-1","FighterFlap1/FighterFlapInner1",
                            "FighterFlap-1/FighterFlapOuter-1","FighterFlap1/FighterFlapOuter1",
                            "FighterFlap-1/FighterV3_FlapSkin","FighterFlap1/FighterV3_FlapSkin",
                            "FighterHinge-1","FighterHinge1","FighterExhaustLiner-1","FighterExhaustLiner1",
                            "FighterWindshield","FighterCanopyFairing","FighterCanopyFrameFront","FighterCanopyFrameRear"]:
                    var panel:=rig.get_node_or_null(label) as MeshInstance3D
                    if panel!=null:
                        check((panel.material_override as StandardMaterial3D).albedo_color.is_equal_approx(panel.get_meta("fighter_base_albedo",Color.BLACK)),
                            "repair restores engine access materials")
            check(_visible(rig,"FighterV35_WingEdge1") and
                _visible(rig,"FighterV35_WingAccess1")== (lod>=8) and
                _visible(rig,"FighterWingAccessLid1")== (lod>=8) and
                _visible(rig,"FighterWingSeam1")== (lod>=8) and
                _visible(rig,"FighterWingAccessLatch1")== (lod==13) and
                _visible(rig,"FighterV35_LowerAccess1")== (lod==13),"repair restores all original panels")
            check(_visible(rig,"FaccionFighterVentral1")== (lod>=8),"repair restores ventral marking")
            check(smoke.transform.is_equal_approx(smoke_rest) and flame.transform.is_equal_approx(flame_rest),
                "repair restores effect transforms")
            if lobe!=null and tongue!=null:
                check(lobe.transform.is_equal_approx(lobe_rest) and tongue.transform.is_equal_approx(tongue_rest) and not lobe.visible and not tongue.visible,"repair restores and hides layered effects")
            if crown!=null:
                check(crown.transform.is_equal_approx(crown_rest) and not crown.visible,"repair restores and hides plume crown")
            if debris!=null:
                check(debris.transform.is_equal_approx(debris_rest) and not debris.visible,"repair restores and hides debris")
            check(model.transform.is_equal_approx(base_transform),"damage never modifies tactical root")
            check(not Models.set_fighter_damage(model,-1) and not Models.set_fighter_damage(model,5),
                "invalid damage rejected")
            if render:
                vp.remove_child(model)
            model.free()
        if counts.size()==3:
            check(counts[0]<counts[1] and counts[1]<counts[2],"fleet and Android LOD reduce actual visible triangles")
            if faction==0:
                print("A07 visible triangles D0: LOD6=%d LOD8=%d LOD13=%d"%counts)
    check(paint_colors.size()==8,"all eight distinct faction colors")
    var legacy: Node3D = Models.build("fighter",0,false,8)
    check(legacy!=null and not legacy.has_meta("fighter_art_revision"),"legacy fallback preserved")
    if legacy!=null:
        legacy.free()
    if render:
        check(captures==89,"24 faction renders, 19 inspection views, 30 surface controls, 11 damage views and 5 actions")
        vp.queue_free()
        await process_frame
    if failures==0:
        print("PASS A07 fighter V3 native geometry and reversible damage")
    quit(0 if failures==0 else 1)
