extends SceneTree
const Art = preload("res://scripts/ui/UnitModels3D.gd")
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Identity = preload("res://scripts/ui/FactionIdentity.gd")
var issues: int = 0
func _initialize() -> void:
    preload("res://tests/reduced_models.gd").units()
    call_deferred("_run")
func check(ok: bool, message: String) -> void:
    if not ok:
        issues += 1
        push_error("M01: "+message)
func closed(mesh: Mesh) -> bool:
    var counts: Dictionary = {}
    var v: PackedVector3Array = mesh.get_faces()
    for i in range(0,v.size(),3):
        for j in range(3):
            var a: String = str(v[i+j])
            var b: String = str(v[i+(j+1)%3])
            var key: String = a+"|"+b if a<b else b+"|"+a
            counts[key] = int(counts.get(key,0))+1
    for n in counts.values():
        if n != 2:
            return false
    return not counts.is_empty()
# Independent segment/triangle query (not the production projection helper).
func legacy_segment_x_at(faces: PackedVector3Array, side: int, y: float, z: float) -> float:
    var farthest: float=-INF
    var start:=Vector3(float(side)*2.0,y,z)
    var end:=Vector3(0,y,z)
    for i in range(0,faces.size(),3):
        var hit: Variant=Geometry3D.segment_intersects_triangle(start,end,faces[i],faces[i+1],faces[i+2])
        if hit is Vector3:
            var point: Vector3=hit
            farthest=maxf(farthest,float(side)*point.x)
    return farthest

# Independent full 3D plane/half-space intersection, not the factory's
# projected YZ barycentric formula. Bounds the signed gap to the final mesh.
func hull_x_at(faces: PackedVector3Array, side: int, y: float, z: float) -> float:
    var farthest: float=-INF
    for i in range(0,faces.size(),3):
        var a: Vector3=faces[i]
        var b: Vector3=faces[i+1]
        var c: Vector3=faces[i+2]
        var normal: Vector3=(b-a).cross(c-a)
        if absf(normal.x)<0.00000001:
            continue
        var hit:=Vector3(a.x-(normal.y*(y-a.y)+normal.z*(z-a.z))/normal.x,y,z)
        var tolerance: float=normal.length_squared()*0.00001
        if (b-a).cross(hit-a).dot(normal)<-tolerance:
            continue
        if (c-b).cross(hit-b).dot(normal)<-tolerance:
            continue
        if (a-c).cross(hit-c).dot(normal)<-tolerance:
            continue
        farthest=maxf(farthest,float(side)*hit.x)
    return farthest

# Verify the sculpted pieces against the original dimensions independently
# of the construction function. All 16 solids stay in their original slots.
func check_patrol_hard_surface(model: Node3D, lod: int) -> void:
    var expected: Dictionary={
        "MarcoTrasero":Vector3(0.24,0.29,0.032),
        "PuertaTrasera":Vector3(0.19,0.23,0.022),
        "ViseraFrontal":Vector3(0.46,0.045,0.16),
        "RegistroPopaPatrulla":Vector3(0.36,0.04,0.37)}
    for side in [-1,1]:
        for i in range(2):
            expected["MarcoPatrulla_%d_%d"%[side,i]]=Vector3(0.048,0.16,0.19)
            expected["CristalPatrulla_%d_%d"%[side,i]]=Vector3(0.020,0.124,0.15)
    for i in range(2):
        expected["MarcoFrontalPatrulla_%d"%i]=Vector3(0.195,0.155,0.030)
        expected["CristalFrontalPatrulla_%d"%i]=Vector3(0.16,0.12,0.020)
    var found: int=0
    var sculpted: int=0
    for node in model.find_children("*","MeshInstance3D",true,false):
        var part: MeshInstance3D=node as MeshInstance3D
        var label: String=str(part.name)
        var beveled: bool=bool(part.get_meta("patrol_bevel_v112",false))
        if beveled:
            sculpted+=1
        if not expected.has(label):
            check(not beveled,"No unrelated piece sculpted "+label)
            continue
        found+=1
        check(part.get_aabb().size.is_equal_approx(expected[label]),"V1.12 preserves original extent "+label)
        check(beveled==(lod>=13),"Bevel only in inspection LOD "+label)
        if lod<13:
            check(part.mesh is BoxMesh,"Tactical mesh remains original "+label)
            continue
        check(part.mesh is ArrayMesh and closed(part.mesh),"Closed beveled solid "+label)
        var faces: PackedVector3Array=part.mesh.get_faces()
        check(faces.size()==44*3,"Exact 44 triangles "+label)
        for j in range(0,faces.size(),3):
            var a: Vector3=faces[j]
            var b: Vector3=faces[j+1]
            var c: Vector3=faces[j+2]
            var n: Vector3=(b-a).cross(c-a)
            check(n.length_squared()>0.0 and n.dot(a+b+c)<0.0,"Nondegenerate outward CW face "+label)
    check(found==16 and sculpted==(16 if lod>=13 else 0),"All 16 inspection pieces; no tactical resource increase")

# Sample actual rendered-mesh surfaces with the independent triangle query.
# Verify door contact and the open grip, not just metadata or vertex count.
func check_deformed_normals(mesh: Mesh, label: String) -> void:
    var arrays: Array=mesh.surface_get_arrays(0)
    var vertices: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
    var normals: PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
    check(vertices.size()==normals.size() and mesh.get_surface_count()==1,"One deformed surface "+label)
    for i in range(vertices.size()):
        check(vertices[i].is_finite() and normals[i].is_finite() and absf(normals[i].length()-1.0)<0.001,"Finite corrected normal "+label)

func check_opaque_pigment(mesh: Mesh, label: String) -> void:
    var arrays: Array=mesh.surface_get_arrays(0)
    if not arrays[Mesh.ARRAY_COLOR] is PackedColorArray:
        check(false,"Missing physical pigment "+label)
        return
    var colors: PackedColorArray=arrays[Mesh.ARRAY_COLOR]
    var vertices: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
    check(colors.size()==vertices.size(),"One pigment per vertex "+label)
    var lo: float=INF
    var hi: float=-INF
    for pigment in colors:
        var shade: float=pigment.r+pigment.g+pigment.b
        check(pigment.a>0.999 and is_finite(shade) and shade>=0.0 and shade<=3.0,"Opaque finite pigment "+label)
        lo=minf(lo,shade)
        hi=maxf(hi,shade)
    check(hi-lo>0.15,"Nonuniform physical pigment "+label)

func check_patrol_lenses(model: Node3D, lod: int) -> void:
    for side in [-1,1]:
        var lens: MeshInstance3D=model.get_node("CabinaPatrulla/LuzNavegacion_%d"%side) as MeshInstance3D
        var mat: StandardMaterial3D=lens.material_override as StandardMaterial3D
        check(lens.get_aabb().size.is_equal_approx(Vector3(0.075,0.056,0.075)),"Original navigation light envelope")
        check(bool(lens.get_meta("patrol_lens_v115",false))==(lod>=13),"Inspection-only navigation lens")
        if lod>=13:
            check(lens.mesh is ArrayMesh and lens.mesh.get_faces().size()==132 and closed(lens.mesh),"One closed beveled lens")
            check(mat.vertex_color_use_as_albedo and mat.albedo_color.is_equal_approx(Color.WHITE) and is_equal_approx(mat.roughness,0.24),"Physical navigation pigment")
            check_opaque_pigment(lens.mesh,"navigation lens")
            var arrays: Array=lens.mesh.surface_get_arrays(0)
            var colors: PackedColorArray=arrays[Mesh.ARRAY_COLOR]
            var vertices: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
            for i in range(vertices.size()):
                if vertices[i].y>0.02:
                    check(colors[i].r>colors[i].g if side<0 else colors[i].g>colors[i].r,"Correct navigation color at top")
                elif vertices[i].y< -0.02:
                    check(colors[i].r<0.3 and colors[i].g<0.3 and colors[i].b<0.3,"Dark integrated lens base")
        else:
            check(lens.mesh is BoxMesh and not mat.vertex_color_use_as_albedo and is_equal_approx(mat.emission_energy_multiplier,0.75),"Unchanged tactical light")

func check_patrol_equipment(model: Node3D, lod: int) -> void:
    var expected: Dictionary={
        "BaseProaPatrulla":Vector3(0.30,0.06,0.32),
        "DetalleFrontal":Vector3(0.055,0.055,0.18),
        "PlacaMastil":Vector3(0.20,0.055,0.22),
        "TravesanoMastil":Vector3(0.22,0.045,0.06),
        "CaraSensor":Vector3(0.25,0.055,0.018)}
    var sculpted: int=0
    for node in model.find_children("*","MeshInstance3D",true,false):
        var part: MeshInstance3D=node as MeshInstance3D
        if not expected.has(str(part.name)):
            check(not part.get_meta("patrol_equipment_v114",false),"Unrelated equipment unchanged")
            continue
        check(part.get_aabb().size.is_equal_approx(expected[str(part.name)]),"Preserved equipment extent")
        if lod>=13:
            check(part.get_meta("patrol_equipment_v114",false) and part.mesh.get_faces().size()==132 and closed(part.mesh),"Closed equipment bevel")
            check((part.material_override as StandardMaterial3D).albedo_texture!=null,"Fitted equipment surface")
            sculpted+=1
        else:
            check(part.mesh is BoxMesh and not part.get_meta("patrol_equipment_v114",false),"Original tactical equipment")
    check(sculpted==(5 if lod>=13 else 0),"Exact five inspection equipment solids")
    var count: int=0
    for side in [-1,1]:
        var rotor: Node3D=model.get_node("RotorPatrulla_%d"%side) as Node3D
        var blades: Array[Node]=rotor.find_children("PalaVisual","MeshInstance3D",true,false)
        check(blades.size()==3,"Three original rotor pivots")
        for candidate in blades:
            var blade: MeshInstance3D=candidate as MeshInstance3D
            count+=1
            check(blade.position.is_equal_approx(Vector3(0,0.063,0)) and blade.scale.is_equal_approx(Vector3(0.070,0.13,0.027)),"Blade mounting and footprint retained")
            if lod>=13:
                check(blade.mesh is ArrayMesh and blade.get_meta("patrol_blade_v114",false),"Swept rotor blade")
                check(blade.mesh.get_faces().size()==int(blade.get_meta("patrol_blade_source_faces",0)),"Blade source triangle parity")
                check(is_equal_approx(blade.rotation_degrees.z,float(side)*12.0),"Mirrored rotor pitch")
                check_deformed_normals(blade.mesh,"rotor")
            else:
                check(blade.mesh is SphereMesh and is_equal_approx(blade.rotation_degrees.z,18.0),"Original tactical rotor")
    check(count==6,"No added rotor meshes")

func check_patrol_access(model: Node3D, lod: int) -> void:
    var cabin: MeshInstance3D=model.get_node("CabinaPatrulla/CarcasaCabina") as MeshInstance3D
    var hull: PackedVector3Array=cabin.mesh.get_faces()
    for side in [-1,1]:
        var door: MeshInstance3D=model.get_node("CabinaPatrulla/PuertaPatrulla_%d"%side) as MeshInstance3D
        var grip: MeshInstance3D=model.get_node_or_null("CabinaPatrulla/PasamanosPuerta_%d"%side) as MeshInstance3D
        if lod<13:
            check(door.mesh is BoxMesh and door.position.is_equal_approx(Vector3(float(side)*0.295,0.77,0.29)) and grip==null,"Original tactical access unchanged")
            continue
        check(door.get_meta("patrol_access_v113",false) and door.mesh.get_faces().size()==36 and closed(door.mesh),"Closed fitted door with twelve triangles")
        check(grip!=null and grip.get_meta("patrol_grip_v113",false) and grip.mesh.get_faces().size()==84 and closed(grip.mesh),"Closed open-center 28-triangle handle")
        if grip==null:
            continue
        check(door.mesh.get_surface_count()==1 and grip.mesh.get_surface_count()==1,"No extra access draw surfaces")
        check(door.position.is_zero_approx() and grip.position.is_zero_approx(),"Fitted pieces share cabin frame")
        var df: PackedVector3Array=door.mesh.get_faces()
        var gf: PackedVector3Array=grip.mesh.get_faces()
        for i in range(1,6):
            for j in range(1,6):
                var y: float=0.705+float(i)*0.170/6.0
                var z: float=0.280+float(j)*0.110/6.0
                var shell: float=hull_x_at(hull,side,y,z)
                var inner: float=-hull_x_at(df,-side,y,z)
                var outer: float=hull_x_at(df,side,y,z)
                check(is_finite(shell) and is_finite(inner) and is_finite(outer) and inner<shell-0.001 and outer>shell+0.008 and outer<shell+0.027,"Door remains embedded and visible across slope")
        for y in [0.744,0.794,0.845]:
            var z: float=0.369
            var door_out: float=hull_x_at(df,side,y,z)
            var grip_in: float=-hull_x_at(gf,-side,y,z)
            var grip_out: float=hull_x_at(gf,side,y,z)
            check(is_finite(grip_in) and is_finite(grip_out) and grip_out>door_out+0.024,"Handle projects above door")
            if is_equal_approx(y,0.794):
                check(grip_in>door_out+0.014,"True open grip clearance")
            else:
                check(grip_in<door_out-0.002,"Both handle mounts attach to door")
        var door_mat: StandardMaterial3D=door.material_override as StandardMaterial3D
        var grip_mat: StandardMaterial3D=grip.material_override as StandardMaterial3D
        check(door_mat.albedo_texture!=null and door_mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and grip_mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"Opaque fitted hardware finish")
        var aft_mat: StandardMaterial3D=(model.get_node("RegistroPopaPatrulla") as MeshInstance3D).material_override as StandardMaterial3D
        check(door_mat.albedo_texture==aft_mat.albedo_texture,"Access finish reuses existing atlas")

func check_patrol_relief(model: Node3D, lod: int) -> void:
    var hull: MeshInstance3D=model.get_node("CascoNaval") as MeshInstance3D
    var hull_faces: PackedVector3Array=hull.mesh.get_faces()
    for path in ["RegistroPopaPatrulla","CabinaPatrulla/PuertaTrasera","EscalonPopa_-1","EscalonPopa_1"]:
        var aft: MeshInstance3D=model.get_node(path) as MeshInstance3D
        check(aft.get_meta("patrol_aft_finish_v111",false)==(lod>=13),"Aft finish inspection only")
        if lod>=13:
            var mat: StandardMaterial3D=aft.material_override as StandardMaterial3D
            check(mat.albedo_texture!=null and mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"Aft finish remains opaque")
    for side in [-1,1]:
        var plate: MeshInstance3D=model.get_node_or_null("PlacaServicio_%d"%side) as MeshInstance3D
        check((plate!=null)==(lod>=13),"Plate detail tier")
        if lod<13 or plate==null:
            continue
        check(plate.get_meta("patrol_conformal_plate_v111",false) and closed(plate.mesh) and plate.mesh.get_faces().size()==36,"Closed conformal plate at unchanged triangle count")
        var outer_count: int=0
        var inner_count: int=0
        var ray_delta: float=0.0
        var outer_min: float=INF
        var outer_max: float=-INF
        var inner_min: float=INF
        var inner_max: float=-INF
        var plate_faces: PackedVector3Array=plate.mesh.get_faces()
        # A closed edge inventory alone cannot detect inside-out geometry.
        # Godot uses clockwise front faces; verify all twelve triangles
        # point out from a convex volume with back-face culling enabled.
        var center: Vector3=plate.get_aabb().get_center()
        var min_winding: float=INF
        for i in range(0,plate_faces.size(),3):
            var a: Vector3=plate_faces[i]
            var b: Vector3=plate_faces[i+1]
            var c: Vector3=plate_faces[i+2]
            var cross: Vector3=(b-a).cross(c-a)
            var outward: Vector3=(a+b+c)/3.0-center
            var signed_distance: float=-cross.normalized().dot(outward)
            min_winding=minf(min_winding,signed_distance)
            check(cross.length_squared()>0.0000000001 and signed_distance>0.002,
                "Plate clockwise exterior face side=%d triangle=%d signed=%.8f"%[side,i/3,signed_distance])
        var plate_material: StandardMaterial3D=plate.material_override as StandardMaterial3D
        check(plate_material!=null and plate_material.cull_mode==BaseMaterial3D.CULL_BACK,
            "Plate preserves back-face culling; no double-sided disguise")
        print("M01 relief winding side=",side," min_exterior_distance=",min_winding)
        check(plate.has_meta("patrol_rest"),"Late-built plate is reversible in sinking")
        for point in plate_faces:
            var hull_x: float=hull_x_at(hull_faces,side,point.y,point.z)
            var gap: float=float(side)*point.x-hull_x
            var old_ray: float=legacy_segment_x_at(hull_faces,side,point.y,point.z)
            if is_finite(old_ray) and is_finite(hull_x):
                ray_delta=maxf(ray_delta,absf(old_ray-hull_x))
            # 0.0005 world units, far smaller than the 0.004 insertion
            # depth; independent CPU reconstruction found ~0.000343 maximum
            # interpolation residual across the entire outer relief.
            check(is_finite(hull_x) and (absf(gap-0.012)<=0.0005 or absf(gap+0.004)<=0.0005),
                "Plate vertex contact side=%d point=%s hull=%.8f gap=%.8f legacy_ray=%.8f"%[side,str(point),hull_x,gap,old_ray])
            if gap>0.0:
                outer_count+=1
                outer_min=minf(outer_min,gap)
                outer_max=maxf(outer_max,gap)
            else:
                inner_count+=1
                inner_min=minf(inner_min,gap)
                inner_max=maxf(inner_max,gap)
        check(outer_count>0 and inner_count>0,"Plate spans outer and inner skin")
        # Test actual face interiors as well as corners. Mixed inner/outer
        # triangles are the closed side walls, so do not require a fixed gap.
        for i in range(0,plate_faces.size(),3):
            var a: Vector3=plate_faces[i]
            var b: Vector3=plate_faces[i+1]
            var c: Vector3=plate_faces[i+2]
            var ga: float=float(side)*a.x-hull_x_at(hull_faces,side,a.y,a.z)
            var gb: float=float(side)*b.x-hull_x_at(hull_faces,side,b.y,b.z)
            var gc: float=float(side)*c.x-hull_x_at(hull_faces,side,c.y,c.z)
            if (ga>0 and gb>0 and gc>0) or (ga<0 and gb<0 and gc<0):
                for sample in [(a+b+c)/3.0,(a+b)*0.5,(b+c)*0.5,(c+a)*0.5]:
                    var gap: float=float(side)*sample.x-hull_x_at(hull_faces,side,sample.y,sample.z)
                    check(is_finite(gap) and (absf(gap-0.012)<=0.0006 if ga>0 else absf(gap+0.004)<=0.0006),
                        "Plate face contact side=%d point=%s gap=%.8f"%[side,str(sample),gap])
        print("M01 relief side=",side," outer=[",outer_min,",",outer_max,"] inner=[",inner_min,",",inner_max,"] legacy_ray_delta=",ray_delta)
        # The top-level rim segments must follow all three coordinates.
        var sign: float=float(side)
        var expected: Array[Vector3]=[Vector3(sign*0.13,0.602,-1.47),
            Vector3(sign*0.27,0.582,-1.08),Vector3(sign*0.35,0.566,-0.76),
            Vector3(sign*0.43,0.566,0),Vector3(sign*0.40,0.566,0.72),
            Vector3(sign*0.32,0.566,1.20)]
        for i in range(expected.size()-1):
            var rim: MeshInstance3D=model.get_node("BordePatrulla_%d_%d"%[side,i]) as MeshInstance3D
            var segment: Vector3=expected[i+1]-expected[i]
            check(rim.basis.z.normalized().dot(segment.normalized())>0.99999,"Rim follows slope and yaw")
            check(rim.position.is_equal_approx((expected[i]+expected[i+1])*0.5),"Rim center aligned")
            var length: float=(rim.mesh as BoxMesh).size.z
            check(is_equal_approx(length,segment.length()+0.014),"Rim joint overlap retained")

func triangles_of(model: Node3D) -> int:
    var count: int = 0
    for piece in model.find_children("*","MeshInstance3D",true,false):
        count += int(float((piece as MeshInstance3D).mesh.get_faces().size())/3.0)
    return count

func check_live_battle() -> void:
    var parent := Node3D.new()
    var state: Dictionary = {"units":[]}
    state[Identity.STATE_FIELD] = {"0":"dominio_turquesa","1":"orden_onix"}
    var cells: Dictionary = {}
    for i in range(12):
        var cell := Vector2i(i,0)
        var unit: Dictionary = Roles.make_unit("M01-%d" % i,0,cell,"patrol")
        if i == 10:
            unit["hp"] = 2
        state["units"].append(unit)
        cells[cell] = {"kind":"water","seen":true,"visible":true}
    var hidden_cell := Vector2i(12,0)
    state["units"].append(Roles.make_unit("M01-hidden",1,hidden_cell,"patrol"))
    cells[hidden_cell] = {"kind":"water","seen":true,"visible":false}
    var original: Dictionary = state.duplicate(true)
    var stats: Dictionary = Terrain._make_units(parent,state,cells,"M01-0",0)
    check(int(stats.get("patrol_visible",0)) == 12,"All twelve visible patrols retain native model")
    check(int(stats.get("patrol_lod8",0)) == 8,"Eight LOD8 and four LOD6")
    check(int(stats.get("hidden_enemies",0)) == 1,"Hidden enemy not exposed")
    var detailed: Node3D = parent.get_node_or_null("Unidad3D_M01-0") as Node3D
    var light: Node3D = parent.get_node_or_null("Unidad3D_M01-10") as Node3D
    check(detailed != null and light != null,"Both LODs present in battle renderer")
    if detailed != null and light != null:
        check(int(detailed.get_meta("patrol_lod",0)) == 8 and int(light.get_meta("patrol_lod",0)) == 6,"Correct battle LODs")
        check(triangles_of(light) < triangles_of(detailed),"Real LOD6 triangle reduction")
        check(int(light.get_meta("patrol_damage",-1)) == 3,"HP visual damage only")
        check(int(detailed.get_meta("tarvoka_patrol_visual_faction",-1)) == 6,"Chosen art faction")
        check(int(detailed.get_meta("faction",-1)) == 0,"Logical side preserved")
        check(detailed.scale.is_equal_approx(Vector3.ONE*0.64),"Fits grid cell")
        check(detailed.position.is_equal_approx(Terrain.world_at(Vector2i.ZERO)+Vector3(0,Terrain.height_at(cells,Vector2i.ZERO)-0.07,0)),"Waterline placement")
        print("M01 battle LOD6 triangles=",triangles_of(light)," LOD8 triangles=",triangles_of(detailed))
    check(not parent.has_node("Unidad3D_M01-hidden"),"Fog does not instantiate hidden enemy")
    check(state == original,"Battle state never mutated")
    parent.free()

# Exercise two actual factory instances. The shared Shader resource must
# not share mutable material phase between models or factions.
# Sample actual triangle solids along x-directed rays. Deduplicate hits
# at shared triangle edges before pairing interior intervals. This checks
# contact, not merely overlapping AABBs of two effects.
func patrol_fx_faces(part: MeshInstance3D) -> PackedVector3Array:
    var group: Node3D=part.get_parent() as Node3D
    var result: PackedVector3Array=part.mesh.get_faces()
    var xf: Transform3D=group.transform*part.transform
    for i in range(result.size()):
        result[i]=xf*result[i]
    return result

func patrol_fx_intervals(faces: PackedVector3Array,y: float,z: float) -> PackedFloat32Array:
    var hits:=PackedFloat32Array()
    var start:=Vector3(-2,y,z)
    var end:=Vector3(2,y,z)
    for i in range(0,faces.size(),3):
        var hit: Variant=Geometry3D.segment_intersects_triangle(start,end,faces[i],faces[i+1],faces[i+2])
        if hit is Vector3:
            var point: Vector3=hit
            hits.append(point.x)
    hits.sort()
    var distinct:=PackedFloat32Array()
    for x in hits:
        if distinct.is_empty() or absf(x-distinct[distinct.size()-1])>0.00001:
            distinct.append(x)
    return distinct

func patrol_fx_contact(a: MeshInstance3D,b: MeshInstance3D) -> bool:
    var ag: Node3D=a.get_parent() as Node3D
    var bg: Node3D=b.get_parent() as Node3D
    var box_a: AABB=ag.transform*a.transform*a.get_aabb()
    var box_b: AABB=bg.transform*b.transform*b.get_aabb()
    if not box_a.intersects(box_b):
        return false
    var region: AABB=box_a.intersection(box_b)
    if region.size.x<=0.0 or region.size.y<=0.0 or region.size.z<=0.0:
        return false
    var af: PackedVector3Array=patrol_fx_faces(a)
    var bf: PackedVector3Array=patrol_fx_faces(b)
    for yi in range(11):
        var y: float=region.position.y+region.size.y*(float(yi)+0.5)/11.0
        for zi in range(11):
            var z: float=region.position.z+region.size.z*(float(zi)+0.5)/11.0
            var ia: PackedFloat32Array=patrol_fx_intervals(af,y,z)
            if ia.is_empty() or ia.size()%2!=0:
                continue
            var ib: PackedFloat32Array=patrol_fx_intervals(bf,y,z)
            if ib.is_empty() or ib.size()%2!=0:
                continue
            for i in range(0,ia.size(),2):
                for j in range(0,ib.size(),2):
                    if minf(ia[i+1],ib[j+1])-maxf(ia[i],ib[j])>0.0001:
                        return true
    return false

func check_patrol_shader_clock() -> void:
    var first: Node3D=Art.build("patrol",0,true,13)
    var second: Node3D=Art.build("patrol",1,true,13)
    if first==null or second==null:
        check(false,"Two inspection models for shader clock")
        if first!=null:
            first.free()
        if second!=null:
            second.free()
        return
    var first_cloud: MeshInstance3D=first.get_node("DanoPatrulla/Humo/HumoNube_0") as MeshInstance3D
    var upper_cloud: MeshInstance3D=first.get_node("DanoPatrulla/HumoSuperior/HumoNube_0") as MeshInstance3D
    var second_cloud: MeshInstance3D=second.get_node("DanoPatrulla/Humo/HumoNube_0") as MeshInstance3D
    var one: ShaderMaterial=first_cloud.material_override as ShaderMaterial
    var upper: ShaderMaterial=upper_cloud.material_override as ShaderMaterial
    var two: ShaderMaterial=second_cloud.material_override as ShaderMaterial
    if one==null or upper==null or two==null:
        check(false,"Inspection smoke uses actual shader materials")
        first.free()
        second.free()
        return
    check(one!=two and one!=upper and one.shader==two.shader and one.shader==upper.shader,"Shared shader, independent material state")
    Art.set_patrol_damage(first,3)
    # Test real indexed plume and flame surfaces at nine evenly spaced
    # phases of the native ambient animation. No scene-tree raycast needed.
    var source_fire: Node3D=first.get_node("DanoPatrulla/FuegoSecundario") as Node3D
    for step in range(9):
        Art.animate_patrol_damage(first,float(step)/8.0)
        check(patrol_fx_contact(first_cloud,upper_cloud),"Continuous actual smoke volumes at phase %d"%step)
        var contact: bool=false
        for part in source_fire.get_children():
            if patrol_fx_contact(first_cloud,part as MeshInstance3D):
                contact=true
                break
        check(contact,"Actual smoke meets aft flame volume at phase %d"%step)
    Art.set_patrol_damage(first,3)
    Art.set_patrol_damage(second,2)
    check(Art.animate_patrol_damage(first,0.25),"Animate shader clock")
    check(is_equal_approx(float(one.get_shader_parameter("phase")),0.3+TAU*0.25),"Lower plume phase follows clock")
    check(is_equal_approx(float(upper.get_shader_parameter("phase")),1.7+TAU*0.25),"Upper plume phase follows clock")
    check(is_equal_approx(float(two.get_shader_parameter("phase")),0.3),"Another faction phase unaffected")
    var quarter: float=float(one.get_shader_parameter("phase"))
    Art.animate_patrol_damage(first,1.25)
    check(is_equal_approx(float(one.get_shader_parameter("phase")),quarter),"Wrapped phase has no cumulative drift")
    Art.animate_patrol_damage(first,-0.75)
    check(is_equal_approx(float(one.get_shader_parameter("phase")),quarter),"Negative clock wraps deterministically")
    var smoke_pose: Transform3D=(first_cloud.get_parent() as Node3D).transform
    check(not Art.animate_patrol_damage(first,NAN) and not Art.animate_patrol_damage(first,INF),"Invalid clock rejected")
    check(is_equal_approx(float(one.get_shader_parameter("phase")),quarter) and (first_cloud.get_parent() as Node3D).transform.is_equal_approx(smoke_pose),"Invalid clock leaves shader and transform untouched")
    Art.animate_patrol_damage(first,1.0)
    check(is_equal_approx(float(one.get_shader_parameter("phase")),0.3),"Cycle closes at phase zero")
    Art.animate_patrol_damage(first,0.75)
    Art.set_patrol_damage(first,4,0.4)
    check(is_equal_approx(float(one.get_shader_parameter("phase")),0.3) and not Art.animate_patrol_damage(first,0.5),"Sink resets and freezes shader")
    Art.set_patrol_damage(first,0)
    check(is_equal_approx(float(upper.get_shader_parameter("phase")),1.7) and not Art.animate_patrol_damage(first,0.5),"Repair resets and freezes upper shader")
    first.free()
    second.free()

func _run() -> void:
    check_live_battle()
    check_patrol_shader_clock()
    var workload: Array = []
    var workload_lod6: Array = []
    var shared_enamel: Texture2D
    var shared_surfaces: Dictionary={}
    var shared_hardware: Texture2D
    for faction in range(-1,8):
        var low_meshes: int = 0
        var low_triangles: int = 0
        for lod in [6,8,13]:
            var model: Node3D = Art.build("patrol",faction,true,lod)
            check(model != null,"Factory")
            if model == null:
                continue
            check(model.get_meta("patrol_art_revision","") == "1.21","Correct revision")
            check_patrol_lenses(model,lod)
            check_patrol_equipment(model,lod)
            check_patrol_hard_surface(model,lod)
            check_patrol_access(model,lod)
            for path in ["RegistroPopaPatrulla","CabinaPatrulla/PuertaTrasera"]:
                var hardware: MeshInstance3D=model.get_node(path) as MeshInstance3D
                var hardware_mat: StandardMaterial3D=hardware.material_override as StandardMaterial3D
                check(hardware.get_meta("patrol_hardware_v112",false)==(lod>=13),"Hardware texture inspection only")
                if lod>=13:
                    check(hardware_mat.albedo_texture!=null and is_equal_approx(hardware_mat.metallic,0.36) and is_equal_approx(hardware_mat.roughness,0.55),"Distinct opaque metal hardware")
                    if shared_hardware==null and hardware_mat.albedo_texture!=null:
                        shared_hardware=hardware_mat.albedo_texture
                        var panel_image: Image=shared_hardware.get_image()
                        check(panel_image!=null and panel_image.get_size()==Vector2i(128,128) and panel_image.has_mipmaps(),"One shared mipmapped hardware panel")
                        if panel_image!=null:
                            var opaque: bool=true
                            for y in range(128):
                                for x in range(128):
                                    opaque=opaque and panel_image.get_pixel(x,y).a>0.999
                            check(opaque,"Hardware texture fully opaque")
                    else:
                        check(hardware_mat.albedo_texture==shared_hardware,"Hardware texture shared across panels and factions")
                else:
                    check(hardware_mat.albedo_texture==null,"Tactical hardware has no new texture")
            for path in ["CascoNaval","CubiertaPatrulla","CabinaPatrulla/CarcasaCabina","CabinaPatrulla/FaccionTechoCabina"]:
                var part: MeshInstance3D = model.get_node_or_null(path) as MeshInstance3D
                check(part != null and closed(part.mesh),"Closed "+path)
            var roof: MeshInstance3D = model.get_node("CabinaPatrulla/FaccionTechoCabina") as MeshInstance3D
            if faction >= 0:
                check((roof.material_override as StandardMaterial3D).albedo_color.is_equal_approx(Art.faction_paint_color(faction)),"Faction")
            else:
                check((roof.material_override as StandardMaterial3D).albedo_color.is_equal_approx(Color("#4F626A")),"Neutral naval identity")
            check(roof.get_meta("patrol_cabin_roof_v17",false)==(lod>=13),"Sculpted roof inspection tier")
            check(roof.mesh.get_faces().size()==(140 if lod>=13 else 92)*3,"Roof triangle budget")
            var enamel: StandardMaterial3D = roof.material_override as StandardMaterial3D
            check(roof.get_meta("patrol_ornament_v18",false)==(lod>=13),"Ornament only in inspection tier")
            if lod>=13:
                check(enamel.albedo_texture!=null and enamel.uv1_triplanar and not enamel.texture_repeat and is_equal_approx(enamel.roughness,0.72),"Opaque ornamental material")
                if shared_enamel==null and enamel.albedo_texture!=null:
                    shared_enamel=enamel.albedo_texture
                    var sheet: Image=shared_enamel.get_image()
                    check(sheet!=null and sheet.get_size()==Vector2i(128,128) and sheet.has_mipmaps(),"One mipmapped enamel atlas")
                    if sheet!=null and sheet.get_size()==Vector2i(128,128):
                        check(absf(sheet.get_pixel(64,64).r-0.96)<0.005,"Light center")
                        check(absf(sheet.get_pixel(115,64).r-0.75)<0.005,"Dark decorative frame")
                        check(absf(sheet.get_pixel(105,105).r-0.68)<0.005,"Ornamental corner")
                        var opaque: bool=true
                        for py in range(128):
                            for px in range(128):
                                if sheet.get_pixel(px,py).a<0.999:
                                    opaque=false
                        check(opaque,"All decorative pixels opaque")
                else:
                    check(shared_enamel==enamel.albedo_texture,"Same texture across factions")
                check((roof.get_aabb().size*enamel.uv1_scale).is_equal_approx(Vector3.ONE*0.94),"Ornament fits roof")
                for side in [-1,1]:
                    var accent: MeshInstance3D=model.get_node("CabinaPatrulla/FaccionPanelCabina_%d"%side) as MeshInstance3D
                    check(accent.get_meta("patrol_ornament_v18",false) and (accent.material_override as StandardMaterial3D).albedo_texture==shared_enamel,"Same decorative texture on cabin accents")
            else:
                check(enamel.albedo_texture==null,"LOD6/8 paint unchanged")
            var cabin: MeshInstance3D = model.get_node("CabinaPatrulla/CarcasaCabina") as MeshInstance3D
            check((roof.transform*roof.get_aabb()).intersects(cabin.transform*cabin.get_aabb()),"Roof overlaps cabin volume")
            var plinth: MeshInstance3D = model.get_node("CabinaPatrulla/ZocaloCabina") as MeshInstance3D
            check(plinth.get_meta("patrol_cabin_plinth_v17",false)==(lod>=13),"Cabin plinth tier")
            if lod>=13:
                check((plinth.material_override as StandardMaterial3D).albedo_color.is_equal_approx(Color("#414F5A")),"Dark cabin plinth")
            var optical_texture: Texture2D
            var pane_count: int = 0
            for candidate in model.get_node("CabinaPatrulla").get_children():
                if not candidate is MeshInstance3D or not str(candidate.name).begins_with("Cristal"):
                    continue
                var pane: MeshInstance3D = candidate as MeshInstance3D
                var optical: StandardMaterial3D = pane.material_override as StandardMaterial3D
                pane_count += 1
                check(pane.get_meta("patrol_optical_finish_v17",false)==(lod>=13),"Optical finish tier")
                if lod>=13:
                    check(optical.albedo_texture!=null and optical.uv1_triplanar and is_equal_approx(optical.roughness,0.20),"Inspection glazing surface")
                    if optical_texture==null:
                        optical_texture=optical.albedo_texture
                    else:
                        check(optical_texture==optical.albedo_texture,"Shared glazing resource")
                    var pane_bounds: AABB = pane.get_aabb()
                    check((pane_bounds.size*optical.uv1_scale).is_equal_approx(Vector3.ONE*0.94),"Glazing texture fits each pane")
                else:
                    check(optical.albedo_texture==null and is_equal_approx(optical.roughness,0.27),"Original tactical glazing")
            check(pane_count==6,"All six cabin panes inspected")
            check(model.has_node("BarandaPatrulla_1") == (lod >= 13),"LOD")
            var hull: Node3D = model.get_node("CascoNaval") as Node3D
            var rest: Transform3D = hull.transform
            var bounds: AABB = (hull as MeshInstance3D).mesh.get_aabb()
            check(bounds.position.z < -1.70 and bounds.end.z > 1.19,"Longer bow and unchanged stern")
            var cap_deck: MeshInstance3D=model.get_node("CubiertaPatrulla") as MeshInstance3D
            var cap_bounds: AABB=cap_deck.mesh.get_aabb()
            check(closed(cap_deck.mesh),"Deck remains a closed solid after cap inset")
            check(absf(cap_bounds.position.z-bounds.position.z-0.012)<0.0001,"Bow cap separated from hull plane")
            check(absf(bounds.end.z-cap_bounds.end.z-0.012)<0.0001,"Stern cap separated from hull plane")
            for surface_name in ["CascoNaval","CubiertaPatrulla"]:
                var surface: MeshInstance3D=model.get_node(surface_name) as MeshInstance3D
                var surface_mat: StandardMaterial3D=surface.material_override as StandardMaterial3D
                check(surface.get_meta("patrol_surface_v110",false)==(lod>=13),"Inspection-only decorative surface")
                if lod>=13:
                    check(surface_mat.albedo_texture!=null and surface_mat.uv1_triplanar and not surface_mat.texture_repeat,"Opaque fitted surface")
                    check((surface.get_aabb().size*surface_mat.uv1_scale).is_equal_approx(Vector3.ONE*0.94),"Surface fits native bounds")
                    check(is_equal_approx(surface_mat.roughness,0.79 if surface_name=="CubiertaPatrulla" else 0.70),"Surface roughness")
                    if not shared_surfaces.has(surface_name) and surface_mat.albedo_texture!=null:
                        shared_surfaces[surface_name]=surface_mat.albedo_texture
                        var pigment: Image=surface_mat.albedo_texture.get_image()
                        check(pigment!=null and pigment.get_size()==Vector2i(128,128) and pigment.has_mipmaps(),"Mipmapped pigment")
                        if pigment!=null and pigment.get_size()==Vector2i(128,128):
                            var opaque: bool=true
                            var low: float=1.0
                            var high: float=0.0
                            for py in range(128):
                                for px in range(128):
                                    var pixel: Color=pigment.get_pixel(px,py)
                                    opaque=opaque and pixel.a>0.999 and is_equal_approx(pixel.r,pixel.g) and is_equal_approx(pixel.g,pixel.b)
                                    low=minf(low,pixel.r)
                                    high=maxf(high,pixel.r)
                            check(opaque and high-low>0.15,"Neutral opaque decorative contrast")
                    else:
                        check(shared_surfaces.get(surface_name)==surface_mat.albedo_texture,"Shared pigment across factions")
                else:
                    check(surface_mat.albedo_texture==null,"Tactical surface unchanged")
            if lod>=13:
                check(shared_surfaces.get("CascoNaval")!=shared_surfaces.get("CubiertaPatrulla"),"Independent hull/deck pigments")
            check_patrol_relief(model,lod)
            check(model.has_node("BordePatrulla_1_0") == (lod >= 13),"Deck relief LOD")
            check(model.has_node("RefuerzoCasco_1_0") == (lod >= 13),"Hull trim LOD")
            var cabin_panel: MeshInstance3D = model.get_node_or_null("CabinaPatrulla/FaccionPanelCabina_1") as MeshInstance3D
            check((cabin_panel != null) == (lod >= 13),"Cabin identity LOD")
            if cabin_panel != null and faction >= 0:
                check((cabin_panel.material_override as StandardMaterial3D).albedo_color.is_equal_approx(Art.faction_paint_color(faction)),"Cabin panel faction")
            var meshes: int = Art.inspect_meshes(model)
            var triangles: int = 0
            for piece in model.find_children("*","MeshInstance3D",true,false):
                triangles += int(float((piece as MeshInstance3D).mesh.get_faces().size())/3.0)
            if lod == 6:
                low_meshes = meshes
                low_triangles = triangles
            elif lod == 8:
                check(low_meshes <= meshes and low_triangles < triangles,"Reduced geometry in LOD6")
                low_meshes = meshes
                low_triangles = triangles
            else:
                check(low_meshes < meshes and low_triangles < triangles,"Reduced geometry in LOD8")
            if faction == 0:
                print("M01 LOD",lod,": meshes=",meshes," triangles=",triangles)
            var hatch: Node3D = model.get_node("RegistroPopaPatrulla") as Node3D
            var hatch_rest: Transform3D = hatch.transform
            check(model.has_node("CabinaPatrulla/PuertaTrasera"),"Aft cabin service relief")
            check(model.has_node("RotorPatrulla_1/CentroRotor"),"Visible underbody rotor")
            check(model.has_node("UnionRotor_1"),"Rotor shaft joins stern")
            check(model.has_node("MastilPatrulla/AntenaVisual_1") == (lod >= 13),"Mast detail LOD")
            var fx: Node3D = model.get_node("DanoPatrulla") as Node3D
            var cloud_bounds: Array[AABB] = []
            for group_name in ["Humo","HumoSuperior"]:
                var group: Node3D = fx.get_node(group_name) as Node3D
                check(group.get_child_count()==(1 if lod>=13 else 2),"Smoke mesh inventory")
                var merged := AABB()
                var previous := AABB()
                for j in range(group.get_child_count()):
                    var cloud: MeshInstance3D=group.get_child(j) as MeshInstance3D
                    var bounds_cloud: AABB=group.transform*cloud.transform*cloud.get_aabb()
                    var cloud_mat: StandardMaterial3D=cloud.material_override as StandardMaterial3D
                    check(cloud.get_meta("patrol_smoke_finish_v19",false),"Smoke finish metadata")
                    if lod>=13:
                        check(cloud.mesh is ArrayMesh and cloud.get_meta("patrol_plume_v119",false) and cloud.mesh.get_faces().size()==504*3 and closed(cloud.mesh),"Continuous indexed plume is closed with exact face budget")
                        check(bounds_cloud.size.x>=0.35 and bounds_cloud.size.z>=0.40,"Billowing lateral smoke envelope")
                        if group_name=="HumoSuperior":
                            check(bounds_cloud.size.y<bounds_cloud.size.x*1.5,"Expanded upper crown, not a narrow spindle")
                        else:
                            check(bounds_cloud.size.y>bounds_cloud.size.x*1.6,"Lower plume retains upward rise")
                        check_deformed_normals(cloud.mesh,"smoke")
                        check(Art.is_patrol_soft_smoke(cloud),"Only explicit shader smoke is transparent")
                        var soft: ShaderMaterial=cloud.material_override as ShaderMaterial
                        if soft!=null and soft.shader!=null:
                            check(is_equal_approx(float(soft.get_shader_parameter("density")),0.82 if group_name=="HumoSuperior" else 0.96),"Distinct smoke densities")
                            check(soft.shader.code.contains("ALPHA = clamp") and soft.shader.code.contains("depth_draw_never"),"Soft alpha and no depth write")
                        check(cloud.get_meta("patrol_cloud_pigment_v115",false),"Stratified ash pigment")
                        check_opaque_pigment(cloud.mesh,"smoke")
                        var cloud_arrays: Array=cloud.mesh.surface_get_arrays(0)
                        # Report missing arrays cleanly instead of throwing a
                        # secondary conversion error that strands SceneTree QA.
                        if not cloud_arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array or not cloud_arrays[Mesh.ARRAY_COLOR] is PackedColorArray:
                            check(false,"Missing V1.16 plume vertex/pigment arrays")
                            continue
                        var cloud_vertices: PackedVector3Array=cloud_arrays[Mesh.ARRAY_VERTEX]
                        var cloud_colors: PackedColorArray=cloud_arrays[Mesh.ARRAY_COLOR]
                        check(cloud_vertices.size()==254,"One indexed plume with explicit welded poles")
                        if cloud_vertices.size()==254:
                            var source_ring:=AABB(cloud_vertices[29],Vector3.ZERO)
                            var crown_ring:=AABB(cloud_vertices[141],Vector3.ZERO)
                            for k in range(1,14):
                                source_ring=source_ring.expand(cloud_vertices[29+k])
                                crown_ring=crown_ring.expand(cloud_vertices[141+k])
                            check(crown_ring.size.x>source_ring.size.x*1.8 and crown_ring.size.z>source_ring.size.z*2.0,"Crown expands irregularly above the narrow source")
                        var plume_faces: PackedVector3Array=cloud.mesh.get_faces()
                        for face in range(0,plume_faces.size(),3):
                            var face_normal: Vector3=(plume_faces[face+1]-plume_faces[face]).cross(plume_faces[face+2]-plume_faces[face])
                            check(face_normal.length_squared()>0.000000001,"Nondegenerate plume triangle")
                        if cloud_vertices.size()!=cloud_colors.size():
                            check(false,"Plume vertex/pigment size mismatch")
                            continue
                        for vertex_index in range(cloud_vertices.size()):
                            var sample: Vector3=group.transform*cloud.transform*cloud_vertices[vertex_index]
                            var mottling: float=0.035*sin(14.0*sample.x+9.0*sample.y+7.0*sample.z)*cos(11.0*sample.z-5.0*sample.y)
                            var shade: float=clampf(lerpf(0.53,1.0,clampf((sample.y-0.82)/0.85,0.0,1.0))+mottling,0.48,1.0)
                            check(absf(cloud_colors[vertex_index].r-shade)<0.006,"Pigment continuous across lobe intersections")
                    else:
                        check(cloud.mesh is SphereMesh and cloud_mat!=null and not cloud_mat.vertex_color_use_as_albedo and is_equal_approx(cloud_mat.roughness,1.0),"Original opaque tactical smoke")
                    if j==0:
                        merged=bounds_cloud
                    else:
                        check(previous.intersects(bounds_cloud),"Connected smoke lobes")
                        merged=merged.merge(bounds_cloud)
                    previous=bounds_cloud
                cloud_bounds.append(merged)
            check(cloud_bounds[0].intersects(cloud_bounds[1]),"Lower and upper smoke groups overlap")
            for group_name in ["Fuego","FuegoSecundario"]:
                var group: Node3D=fx.get_node(group_name) as Node3D
                check(group.get_child_count()==(3 if lod>=13 else 2),"Flame mesh inventory")
                for candidate in group.get_children():
                    var tongue: MeshInstance3D=candidate as MeshInstance3D
                    var flame_mat: StandardMaterial3D=tongue.material_override as StandardMaterial3D
                    check(flame_mat.emission_enabled and is_equal_approx(flame_mat.emission_energy_multiplier,0.28 if lod>=13 else 0.42),"Restrained flame glow")
                    if lod>=13:
                        check(tongue.mesh is ArrayMesh and tongue.get_meta("patrol_flame_sculpt_v19",false) and tongue.get_meta("patrol_flame_v114",false),"Sculpted inspection flame")
                        check_deformed_normals(tongue.mesh,"flame")
                        var fire_bounds: AABB=group.transform*tongue.transform*tongue.get_aabb()
                        check(tongue.get_meta("patrol_combustion_v117",false) and fire_bounds.position.y<0.60 and fire_bounds.end.y>0.72,"Combustion physically reaches deck and rises")
                        check(tongue.get_meta("patrol_flame_pigment_v115",false) and flame_mat.vertex_color_use_as_albedo,"Heat-gradient flame pigment")
                        check_opaque_pigment(tongue.mesh,"flame")
                        check(tongue.mesh.get_faces().size()==int(tongue.get_meta("patrol_flame_source_faces",0)),"Unchanged flame triangle inventory")
                        check(is_equal_approx(tongue.get_aabb().size.y,float(tongue.get_meta("patrol_flame_source_height",0.0))),"Flame retains original height")
                    else:
                        var tapered: CylinderMesh=tongue.mesh as CylinderMesh
                        check(tapered!=null and tapered.top_radius<tapered.bottom_radius,"Tactical tapered flame")
            var soft_count: int=0
            for part in model.find_children("*","MeshInstance3D",true,false):
                var mesh_part: MeshInstance3D=part as MeshInstance3D
                if Art.is_patrol_soft_smoke(mesh_part):
                    soft_count+=1
                    continue
                var mat: StandardMaterial3D=mesh_part.material_override as StandardMaterial3D
                check(mat!=null and mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"Opaque non-smoke material")
            check(soft_count==(2 if lod>=13 else 0),"Exact intentional inspection-only shader inventory")
            var origin: Vector3 = model.position
            for stage in range(5):
                check(Art.set_patrol_damage(model,stage,0.7),"Damage")
                check(model.position == origin,"Tactical origin unchanged")
                check(int(model.get_meta("patrol_damage",-1)) == stage,"Damage state")
                var visible_meshes: int = 0
                var visible_triangles: int = 0
                for piece in model.find_children("*","MeshInstance3D",true,false):
                    var visible_part: MeshInstance3D = piece as MeshInstance3D
                    var active: bool = true
                    var ancestor: Node = visible_part
                    while ancestor!=null:
                        if ancestor is Node3D and not (ancestor as Node3D).visible:
                            active=false
                            break
                        ancestor=ancestor.get_parent()
                    if active:
                        visible_meshes += 1
                        visible_triangles += int(float(visible_part.mesh.get_faces().size())/3.0)
                check(visible_meshes>0 and visible_meshes<=meshes and visible_triangles>0 and visible_triangles<=triangles,"Sane patrol workload")
                var row: Dictionary = {"faction":faction,"lod":lod,"damage":stage,"allocated_meshes":meshes,"visible_meshes":visible_meshes,"visible_triangles":visible_triangles}
                if lod == 6:
                    workload_lod6.append(row)
                else:
                    workload.append(row)
                if stage in [2,3]:
                    check(absf(hatch.rotation_degrees.z)>10,"Physical hatch damage")
                    var smoke: Node3D = model.get_node("DanoPatrulla/Humo") as Node3D
                    var rest_fx: Transform3D = smoke.transform
                    check(Art.animate_patrol_damage(model,0.25),"Persistent damage motion")
                    var moved: Transform3D = smoke.transform
                    check(not moved.is_equal_approx(rest_fx),"Smoke visibly moves")
                    Art.animate_patrol_damage(model,0.25)
                    check(smoke.transform.is_equal_approx(moved),"No cumulative effect drift")
                if stage == 3:
                    check(Art.pose_patrol(model,"move",0.25),"Critical cosmetic state does not disable gameplay pose")
                    check(int(model.get_meta("patrol_damage",-1)) == 3,"Motion preserves critical damage")
                if stage == 4:
                    check(hull.position.y < -1.0,"Sinking")
                    check(not Art.pose_patrol(model,"move",0.25),"No resurrection")
                    check(is_equal_approx(float(model.get_meta("patrol_sink_phase",-1.0)),0.7),"Partial sink progress stored")
                    var sunk_pose: Transform3D=hull.transform
                    Art.set_patrol_damage(model,4,0.7)
                    check(hull.transform.is_equal_approx(sunk_pose),"Repeated sink phase never drifts")
                    Art.set_patrol_damage(model,4,1.5)
                    check(is_equal_approx(float(model.get_meta("patrol_sink_phase",-1.0)),1.0),"Sink progress clamps")
                    check(hull.position.y < -2.0,"Complete sink remains below water")
                    var complete: Transform3D=hull.transform
                    Art.restore_model_pose("patrol",model)
                    check(hull.transform.is_equal_approx(complete),"Restoring action does not resurrect wreck")
                    check(not Art.animate_patrol_damage(model,0.4),"No effect motion on sunk wreck")
            Art.set_patrol_damage(model,0)
            check(is_zero_approx(float(model.get_meta("patrol_sink_phase",-1.0))),"Repair clears sink progress")
            check(hull.transform.is_equal_approx(rest),"Restore")
            check(hatch.transform.is_equal_approx(hatch_rest),"Hatch restored")
            check(not Art.animate_patrol_damage(model,0.25),"No effect animation after repair")
            check(Art.pose_model("patrol",model,"move",0.25),"Motion dispatch")
            check(absf((model.get_node("RotorPatrulla_1") as Node3D).rotation.z)>0.5,"Rotor movement")
            check(Art.pose_model("patrol",model,"attack",0.1,Vector2i(1,0)),"Action dispatch")
            var flash: Node3D = model.get_node("ModuloVisualPatrulla/DestelloVisual") as Node3D
            check(flash.visible,"Transient visual flash")
            Art.restore_model_pose("patrol",model)
            check(not flash.visible,"Flash cleared")
            check(Art.pose_model("patrol",model,"hit",0.12),"Impact pose dispatch")
            var hit: Node3D = model.get_node("DanoPatrulla/ImpactoVisualPatrulla") as Node3D
            check(hit.visible,"Transient impact")
            Art.restore_model_pose("patrol",model)
            check(not hit.visible,"Impact cleared")
            model.free()
    var output: String = ProjectSettings.globalize_path("res://build/qa/patrol-v1")
    check(DirAccess.make_dir_recursive_absolute(output)==OK,"Output")
    var view := SubViewport.new()
    view.size = Vector2i(900,650)
    view.transparent_bg = false # Opaque composited framebuffer for smoke proof.
    view.own_world_3d = true
    view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
    root.add_child(view)
    var env := WorldEnvironment.new()
    env.environment = Environment.new()
    env.environment.background_mode = Environment.BG_COLOR
    env.environment.background_color = Color("#263A48")
    env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.environment.ambient_light_color = Color("#C8D9E4")
    env.environment.ambient_light_energy = 0.85
    view.add_child(env)
    var light := DirectionalLight3D.new()
    light.rotation_degrees = Vector3(-55,-35,0)
    light.light_energy = 1.3
    view.add_child(light)
    var camera := Camera3D.new()
    camera.projection = Camera3D.PROJECTION_ORTHOGONAL
    camera.size = 2.3
    view.add_child(camera)
    camera.current = true
    var model: Node3D = Art.build("patrol",0,true,13)
    view.add_child(model)
    for i in range(16):
        camera.position = Vector3(4,3,-5) if i<5 else Vector3(-4,3,5)
        camera.look_at(Vector3(0,0.35,0),Vector3.UP)
        Art.set_patrol_damage(model,i if i<5 else 0,0.55 if i==4 else 0.0)
        if i == 6:
            Art.pose_patrol(model,"move",0.25)
        if i >= 9:
            camera.size = 1.6
            camera.position = Vector3(2.5,1.7,3.0) if i != 11 else Vector3(2.2,-1.8,3.0)
            camera.look_at(Vector3(0,0.75,0.25) if i != 11 else Vector3(0,0.12,1.0),Vector3.UP)
            Art.set_patrol_damage(model,3 if i == 10 else 0)
        if i == 14 or i == 15:
            camera.size = 1.8
            camera.position = Vector3(2.4,2.1,3.4)
            camera.look_at(Vector3(0,0.88,0.22),Vector3.UP)
            if i == 14:
                Art.set_patrol_damage(model,3)
            else:
                Art.pose_patrol(model,"hit",0.12)
        if i == 12 or i == 13:
            camera.size = 1.7
            camera.position = Vector3(2.4,1.9,-3.5) if i == 12 else Vector3(-2.4,1.9,-3.5)
            camera.look_at(Vector3(0,0.55,-0.85),Vector3.UP)
        if i == 8:
            Art.pose_patrol(model,"attack",0.10)
            camera.size = 1.7
        if i == 7:
            camera.position = Vector3(3,-2,4)
            camera.look_at(Vector3.ZERO,Vector3.UP)
        await process_frame
        await process_frame
        await process_frame
        var img: Image = view.get_texture().get_image()
        check(img != null and not img.is_empty(),"Real image")
        if img != null and not img.is_empty():
            check(img.save_png(output+"/patrol_%d.png" % i)==OK,"Saved image")
    # Matched inspection/tactical macro pair, without changing historical views.
    Art.set_patrol_damage(model,0)
    camera.size=1.08
    camera.position=Vector3(1.3,3.6,-1.2)
    camera.look_at(Vector3(0,1.06,0),Vector3.UP)
    var tactical: Node3D=Art.build("patrol",0,true,8)
    check(tactical!=null,"Tactical macro factory")
    if tactical!=null:
        view.add_child(tactical)
        tactical.hide()
        for macro_lod in [13,8]:
            model.visible=macro_lod==13
            tactical.visible=macro_lod==8
            await process_frame
            await process_frame
            await process_frame
            var macro: Image=view.get_texture().get_image()
            check(macro!=null and not macro.is_empty(),"Ornamental macro")
            if macro!=null and not macro.is_empty():
                check(macro.save_png(output+"/patrol_v18_roof_lod%d.png"%macro_lod)==OK,"Saved ornament macro")
        tactical.queue_free()
        model.show()
    # Fixed-camera damage comparison: no changes to historical 22 views.
    camera.size=1.7
    camera.position=Vector3(2.6,2.0,3.4)
    camera.look_at(Vector3(0,1.0,0.45),Vector3.UP)
    for macro_stage in [0,2,3]:
        Art.set_patrol_damage(model,macro_stage)
        await process_frame
        await process_frame
        await process_frame
        var damage_macro: Image=view.get_texture().get_image()
        check(damage_macro!=null and not damage_macro.is_empty(),"Damage macro")
        if damage_macro!=null and not damage_macro.is_empty():
            check(damage_macro.save_png(output+"/patrol_v19_damage_D%d.png"%macro_stage)==OK,"Saved damage macro")
    Art.set_patrol_damage(model,0)
    # Fixed D0 closeups of the revised hull/deck; preserve all 25 prior views.
    camera.size=1.9
    for surface_view in ["port","starboard","deck"]:
        if surface_view=="deck":
            camera.position=Vector3(0.1,4.2,0.1)
            camera.look_at(Vector3(0,0.42,0),Vector3.BACK)
            camera.size=2.3
        else:
            camera.position=Vector3(-4.2 if surface_view=="port" else 4.2,1.3,0.3)
            camera.look_at(Vector3(0,0.38,0),Vector3.UP)
        await process_frame
        await process_frame
        await process_frame
        var surface_macro: Image=view.get_texture().get_image()
        check(surface_macro!=null and not surface_macro.is_empty(),"Surface macro")
        if surface_macro!=null and not surface_macro.is_empty():
            check(surface_macro.save_png(output+"/patrol_v110_"+surface_view+".png")==OK,"Saved surface macro")
    # Full-length views complement the deliberately cropped V1.10 macros.
    for full_view in ["port","starboard","deck","stern"]:
        if full_view=="deck":
            camera.size=3.4
            camera.position=Vector3(0.1,4.2,-0.23)
            camera.look_at(Vector3(0,0.42,-0.23),Vector3.BACK)
        elif full_view=="stern":
            camera.size=1.65
            camera.position=Vector3(2.1,2.0,3.4)
            camera.look_at(Vector3(0,0.48,0.87),Vector3.UP)
        else:
            camera.size=2.7
            camera.position=Vector3(-4.2 if full_view=="port" else 4.2,1.3,-0.23)
            camera.look_at(Vector3(0,0.65,-0.23),Vector3.UP)
        await process_frame
        await process_frame
        await process_frame
        var full_macro: Image=view.get_texture().get_image()
        check(full_macro!=null and not full_macro.is_empty(),"Full surface view")
        if full_macro!=null and not full_macro.is_empty():
            check(full_macro.save_png(output+"/patrol_v111_"+full_view+".png")==OK,"Saved full surface view")
    # Identical front/rear cameras for visual comparison of LOD13 hardware
    # against the unchanged tactical LOD8. Keep the earlier 32 camera names.
    var hardware_tactical: Node3D=Art.build("patrol",0,true,8)
    check(hardware_tactical!=null,"Hardware macro tactical factory")
    if hardware_tactical!=null:
        view.add_child(hardware_tactical)
        for hardware_view in ["front","aft"]:
            camera.size=1.05 if hardware_view=="front" else 1.25
            if hardware_view=="front":
                camera.position=Vector3(1.4,1.45,-3.2)
                camera.look_at(Vector3(0,0.93,-0.20),Vector3.UP)
            else:
                camera.position=Vector3(1.35,2.2,3.1)
                camera.look_at(Vector3(0,0.72,0.58),Vector3.UP)
            for hardware_lod in [13,8]:
                model.visible=hardware_lod==13
                hardware_tactical.visible=hardware_lod==8
                await process_frame
                await process_frame
                await RenderingServer.frame_post_draw
                var hardware_image: Image=view.get_texture().get_image()
                check(hardware_image!=null and not hardware_image.is_empty(),"Real hardware macro")
                if hardware_image!=null and not hardware_image.is_empty():
                    check(hardware_image.save_png(output+"/patrol_v112_%s_lod%d.png"%[hardware_view,hardware_lod])==OK,"Saved hardware macro")
        for access_view in ["port","starboard"]:
            camera.size=0.78
            camera.position=Vector3(-3.0 if access_view=="port" else 3.0,1.15,1.15)
            camera.look_at(Vector3(0,0.83,0.27),Vector3.UP)
            for access_lod in [13,8]:
                model.visible=access_lod==13
                hardware_tactical.visible=access_lod==8
                await process_frame
                await process_frame
                await RenderingServer.frame_post_draw
                var access_image: Image=view.get_texture().get_image()
                check(access_image!=null and not access_image.is_empty(),"Real access macro")
                if access_image!=null and not access_image.is_empty():
                    check(access_image.save_png(output+"/patrol_v113_%s_lod%d.png"%[access_view,access_lod])==OK,"Saved access macro")
        for equipment_view in ["mast","bow","stern","access"]:
            if equipment_view=="mast":
                # The factory may scale the ship. Frame the real scene node
                # instead of assuming an unscaled world-space mast height.
                camera.size=0.74
                var mast_node: Node3D=model.get_node("MastilPatrulla") as Node3D
                var mast_focus: Vector3=mast_node.to_global(Vector3(0,0.21,0))
                camera.position=mast_focus+Vector3(1.3,0.48,-2.5)
                camera.look_at(mast_focus,Vector3.UP)
            elif equipment_view=="bow":
                camera.size=1.10
                camera.position=Vector3(1.4,1.48,-3.2)
                camera.look_at(Vector3(0,0.64,-0.96),Vector3.UP)
            elif equipment_view=="stern":
                camera.size=0.96
                camera.position=Vector3(0.95,0.42,3.2)
                camera.look_at(Vector3(0,0.23,1.12),Vector3.UP)
            else:
                camera.size=1.20
                camera.position=Vector3(3.2,0.98,1.15)
                camera.look_at(Vector3(0,0.76,0.30),Vector3.UP)
            for equipment_lod in [13,8]:
                model.visible=equipment_lod==13
                hardware_tactical.visible=equipment_lod==8
                if equipment_view=="mast":
                    var active_model: Node3D=model if equipment_lod==13 else hardware_tactical
                    var active_mast: Node3D=active_model.get_node("MastilPatrulla") as Node3D
                    var frame_extent: Vector2=Vector2(view.size)
                    for anchor in [Vector3(0,0,0),Vector3(-0.17,0.435,0),Vector3(0.17,0.435,0)]:
                        var screen_point: Vector2=camera.unproject_position(active_mast.to_global(anchor))
                        check(Rect2(frame_extent*0.08,frame_extent*0.84).has_point(screen_point),"Mast base and sensor inside matched macro safe frame")
                await process_frame
                await process_frame
                await RenderingServer.frame_post_draw
                var equipment_image: Image=view.get_texture().get_image()
                check(equipment_image!=null and not equipment_image.is_empty(),"Real equipment macro")
                if equipment_image!=null and not equipment_image.is_empty():
                    check(equipment_image.save_png(output+"/patrol_v114_%s_lod%d.png"%[equipment_view,equipment_lod])==OK,"Saved equipment macro")
        # Matched LOD8/13 captures of the actual lenses and D3 effects.
        for finish_view in ["lights","damage"]:
            var finish_focus: Vector3
            if finish_view=="lights":
                camera.size=0.95
                finish_focus=model.to_global(Vector3(0,1.10,0.12))
                camera.position=finish_focus+Vector3(0,2.5,-1.7)
            else:
                camera.size=1.55
                finish_focus=model.to_global(Vector3(0.12,1.18,0.27))
                camera.position=finish_focus+Vector3(2.4,1.35,2.8)
            camera.look_at(finish_focus,Vector3.UP)
            for finish_lod in [13,8]:
                var active_finish: Node3D=model if finish_lod==13 else hardware_tactical
                model.visible=finish_lod==13
                hardware_tactical.visible=finish_lod==8
                Art.set_patrol_damage(active_finish,3 if finish_view=="damage" else 0)
                await process_frame
                await process_frame
                await RenderingServer.frame_post_draw
                var finish_image: Image=view.get_texture().get_image()
                check(finish_image!=null and not finish_image.is_empty(),"Real finish macro")
                if finish_image!=null and not finish_image.is_empty():
                    check(finish_image.save_png(output+"/patrol_v115_%s_lod%d.png"%[finish_view,finish_lod])==OK,"Saved finish macro")
        # Whole-silhouette two-sided evidence, with full plume in frame.
        model.show()
        hardware_tactical.hide()
        for plume_side in ["port","starboard"]:
            var plume_focus: Vector3=model.to_global(Vector3(0,0.83,0))
            camera.size=3.45
            camera.position=plume_focus+Vector3(-4.0 if plume_side=="port" else 4.0,2.5,3.8)
            camera.look_at(plume_focus,Vector3.UP)
            for plume_stage in [2,3]:
                Art.set_patrol_damage(model,plume_stage)
                await process_frame
                await process_frame
                await RenderingServer.frame_post_draw
                var plume_image: Image=view.get_texture().get_image()
                check(plume_image!=null and not plume_image.is_empty(),"Real full plume frame")
                if plume_image!=null and not plume_image.is_empty():
                    check(plume_image.save_png(output+"/patrol_v116_%s_D%d.png"%[plume_side,plume_stage])==OK,"Saved full plume frame")
        # Isolate the actual GPU contribution of smoke with the same camera,
        # hull, fire and lighting. Metadata alone cannot prove shader output.
        Art.set_patrol_damage(model,3)
        await process_frame
        await process_frame
        await RenderingServer.frame_post_draw
        var with_smoke: Image=view.get_texture().get_image()
        # Keep every FX transform fixed, so only the shader's clock changes.
        var clock_fx: Node3D=model.get_node("DanoPatrulla") as Node3D
        var clock_poses: Dictionary={}
        for child in clock_fx.get_children():
            if child is Node3D:
                clock_poses[child]=child.transform
        Art.animate_patrol_damage(model,0.25)
        for key in clock_poses:
            var effect: Node3D=key as Node3D
            effect.transform=clock_poses[key]
        await process_frame
        await process_frame
        await RenderingServer.frame_post_draw
        var animated_smoke: Image=view.get_texture().get_image()
        var clock_pixels: int=0
        if with_smoke!=null and animated_smoke!=null and with_smoke.get_size()==animated_smoke.get_size():
            for y in range(0,with_smoke.get_height(),3):
                for x in range(0,with_smoke.get_width(),3):
                    var before: Color=with_smoke.get_pixel(x,y)
                    var after: Color=animated_smoke.get_pixel(x,y)
                    if absf(before.r-after.r)+absf(before.g-after.g)+absf(before.b-after.b)>0.025:
                        clock_pixels+=1
        check(clock_pixels>20,"Actual smoke pigment evolves with geometry frozen")
        Art.set_patrol_damage(model,3)
        var lower_smoke: Node3D=model.get_node("DanoPatrulla/Humo") as Node3D
        var upper_smoke: Node3D=model.get_node("DanoPatrulla/HumoSuperior") as Node3D
        lower_smoke.hide()
        upper_smoke.hide()
        await process_frame
        await process_frame
        await RenderingServer.frame_post_draw
        var without_smoke: Image=view.get_texture().get_image()
        var affected: int=0
        if with_smoke!=null and without_smoke!=null and with_smoke.get_size()==without_smoke.get_size():
            for y in range(0,with_smoke.get_height(),3):
                for x in range(0,with_smoke.get_width(),3):
                    var before: Color=without_smoke.get_pixel(x,y)
                    var after: Color=with_smoke.get_pixel(x,y)
                    if absf(before.r-after.r)+absf(before.g-after.g)+absf(before.b-after.b)>0.06:
                        affected+=1
        check(affected>30,"Real soft smoke shader changes actual native framebuffer")
        # Re-render the exact same two meshes with only alpha forced to 1.
        # This is a temporary QA material, never assigned to the final model.
        var lower_cloud: MeshInstance3D=lower_smoke.get_child(0) as MeshInstance3D
        var upper_cloud: MeshInstance3D=upper_smoke.get_child(0) as MeshInstance3D
        var original_materials: Array[Material]=[lower_cloud.material_override,upper_cloud.material_override]
        var original_shader: Shader=(original_materials[0] as ShaderMaterial).shader
        var opaque_shader:=Shader.new()
        opaque_shader.code=original_shader.code.replace("ALPHA = clamp(density * edge * turbulence * envelope, 0.0, 0.88);","ALPHA = 1.0;")
        check(opaque_shader.code!=original_shader.code,"QA opaque reference changes only alpha expression")
        var clouds: Array[MeshInstance3D]=[lower_cloud,upper_cloud]
        for i in range(2):
            var reference: ShaderMaterial=(original_materials[i] as ShaderMaterial).duplicate() as ShaderMaterial
            reference.shader=opaque_shader
            reference.set_shader_parameter("density",float((original_materials[i] as ShaderMaterial).get_shader_parameter("density")))
            reference.set_shader_parameter("phase",float((original_materials[i] as ShaderMaterial).get_shader_parameter("phase")))
            clouds[i].material_override=reference
        lower_smoke.show()
        upper_smoke.show()
        await process_frame
        await process_frame
        await RenderingServer.frame_post_draw
        var opaque_smoke: Image=view.get_texture().get_image()
        for i in range(2):
            clouds[i].material_override=original_materials[i]
            check(Art.is_patrol_soft_smoke(clouds[i]),"Original soft smoke material restored")
        var partial: int=0
        if with_smoke!=null and without_smoke!=null and opaque_smoke!=null and with_smoke.get_size()==without_smoke.get_size() and with_smoke.get_size()==opaque_smoke.get_size():
            for y in range(0,with_smoke.get_height(),3):
                for x in range(0,with_smoke.get_width(),3):
                    var bg: Color=without_smoke.get_pixel(x,y)
                    var translucent: Color=with_smoke.get_pixel(x,y)
                    var opaque: Color=opaque_smoke.get_pixel(x,y)
                    var full: Vector3=Vector3(opaque.r-bg.r,opaque.g-bg.g,opaque.b-bg.b)
                    var blended: Vector3=Vector3(translucent.r-bg.r,translucent.g-bg.g,translucent.b-bg.b)
                    if full.length()>0.08 and blended.length()>0.02 and blended.length()<full.length()*0.85 and blended.dot(full)>0.0:
                        partial+=1
        check(partial>30,"Actual GPU smoke blends background instead of opaque silhouette")
        # Archive the exact comparison buffers separately. The existing 56
        # historical screenshots and their manifest stay byte-for-byte schema compatible.
        var smoke_dir: String=ProjectSettings.globalize_path("res://build/qa/patrol-smoke-proof")
        check(DirAccess.make_dir_recursive_absolute(smoke_dir)==OK,"Smoke proof output")
        var smoke_frames: Dictionary={"phase0.png":with_smoke,"phase025.png":animated_smoke,"hidden.png":without_smoke,"opaque.png":opaque_smoke}
        var smoke_hashes: Dictionary={}
        for filename in smoke_frames:
            var image: Image=smoke_frames[filename] as Image
            if image==null or image.is_empty():
                check(false,"Missing smoke proof frame "+str(filename))
                continue
            var full_path: String=smoke_dir+"/"+str(filename)
            check(image.save_png(full_path)==OK,"Save smoke proof "+str(filename))
            smoke_hashes[filename]=FileAccess.get_sha256(full_path)
        var smoke_report: FileAccess=FileAccess.open(smoke_dir+"/smoke-proof.json",FileAccess.WRITE)
        check(smoke_report!=null,"Smoke proof report")
        if smoke_report!=null:
            smoke_report.store_string(JSON.stringify({"schema":1,"source_commit":OS.get_environment("M01_SMOKE_SOURCE"),"revision":str(model.get_meta("patrol_art_revision","")),"size":[900,650],"stride":3,"hashes":smoke_hashes,"counts":{"animated":clock_pixels,"affected":affected,"partial":partial}}))
            smoke_report.close()
        Art.set_patrol_damage(model,0)
        Art.set_patrol_damage(hardware_tactical,0)
        hardware_tactical.queue_free()
        model.show()
    camera.size = 2.8
    camera.position = Vector3(4,3,-5)
    camera.look_at(Vector3(0,0.35,0),Vector3.UP)
    var sea := MeshInstance3D.new()
    var plane := PlaneMesh.new()
    plane.size = Vector2(14,14)
    sea.mesh = plane
    var water := StandardMaterial3D.new()
    water.albedo_color = Color("#315D72")
    sea.material_override = water
    sea.position.y = 0.03
    view.add_child(sea)
    model.hide()
    await process_frame
    await process_frame
    await process_frame
    var empty: Image = view.get_texture().get_image()
    model.show()
    for i in range(4):
        Art.set_patrol_damage(model,0 if i == 0 else 4,float(i)/3.0)
        await process_frame
        await process_frame
        await process_frame
        var frame: Image = view.get_texture().get_image()
        check(frame != null and not frame.is_empty(),"Waterline frame")
        if frame != null and not frame.is_empty():
            check(frame.save_png(output+"/patrol_sink_%d.png" % i)==OK,"Waterline saved")
            if empty != null and empty.get_size() == frame.get_size():
                var changed: int = 0
                for y in range(0,frame.get_height(),8):
                    for x in range(0,frame.get_width(),8):
                        var p: Color = empty.get_pixel(x,y)
                        var r: Color = frame.get_pixel(x,y)
                        if absf(p.r-r.r)+absf(p.g-r.g)+absf(p.b-r.b)>0.12:
                            changed += 1
                if i == 0:
                    check(changed>50,"Visible above sea")
                elif i == 3:
                    check(changed<10,"Complete submersion")
    view.queue_free()
    check(workload.size()==90,"Complete patrol workload states")
    var workload_file: FileAccess = FileAccess.open(output+"/workload.json",FileAccess.WRITE)
    check(workload_file!=null,"Workload evidence file")
    if workload_file!=null:
        workload_file.store_string(JSON.stringify(workload))
        workload_file.close()
    check(workload_lod6.size()==45,"Complete patrol LOD6 workload states")
    var lod6_file: FileAccess = FileAccess.open(output+"/workload_lod6.json",FileAccess.WRITE)
    check(lod6_file!=null,"LOD6 workload evidence file")
    if lod6_file!=null:
        lod6_file.store_string(JSON.stringify(workload_lod6))
        lod6_file.close()
    var evidence: Dictionary = {}
    for i in range(16):
        var filename: String = "patrol_%d.png" % i
        evidence[filename]=FileAccess.get_sha256(output+"/"+filename)
    for i in range(4):
        var filename: String = "patrol_sink_%d.png" % i
        evidence[filename]=FileAccess.get_sha256(output+"/"+filename)
    for macro_lod in [13,8]:
        var macro_filename: String = "patrol_v18_roof_lod%d.png"%macro_lod
        evidence[macro_filename]=FileAccess.get_sha256(output+"/"+macro_filename)
    for macro_stage in [0,2,3]:
        var damage_filename: String="patrol_v19_damage_D%d.png"%macro_stage
        evidence[damage_filename]=FileAccess.get_sha256(output+"/"+damage_filename)
    for surface_view in ["port","starboard","deck"]:
        var surface_filename: String="patrol_v110_"+surface_view+".png"
        evidence[surface_filename]=FileAccess.get_sha256(output+"/"+surface_filename)
    for full_view in ["port","starboard","deck","stern"]:
        var full_filename: String="patrol_v111_"+full_view+".png"
        evidence[full_filename]=FileAccess.get_sha256(output+"/"+full_filename)
    for hardware_view in ["front","aft"]:
        for hardware_lod in [13,8]:
            var hardware_filename: String="patrol_v112_%s_lod%d.png"%[hardware_view,hardware_lod]
            evidence[hardware_filename]=FileAccess.get_sha256(output+"/"+hardware_filename)
        check(evidence["patrol_v112_%s_lod13.png"%hardware_view]!=evidence["patrol_v112_%s_lod8.png"%hardware_view],"Real inspection/tactical visual difference "+hardware_view)
    for access_view in ["port","starboard"]:
        for access_lod in [13,8]:
            var access_name: String="patrol_v113_%s_lod%d.png"%[access_view,access_lod]
            evidence[access_name]=FileAccess.get_sha256(output+"/"+access_name)
        check(evidence["patrol_v113_%s_lod13.png"%access_view]!=evidence["patrol_v113_%s_lod8.png"%access_view],"Fitted access visual difference "+access_view)
    for equipment_view in ["mast","bow","stern","access"]:
        for equipment_lod in [13,8]:
            var equipment_name: String="patrol_v114_%s_lod%d.png"%[equipment_view,equipment_lod]
            evidence[equipment_name]=FileAccess.get_sha256(output+"/"+equipment_name)
        check(evidence["patrol_v114_%s_lod13.png"%equipment_view]!=evidence["patrol_v114_%s_lod8.png"%equipment_view],"Real equipment detail difference "+equipment_view)
    for finish_view in ["lights","damage"]:
        for finish_lod in [13,8]:
            var finish_name: String="patrol_v115_%s_lod%d.png"%[finish_view,finish_lod]
            evidence[finish_name]=FileAccess.get_sha256(output+"/"+finish_name)
        check(evidence["patrol_v115_%s_lod13.png"%finish_view]!=evidence["patrol_v115_%s_lod8.png"%finish_view],"Real finish detail difference "+finish_view)
    for plume_side in ["port","starboard"]:
        for plume_stage in [2,3]:
            var plume_name: String="patrol_v116_%s_D%d.png"%[plume_side,plume_stage]
            evidence[plume_name]=FileAccess.get_sha256(output+"/"+plume_name)
        check(evidence["patrol_v116_%s_D2.png"%plume_side]!=evidence["patrol_v116_%s_D3.png"%plume_side],"Distinct plume and combustion states")
    check(evidence.size()==56,"Complete historical and new plume captures")
    for digest in evidence.values():
        check(str(digest).length()==64,"Capture SHA-256")
    var evidence_file: FileAccess = FileAccess.open(output+"/evidence.json",FileAccess.WRITE)
    check(evidence_file!=null,"Capture manifest")
    if evidence_file!=null:
        evidence_file.store_string(JSON.stringify(evidence))
        evidence_file.close()
    if issues > 0:
        quit(1)
    else:
        print("PASS M01 PATROL V1.21: 27 variants, 56 PNGs")
        quit(0)
