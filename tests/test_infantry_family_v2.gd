extends SceneTree

# Authentic Godot 4.3 procedural V2 acceptance test. Checks native 3D,
# opaque closed surfaces, material response, all 8 factions/6 variants/2 LOD.
const Models = preload("res://scripts/ui/UnitModels3D.gd")
const Infantry = preload("res://scripts/ui/InfantryFamilyV1.gd")
const Finish = preload("res://scripts/ui/InfantrySculptFinishV2.gd")
const Specialist = preload("res://scripts/ui/InfantryVariantsV4.gd")
const EngineerV5 = preload("res://scripts/ui/InfantryEngineerSilhouetteV5.gd")
const Roster = preload("res://scripts/ui/InfantryCampRosterV1.gd")
const Arsenal = preload("res://scripts/core/ModernArsenal.gd")
const OUT := "res://build/qa/infantry-v2"
const EngineerSmooth=preload("res://scripts/ui/InfantryEngineerSmoothV13.gd")
const EngineerHands=preload("res://scripts/ui/InfantryEngineerFinishV9.gd")
const EngineerArmor=preload("res://scripts/ui/InfantryEngineerOuterArmorV17.gd")
var failed: int = 0
var rendered: int = 0
var family_receipts: Dictionary={}

# Read the actual rest-pose model before it enters the viewport. Account
# for hidden ancestors: Node3D.is_visible_in_tree() cannot be used yet.
func receipt_visible(part: Node3D,model: Node3D)->bool:
    var cursor: Node=part
    while cursor!=null:
        if cursor is Node3D and not (cursor as Node3D).visible:
            return false
        if cursor==model:
            return true
        cursor=cursor.get_parent()
    return false

func family_receipt(model: Node3D,role: String,faction: int,lod: int,build_us: int)->Dictionary:
    var visible_meshes: int=0
    var triangles: int=0
    var surfaces: int=0
    var materials: Dictionary={}
    var textures: Dictionary={}
    var texture_bytes: int=0
    var geometry_parts: Array[Dictionary]=[]
    var small_hardware: int=0
    for node in model.find_children("*","MeshInstance3D",true,false):
        var part: MeshInstance3D=node as MeshInstance3D
        if part.mesh==null or not receipt_visible(part,model):
            continue
        visible_meshes+=1
        var part_triangles: int=int(part.mesh.get_faces().size()/3)
        triangles+=part_triangles
        geometry_parts.append({"name":str(part.name),"triangles":part_triangles,
            "type":part.mesh.get_class()})
        if part.has_meta(EngineerSmooth.SMALL_HARDWARE_LOD) and part.mesh is SphereMesh:
            var sphere: SphereMesh=part.mesh as SphereMesh
            if sphere.radial_segments==10 and sphere.rings==6:
                small_hardware+=1
        surfaces+=part.mesh.get_surface_count()
        for surface in range(part.mesh.get_surface_count()):
            var mat: Material=part.get_active_material(surface)
            if mat==null:
                continue
            materials[mat.get_instance_id()]=true
            if mat is StandardMaterial3D:
                var pbr: StandardMaterial3D=mat as StandardMaterial3D
                for tex in [pbr.albedo_texture,pbr.normal_texture]:
                    if tex==null or textures.has(tex.get_instance_id()):
                        continue
                    textures[tex.get_instance_id()]=true
                    var image: Image=tex.get_image()
                    if image!=null and not image.is_empty():
                        texture_bytes+=image.get_data().size()
    geometry_parts.sort_custom(func(a: Dictionary,b: Dictionary)->bool: return int(a["triangles"])>int(b["triangles"]))
    return {"role":role,"faction":faction,"lod":lod,"visible_meshes":visible_meshes,
        "largest_visible_parts":geometry_parts.slice(0,12),"small_hardware_lod_count":small_hardware,
        "visible_triangles":triangles,"visible_surfaces":surfaces,
        "active_material_resources":materials.size(),"active_albedo_normal_textures":textures.size(),
        "decoded_texture_bytes":texture_bytes,"build_us":build_us}

func receipt_key(role: String,faction: int,lod: int)->String:
    return "%s:%d:%d"%[role,faction,lod]

func check(ok: bool, reason: String) -> void:
    if not ok:
        failed+=1
        push_error("INFANTRY V2 NATIVE QA: "+reason)

# Independent geometric check of the real sibling sleeve, expressed in
# the shoulder's frame. No calls to the V79 production projection.
func sleeve_outer_v79(faces: PackedVector3Array,xy: Vector2,face: int)->float:
    var extreme: float=-INF if face>0 else INF
    var origin:=Vector3(xy.x,xy.y,2.0*float(face))
    for i in range(0,faces.size(),3):
        var hit: Variant=Geometry3D.ray_intersects_triangle(origin,Vector3(0,0,-float(face)),faces[i],faces[i+1],faces[i+2])
        if hit is Vector3:
            var z: float=(hit as Vector3).z
            extreme=maxf(extreme,z) if face>0 else minf(extreme,z)
    return extreme

func count_meshes(n: Node) -> int:
    var count: int=1 if n is MeshInstance3D else 0
    for c in n.get_children():
        count+=count_meshes(c)
    return count

func opaque(n: Node) -> bool:
    if n is MeshInstance3D:
        var mesh: MeshInstance3D=n as MeshInstance3D
        var m: StandardMaterial3D=mesh.material_override as StandardMaterial3D
        if m==null or m.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or m.albedo_color.a<0.99:
            return false
    for c in n.get_children():
        if not opaque(c):
            return false
    return true

# Mesh topology QA: every edge of a sealed native triangular surface must
# be referenced twice. A bounding box alone cannot detect hollow armor.
func _vkey(v: Vector3) -> String:
    return "%d:%d:%d" % [
        roundi(v.x*100000.0),roundi(v.y*100000.0),roundi(v.z*100000.0)]

func closed_solid(mesh: Mesh) -> bool:
    if not mesh is ArrayMesh or mesh.get_surface_count()==0:
        return false
    for surf in range(mesh.get_surface_count()):
        var arrays: Array=mesh.surface_get_arrays(surf)
        var points: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
        # SurfaceTool commits unindexed triangle soups. Godot returns Nil
        # for ARRAY_INDEX, not an empty PackedInt32Array. Both encodings
        # must be handled without a runtime type error.
        var index_field: Variant=arrays[Mesh.ARRAY_INDEX]
        var indices: PackedInt32Array=(
            index_field if index_field is PackedInt32Array else PackedInt32Array())
        var edges: Dictionary={}
        var count: int=indices.size() if indices.size()>0 else points.size()
        if count==0 or count%3!=0:
            return false
        for i in range(0,count,3):
            var keys: Array[String]=[]
            for j in range(3):
                var index: int=indices[i+j] if indices.size()>0 else i+j
                keys.append(_vkey(points[index]))
            for j in range(3):
                var edge: Array[String]=[keys[j],keys[(j+1)%3]]
                edge.sort()
                var signature: String=edge[0]+"|"+edge[1]
                edges[signature]=int(edges.get(signature,0))+1
        for uses in edges.values():
            if int(uses)!=2:
                return false
    return true

# The actual forearm endpoint must meet the actual palm after every
# native pose, not merely appear close in one camera view.
func engineer_grip_contact(model: Node3D,side: int)->bool:
    var arm: Node3D=model.find_child("BrazoRig_%d"%side,true,false) as Node3D
    var palm: Node3D=model.find_child(EngineerHands.GRIP+"_%d"%side,true,false) as Node3D
    var link: MeshInstance3D=model.find_child(EngineerHands.LINK+"_%d"%side,true,false) as MeshInstance3D
    if arm==null or palm==null or link==null or not palm.visible or not link.visible:
        return false
    var grip: Vector3=palm.get_parent().transform*palm.position
    return (arm.transform*link.transform*Vector3(0,0.5,0)).distance_to(grip)<0.003

func family_grip_contact(model: Node3D, side: int) -> bool:
    var gun: Node3D=model.find_child("ArmamentoRig",true,false) as Node3D
    var arm: Node3D=model.find_child("BrazoRig_%d"%side,true,false) as Node3D
    var palm: Node3D=model.find_child("V2_PalmaGuante_%d"%side,true,false) as Node3D
    var link: Node3D=model.find_child("V2_AntebrazoCerrado_%d"%side,true,false) as Node3D
    if gun==null or arm==null or palm==null or link==null or link.get_parent()!=arm:
        return false
    var active: bool=bool(model.get_meta(Finish.SERVICE_FLAG,false)) and side>0
    var holder: Node3D=model.find_child(Finish.SERVICE_RIG,true,false) as Node3D if active else gun
    if holder==null or palm.get_parent()!=holder:
        return false
    var endpoint: Vector3=arm.transform*(link.transform*Vector3(0,0.5,0))
    var contact: Vector3=holder.transform*palm.position
    return endpoint.distance_to(contact)<0.0001 and palm.visible and link.visible

# V49: use the actual triangulated palm, not just a center or AABB.
# At fixed Y/Z the sculpted palm is a single solid interval along X.
func v49_inside_palm(palm: MeshInstance3D, point: Vector3) -> bool:
    return palm!=null and v58_inside_convex_mesh(palm.mesh,point)

# Both V13 palms and V20 organic service handles are single-interval
# solids on a line parallel to X. Require a real intersection on each side.
func v58_inside_convex_mesh(mesh: Mesh, point: Vector3) -> bool:
    if mesh==null or not mesh.get_aabb().has_point(point):
        return false
    var faces: PackedVector3Array=mesh.get_faces()
    var left: bool=false
    var right: bool=false
    for i in range(0,faces.size(),3):
        if not left:
            left=Geometry3D.segment_intersects_triangle(point,point-Vector3.RIGHT,faces[i],faces[i+1],faces[i+2])!=null
        if not right:
            right=Geometry3D.segment_intersects_triangle(point,point+Vector3.RIGHT,faces[i],faces[i+1],faces[i+2])!=null
        if left and right:
            return true
    return false

# Use the center of the actual upper cap of each digit, in palm space.
# V89 tests the physical lower cap against the torso surface, not its AABB.
func v89_seated_neck(model: Node3D) -> bool:
    var collar: MeshInstance3D=model.find_child("CuelloProtegido",true,false) as MeshInstance3D
    var torso: MeshInstance3D=model.find_child("PetoBase",true,false) as MeshInstance3D
    var head: Node3D=model.find_child("CabezaRig",true,false) as Node3D
    if collar==null or torso==null or head==null or collar.mesh==null or torso.mesh==null or collar.get_parent()!=head or head.get_parent()!=torso.get_parent():
        return false
    var cap_y: float=collar.mesh.get_aabb().position.y
    var unique: Dictionary={}
    var to_torso: Transform3D=torso.transform.affine_inverse()*head.transform*collar.transform
    for v in collar.mesh.get_faces():
        if absf(v.y-cap_y)<0.0001:
            unique[v]=true
    if unique.size()!=25:
        return false
    for point in unique:
        if not v58_inside_convex_mesh(torso.mesh,to_torso*point):
            return false
    return true

func v90_seated_waist(model: Node3D)->bool:
    var torso: Node3D=model.find_child("TorsoRig",true,false) as Node3D
    var hips: Node3D=model.find_child("CaderaRig",true,false) as Node3D
    var core: MeshInstance3D=model.find_child("PetoBase",true,false) as MeshInstance3D
    var waist: MeshInstance3D=model.find_child("CinturaEquipo",true,false) as MeshInstance3D
    if torso==null or hips==null or core==null or waist==null or core.mesh==null or waist.mesh==null or torso.get_parent()!=hips.get_parent() or core.get_parent()!=torso or waist.get_parent()!=hips:
        return false
    var cap_y: float=core.mesh.get_aabb().position.y
    var local_center: Vector3=Vector3(0,cap_y,0)
    var to_waist: Transform3D=(hips.transform*waist.transform).affine_inverse()*torso.transform*core.transform
    if (to_waist*local_center).length()>0.0001:
        return false
    var unique: Dictionary={}
    for v in core.mesh.get_faces():
        if absf(v.y-cap_y)<0.0001:
            unique[v]=true
    if unique.size()!=17:
        return false
    for point: Vector3 in unique:
        if not v58_inside_convex_mesh(waist.mesh,to_waist*point) or not v58_inside_convex_mesh(waist.mesh,to_waist*((point+local_center)*0.5)):
            return false
    return true

func v91_face_contact(part: MeshInstance3D,support: MeshInstance3D)->bool:
    if part==null or support==null or part.mesh==null or support.mesh==null or part.get_parent()!=support.get_parent():
        return false
    var relative: Transform3D=support.transform.affine_inverse()*part.transform
    var cache: Dictionary={}
    var inward: bool=false
    var outward: bool=false
    var limit: float=float(part.get_meta("tarvoka_v91_depth_limit",0.0))+0.0003
    for vertex in part.mesh.get_faces():
        var p: Vector3=relative*vertex
        var xy:=Vector2(p.x,p.y)
        if not cache.has(xy):
            cache[xy]=Finish.boot_front_surface_v32(support.mesh,p.x,p.y)
        var delta: float=float(cache[xy])-p.z
        if not is_finite(delta) or absf(delta)>limit:
            return false
        inward=inward or delta< -0.0008
        outward=outward or delta>0.0008
    return inward and outward

# The ring's first two triangles in each eight-triangle sector are
# its outward face. Test the centroid of each against every other
# visible real head mesh (including V1 spheres in negative control).
func v93_ear_exposure(model: Node3D,side: int)->int:
    var head: Node3D=model.find_child("CabezaRig",true,false) as Node3D
    var ring: MeshInstance3D=model.find_child("V92_MedicEarRing_%d"%side,true,false) as MeshInstance3D
    if head==null or ring==null or ring.mesh==null or ring.get_parent()!=head or not ring.visible:
        return 0
    var faces: PackedVector3Array=ring.mesh.get_faces()
    if faces.size()!=576:
        return 0
    var blockers: Array[Dictionary]=[]
    for child in head.get_children():
        var part: MeshInstance3D=child as MeshInstance3D
        if part==null or part==ring or part.mesh==null or not part.visible:
            continue
        var inverse: Transform3D=part.transform.affine_inverse()
        blockers.append({"faces":part.mesh.get_faces(),"transform":part.transform,"inverse":inverse,
            "bounds":part.transform*part.mesh.get_aabb(),"direction":inverse.basis*Vector3(-side,0,0)})
    var clear: int=0
    for sector in range(24):
        for triangle in range(2):
            var offset: int=sector*24+triangle*3
            var sample: Vector3=ring.transform*((faces[offset]+faces[offset+1]+faces[offset+2])/3.0)
            var origin: Vector3=sample+Vector3(float(side)*2.0,0,0)
            var blocked: bool=false
            for blocker in blockers:
                var bounds: AABB=blocker["bounds"]
                if sample.y<bounds.position.y or sample.y>bounds.end.y or sample.z<bounds.position.z or sample.z>bounds.end.z:
                    continue
                var inverse: Transform3D=blocker["inverse"]
                var transform: Transform3D=blocker["transform"]
                var local_origin: Vector3=inverse*origin
                var direction: Vector3=blocker["direction"]
                var triangles: PackedVector3Array=blocker["faces"]
                for i in range(0,triangles.size(),3):
                    var hit: Variant=Geometry3D.ray_intersects_triangle(local_origin,direction,triangles[i],triangles[i+1],triangles[i+2])
                    if hit is Vector3 and float(side)*((transform*(hit as Vector3)).x-sample.x)>0.0005:
                        blocked=true
                        break
                if blocked:
                    break
            if not blocked:
                clear+=1
    return clear

func v49_digit_root_inside(palm: MeshInstance3D, digit: MeshInstance3D) -> bool:
    if palm==null or digit==null or digit.mesh==null or digit.get_parent()!=palm.get_parent():
        return false
    var top: float=digit.mesh.get_aabb().end.y
    var sum: Vector3=Vector3.ZERO
    var count: int=0
    for vertex in digit.mesh.get_faces():
        if absf(vertex.y-top)<0.00001:
            sum+=vertex
            count+=1
    if count==0:
        return false
    return v49_inside_palm(palm,palm.transform.affine_inverse()*(digit.transform*(sum/float(count))))

# V53 verifies the entire root cap, including a minimum 0.007-unit
# inward horizontal margin. No AABB-only acceptance of the palm surface.
func v53_root_cap_margin(palm: MeshInstance3D, digit: MeshInstance3D) -> bool:
    if palm==null or digit==null or digit.mesh==null or digit.get_parent()!=palm.get_parent():
        return false
    var top: float=digit.mesh.get_aabb().end.y
    var seen: Dictionary={}
    for vertex in digit.mesh.get_faces():
        if absf(vertex.y-top)>0.00001:
            continue
        var key: String=_vkey(vertex)
        if seen.has(key):
            continue
        seen[key]=true
        var point: Vector3=palm.transform.affine_inverse()*(digit.transform*vertex)
        for offset in [-0.007,0.0,0.007]:
            if not v49_inside_palm(palm,point+Vector3.RIGHT*float(offset)):
                return false
    return seen.size()==11

# V55: full embedded thumb cap and smaller rounded tip.
func v55_thumb_profile(palm: MeshInstance3D, thumb: MeshInstance3D) -> bool:
    if palm==null or thumb==null or thumb.get_parent()!=palm or not thumb.mesh is ArrayMesh:
        return false
    var bounds: AABB=thumb.mesh.get_aabb()
    if not is_equal_approx(bounds.position.y,-0.055) or not is_equal_approx(bounds.end.y,0.060):
        return false
    var root: Dictionary={}
    var tip: Dictionary={}
    for vertex in thumb.mesh.get_faces():
        if absf(vertex.y-bounds.end.y)<0.00001:
            var key: String=_vkey(vertex)
            if root.has(key):
                continue
            root[key]=true
            for offset in [-0.02,0.0,0.02]:
                if not v49_inside_palm(palm,thumb.transform*vertex+Vector3.RIGHT*float(offset)):
                    return false
        elif absf(vertex.y-bounds.position.y)<0.00001:
            if absf(vertex.x)>0.01101 or absf(vertex.z+0.009)>0.01301:
                return false
            tip[_vkey(vertex)]=true
    return root.size()==13 and tip.size()==13 and thumb.mesh.get_faces().size()==504

# V56: sample the physical wrist cap in palm coordinates.
func v56_wrist_overlap(model: Node3D, side: int) -> bool:
    var palm: MeshInstance3D=model.find_child("V2_PalmaGuante_%d"%side,true,false) as MeshInstance3D
    var link: MeshInstance3D=model.find_child("V2_AntebrazoCerrado_%d"%side,true,false) as MeshInstance3D
    if palm==null or link==null or link.mesh==null:
        return false
    var arm: Node3D=link.get_parent() as Node3D
    var holder: Node3D=palm.get_parent() as Node3D
    if arm==null or holder==null or arm.get_parent()!=holder.get_parent():
        return false
    var top: float=link.mesh.get_aabb().end.y
    var relative: Transform3D=(holder.transform*palm.transform).affine_inverse()*arm.transform*link.transform
    var center: Vector3=Vector3(0,top,0)
    if not v49_inside_palm(palm,relative*center):
        return false
    var sampled: Dictionary={}
    for vertex in link.mesh.get_faces():
        if absf(vertex.y-top)<0.00001:
            var key: String=_vkey(vertex)
            if sampled.has(key):
                continue
            sampled[key]=true
            if not v49_inside_palm(palm,relative*(center.lerp(vertex,0.4))):
                return false
    return sampled.size()>=11

# V54: demonstrate actual shared volume between the closed palm and
# existing box-shaped equipment, not just a hand rig's local coordinates.
func v54_prop_contact(model: Node3D, side: int, active: bool) -> bool:
    var palm: MeshInstance3D=model.find_child("V2_PalmaGuante_%d"%side,true,false) as MeshInstance3D
    var name: String="V6_ServiceHandle" if active and side>0 else ("V2_Empunadura" if side>0 else "V2_GuardamanosFusil")
    var prop: MeshInstance3D=model.find_child(name,true,false) as MeshInstance3D
    if palm==null or prop==null or prop.mesh==null or prop.get_parent()!=palm.get_parent():
        return false
    # V20 replaced the hero service handle with a closed ArrayMesh.
    # Never accept an AABB sample alone for that curved geometry.
    if not (prop.mesh is BoxMesh or (prop.mesh is ArrayMesh and name=="V6_ServiceHandle" and bool(prop.get_meta(Specialist.KIT_V20,false)))):
        return false
    var bounds: AABB=prop.mesh.get_aabb()
    var relative: Transform3D=palm.transform.affine_inverse()*prop.transform
    for x in [-0.375,0.0,0.375]:
        for y in [-0.49,-0.25,0.0,0.25,0.49]:
            for z in [-0.375,0.0,0.375]:
                var sample: Vector3=bounds.get_center()+bounds.size*Vector3(float(x),float(y),float(z))
                if v58_inside_convex_mesh(prop.mesh,sample) and v49_inside_palm(palm,relative*sample):
                    return true
    return false

# V50: verify each digit stays on its intended holder across service
# entry/exit. The actual physical handle center must sit inside the palm.
func v50_hand_holder(model: Node3D, side: int, active: bool) -> bool:
    var palm: MeshInstance3D=model.find_child("V2_PalmaGuante_%d"%side,true,false) as MeshInstance3D
    var holder: Node3D=model.find_child(Finish.SERVICE_RIG if active and side>0 else "ArmamentoRig",true,false) as Node3D
    if palm==null or holder==null or palm.get_parent()!=holder:
        return false
    var center: Vector3=Vector3(0.0,-0.065,0.018) if active and side>0 else Finish.family_grip_point(side)
    if palm.position.distance_to(center)>0.00001:
        return false
    if bool(model.get_meta("tarvoka_infantry_v2_hero",false)):
        var thumb: Node3D=model.find_child("V13_Pulgar_%d"%side,true,false) as Node3D
        if thumb==null or thumb.get_parent()!=palm:
            return false
        for finger in range(4):
            var digit: Node3D=model.find_child("V2_DedoGuante_%d_%d"%[side,finger],true,false) as Node3D
            var expected: Vector3=center+Vector3((float(finger)-1.5)*0.041,-0.071,-0.046)
            if digit==null or digit.get_parent()!=holder or digit.position.distance_to(expected)>0.00001:
                return false
    if active and side>0:
        var handle: MeshInstance3D=holder.find_child("V6_ServiceHandle",true,false) as MeshInstance3D
        if handle==null or handle.mesh==null or handle.get_parent()!=holder:
            return false
        if not v49_inside_palm(palm,palm.transform.affine_inverse()*(handle.transform*handle.mesh.get_aabb().get_center())):
            return false
    return true

# V19: shared cache across factions, unique pixel data for each role.
func check_v19_surfaces() -> void:
    for kind in ["fabric","rubber","armor"]:
        var albedos: Array[ImageTexture]=[]
        var normals: Array[ImageTexture]=[]
        for role in Finish.FAMILY_ANATOMY_ROLES:
            var tex: ImageTexture=Finish._family_texture(kind,role)
            var normal: ImageTexture=Finish._family_normal(kind,role)
            check(tex==Finish._family_texture(kind,role) and normal==Finish._family_normal(kind,role),
                "V19 reuses resources for same role and material")
            var img: Image=tex.get_image()
            var nimg: Image=normal.get_image()
            check(img.get_size()==Vector2i(64,64) and nimg.get_size()==Vector2i(64,64) and
                img.has_mipmaps() and nimg.has_mipmaps(),"V19 compact mipmapped textures")
            check(img.detect_alpha()==Image.ALPHA_NONE and nimg.detect_alpha()==Image.ALPHA_NONE,
                "V19 every texture pixel opaque")
            for other in albedos:
                check(tex!=other and img.get_data()!=other.get_image().get_data(),
                    "V19 role-specific albedo pixel content "+role+" "+kind)
            for other in normals:
                check(normal!=other and nimg.get_data()!=other.get_image().get_data(),
                    "V19 role-specific normal pixel content "+role+" "+kind)
            albedos.append(tex)
            normals.append(normal)

# Independent reference: transform every actual vertex, including
# duplicates, rather than using the production cached Y projection.
func reference_sole_floor_v24(model: Node3D) -> float:
    var soldier: Node3D=model.find_child("Infanteria_3D",true,false) as Node3D
    var result: float=INF
    for side in [-1,1]:
        var sole: MeshInstance3D=model.find_child("V2_Suela_%d"%side,true,false) as MeshInstance3D
        if sole==null or sole.mesh==null:
            return INF
        var relative:=Transform3D.IDENTITY
        var node: Node3D=sole
        while node!=null and node!=soldier:
            relative=node.transform*relative
            node=node.get_parent() as Node3D
        var points: PackedVector3Array=sole.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
        for vertex in points:
            result=minf(result,(relative*vertex).y)
    return result

func expected_dust_v24(model: Node3D,side: int,t: float) -> Vector3:
    var sole: MeshInstance3D=model.find_child("V2_Suela_%d"%side,true,false) as MeshInstance3D
    if sole==null or sole.mesh==null:
        return Vector3.INF
    var bounds: AABB=sole.mesh.get_aabb()
    var point:=Vector3(bounds.get_center().x,bounds.position.y,bounds.get_center().z)
    var node: Node3D=sole
    while node!=null and node!=model:
        point=node.transform*point
        node=node.get_parent() as Node3D
    var p: float=clampf((t-0.08)/0.77,0.0,1.0)
    return point+Vector3(float(side)*0.10*p,0.04+0.10*p,0.15*p)

func _initialize() -> void:
    call_deferred("_run")

func save_frame(view: SubViewport, name: String) -> void:
    await process_frame
    await process_frame
    var png: Image=view.get_texture().get_image()
    check(png!=null and not png.is_empty(),"native frame "+name)
    if png!=null and not png.is_empty():
        check(png.save_png(OUT+"/"+name+".png")==OK,"save genuine PNG "+name)
        rendered+=1

# Independent scalar barycentric XY projection, not a second Godot ray.
# Include shared triangle edges despite Float32 transform roundoff.
func logistic_shell_z_v94(faces: PackedVector3Array,x: float,y: float)->float:
    var top: float=-INF
    for i in range(0,faces.size(),3):
        var a: Vector3=faces[i]
        var b: Vector3=faces[i+1]
        var c: Vector3=faces[i+2]
        var bx: float=b.x-a.x
        var by: float=b.y-a.y
        var cx: float=c.x-a.x
        var cy: float=c.y-a.y
        var det: float=bx*cy-by*cx
        if absf(det)<0.0000000001:
            continue
        var px: float=x-a.x
        var py: float=y-a.y
        var u: float=(px*cy-py*cx)/det
        var v: float=(bx*py-by*px)/det
        if u>=-0.00002 and v>=-0.00002 and u+v<=1.00002:
            top=maxf(top,a.z+u*(b.z-a.z)+v*(c.z-a.z))
    return top

# Independently read the actual rendering vertex buffer, not the snapped
# TriangleMesh returned by get_faces(). Both authored surfaces are unindexed.
func logistic_raw_vertices_v94(mesh: Mesh)->PackedVector3Array:
    if mesh==null or not mesh is ArrayMesh or mesh.get_surface_count()!=1:
        return PackedVector3Array()
    if mesh.surface_get_primitive_type(0)!=Mesh.PRIMITIVE_TRIANGLES:
        return PackedVector3Array()
    var arrays: Array=mesh.surface_get_arrays(0)
    var indices: Variant=arrays[Mesh.ARRAY_INDEX]
    if indices!=null and not indices.is_empty():
        return PackedVector3Array()
    return arrays[Mesh.ARRAY_VERTEX]

# Count both physical layers, not merely proximity to either permitted offset.
func logistic_contact_layers_v94(part: MeshInstance3D,pack: MeshInstance3D,faces: PackedVector3Array)->Vector3i:
    var counts:=Vector3i.ZERO
    var into_pack: Transform3D=pack.transform.affine_inverse()*part.transform
    for vertex in logistic_raw_vertices_v94(part.mesh):
        var p: Vector3=into_pack*vertex
        var z: float=logistic_shell_z_v94(faces,p.x,p.y)
        if is_finite(z) and absf(p.z-z-0.012)<=0.00004:
            counts.x+=1
        elif is_finite(z) and absf(p.z-z+0.006)<=0.00004:
            counts.y+=1
        else:
            if counts.z==0:
                print("V94 contact diagnostic %s vertex=%s shell_z=%s offset=%s"%[part.name,p,z,p.z-z])
            counts.z+=1
    return counts

func check_logistic_pack_v94(model: Node3D,role: String,faction: int,hero: bool)->void:
    var expected: bool=role=="infantry_logistic" and hero
    check(int(model.get_meta(Specialist.LOGISTIC_PACK_V94,0))==(3 if expected else 0),"V94 only affects detailed logistic specialist")
    if role!="infantry_logistic":
        return
    var pack: MeshInstance3D=model.find_child("V4_BolsaSuministros",true,false) as MeshInstance3D
    check(pack!=null and pack.mesh is ArrayMesh,"V94 actual supply pack surface")
    if pack==null or pack.mesh==null:
        return
    var faces: PackedVector3Array=logistic_raw_vertices_v94(pack.mesh)
    check(not faces.is_empty(),"V94 actual render shell buffer")
    for index in range(Specialist.LOGISTIC_PACK_NAMES_V94.size()):
        var part: MeshInstance3D=model.find_child(Specialist.LOGISTIC_PACK_NAMES_V94[index],true,false) as MeshInstance3D
        check(part!=null,"V94 existing rear marker")
        if part==null:
            continue
        check(part.get_parent()==pack.get_parent() and part.visible,"V94 rear marker retains visible torso anchor")
        if not expected:
            check(part.mesh is BoxMesh and not part.has_meta(Specialist.LOGISTIC_PACK_V94),"V94 mobile primitive unchanged")
            continue
        check(part.mesh is ArrayMesh and part.has_meta(Specialist.LOGISTIC_PACK_V94) and closed_solid(part.mesh),"V94 conformal closed rear marker")
        if part.mesh==null:
            continue
        var vertices: PackedVector3Array=logistic_raw_vertices_v94(part.mesh)
        check(vertices.size()==(168 if index==0 else 276),"V94 exact tessellation budget")
        var mat: StandardMaterial3D=part.material_override as StandardMaterial3D
        check(mat!=null and mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"V94 opaque rear material")
        if index==0:
            check(mat!=null and mat.albedo_color.is_equal_approx(Models.faction_paint_color(faction)) and not part.has_meta(Finish.STAGE_MATS),"V94 original exact faction color is not weathered")
        else:
            check(part.has_meta(Finish.STAGE_MATS),"V94 original cloth damage palette retained")
        var layer_vertices: int=84 if index==0 else 138
        var layers: Vector3i=logistic_contact_layers_v94(part,pack,faces)
        check(layers==Vector3i(layer_vertices,layer_vertices,0),"V94 both physical rear marker layers follow actual backpack shell F%d %s: %s"%[faction,part.name,layers])
        if faction==0 and index==0:
            # Engine-specific regression: raw render vertices retain precision
            # that the physics TriangleMesh accessor loses.
            var precision_tool:=SurfaceTool.new()
            precision_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
            for point in [Vector3(0,0,0.123449),Vector3(1,0,0.123449),Vector3(0,1,0.123449)]:
                precision_tool.add_vertex(point)
            var precision_mesh: ArrayMesh=precision_tool.commit()
            var raw: PackedVector3Array=logistic_raw_vertices_v94(precision_mesh)
            var snapped: PackedVector3Array=precision_mesh.get_faces()
            check(raw.size()==3 and snapped.size()==3 and absf(raw[0].z-0.123449)<0.000001 and absf(raw[0].z-snapped[0].z)>0.00004,"V94 Godot TriangleMesh quantization reproduced")
            check(Specialist._logistic_render_triangles_v94(precision_mesh)==raw,"V94 production reads exact render vertices")
            var calibration:=PackedVector3Array([Vector3(0,0,0.1),Vector3(1,0,0.2),Vector3(0,1,0.3),Vector3(1,0,0.2),Vector3(1,1,0.4),Vector3(0,1,0.3)])
            check(absf(logistic_shell_z_v94(calibration,0.5,0.5)-0.25)<0.000001,"V94 independent shared-edge calibration")
            check(not is_finite(logistic_shell_z_v94(calibration,1.01,0.5)),"V94 independent out-of-surface calibration")
            check(absf(Specialist._logistic_shell_plane_v94(calibration,0.5,0.5)-0.25)<0.000001,"V94 production shared-edge calibration")
            check(not is_finite(Specialist._logistic_shell_plane_v94(calibration,1.01,0.5)),"V94 production rejects projection outside surface")
            # A translated real mesh must fail even with unchanged metadata.
            var old_position: Vector3=part.position
            part.position.z+=0.05
            check(logistic_contact_layers_v94(part,pack,faces).z==vertices.size(),"V94 detached plate cannot certify physical contact")
            part.position=old_position
            check(logistic_contact_layers_v94(part,pack,faces)==layers,"V94 restoration recovers real contact")
            check(Specialist._logistic_pack_grid_v94(pack,part,PackedFloat32Array([0.5,0.6]),PackedFloat32Array([0.0,0.1]))==null,"V94 rejects unsupported shell projection")
            check(Specialist._logistic_pack_grid_v94(pack,part,PackedFloat32Array([0.0,0.0]),PackedFloat32Array([0.0,0.1]))==null,"V94 rejects duplicate grid coordinates")
            check(Specialist._logistic_pack_grid_v94(pack,part,PackedFloat32Array([0.1,0.0]),PackedFloat32Array([0.0,0.1]))==null,"V94 rejects reversed grid coordinates")

# V95: independent lower-to-upper ray through the actual module.
func canteen_mount_interval_v95(faces: PackedVector3Array,x: float,z: float)->Vector2:
    var low: float=INF
    var high: float=-INF
    for i in range(0,faces.size(),3):
        var hit: Variant=Geometry3D.ray_intersects_triangle(Vector3(x,-2,z),Vector3.UP,faces[i],faces[i+1],faces[i+2])
        if hit is Vector3:
            low=minf(low,hit.y)
            high=maxf(high,hit.y)
    return Vector2(low,high)

func check_logistic_canteens_v95(model: Node3D,role: String,faction: int,hero: bool)->void:
    var expected: bool=role=="infantry_logistic" and hero
    check(int(model.get_meta(Specialist.LOGISTIC_CANTEEN_V95,0))==(2 if expected else 0),"V95 canteens only on detailed logistic")
    if role!="infantry_logistic":
        return
    var shared_mesh: Mesh=null
    var shared_material: Material=null
    for side in [-1,1]:
        var part: MeshInstance3D=model.find_child("V4_CantimploraSuministro_%d"%side,true,false) as MeshInstance3D
        if not expected:
            check(part==null,"V95 mobile no extra canteens")
            continue
        var module: MeshInstance3D=model.find_child("V4_ModuloSuministro_%d"%side,true,false) as MeshInstance3D
        check(part!=null and module!=null,"V95 real canteen and support")
        if part==null or module==null or part.mesh==null or module.mesh==null:
            continue
        check(part.visible and part.get_parent()==module.get_parent() and part.mesh is ArrayMesh and closed_solid(part.mesh),"V95 sealed bottle on existing torso rig")
        if not part.mesh is ArrayMesh:
            continue
        var raw: PackedVector3Array=logistic_raw_vertices_v94(part.mesh)
        check(raw.size()==1728 and int(part.get_meta("tarvoka_v95_legacy_triangles",0))==144,"V95 exact 576 triangles replacing 144")
        var bounds: AABB=part.mesh.get_aabb()
        check(bounds.position.is_equal_approx(Vector3(-0.060,-0.120,-0.043)) and bounds.end.is_equal_approx(Vector3(0.060,0.125,0.043)),"V95 compact bottle bounds")
        check(absf(part.position.y+bounds.position.y+0.48)<0.00001,"V95 preserves original lowest height")
        var colors: PackedColorArray=part.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
        var tones: Dictionary={}
        for color in colors:
            tones[color.to_rgba32()]=true
        check(colors.size()==raw.size() and tones.size()==3,"V95 three real vertex color zones")
        var mat: StandardMaterial3D=part.material_override as StandardMaterial3D
        check(mat!=null and mat.vertex_color_use_as_albedo and mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and part.has_meta(Finish.STAGE_MATS),"V95 opaque shared PBR and damage materials")
        if shared_mesh!=null:
            check(shared_mesh==part.mesh and shared_material==part.material_override,"V95 both canteens reuse geometry and material")
        shared_mesh=part.mesh
        shared_material=part.material_override
        var relative: Transform3D=module.transform.affine_inverse()*part.transform
        var faces: PackedVector3Array=logistic_raw_vertices_v94(module.mesh)
        var unique: Dictionary={}
        for v in raw:
            if absf(v.y-0.125)<0.000001:
                unique[v]=true
        check(unique.size()==17,"V95 top stem has seventeen independent contact vertices")
        for v in unique:
            var q: Vector3=relative*v
            var interval: Vector2=canteen_mount_interval_v95(faces,q.x,q.z)
            check(is_finite(interval.x) and is_finite(interval.y) and q.y-interval.x>=0.01 and q.y-interval.x<=0.05 and q.y<interval.y,"V95 top stem truly embeds in lower module")
        if side==1 and faction==0:
            var detached: Transform3D=relative
            detached.origin.y-=0.10
            check(not Specialist._canteen_mount_v95(module,detached,part.mesh as ArrayMesh),"V95 detached canteen cannot pass support test")

# V95 movement checks use the real posed transforms in the viewport.
# For the closed upper thigh, independently test the front/rear interval
# at each unique canteen vertex. This is sampled penetration QA, not a
# full swept-volume collision solver.
func canteen_thigh_clear_v95(part: MeshInstance3D,thigh: MeshInstance3D)->bool:
    var bounds: AABB=thigh.mesh.get_aabb()
    var relative: Transform3D=thigh.global_transform.affine_inverse()*part.global_transform
    if not bounds.intersects(relative*part.mesh.get_aabb()):
        return true
    var raw: PackedVector3Array=logistic_raw_vertices_v94(thigh.mesh)
    var reversed:=PackedVector3Array()
    for point in raw:
        reversed.append(Vector3(point.x,point.y,-point.z))
    var tested: Dictionary={}
    for vertex in logistic_raw_vertices_v94(part.mesh):
        if tested.has(vertex):
            continue
        tested[vertex]=true
        var p: Vector3=relative*vertex
        if not bounds.has_point(p):
            continue
        var front: float=-logistic_shell_z_v94(reversed,p.x,p.y)
        var back: float=logistic_shell_z_v94(raw,p.x,p.y)
        if is_finite(front) and is_finite(back) and p.z>front+0.001 and p.z<back-0.001:
            print("V95 sampled thigh penetration %s/%s %s"%[part.name,thigh.name,p])
            return false
    return true

func check_logistic_canteen_motion_v95(model: Node3D)->void:
    var bottles: Array[MeshInstance3D]=[]
    var thighs: Array[MeshInstance3D]=[]
    var anchors: Array[Transform3D]=[]
    for side in [-1,1]:
        var part: MeshInstance3D=model.find_child("V4_CantimploraSuministro_%d"%side,true,false) as MeshInstance3D
        var thigh: MeshInstance3D=model.find_child("V2_MusloTaper_%d"%side,true,false) as MeshInstance3D
        if part==null or thigh==null or not part.mesh is ArrayMesh or not thigh.mesh is ArrayMesh:
            check(false,"V95 posed physical meshes are required")
            return
        bottles.append(part)
        thighs.append(thigh)
        anchors.append(part.transform)
    var palette: Array=bottles[0].get_meta(Finish.STAGE_MATS,[])
    check(palette.size()==5,"V95 five reversible damage materials")
    if palette.size()!=5:
        return
    for action in ["idle","move","run","work","aim","attack","hit_bullet"]:
        for phase in [0.0,0.25,0.5,0.75,1.0]:
            check(Models.pose_model("infantry_logistic",model,action,phase),"V95 real motion "+action)
            for i in range(bottles.size()):
                check(bottles[i].transform.is_equal_approx(anchors[i]) and canteen_thigh_clear_v95(bottles[i],thighs[i]),"V95 bottle stays anchored without sampled thigh penetration "+action+" "+str(phase))
    for stage in range(1,5):
        check(Infantry.set_damage(model,stage) and Models.pose_model("infantry_logistic",model,"move",0.25),"V95 persistent damage stage "+str(stage))
        for i in range(bottles.size()):
            check(bottles[i].material_override==palette[stage] and bottles[i].transform.is_equal_approx(anchors[i]),"V95 exact staged canteen material and anchor")
    Models.restore_model_pose("infantry_logistic",model)
    check(Infantry.damage_stage(model)==0 and bottles[0].material_override==palette[0] and bottles[1].material_override==palette[0],"V95 clean restoration")

func _run() -> void:
    check_v19_surfaces()
    check(DirAccess.make_dir_recursive_absolute(
        ProjectSettings.globalize_path(OUT))==OK,"create QA image directory")
    var view := SubViewport.new()
    view.size=Vector2i(840,700)
    view.own_world_3d=true
    view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    root.add_child(view)
    var world := WorldEnvironment.new()
    var env := Environment.new()
    env.background_mode=Environment.BG_COLOR
    env.background_color=Color("#202e38")
    env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color=Color("#e1ecf2")
    env.ambient_light_energy=0.75
    world.environment=env
    view.add_child(world)
    var key_light := DirectionalLight3D.new()
    key_light.rotation_degrees=Vector3(-48,-37,0)
    key_light.light_energy=2.5
    view.add_child(key_light)
    var rim := DirectionalLight3D.new()
    rim.rotation_degrees=Vector3(-24,145,0)
    rim.light_energy=1.5
    view.add_child(rim)
    var camera := Camera3D.new()
    camera.projection=Camera3D.PROJECTION_ORTHOGONAL
    camera.size=3.6
    camera.position=Vector3(2.5,2.35,4.2)
    view.add_child(camera)
    camera.look_at(Vector3(0,1.0,0),Vector3.UP)
    camera.current=true
    var baseline := Node3D.new()
    baseline.name="V1Comparacion"
    check(Infantry.build(baseline,"line",Models.faction_paint_color(0),true),
        "build exact old V1 for visual baseline")
    baseline.scale=Vector3.ONE*0.83
    baseline.rotation_degrees.y=180
    view.add_child(baseline)
    await save_frame(view,"g01_baseline_v1")
    baseline.free()
    for faction in range(8):
        for role in Infantry.ROLES:
            var receipt_started: int=Time.get_ticks_usec()
            var hero: Node3D=Models.build(role,faction,true,13)
            var hero_build_us: int=Time.get_ticks_usec()-receipt_started
            receipt_started=Time.get_ticks_usec()
            var mobile: Node3D=Models.build(role,faction,true,8)
            var mobile_build_us: int=Time.get_ticks_usec()-receipt_started
            check(hero!=null and mobile!=null,"both native LODs %s F%d"%[role,faction])
            if hero==null or mobile==null:
                continue
            var n_hero: int=count_meshes(hero)
            var n_lite: int=count_meshes(mobile)
            var hero_receipt: Dictionary=family_receipt(hero,role,faction,13,hero_build_us)
            var mobile_receipt: Dictionary=family_receipt(mobile,role,faction,8,mobile_build_us)
            family_receipts[receipt_key(role,faction,13)]=hero_receipt
            family_receipts[receipt_key(role,faction,8)]=mobile_receipt
            check_logistic_pack_v94(hero,role,faction,true)
            check_logistic_pack_v94(mobile,role,faction,false)
            check_logistic_canteens_v95(hero,role,faction,true)
            check_logistic_canteens_v95(mobile,role,faction,false)
            if role=="infantry_engineer":
                check(int(hero_receipt["visible_triangles"])==96584-int(hero.get_meta("tarvoka_v19_hidden_forearm_triangles",0)) and int(hero_receipt["small_hardware_lod_count"])==0,
                    "G05 hero triangles change only by hidden duplicate forearms")
                check(int(mobile_receipt["visible_triangles"])==33828-int(mobile.get_meta("tarvoka_v19_hidden_forearm_triangles",0)) and int(mobile_receipt["small_hardware_lod_count"])>0,
                    "G05 mobile preserves hardware savings and hides duplicate forearms")
            check(int(hero_receipt["visible_triangles"])>0 and int(mobile_receipt["visible_triangles"])>0,"actual visible geometry receipt")
            if role in Finish.FAMILY_ANATOMY_ROLES:
                check(int(mobile_receipt["visible_triangles"])<int(hero_receipt["visible_triangles"]),"refined LOD8 reduces actual rendered triangles "+role)
            check(Finish.has_model(hero) and Finish.has_model(mobile),
                "V2 actually installed on both real meshes")
            if Specialist.supports(role):
                check(Specialist.has_model(hero,role) and
                    Specialist.has_model(mobile,role),
                    "approved specialist has real 3D gear in BOTH LODs: "+role)
                for soldier in [hero,mobile]:
                    var signature: String=str(Specialist.MARKER[role])
                    var gear: MeshInstance3D=soldier.find_child(
                        signature,true,false) as MeshInstance3D
                    check(gear!=null and gear.mesh!=null and
                        gear.material_override is StandardMaterial3D,
                        "unique physical 3D specialist signature "+role)
            else:
                check(not hero.has_meta(Specialist.FLAG) and
                    not mobile.has_meta(Specialist.FLAG),
                    "older models remain unchanged, no random kit")
            # Engineer V5 is a physical silhouette, not a new tactical class.
            # Confirm it reads differently from Guardia front AND rear in both LODs.
            if role=="infantry_engineer":
                check(EngineerV5.has_model(hero) and EngineerV5.has_model(mobile),
                    "V5 engineer identity exists in real hero and tactical meshes")
                for soldier in [hero,mobile]:
                    var barrier: MeshInstance3D=soldier.find_child(
                        EngineerV5.BARRIER,true,false) as MeshInstance3D
                    var banner: MeshInstance3D=soldier.find_child(
                        EngineerV5.FACTION_PANEL,true,false) as MeshInstance3D
                    var harness: MeshInstance3D=soldier.find_child(
                        "V5_ArnesDiagonalIngeniero",true,false) as MeshInstance3D
                    var brow: MeshInstance3D=soldier.find_child(
                        "V5_ViseraObraIngeniero",true,false) as MeshInstance3D
                    check(barrier!=null and barrier.mesh is BoxMesh and
                        (barrier.mesh as BoxMesh).size.x>=1.10,
                        "folded defensive barrier visibly widens engineer rear silhouette")
                    check(harness!=null and brow!=null and
                        harness.visible and brow.visible,
                        "construction harness and helmet distinguish engineer from front")
                    var banner_paint: StandardMaterial3D=(
                        banner.material_override as StandardMaterial3D
                        if banner!=null else null)
                    check(banner_paint!=null and banner_paint.albedo_color.is_equal_approx(
                        Models.faction_paint_color(faction)) and
                        banner_paint.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,
                        "wide rear construction barrier retains exact faction palette")
                    var hero_piece: Node3D=soldier.find_child(
                        "V5_CierreObraIngeniero",true,false) as Node3D
                    check((hero_piece!=null)==bool(soldier.get_meta(
                        "tarvoka_infantry_engineer_v5_hero",false)),
                        "engineer hero hardware omitted in Android LOD8")
            else:
                check(not hero.has_meta(EngineerV5.FLAG) and
                    not mobile.has_meta(EngineerV5.FLAG),
                    "Guardia, other specialists and old sketches unchanged")
            check(n_hero>n_lite and n_lite>=70,
                "mobile LOD reduction without loss of soldier silhouette")
            check(opaque(hero) and opaque(mobile),
                "no transparent surfaces / no missing material on either LOD")
            for model in [hero,mobile]:
                for name in ["V2_CorazaPectoralHermetica","V2_MochilaOrganica",
                        "V2_CascoEsferoideCerrado","V2_PiernaFalsaNoExiste"]:
                    if name=="V2_PiernaFalsaNoExiste":
                        check(model.find_child(name,true,false)==null,
                            "no extra proxy geometry")
                        continue
                    var part: MeshInstance3D=model.find_child(name,true,false) as MeshInstance3D
                    check(part!=null and part.mesh is ArrayMesh,
                        "real triangulated, fully closed sculpt "+name)
                    if part!=null and part.mesh!=null:
                        check(part.mesh.get_surface_count()>0 and
                            part.mesh.get_aabb().size.length()>0.12,
                            "nondegenerate dimensional geometry "+name)
                        check(closed_solid(part.mesh),
                            "watertight non-open full 360 degree "+name)
                var refined: bool=role in Finish.FAMILY_ANATOMY_ROLES
                check(bool(model.get_meta(Finish.FAMILY_ANATOMY_V5,false))==refined,
                    "V5 anatomy limited to five intended core roles "+role)
                if refined:
                    check(str(model.get_meta(Finish.FAMILY_IDENTITY_V6,""))==role,
                        "V6 role-specific head and chest")
                    check(bool(model.get_meta(Finish.SURFACE_V7,false)),
                        "V7 native material finish applied")
                    check(str(model.get_meta(Finish.SCULPT_V8,""))==role,
                        "V8 face integrated on exact role")
                    check(str(model.get_meta(Finish.ARMOR_V10,""))==role,
                        "V10 role-specific closed armor and fitted arms")
                    check(bool(model.get_meta(Finish.GAIT_V11,false)),
                        "V11 articulated knees and ankles")
                    for side in [-1,1]:
                        var knee: Node3D=model.find_child("V11_RodillaRig_%d"%side,true,false) as Node3D
                        var ankle: Node3D=model.find_child("V11_TobilloRig_%d"%side,true,false) as Node3D
                        var sole: Node3D=model.find_child("V2_Suela_%d"%side,true,false) as Node3D
                        check(knee!=null and ankle!=null and sole!=null and
                            ankle.get_parent()==knee and sole.get_parent()==ankle,
                            "closed boot follows independent ankle and knee")
                    var body: Node3D=model.find_child("Infanteria_3D",true,false) as Node3D
                    var rest_floor: float=float(model.get_meta(Finish.GROUND_V11,INF))
                    var knee_motion: bool=false
                    for phase in [0.0,0.125,0.25,0.375,0.5,0.625,0.75,0.875,1.0]:
                        check(Models.pose_model(role,model,"move",phase),"articulated gait sample")
                        var lowest: float=Finish.family_sole_floor(model)
                        var reference_floor: float=reference_sole_floor_v24(model)
                        check(is_finite(reference_floor) and absf(lowest-reference_floor)<0.00001,
                            "V24 optimized sole projection equals full native mesh")
                        check(body!=null and is_finite(rest_floor) and
                            absf(lowest+body.position.y-rest_floor)<0.0001,
                            "stance sole remains at original floor level")
                        for side in [-1,1]:
                            var knee: Node3D=model.find_child("V11_RodillaRig_%d"%side,true,false) as Node3D
                            var ankle: Node3D=model.find_child("V11_TobilloRig_%d"%side,true,false) as Node3D
                            if knee!=null and ankle!=null:
                                knee_motion=knee_motion or absf(knee.rotation_degrees.x)>5.0
                                check(knee.rotation_degrees.x>=-33.01 and knee.rotation_degrees.x<=0.001 and
                                    absf(ankle.rotation_degrees.x)<=20.01,
                                    "bounded knee flex and ankle compensation")
                    check(knee_motion,"independent knees really animate")
                    check(str(model.get_meta(Finish.MOTION_V12,""))==role,"V12 exact role")
                    check(str(model.get_meta(Finish.CONTACT_V13,""))==role,"V13 anatomy identity")
                    check(str(model.get_meta(Finish.RELIEF_V14,""))==role,"V14 native material relief")
                    check(str(model.get_meta(Finish.FIT_V15,""))==role,"V15 proportion fit")
                    check(str(model.get_meta(Finish.PREMIUM_V16,""))==role,"V16 premium art identity")
                    check(str(model.get_meta(Finish.GEAR_V17,""))==role,"V17 role-specific kit")
                    check(str(model.get_meta(Finish.OPTICS_V18,""))==role,"V18 optics identity")
                    check(str(model.get_meta(Finish.SURFACES_V19,""))==role,"V19 individual surface identity")
                    var v47_hero: bool=bool(model.get_meta("tarvoka_infantry_v2_hero",false))
                    check(int(model.get_meta(Finish.NAPE_V47,0))==(1 if v47_hero else 0),
                        "V47 fitted rear shield hero only")
                    if v47_hero:
                        var v47_nape: MeshInstance3D=model.find_child("V16_ArmorNape",true,false) as MeshInstance3D
                        var v47_shell: MeshInstance3D=model.find_child("V2_CascoEsferoideCerrado",true,false) as MeshInstance3D
                        check(v47_nape!=null and v47_shell!=null and v47_nape.get_parent()==v47_shell.get_parent() and
                            v47_nape.has_meta("tarvoka_v47_surface") and closed_solid(v47_nape.mesh) and
                            v47_nape.mesh.get_faces().size()==864 and v47_nape.has_meta(Finish.STAGE_MATS),
                            "V47 closed actual staged rear shield")
                        if v47_nape!=null and v47_shell!=null:
                            var v47_cache: Dictionary={}
                            var v47_fit: bool=true
                            var v47_inner: bool=false
                            var v47_outer: bool=false
                            for v47_point in v47_nape.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
                                var v47_local: Vector3=v47_shell.transform.affine_inverse()*v47_point
                                var v47_key:=Vector2(v47_local.x,v47_local.y)
                                if not v47_cache.has(v47_key):
                                    v47_cache[v47_key]=Finish.kit_rear_surface(v47_shell.mesh,v47_key.x,v47_key.y)
                                var v47_delta: float=v47_local.z-float(v47_cache[v47_key])
                                v47_fit=v47_fit and is_finite(v47_delta) and v47_delta>=-0.0152 and v47_delta<=0.0232
                                v47_inner=v47_inner or v47_delta< -0.001
                                v47_outer=v47_outer or v47_delta>0.012
                            check(v47_fit and v47_inner and v47_outer,
                                "V47 rear armor vertices retain continuous fitted relief")
                    var v46_hero: bool=bool(model.get_meta("tarvoka_infantry_v2_hero",false))
                    check(int(model.get_meta(Finish.HELMET_FRONT_V46,0))==(2 if v46_hero else 0),
                        "V46 two frontal helmet reliefs only in LOD13")
                    if v46_hero:
                        for v46_label in ["V2_FaccionCasco","V2_BordeFrontalCasco"]:
                            var v46_part: MeshInstance3D=model.find_child(v46_label,true,false) as MeshInstance3D
                            check(v46_part!=null and v46_part.has_meta("tarvoka_v46_shell") and
                                closed_solid(v46_part.mesh) and v46_part.mesh.get_faces().size()==576,
                                "V46 closed fitted frontal helmet part")
                            if v46_part==null or not v46_part.has_meta("tarvoka_v46_shell"):
                                continue
                            var v46_shell: MeshInstance3D=model.find_child(str(v46_part.get_meta("tarvoka_v46_shell")),true,false) as MeshInstance3D
                            check(v46_shell!=null and v46_shell.get_parent()==v46_part.get_parent() and
                                str(v46_part.get_parent().name)=="CabezaRig","V46 actual shared head rig")
                            if v46_shell==null:
                                continue
                            var v46_fit: bool=true
                            var v46_inside: bool=false
                            var v46_outside: bool=false
                            var v46_cache: Dictionary={}
                            var v46_limit: float=0.0092 if v46_label=="V2_FaccionCasco" else 0.0312
                            for v46_point in v46_part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
                                var v46_local: Vector3=v46_shell.transform.affine_inverse()*v46_point
                                var v46_key:=Vector2(v46_local.x,v46_local.y)
                                if not v46_cache.has(v46_key):
                                    v46_cache[v46_key]=Finish.boot_front_surface_v32(v46_shell.mesh,v46_key.x,v46_key.y)
                                var v46_delta: float=float(v46_cache[v46_key])-v46_local.z
                                v46_fit=v46_fit and is_finite(v46_delta) and absf(v46_delta)<=v46_limit
                                v46_inside=v46_inside or v46_delta< -0.001
                                v46_outside=v46_outside or v46_delta>0.001
                            check(v46_fit and v46_inside and v46_outside,
                                "V46 both relief sides conform to actual front shell")
                            if v46_label=="V2_FaccionCasco":
                                var v46_paint: StandardMaterial3D=v46_part.material_override as StandardMaterial3D
                                check(v46_paint!=null and v46_paint.albedo_color.is_equal_approx(Models.faction_paint_color(faction)) and
                                    v46_paint.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,
                                    "V46 exact opaque faction identifier preserved")
                    var v45_hero: bool=bool(model.get_meta("tarvoka_infantry_v2_hero",false))
                    check(int(model.get_meta(Finish.HELMET_FIT_V45,0))==(6 if v45_hero else 0),
                        "V45 six fitted helmet pieces only in hero LOD")
                    if v45_hero:
                        for v45_side in [-1,1]:
                            for v45_prefix in ["V2_OrejeraMoldeada","V2_OrejerasFijacion","V16_RubberHelmetRail"]:
                                var v45_part: MeshInstance3D=model.find_child(v45_prefix+"_%d"%v45_side,true,false) as MeshInstance3D
                                check(v45_part!=null and v45_part.has_meta("tarvoka_v45_surface") and
                                    closed_solid(v45_part.mesh) and v45_part.mesh.get_faces().size()==576,
                                    "V45 real closed helmet attachment")
                                if v45_part==null or not v45_part.has_meta("tarvoka_v45_surface"):
                                    continue
                                var v45_shell: MeshInstance3D=model.find_child(str(v45_part.get_meta("tarvoka_v45_surface")),true,false) as MeshInstance3D
                                check(v45_shell!=null and v45_shell.get_parent()==v45_part.get_parent() and
                                    str(v45_part.get_parent().name)=="CabezaRig",
                                    "V45 attachment shares real head pivot")
                                if v45_shell==null:
                                    continue
                                var v45_cache: Dictionary={}
                                var v45_fit: bool=true
                                var v45_inner: bool=false
                                var v45_outer: bool=false
                                var v45_limit: float=0.0341 if v45_prefix=="V2_OrejeraMoldeada" else (0.0165 if v45_prefix=="V16_RubberHelmetRail" else 0.0091)
                                for v45_point in v45_part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
                                    var v45_local: Vector3=v45_point-v45_shell.position
                                    var v45_key:=Vector2(v45_local.y,v45_local.z)
                                    if not v45_cache.has(v45_key):
                                        v45_cache[v45_key]=Finish.side_surface_v34(v45_shell.mesh,v45_side,v45_key.x,v45_key.y)
                                    var v45_delta: float=(v45_local.x-float(v45_cache[v45_key]))*float(v45_side)
                                    v45_fit=v45_fit and is_finite(v45_delta) and absf(v45_delta)<=v45_limit
                                    v45_inner=v45_inner or v45_delta< -0.001
                                    v45_outer=v45_outer or v45_delta>0.001
                                check(v45_fit and v45_inner and v45_outer,
                                    "V45 lateral relief embedded and surface-conforming")
                    var v43_hero: bool=bool(model.get_meta("tarvoka_infantry_v2_hero",false))
                    check(model.has_meta(Finish.SURFACE_V43)==v43_hero,"V43 hero-only surface maps")
                    if v43_hero:
                        check(str(model.get_meta(Finish.SURFACE_V43,""))==role,"V43 actual role identity")
                        for v43_label in ["V2_Suela_-1","V2_Suela_1","V2_CascoEsferoideCerrado"]:
                            var v43_part: MeshInstance3D=model.find_child(v43_label,true,false) as MeshInstance3D
                            check(v43_part!=null and v43_part.has_meta(Finish.STAGE_MATS),"V43 staged surface")
                            if v43_part==null or not v43_part.has_meta(Finish.STAGE_MATS):
                                continue
                            var v43_kind: String="sole_v43" if v43_label.begins_with("V2_Suela") else "helmet_v43"
                            var v43_base: String="rubber" if v43_kind=="sole_v43" else "armor"
                            var v43_tex: ImageTexture=Finish._family_texture(v43_kind,role)
                            var v43_norm: ImageTexture=Finish._family_normal(v43_kind,role)
                            check(v43_tex.get_image().get_data()!=Finish._family_texture(v43_base,role).get_image().get_data() and
                                v43_norm.get_image().get_data()!=Finish._family_normal(v43_base,role).get_image().get_data() and
                                v43_tex.get_image().has_mipmaps() and v43_norm.get_image().has_mipmaps() and
                                v43_tex.get_image().detect_alpha()==Image.ALPHA_NONE and
                                v43_norm.get_image().detect_alpha()==Image.ALPHA_NONE,
                                "V43 distinct opaque mipmapped maps")
                            var v43_palette: Array=v43_part.get_meta(Finish.STAGE_MATS)
                            for v43_stage in range(5):
                                var v43_mat: StandardMaterial3D=v43_palette[v43_stage]
                                check(v43_mat.albedo_texture==v43_tex and v43_mat.normal_texture==v43_norm and
                                    v43_mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and
                                    is_equal_approx(v43_mat.normal_scale,(0.65 if v43_kind=="sole_v43" else 0.32)*(1.0+0.035*float(v43_stage))),
                                    "V43 exact dedicated maps across damage stages")
                    # V59/V60 preserve all tactical materials, faction
                    # paint, gear anchors and damage reversibility.
                    for v59_label in Finish.EQUIPMENT_KIND_V59.keys():
                        var v59_part: MeshInstance3D=model.find_child(str(v59_label),true,false) as MeshInstance3D
                        check(v59_part!=null and v59_part.has_meta(Finish.EQUIPMENT_FINISH_V59)==v43_hero,"V59 detailed-only equipment "+str(v59_label))
                        if v59_part==null or not v43_hero:
                            continue
                        var v59_kind: String=str(Finish.EQUIPMENT_KIND_V59[v59_label])
                        var v59_surface: String="equipment_"+v59_kind+"_v59"
                        var v59_palette: Array=v59_part.get_meta(Finish.STAGE_MATS,[])
                        check(v59_palette.size()==5 and str(v59_part.get_meta(Finish.EQUIPMENT_FINISH_V59,""))==v59_surface,"V59 correct staged surface")
                        if v59_palette.size()!=5:
                            continue
                        var v59_clean: StandardMaterial3D=v59_palette[0]
                        check(is_equal_approx(v59_clean.roughness,0.74 if v59_kind=="armor" else 0.91) and is_equal_approx(v59_clean.metallic,0.26 if v59_kind=="armor" else 0.0),"V59 differentiated equipment response")
                        for v59_stage in range(5):
                            var v59_mat: StandardMaterial3D=v59_palette[v59_stage]
                            check(v59_mat.albedo_texture==Finish._family_texture(v59_surface,role) and v59_mat.normal_texture==Finish._family_normal(v59_surface,role) and v59_mat.normal_enabled and v59_mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"V59 opaque cached maps across stages")
                        check(Infantry.set_damage(model,3) and Models.pose_model(role,model,"idle",0.0) and v59_part.material_override==v59_palette[3],"V59 actual damaged equipment")
                        Models.restore_model_pose(role,model)
                        check(v59_part.material_override==v59_clean,"V59 restore exact equipment material")
                    var v60_belt: MeshInstance3D=model.find_child("FaccionCinturon",true,false) as MeshInstance3D
                    check(v60_belt!=null and v60_belt.has_meta(Finish.BELT_FINISH_V60)==v43_hero,"V60 hero-only belt contour")
                    if v60_belt!=null:
                        check(str(v60_belt.get_parent().name)=="CaderaRig" and v60_belt.position.is_equal_approx(Vector3(0,0,-0.183)),"V60 preserves waist anchor")
                        var v60_mat: StandardMaterial3D=v60_belt.material_override as StandardMaterial3D
                        check(v60_mat!=null and v60_mat.albedo_color.is_equal_approx(Models.faction_paint_color(faction)),"V60 exact faction paint")
                        if v43_hero:
                            var v60_before: AABB=v60_belt.get_meta(Finish.BELT_FINISH_V60,AABB())
                            var v60_after: AABB=v60_belt.mesh.get_aabb()
                            check(closed_solid(v60_belt.mesh) and Vector2(v60_before.size.x,v60_before.size.y).is_equal_approx(Vector2(v60_after.size.x,v60_after.size.y)) and v60_belt.mesh.get_faces().size()==480,"V61 closed 160-triangle plate with original width and height")
                            var v61_waist: MeshInstance3D=model.find_child("CinturaEquipo",true,false) as MeshInstance3D
                            check(v61_waist!=null and int(v60_belt.get_meta(Finish.BELT_FIT_V61,0))>16,"V61 actual waist surface sampling")
                            if v61_waist!=null:
                                var v61_relative: Transform3D=v61_waist.transform.affine_inverse()*v60_belt.transform
                                var v61_samples: Dictionary={}
                                var v61_inner: bool=false
                                var v61_outer: bool=false
                                var v61_fit: bool=true
                                for v61_vertex in v60_belt.mesh.get_faces():
                                    var v61_point: Vector3=v61_relative*v61_vertex
                                    var v61_key:=Vector2(v61_point.x,v61_point.y)
                                    if not v61_samples.has(v61_key):
                                        v61_samples[v61_key]=Finish.boot_front_surface_v32(v61_waist.mesh,v61_key.x,v61_key.y)
                                    var v61_offset: float=v61_point.z-float(v61_samples[v61_key])
                                    v61_fit=v61_fit and is_finite(v61_offset) and v61_offset>=-0.0182 and v61_offset<=0.0082
                                    v61_inner=v61_inner or v61_offset>0.002
                                    v61_outer=v61_outer or v61_offset< -0.002
                                check(v61_fit and v61_inner and v61_outer,"V61 plate conforms and penetrates waist rather than floating")
                        else:
                            check(v60_belt.mesh is BoxMesh,"V60 tactical belt remains original")
                    check(model.has_meta(Finish.MATTE_FINISH_V62)==v43_hero,"V62 detailed-only matte finish")
                    if v43_hero:
                        var v62_textile: Vector3=Finish.TEXTILE_PROFILES_V29[role]
                        var v62_armor: Vector4=Finish.material_profile_v38(role,"armor")
                        # Vector3/4 components and material properties are float32.
                        # Accept only rounding at the exact design boundary.
                        const V62_EPS: float=0.000001
                        check(v62_textile.x>=0.92-V62_EPS and v62_textile.y<=0.20+V62_EPS and v62_textile.z>=5.4-V62_EPS and v62_armor.x>=0.70-V62_EPS and v62_armor.z<=0.27+V62_EPS,"V62 restrained textile relief and painted armor response")
                        var v62_texture: Image=Finish._family_texture("fabric",role).get_image()
                        var v62_min: float=1.0
                        var v62_max: float=0.0
                        for v62_y in range(v62_texture.get_height()):
                            for v62_x in range(v62_texture.get_width()):
                                var v62_tone: float=v62_texture.get_pixel(v62_x,v62_y).r
                                v62_min=minf(v62_min,v62_tone)
                                v62_max=maxf(v62_max,v62_tone)
                        check(v62_max-v62_min<0.08 and v62_texture.has_mipmaps(),"V62 subtle actual fabric pixels")
                        if v60_belt!=null and v60_belt.has_meta(Finish.STAGE_MATS):
                            var v62_belt_palette: Array=v60_belt.get_meta(Finish.STAGE_MATS)
                            check(v62_belt_palette.size()==5 and v62_belt_palette[0].roughness>=0.70-V62_EPS,"V62 matte waist plate shares staged armor finish")
                        else:
                            check(false,"V62 actual waist material")
                    var v38_hero: bool=bool(model.get_meta("tarvoka_infantry_v2_hero",false))
                    check(model.has_meta(Finish.MATERIAL_V38)==v38_hero,
                        "V38 material hierarchy only on hero models")
                    if v38_hero:
                        check(str(model.get_meta(Finish.MATERIAL_V38,""))==role,"V38 real role identity")
                        for v38_kind in ["armor","rubber"]:
                            var v38_name: String="V2_CorazaPectoralHermetica" if v38_kind=="armor" else "V2_BotaMoldeada_1"
                            var v38_part: MeshInstance3D=model.find_child(v38_name,true,false) as MeshInstance3D
                            check(v38_part!=null and v38_part.has_meta(Finish.STAGE_MATS),"V38 staged physical material")
                            if v38_part==null or not v38_part.has_meta(Finish.STAGE_MATS):
                                continue
                            var v38_palette: Array=v38_part.get_meta(Finish.STAGE_MATS)
                            check(v38_palette.size()==5,"V38 five damage stages")
                            if v38_palette.size()!=5:
                                continue
                            var v38_profile: Vector4=Finish.material_profile_v38(role,v38_kind)
                            var v38_clean: StandardMaterial3D=v38_palette[0]
                            for v38_stage in range(5):
                                var v38_mat: StandardMaterial3D=v38_palette[v38_stage]
                                var v38_expected_rough: float=minf(1.0,v38_profile.x+float(v38_stage)*0.065)
                                check(is_equal_approx(v38_mat.roughness,v38_expected_rough) and
                                    is_equal_approx(v38_mat.metallic,v38_profile.y*(1.0-0.06*float(v38_stage))) and
                                    is_equal_approx(v38_mat.metallic_specular,v38_profile.z*(1.0-0.075*float(v38_stage))) and
                                    is_equal_approx(v38_mat.normal_scale,v38_profile.w*(1.0+0.035*float(v38_stage))),
                                    "V38 actual PBR profile and progressive damage")
                                check(v38_mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and
                                    v38_mat.albedo_color.a==1.0 and v38_mat.normal_enabled and
                                    v38_mat.normal_texture==v38_clean.normal_texture and
                                    v38_mat.albedo_texture==v38_clean.albedo_texture,
                                    "V38 opaque shared textures through all stages")
                    else:
                        var v38_tactical: MeshInstance3D=model.find_child("V2_CorazaPectoralHermetica",true,false) as MeshInstance3D
                        if v38_tactical!=null and v38_tactical.has_meta(Finish.STAGE_MATS):
                            var v38_legacy: Array=v38_tactical.get_meta(Finish.STAGE_MATS)
                            check(is_equal_approx(v38_legacy[0].roughness,0.58) and
                                is_equal_approx(v38_legacy[0].metallic,0.09) and
                                not v38_legacy[0].normal_enabled,"V38 untouched tactical material")
                    var v37_hero: bool=bool(model.get_meta("tarvoka_infantry_v2_hero",false))
                    check(model.has_meta(Finish.SHOULDER_V36)==v37_hero and
                        model.has_meta(Finish.ELBOW_V37)==v37_hero,
                        "V36/V37 hero-only joint sculpt")
                    if v37_hero:
                        check(str(model.get_meta(Finish.SHOULDER_V36,""))==role and
                            str(model.get_meta(Finish.ELBOW_V37,""))==role and
                            int(model.get_meta(Finish.JOINT_COUNT_V37,0))==4,
                            "V36/V37 four real refined joint meshes")
                        for v37_side in [-1,1]:
                            var v37_suffix: String="_%d"%v37_side
                            var v37_arm: Node3D=model.find_child("BrazoRig"+v37_suffix,true,false) as Node3D
                            for v37_prefix in ["Hombrera","V13_CodoProtegido"]:
                                var v37_part: MeshInstance3D=model.find_child(v37_prefix+v37_suffix,true,false) as MeshInstance3D
                                var v37_key: String="tarvoka_v36_original_bounds" if v37_prefix=="Hombrera" else "tarvoka_v37_original_bounds"
                                check(v37_part!=null and v37_part.has_meta(v37_key) and
                                    v37_part.get_parent()==v37_arm and closed_solid(v37_part.mesh) and
                                    v37_part.has_meta(Finish.STAGE_MATS),"V37 sealed staged joint on actual arm")
                                if v37_part==null or not v37_part.has_meta(v37_key):
                                    continue
                                var v37_before: AABB=v37_part.get_meta(v37_key)
                                var v37_after: AABB=v37_part.mesh.get_aabb()
                                check(v37_before.size.is_equal_approx(v37_after.size) and
                                    v37_before.get_center().is_equal_approx(v37_after.get_center()),
                                    "V37 joint original envelope preserved")
                                var v37_expected: int=1440 if v37_prefix=="Hombrera" else 1152
                                check(v37_part.mesh.get_faces().size()==v37_expected,
                                    "V37 actual revised triangle count")
                                if v37_prefix=="V13_CodoProtegido":
                                    check(v37_part.position.is_equal_approx(Finish.ELBOW_LOCAL),
                                        "V37 unchanged solved elbow pivot")
                    else:
                        check(not model.has_meta(Finish.JOINT_COUNT_V37),"V37 tactical joint geometry untouched")
                    var v35_hero: bool=bool(model.get_meta("tarvoka_infantry_v2_hero",false))
                    check(model.has_meta(Finish.BADGES_V34)==v35_hero and
                        model.has_meta(Finish.COLLAR_V35)==v35_hero,
                        "V34/V35 only detailed infantry")
                    if v35_hero:
                        check(str(model.get_meta(Finish.BADGES_V34,""))==role and
                            int(model.get_meta(Finish.BADGE_COUNT_V34,0))==4 and
                            str(model.get_meta(Finish.COLLAR_V35,""))==role,
                            "V34/V35 fitted badges and neck seal identity")
                        for v34_side in [-1,1]:
                            for v34_prefix in ["FaccionHombro","V2_FaccionParcheManga"]:
                                var v34_badge: MeshInstance3D=model.find_child(v34_prefix+"_%d"%v34_side,true,false) as MeshInstance3D
                                check(v34_badge!=null and v34_badge.has_meta("tarvoka_v34_shell") and
                                    int(v34_badge.get_meta("tarvoka_v34_sample_count",0))>12 and
                                    closed_solid(v34_badge.mesh),"V34 actual closed fitted badge")
                                if v34_badge==null or not v34_badge.has_meta("tarvoka_v34_shell"):
                                    continue
                                var v34_shell: MeshInstance3D=model.find_child(str(v34_badge.get_meta("tarvoka_v34_shell")),true,false) as MeshInstance3D
                                check(v34_shell!=null and v34_shell.get_parent()==v34_badge.get_parent(),
                                    "V34 shell and emblem share animated rig")
                                var v34_mat: StandardMaterial3D=v34_badge.material_override as StandardMaterial3D
                                check(v34_mat!=null and v34_mat.albedo_color.is_equal_approx(Models.faction_paint_color(faction)) and
                                    v34_mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,
                                    "V34 exact faction paint retained")
                                if v34_shell!=null:
                                    var v34_points: PackedVector3Array=v34_badge.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
                                    var v34_fit: bool=true
                                    var v34_inside: bool=false
                                    var v34_outside: bool=false
                                    var v34_cache: Dictionary={}
                                    for v34_point in v34_points:
                                        var v34_local: Vector3=v34_point-v34_shell.position
                                        var v34_key:=Vector2(v34_local.y,v34_local.z)
                                        if not v34_cache.has(v34_key):
                                            v34_cache[v34_key]=Finish.side_surface_v34(v34_shell.mesh,v34_side,v34_local.y,v34_local.z)
                                        var v34_delta: float=(v34_local.x-float(v34_cache[v34_key]))*float(v34_side)
                                        v34_fit=v34_fit and is_finite(v34_delta) and absf(v34_delta)<=0.0091
                                        v34_inside=v34_inside or v34_delta< -0.001
                                        v34_outside=v34_outside or v34_delta>0.001
                                    check(v34_fit and v34_inside and v34_outside,
                                        "V34 all real vertices follow shell, embedded inner surface")
                        var v35_neck: MeshInstance3D=model.find_child("CuelloProtegido",true,false) as MeshInstance3D
                        check(v35_neck!=null and v35_neck.has_meta("tarvoka_v35_original_bounds") and
                            closed_solid(v35_neck.mesh),"V35 sealed neck contour")
                        if v35_neck!=null and v35_neck.has_meta("tarvoka_v35_original_bounds"):
                            var v35_before: AABB=v35_neck.get_meta("tarvoka_v35_original_bounds")
                            var v35_after: AABB=v35_neck.mesh.get_aabb()
                            if role=="infantry_medic":
                                check(v35_after.size.x>=0.40 and v35_after.size.x<=0.42 and
                                    absf(v35_after.position.y+0.16)<0.0001 and
                                    is_equal_approx(v35_before.end.y,v35_after.end.y) and
                                    v35_neck.mesh.get_faces().size()==1296 and bool(v35_neck.get_meta("tarvoka_medic_collar_seated_v89",false)),
                                    "V89 embedded lower neck cap, unchanged upper boundary and 432 triangles")
                            else:
                                check(v35_before.size.is_equal_approx(v35_after.size) and
                                    v35_before.get_center().is_equal_approx(v35_after.get_center()) and
                                    v35_neck.mesh.get_faces().size()==1296,
                                    "V35 original envelope and 432 triangles")
                    else:
                        check(not model.has_meta(Finish.BADGE_COUNT_V34),
                            "V34 no tactical changes")
                    var v32_hero: bool=bool(model.get_meta("tarvoka_infantry_v2_hero",false))
                    check(model.has_meta(Finish.BOOTS_V32)==v32_hero,
                        "V32 detail only on hero boots")
                    if v32_hero:
                        check(str(model.get_meta(Finish.BOOTS_V32,""))==role and
                            int(model.get_meta(Finish.BOOT_COUNT_V32,0))==4,
                            "V32 four actual fitted boot parts")
                    for v32_side in [-1,1]:
                        var v32_suffix: String="_%d"%v32_side
                        var v32_boot: MeshInstance3D=model.find_child("V2_BotaMoldeada"+v32_suffix,true,false) as MeshInstance3D
                        var v32_sole: MeshInstance3D=model.find_child("V2_Suela"+v32_suffix,true,false) as MeshInstance3D
                        check(v32_boot!=null and v32_sole!=null and
                            v32_boot.get_parent()==v32_sole.get_parent() and
                            is_equal_approx(v32_sole.mesh.get_aabb().position.y,-0.9675),
                            "V32 unchanged outsole and real ankle pivot")
                        if v32_hero and v32_boot!=null:
                            var v32_before: AABB=v32_boot.get_meta("tarvoka_v32_original_bounds",AABB())
                            var v32_after: AABB=v32_boot.mesh.get_aabb()
                            check(closed_solid(v32_boot.mesh) and
                                v32_boot.mesh.get_faces().size()==1152 and
                                is_equal_approx(v32_before.position.y,v32_after.position.y) and
                                is_equal_approx(v32_before.end.y,v32_after.end.y),
                                "V32 closed 384-triangle boot with original height")
                        for v32_prefix in ["V32_ArmorToe","V32_RubberInstep"]:
                            var v32_detail: MeshInstance3D=model.find_child(v32_prefix+v32_suffix,true,false) as MeshInstance3D
                            if not v32_hero:
                                check(v32_detail==null,"V32 no extra tactical boot meshes")
                                continue
                            check(v32_detail!=null and v32_detail.get_parent()==v32_boot and
                                closed_solid(v32_detail.mesh) and v32_detail.has_meta(Finish.STAGE_MATS),
                                "V32 sealed staged protection follows actual boot")
                            if v32_detail==null or v32_boot==null:
                                continue
                            var v32_contact: Vector3=v32_detail.get_meta("tarvoka_v32_contact",Vector3.INF)
                            check(v32_contact.is_finite() and
                                is_equal_approx(v32_contact.z,Finish.boot_front_surface_v32(v32_boot.mesh,
                                    v32_contact.x,v32_contact.y)) and
                                v32_detail.mesh.get_aabb().has_point(v32_contact-v32_detail.position),
                                "V32 sampled boot contact lies inside armor envelope")
                    var v30_hero: bool=bool(model.get_meta("tarvoka_infantry_v2_hero",false))
                    check(model.has_meta(Finish.TEXTILE_V29)==v30_hero and
                        model.has_meta(Finish.EQUIPMENT_V30)==v30_hero,
                        "V29/V30 hero-only finish")
                    if v30_hero:
                        check(str(model.get_meta(Finish.TEXTILE_V29,""))==role and
                            str(model.get_meta(Finish.EQUIPMENT_V30,""))==role and
                            int(model.get_meta(Finish.EQUIPMENT_COUNT_V30,0))==7,
                            "V29/V30 real textile and seven equipment parts")
                        var v29_fabric: MeshInstance3D=model.find_child("V2_MangaCerrada_1",true,false) as MeshInstance3D
                        var v29_profile: Vector3=Finish.TEXTILE_PROFILES_V29[role]
                        check(v29_fabric!=null and v29_fabric.material_override is StandardMaterial3D,
                            "V29 textile exists on actual arm")
                        if v29_fabric!=null and v29_fabric.material_override is StandardMaterial3D:
                            var v29_mat: StandardMaterial3D=v29_fabric.material_override
                            check(v29_mat.uv1_triplanar and not v29_mat.uv1_world_triplanar and
                                is_equal_approx(v29_mat.roughness,v29_profile.x) and
                                is_equal_approx(v29_mat.normal_scale,v29_profile.y) and
                                v29_mat.uv1_scale.is_equal_approx(Vector3.ONE*v29_profile.z),
                                "V29 actual role-specific PBR and local mapping")
                        var v30_labels: Array[String]=["V2_CierreMochila"]
                        for v30_side in [-1,1]:
                            for v30_prefix in ["V2_BolsilloCurvo","V2_BolsilloPeitoral","V2_CinchaPortaequipo"]:
                                v30_labels.append(v30_prefix+"_%d"%v30_side)
                        for v30_label in v30_labels:
                            var v30_part: MeshInstance3D=model.find_child(v30_label,true,false) as MeshInstance3D
                            check(v30_part!=null and v30_part.has_meta("tarvoka_v30_original_bounds") and
                                v30_part.has_meta(Finish.STAGE_MATS) and closed_solid(v30_part.mesh),
                                "V30 closed staged equipment "+v30_label)
                            if v30_part==null or not v30_part.has_meta("tarvoka_v30_original_bounds"):
                                continue
                            var v30_before: AABB=v30_part.get_meta("tarvoka_v30_original_bounds")
                            var v30_after: AABB=v30_part.mesh.get_aabb()
                            if role=="infantry_medic" and v30_label=="V2_CierreMochila":
                                check(bool(v30_part.get_meta(Specialist.MEDIC_PACK_CLOSURE_V83,false)) and is_equal_approx(v30_after.size.x,v30_before.size.x) and is_equal_approx(v30_after.size.y,v30_before.size.y) and is_equal_approx(v30_after.get_center().x,v30_before.get_center().x+0.10) and is_equal_approx(v30_after.get_center().y,v30_before.get_center().y) and v30_part.mesh.get_faces().size()==576,"V83 closure keeps V30 topology and XY envelope, depth follows real backpack")
                            else:
                                check(v30_after.size.is_equal_approx(v30_before.size) and
                                    v30_after.get_center().is_equal_approx(v30_before.get_center()) and
                                    v30_part.mesh.get_faces().size()==576,
                                    "V30 original envelope with 192 closed triangles")
                            if v30_label.begins_with("V2_BolsilloCurvo"):
                                check(absf(v30_before.get_center().x)>0.0001 and
                                    is_equal_approx(v30_after.get_center().x,v30_before.get_center().x),
                                    "V30.1 asymmetric nine-sided original pocket center preserved")
                    else:
                        check(not model.has_meta(Finish.EQUIPMENT_COUNT_V30),
                            "V30 tactical equipment unchanged")
                    var v28_hero: bool=bool(model.get_meta("tarvoka_infantry_v2_hero",false))
                    check(model.has_meta(Finish.ANATOMY_V27)==v28_hero and
                        model.has_meta(Finish.HELMET_V28)==v28_hero,
                        "V27/V28 detailed-only shape refinements")
                    if v28_hero:
                        check(str(model.get_meta(Finish.ANATOMY_V27,""))==role and
                            int(model.get_meta(Finish.ANATOMY_COUNT_V27,0))==8 and
                            str(model.get_meta(Finish.HELMET_V28,""))==role,
                            "V27/V28 real anatomy and helmet identity")
                        for v27_side in [-1,1]:
                            for v27_prefix in ["V2_MangaCerrada","V2_AntebrazoCerrado","V2_MusloTaper","V2_PantorrillaTaper"]:
                                var v27_part: MeshInstance3D=model.find_child(v27_prefix+"_%d"%v27_side,true,false) as MeshInstance3D
                                check(v27_part!=null and v27_part.has_meta("tarvoka_v27_original_bounds") and
                                    closed_solid(v27_part.mesh),"V27 actual watertight limb "+v27_prefix)
                                if v27_part==null or not v27_part.has_meta("tarvoka_v27_original_bounds"):
                                    continue
                                var v27_before: AABB=v27_part.get_meta("tarvoka_v27_original_bounds")
                                var v27_after: AABB=v27_part.mesh.get_aabb()
                                check(is_equal_approx(v27_before.position.y,v27_after.position.y) and
                                    is_equal_approx(v27_before.end.y,v27_after.end.y),
                                    "V27 original longitudinal endpoints retained")
                                check(v27_part.mesh.get_faces().size()==960,
                                    "V27 twenty sides and eight capped contour rings")
                        var v28_shell: MeshInstance3D=model.find_child("V2_CascoEsferoideCerrado",true,false) as MeshInstance3D
                        check(v28_shell!=null and v28_shell.has_meta("tarvoka_v28_original_bounds") and
                            closed_solid(v28_shell.mesh),"V28 helmet stays sealed")
                        if v28_shell!=null and v28_shell.has_meta("tarvoka_v28_original_bounds"):
                            var v28_before: AABB=v28_shell.get_meta("tarvoka_v28_original_bounds")
                            var v28_after: AABB=v28_shell.mesh.get_aabb()
                            var v281_arrays: Array=v28_shell.mesh.surface_get_arrays(0)
                            var v281_vertices: PackedVector3Array=v281_arrays[Mesh.ARRAY_VERTEX]
                            check(v281_vertices.size()==int(v28_shell.get_meta("tarvoka_v28_source_face_count")),
                                "V28.1 same original helmet vertex count")
                            check(is_equal_approx(v28_before.position.y,v28_after.position.y) and
                                is_equal_approx(v28_before.end.y,v28_after.end.y),
                                "V28.1 unchanged height "+role+" before="+str(v28_before)+" after="+str(v28_after))
                            check(is_equal_approx(v28_before.position.z,v28_after.position.z),
                                "V28.1 unchanged front edge "+role+" before="+str(v28_before.position.z)+" after="+str(v28_after.position.z))
                            var v281_indices: PackedInt32Array=v28_shell.get_meta("tarvoka_v281_front_indices",PackedInt32Array())
                            var v281_front: PackedVector3Array=v28_shell.get_meta("tarvoka_v281_front_vertices",PackedVector3Array())
                            var v281_same: bool=not v281_front.is_empty() and v281_indices.size()==v281_front.size()
                            if v281_same:
                                for v281_i in range(v281_indices.size()):
                                    var v281_index: int=v281_indices[v281_i]
                                    if v281_index<0 or v281_index>=v281_vertices.size() or not v281_vertices[v281_index].is_equal_approx(v281_front[v281_i]):
                                        v281_same=false
                                        break
                            check(v281_same,"V28.1 every original front vertex preserved "+role)
                            var v28_front: Vector3=Vector3(0.1,v28_before.get_center().y,v28_before.position.z)
                            check(Finish._helmet_vertex_v28(v28_front,v28_before,Finish.HELMET_PROFILE_V28[role]).is_equal_approx(v28_front),
                                "V28 front visor seat unchanged")
                    else:
                        check(not model.has_meta(Finish.ANATOMY_COUNT_V27),"V27 no tactical contour changes")
                    var v26_hero: bool=bool(model.get_meta("tarvoka_infantry_v2_hero",false))
                    check(model.has_meta(Finish.FACTION_ARMOR_V26)==v26_hero,
                        "V26 livery restricted to detailed models")
                    if v26_hero:
                        check(str(model.get_meta(Finish.FACTION_ARMOR_V26,""))==role and
                            int(model.get_meta(Finish.FACTION_COUNT_V26,0))==10,
                            "V26 ten real faction armor surfaces")
                        var v26_labels: Array[String]=["V2_CascoEsferoideCerrado","V2_CorazaPectoralHermetica"]
                        for v26_side in [-1,1]:
                            for v26_prefix in ["Hombrera","V16_ArmorWaist","V16_ArmorShin","V2_CostillaArmadura"]:
                                v26_labels.append(v26_prefix+"_%d"%v26_side)
                        for v26_label in v26_labels:
                            var v26_part: MeshInstance3D=model.find_child(v26_label,true,false) as MeshInstance3D
                            check(v26_part!=null and v26_part.has_meta(Finish.STAGE_MATS) and
                                v26_part.has_meta("tarvoka_v26_base_paint"),
                                "V26 actual staged armor "+v26_label)
                            if v26_part==null or not v26_part.has_meta(Finish.STAGE_MATS):
                                continue
                            var v26_base: Color=v26_part.get_meta("tarvoka_v26_base_paint",Color.BLACK)
                            var v26_expected: Color=v26_base.lerp(Models.faction_paint_color(faction),
                                Finish.faction_armor_weight_v26(role,v26_label))
                            var v26_palette: Array=v26_part.get_meta(Finish.STAGE_MATS)
                            check(v26_palette.size()==5 and v26_palette[0].albedo_color.is_equal_approx(v26_expected),
                                "V26 actual faction coat on physical shell")
                            for v26_material in v26_palette:
                                check(v26_material.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and
                                    v26_material.albedo_color.a==1.0,"V26 all armor damage stages opaque")
                            if v26_label.begins_with("V2_CostillaArmadura"):
                                var v26_bounds: AABB=v26_part.get_meta("tarvoka_v26_rib_bounds",AABB())
                                check(closed_solid(v26_part.mesh) and
                                    v26_part.mesh.get_aabb().size.is_equal_approx(v26_bounds.size) and
                                    v26_part.mesh.get_aabb().get_center().is_equal_approx(v26_bounds.get_center()),
                                    "V26 rib is closed and original envelope preserved")
                    else:
                        check(not model.has_meta(Finish.FACTION_COUNT_V26),
                            "V26 no tactical livery or geometry change")
                    check(str(model.get_meta(Finish.MOTION_V21,""))==role,"V21 role motion identity")
                    check(str(model.get_meta(Finish.FX_V22,""))==role,"V22 role effect identity")
                    check(str(model.get_meta("tarvoka_infantry_validation_v24",""))==role,
                        "V25 integrated candidate exposes actual V24 pose implementation")
                    var optic_names: Array[String]=["V2_VisorOpacoPBR"]
                    if role=="infantry_commando":
                        for side in [-1,0,1]:
                            optic_names.append("V4_CristalNV_%d"%side)
                    elif role=="infantry_sniper":
                        optic_names.append("V4_CristalPrecision")
                    for optic_name in optic_names:
                        var optic: MeshInstance3D=model.find_child(optic_name,true,false) as MeshInstance3D
                        check(optic!=null and optic.has_meta(Finish.STAGE_MATS),"opaque staged optic "+optic_name)
                        if optic==null or not optic.has_meta(Finish.STAGE_MATS):
                            continue
                        var optical_palette: Array=optic.get_meta(Finish.STAGE_MATS)
                        check(optical_palette.size()==5,"five optical damage states")
                        if optical_palette.size()!=5:
                            continue
                        var pristine: StandardMaterial3D=optical_palette[0] as StandardMaterial3D
                        var worn: StandardMaterial3D=optical_palette[3] as StandardMaterial3D
                        check(pristine!=null and worn!=null and pristine.roughness<0.15 and
                            worn.roughness>0.45 and worn.clearcoat<pristine.clearcoat,
                            "lens gradually loses gloss, not geometry")
                        for optic_mat in optical_palette:
                            check(optic_mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and
                                optic_mat.albedo_color.a==1.0 and not optic_mat.normal_enabled,
                                "all lens stages remain opaque and smooth")
                        check(Infantry.set_damage(model,3) and Models.pose_model(role,model,"idle",0.0) and
                            optic.material_override==worn,"real D3 optic material applied")
                        Models.restore_model_pose(role,model)
                        check(optic.material_override==pristine,"D0 exact optic material restored")
                    var is_hero: bool=bool(model.get_meta("tarvoka_infantry_v2_hero",false))
                    check(int(model.get_meta(Finish.GEAR_COUNT_V17,-1))==(3 if is_hero else 0),
                        "three premium kit meshes, zero tactical additions")
                    for gear_name in ["V17_FabricKitFlap","V17_RubberKitLatch_-1","V17_RubberKitLatch_1"]:
                        var gear: MeshInstance3D=model.find_child(gear_name,true,false) as MeshInstance3D
                        if is_hero:
                            check(gear!=null and gear.mesh is ArrayMesh and closed_solid(gear.mesh) and
                                str(gear.get_parent().name)==str(Finish.GEAR_PARENT_V17[role]) and
                                gear.has_meta(Finish.STAGE_MATS),"sealed opaque kit follows real gear "+gear_name)
                            if gear!=null:
                                var attached: MeshInstance3D=gear.get_parent() as MeshInstance3D
                                var contact: Vector3=gear.get_meta("tarvoka_v17_surface_contact",Vector3.ZERO)
                                check(attached!=null and is_equal_approx(
                                    Finish.kit_rear_surface(attached.mesh,contact.x,contact.y),contact.z),
                                    "V17 contact sampled on actual kit mesh")
                                check(gear.mesh.get_aabb().has_point(contact-gear.position),
                                    "fastener physically overlaps the sampled surface")
                        else:
                            check(gear==null,"no new tactical geometry "+gear_name)
                    var high: bool=bool(model.get_meta("tarvoka_infantry_v2_hero",false))
                    var expected_parts: Dictionary={"V16_ArmorNape":"CabezaRig"}
                    for side in [-1,1]:
                        var suffix: String="_%d"%side
                        expected_parts["V16_RubberHelmetRail"+suffix]="CabezaRig"
                        expected_parts["V16_ArmorWaist"+suffix]="TorsoRig"
                        expected_parts["V16_ArmorShin"+suffix]="V11_RodillaRig"+suffix
                    check(int(model.get_meta(Finish.PREMIUM_COUNT_V16,-1))==(7 if high else 0),
                        "V16 fixed premium budget and no tactical meshes")
                    for key in expected_parts:
                        var detail: MeshInstance3D=model.find_child(str(key),true,false) as MeshInstance3D
                        if high:
                            check(detail!=null and detail.mesh is ArrayMesh and closed_solid(detail.mesh) and
                                str(detail.get_parent().name)==str(expected_parts[key]) and
                                detail.has_meta(Finish.STAGE_MATS),
                                "closed premium plate follows actual pivot "+str(key))
                        else:
                            check(detail==null,"LOD8 excludes premium plate "+str(key))
                    check(model.scale.is_equal_approx(Vector3.ONE*0.83),"same canonical model scale")
                    for side in [-1,1]:
                        var pad: MeshInstance3D=model.find_child("Rodillera_%d"%side,true,false) as MeshInstance3D
                        check(pad!=null and closed_solid(pad.mesh) and pad.mesh.get_aabb().size.z<0.085,
                            "thin closed knee pad instead of projecting ball")
                    var cloth: MeshInstance3D=model.find_child("V2_MusloTaper_1",true,false) as MeshInstance3D
                    var glove: MeshInstance3D=model.find_child("V2_PalmaGuante_1",true,false) as MeshInstance3D
                    var detailed: bool=bool(model.get_meta("tarvoka_infantry_v2_hero",false))
                    if cloth!=null and glove!=null:
                        var fabric_mat: StandardMaterial3D=cloth.material_override as StandardMaterial3D
                        var rubber_mat: StandardMaterial3D=glove.material_override as StandardMaterial3D
                        check(fabric_mat.normal_enabled==detailed and rubber_mat.normal_enabled==detailed,
                            "normal mapping only on detailed LOD")
                        if detailed:
                            check(fabric_mat.normal_texture!=null and rubber_mat.normal_texture!=null and
                                fabric_mat.normal_texture!=rubber_mat.normal_texture and
                                fabric_mat.normal_texture.get_width()==64 and fabric_mat.normal_texture.get_height()==64 and
                                fabric_mat.normal_texture.get_image().has_mipmaps(),
                                "distinct cached mipmapped fabric and rubber relief")
                            check(fabric_mat.albedo_texture==Finish._family_texture("fabric",role) and
                                fabric_mat.normal_texture==Finish._family_normal("fabric",role) and
                                rubber_mat.albedo_texture==Finish._family_texture("rubber",role) and
                                rubber_mat.normal_texture==Finish._family_normal("rubber",role),
                                "V19 model uses its actual role textures")
                        else:
                            check(fabric_mat.albedo_texture==null and rubber_mat.albedo_texture==null and
                                fabric_mat.normal_texture==null and rubber_mat.normal_texture==null,
                                "V19 tactical LOD remains texture free")
                    for side in [-1,1]:
                        var suffix: String="_%d"%side
                        var palm: MeshInstance3D=model.find_child("V2_PalmaGuante"+suffix,true,false) as MeshInstance3D
                        var thumb: MeshInstance3D=model.find_child("V13_Pulgar"+suffix,true,false) as MeshInstance3D
                        var elbow: MeshInstance3D=model.find_child("V13_CodoProtegido"+suffix,true,false) as MeshInstance3D
                        var cuff: MeshInstance3D=model.find_child("V13_CanaBota"+suffix,true,false) as MeshInstance3D
                        var hero_detail: bool=bool(model.get_meta("tarvoka_infantry_v2_hero",false))
                        check(palm!=null and palm.mesh is ArrayMesh and closed_solid(palm.mesh),
                            "V13 sealed sculpted glove")
                        if hero_detail:
                            check(thumb!=null and thumb.get_parent()==palm and closed_solid(thumb.mesh),
                                "physical closed thumb follows palm")
                            check(thumb!=null and bool(thumb.get_meta(Finish.THUMB_FINISH_V55,false)) and v55_thumb_profile(palm,thumb),"V55 rounded thumb and embedded cap "+role)
                            check(elbow!=null and str(elbow.get_parent().name)=="BrazoRig"+suffix and closed_solid(elbow.mesh),
                                "fitted closed elbow stays on arm")
                            check(cuff!=null and str(cuff.get_parent().name)=="V11_TobilloRig"+suffix and closed_solid(cuff.mesh),
                                "boot cuff follows ankle")
                            for finger in range(4):
                                var digit: MeshInstance3D=model.find_child("V2_DedoGuante_%d_%d"%[side,finger],true,false) as MeshInstance3D
                                check(digit!=null and digit.get_parent()==palm.get_parent() and closed_solid(digit.mesh),
                                    "four curved glove fingers with shared grip holder")
                                check(v49_digit_root_inside(palm,digit),"V49 actual digit root enters solid palm "+role+" "+str(side)+" "+str(finger))
                                check(digit!=null and bool(digit.get_meta(Finish.GLOVE_ROOT_V53,false)) and v53_root_cap_margin(palm,digit),"V53 complete closed cap embedded with margin "+role)
                                if digit!=null and finger==0:
                                    var v49_original: Vector3=digit.position
                                    digit.position.x+=0.5
                                    check(not v49_digit_root_inside(palm,digit),"V49 rejects detached finger negative control")
                                    digit.position=v49_original
                        else:
                            check(thumb==null and elbow==null and cuff==null,"no new detail draw nodes on Android LOD8")
                            var badge: Node3D=model.find_child("V3_IdentidadRodillaMapa"+suffix,true,false) as Node3D
                            check(badge!=null and str(badge.get_parent().name)=="V11_RodillaRig"+suffix,
                                "tactical faction marker follows moving knee")
                    var helmet_badge: MeshInstance3D=model.find_child("V2_FaccionCasco",true,false) as MeshInstance3D
                    check(helmet_badge!=null and helmet_badge.mesh is ArrayMesh and
                        closed_solid(helmet_badge.mesh) and helmet_badge.mesh.get_aabb().size.y<0.060,
                        "shallow closed faction helmet badge")
                    var run_flex: float=0.0
                    for action in ["run","aim","attack"]:
                        for phase in [0.0,0.17,0.34,0.5,0.67,0.83,1.0]:
                            check(Models.pose_model(role,model,action,phase),"V12 distinct visual pose "+action)
                            check(absf(Finish.family_sole_floor(model)+body.position.y-rest_floor)<0.0001,
                                "actual outsole vertices preserve floor "+action)
                            for side in [-1,1]:
                                check(family_grip_contact(model,side),"hand contact during "+action)
                                if phase==0.5:
                                    check(v56_wrist_overlap(model,side),"V56 physical wrist cap "+role+" "+action)
                                var knee: Node3D=model.find_child("V11_RodillaRig_%d"%side,true,false) as Node3D
                                if action=="run" and knee!=null:
                                    run_flex=maxf(run_flex,absf(knee.rotation_degrees.x))
                    check(run_flex>33.0 and run_flex<=52.01,"run differs from march")
                    Models.restore_model_pose(role,model)
                    for side in [-1,1]:
                        var knee: Node3D=model.find_child("V11_RodillaRig_%d"%side,true,false) as Node3D
                        var ankle: Node3D=model.find_child("V11_TobilloRig_%d"%side,true,false) as Node3D
                        check(knee!=null and ankle!=null and is_zero_approx(knee.rotation_degrees.x) and
                            is_zero_approx(ankle.rotation_degrees.x),"rest restores both joints")
                    if role=="line":
                        check(is_zero_approx(model.position.y) and
                            str(model.get_meta(Finish.SCULPT_V8,""))=="line",
                            "Guardia native role string is compared exactly; no legacy proxy offset")
                    for name in ["V2_ProteccionBarbilla","V2_BordeFrontalCasco"]:
                        var face: MeshInstance3D=model.find_child(name,true,false) as MeshInstance3D
                        check(face!=null and face.visible and face.mesh is ArrayMesh and closed_solid(face.mesh),
                            "V8 integrated sealed face part "+name)
                    for side in [-1,1]:
                        var cheek: Node3D=model.find_child("V2_Mejilla_%d"%side,true,false) as Node3D
                        check(cheek!=null and not cheek.visible,"old floating cheek removed")
                    var helmet_surface: MeshInstance3D=model.find_child("V2_CascoEsferoideCerrado",true,false) as MeshInstance3D
                    if helmet_surface!=null:
                        var clean: StandardMaterial3D=helmet_surface.material_override as StandardMaterial3D
                        check(clean!=null and clean.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and
                            (clean.albedo_texture!=null)==bool(model.get_meta("tarvoka_infantry_v2_hero",false)),
                            "native texture on LOD13 only; opacity preserved")
                        if clean!=null and detailed:
                            check(clean.albedo_texture==Finish._family_texture("helmet_v43",role) and
                                clean.normal_texture==Finish._family_normal("helmet_v43",role),
                                "V43 actual helmet uses dedicated role coating")
                        for damage in range(5):
                            check(Infantry.set_damage(model,damage) and Models.pose_model(role,model,"idle",0.0),
                                "V7 stage update "+str(damage))
                            var worn: StandardMaterial3D=helmet_surface.material_override as StandardMaterial3D
                            check(int(model.get_meta(Finish.DAMAGE_V7,-1))==damage and
                                worn!=null and worn.albedo_color.a==1.0 and
                                ((worn==clean)==(damage==0)),
                                "stage-specific opaque materials")
                            if worn!=null and clean!=null:
                                check(worn.albedo_texture==clean.albedo_texture and
                                    worn.normal_texture==clean.normal_texture,
                                    "V19 D0-D4 share texture resources")
                            if damage>0:
                                check(worn.albedo_color!=clean.albedo_color,
                                    "damage has distinct surface color")
                        Models.restore_model_pose(role,model)
                        check(helmet_surface.material_override==clean and int(model.get_meta(Finish.DAMAGE_V7,-1))==0,
                            "exact original surface restored after D4")
                    for name in ["V2_CascoEsferoideCerrado","V2_VisorOpacoPBR","CuelloProtegido"]:
                        var head_piece: MeshInstance3D=model.find_child(name,true,false) as MeshInstance3D
                        check(head_piece!=null and head_piece.mesh is ArrayMesh and closed_solid(head_piece.mesh),
                            "closed helmet, collar and visor V6 "+name)
                    for side in [-1,1]:
                        var suffix: String="_%d"%side
                        for prefix in ["Hombrera","V2_MangaCerrada","V2_AntebrazoCerrado",
                                "Rodillera","V2_BotaMoldeada","V2_Suela"]:
                            var sculpt: MeshInstance3D=model.find_child(prefix+suffix,true,false) as MeshInstance3D
                            check(sculpt!=null and sculpt.visible and sculpt.mesh is ArrayMesh and
                                closed_solid(sculpt.mesh) and bool(sculpt.get_meta(Finish.FAMILY_ANATOMY_V5,false)),
                                "V5 closed actual anatomical part "+prefix+suffix)
                        var boot: MeshInstance3D=model.find_child("V2_BotaMoldeada"+suffix,true,false) as MeshInstance3D
                        var sole: MeshInstance3D=model.find_child("V2_Suela"+suffix,true,false) as MeshInstance3D
                        var toe: Node3D=model.find_child("V2_PunteraProtegida"+suffix,true,false) as Node3D
                        if boot!=null and sole!=null:
                            check(boot.get_parent()==sole.get_parent() and
                                boot.mesh.get_aabb().position.y < sole.mesh.get_aabb().end.y and
                                is_equal_approx(sole.mesh.get_aabb().position.y,-0.9675),
                                "boot and outsole overlap; original floor contact retained")
                        check(toe!=null and not toe.visible,"old detached toe hidden")
                    check(bool(model.get_meta(Finish.MEDIC_SERVICE_STANCE_V87,false))==(role=="infantry_medic" and detailed),"V87 service stance restricted to detailed medic")
                    check(bool(model.get_meta(Finish.MEDIC_SERVICE_ATTENTION_V88,false))==(role=="infantry_medic" and detailed),"V88 focused medical posture restricted to detailed medic")
                    check(bool(model.get_meta(Finish.MEDIC_WAIST_PIVOT_V90,false))==(role=="infantry_medic" and detailed),"V90 pelvis pivot restricted to detailed medic")
                    check(bool(model.get_meta(Finish.FAMILY_GRIPS_V5,false)),
                        "V5 physical hand contacts installed")
                    check(bool(model.get_meta(Finish.GLOVE_ROOT_V53,false))==detailed,"V53 only the detailed five-family models")
                    check(v54_prop_contact(model,-1,false) and v54_prop_contact(model,1,false),"V54 actual palm intersects both weapon grips")
                    for action in ["idle","move","aim","attack","capture","work"]:
                        for phase in [0.0,0.27,0.5,0.91]:
                            check(Models.pose_model(role,model,action,phase),
                                "family contact pose "+action)
                            for side in [-1,1]:
                                check(family_grip_contact(model,side),
                                    "no floating hand "+role+" "+action)
                                var link: Node3D=model.find_child("V2_AntebrazoCerrado_%d"%side,true,false) as Node3D
                                check(link!=null and link.scale.y>=0.30 and link.scale.y<=0.60,
                                    "bounded anatomical lower arm "+role+" "+action)
                            if role in ["infantry_logistic","infantry_medic"]:
                                var service: Node3D=model.find_child(Finish.SERVICE_RIG,true,false) as Node3D
                                var expected: bool=action=="work" and phase>0.04 and phase<0.96
                                check(service!=null and service.visible==expected and
                                    bool(model.get_meta(Finish.SERVICE_FLAG,false))==expected,
                                    "service tool appears only during work phase")
                    Models.restore_model_pose(role,model)
                    check(family_grip_contact(model,-1) and family_grip_contact(model,1),
                        "restore retains physical grips")
                    # Repeated service transitions in both directions, including
                    # just outside and inside the actual activation boundaries.
                    if role in ["infantry_logistic","infantry_medic"]:
                        # V51 compare the actual rest transforms before and
                        # after repeated tool/weapon transitions.
                        var v51_nodes: Array[Node3D]=[]
                        var v51_transforms: Array[Transform3D]=[]
                        for v51_name in ["ArmamentoRig","V2_PalmaGuante_-1","V2_PalmaGuante_1","V2_AntebrazoCerrado_-1","V2_AntebrazoCerrado_1","TorsoRig","CabezaRig"]:
                            var v51_part: Node3D=model.find_child(v51_name,true,false) as Node3D
                            if v51_part!=null:
                                v51_nodes.append(v51_part)
                                v51_transforms.append(v51_part.transform)
                        check(v51_nodes.size()==7,"V51/V88 sample weapon, both hand chains, torso and head")
                        for v50_action in ["work","repair","aim","work"]:
                            for v50_phase in [0.0,0.039,0.041,0.15,0.26,0.5,0.74,0.85,0.959,0.961,1.0,0.5,0.0]:
                                check(Models.pose_model(role,model,v50_action,v50_phase),"V50 transition pose")
                                var v50_active: bool=v50_action in ["work","repair"] and v50_phase>0.04 and v50_phase<0.96
                                var v50_service: Node3D=model.find_child(Finish.SERVICE_RIG,true,false) as Node3D
                                check(v50_service!=null and v50_service.visible==v50_active and bool(model.get_meta(Finish.SERVICE_FLAG,false))==v50_active,"V50 service boundary")
                                var v87_gun: Node3D=model.find_child("ArmamentoRig",true,false) as Node3D
                                var v87_lowered: bool=role=="infantry_medic" and detailed and v50_active
                                var v87_weight: float=smoothstep(0.04,0.26,v50_phase)*(1.0-smoothstep(0.74,0.96,v50_phase)) if v87_lowered else 0.0
                                if v87_gun!=null and v50_action in ["work","repair"]:
                                    var v87_original: Transform3D=Transform3D(Basis.from_euler(Vector3(deg_to_rad(-6.0),deg_to_rad(96.0),0)),Vector3(0.04,0.015,-0.25))
                                    var v87_expected: Vector3=(v87_original*Finish.family_grip_point(-1)).lerp(Vector3(-0.76,-0.38,-0.43),v87_weight)
                                    check((v87_gun.transform*Finish.family_grip_point(-1)).distance_to(v87_expected)<0.0002 and absf(v87_gun.rotation_degrees.z+40.0*v87_weight)<0.001,"V87 exact continuous left-hand service weapon trajectory, no change in other roles/LOD")
                                    if v87_lowered and v87_weight>0.999:
                                        check(v87_gun.basis.x.normalized().y< -0.63,"V87 weapon visibly lowered during assistance")
                                        for v87_name in ["ReceptorFusil","CulataFusil","V2_GuardamanosFusil"]:
                                            var v87_piece: MeshInstance3D=model.find_child(v87_name,true,false) as MeshInstance3D
                                            check(v87_piece!=null and v87_piece.mesh!=null and v87_piece.get_parent()==v87_gun,"V87 actual weapon geometry")
                                            if v87_piece!=null and v87_piece.mesh!=null:
                                                for v87_vertex in v87_piece.mesh.get_faces():
                                                    check((v87_gun.transform*v87_piece.transform*v87_vertex).x< -0.58,"V87 receiver/stock/guard clear left of chest at service plateau")
                                if v50_action in ["work","repair"]:
                                    var v88_torso: Node3D=model.find_child("TorsoRig",true,false) as Node3D
                                    var v88_head: Node3D=model.find_child("CabezaRig",true,false) as Node3D
                                    var v88_focus: bool=role=="infantry_medic" and detailed
                                    var v88_pulse: float=sin(v50_phase*PI)
                                    check(v88_torso!=null and v88_head!=null and v88_head.get_parent()==v88_torso,"V88 real anatomical rig")
                                    if v88_torso!=null and v88_head!=null:
                                        check(absf(v88_torso.rotation_degrees.x-(-8.0 if v88_focus else 21.0)*v88_pulse)<0.002,"V88 actual forward torso; other roles and LOD8 retain original pitch")
                                        var v88_pitch: float=-14.0 if v88_focus else (8.0 if role=="infantry_medic" else 5.0)
                                        check(absf(v88_head.rotation_degrees.x-v88_pitch*v88_pulse)<0.002 and absf(v88_head.rotation_degrees.y-(-9.0 if v88_focus else 0.0)*v88_pulse)<0.002,"V88 head attends to kit, isolated by role/LOD")
                                        if v88_focus:
                                            check(v89_seated_neck(model),"V89 entire lower neck cap stays embedded through service phase "+str(v50_phase))
                                            check(v90_seated_waist(model),"V90 entire lower torso cap stays inside waist through service phase "+str(v50_phase))
                                        if v88_focus and v50_active and v50_service!=null:
                                            var v88_pouch: Node3D=model.find_child("V6_MedicalPouch",true,false) as Node3D
                                            check(v88_pouch!=null and v88_pouch.get_parent()==v50_service,"V88 actual held medical pouch target")
                                            if v88_pouch!=null:
                                                var v88_target: Vector3=(v50_service.transform*v88_pouch.position-v88_head.position).normalized()
                                                var v88_old: Vector3=-Basis.from_euler(Vector3(deg_to_rad(8.0*v88_pulse),0,0)).z.normalized()
                                                var v88_now: Vector3=-v88_head.basis.z.normalized()
                                                check(v88_now.dot(v88_target)>v88_old.dot(v88_target)+0.08*v88_pulse,"V88 real gaze improves toward held kit")
                                for v50_side in [-1,1]:
                                    check(v50_hand_holder(model,v50_side,v50_active) and family_grip_contact(model,v50_side),"V50 animated hand/tool contact "+role)
                                    if v50_phase==0.5 or (role=="infantry_medic" and detailed and v50_active):
                                        check(v56_wrist_overlap(model,v50_side),"V56/V87 physical wrist overlap through service transition")
                                    if v50_phase==0.5 or v50_phase==0.0:
                                        check(v54_prop_contact(model,v50_side,v50_active),"V58 actual equipment overlap "+role+" side="+str(v50_side)+" active="+str(v50_active)+" hero="+str(detailed))
                                        if v50_side==1 and v50_active and v50_action=="repair":
                                            var v58_handle: Node3D=model.find_child("V6_ServiceHandle",true,false) as Node3D
                                            if v58_handle!=null:
                                                var v58_position: Vector3=v58_handle.position
                                                v58_handle.position.x+=0.5
                                                check(not v54_prop_contact(model,1,true),"V58 rejects displaced actual service handle")
                                                v58_handle.position=v58_position
                        Models.restore_model_pose(role,model)
                        if role=="infantry_medic" and detailed:
                            check(v89_seated_neck(model),"V89 lower cap fully seated at rest")
                            var v89_neck: MeshInstance3D=model.find_child("CuelloProtegido",true,false) as MeshInstance3D
                            if v89_neck!=null:
                                var v89_old_position: Vector3=v89_neck.position
                                v89_neck.position.y+=0.20
                                check(not v89_seated_neck(model),"V89 rejects detached collar despite metadata")
                                v89_neck.position=v89_old_position
                            for v89_action in ["move","run","aim","attack"]:
                                for v89_phase in [0.15,0.5,0.85]:
                                    check(Models.pose_model(role,model,v89_action,v89_phase) and v89_seated_neck(model),"V89 sealed neck through "+v89_action)
                            Models.restore_model_pose(role,model)
                            check(v90_seated_waist(model),"V90 actual torso seat in rest")
                            var v90_torso: Node3D=model.find_child("TorsoRig",true,false) as Node3D
                            if v90_torso!=null:
                                var v90_original: Vector3=v90_torso.position
                                v90_torso.position.z+=0.35
                                check(not v90_seated_waist(model),"V90 rejects displaced torso despite marker")
                                v90_torso.position=v90_original
                            for v90_action in ["move","run","aim","attack","capture","hit_bullet","hit_explosive"]:
                                for v90_phase in [0.15,0.5,0.85]:
                                    check(Models.pose_model(role,model,v90_action,v90_phase) and v90_seated_waist(model),"V90 cap anchored through "+v90_action)
                            Models.restore_model_pose(role,model)
                        check(v50_hand_holder(model,-1,false) and v50_hand_holder(model,1,false),"V50 restore weapon holders")
                        for v51_index in range(v51_nodes.size()):
                            check(v51_nodes[v51_index].transform.is_equal_approx(v51_transforms[v51_index]),"V51 exact rest transform after repeated service transitions")
                    check(Models.pose_model(role,model,"move",0.5),"V21 exact mid-stride sample")
                    for side in [-1,1]:
                        var hip: Node3D=model.find_child("PiernaRig_%d"%side,true,false) as Node3D
                        var expected_hip: float=20.0*float(side)*float(Finish.GAIT_GAIN_V21[role])
                        check(hip!=null and absf(hip.rotation_degrees.x-expected_hip)<0.001,
                            "V21 role-specific gait amplitude")
                    Models.restore_model_pose(role,model)
                    for action in ["move","hit_bullet","hit_explosive"]:
                        check(Models.pose_model(role,model,action,0.4),"V10 effect pose "+action)
                        var batch: MultiMeshInstance3D=model.get_node_or_null(Finish.FX_V10) as MultiMeshInstance3D
                        var budget: int=8 if bool(model.get_meta("tarvoka_infantry_v2_hero",false)) else 4
                        check(batch!=null and batch.visible and batch.multimesh.instance_count==budget and
                            batch.multimesh.visible_instance_count>0 and batch.multimesh.visible_instance_count<=budget,
                            "one bounded native effect batch "+action)
                        if batch!=null and batch.multimesh.visible_instance_count>0:
                            var basis: Basis=batch.multimesh.get_instance_transform(0).basis
                            if action=="hit_bullet":
                                check(basis.z.length()>basis.x.length()*3.0,"V22 narrow bullet streak")
                            elif action=="hit_explosive":
                                check(is_equal_approx(basis.x.length(),basis.z.length()),
                                    "V22 radial explosive plume")
                            else:
                                check(basis.y.length()<basis.x.length(),"V22 low outsole dust")
                                for particle in range(batch.multimesh.visible_instance_count):
                                    var dust_side: int=-1 if particle%2==0 else 1
                                    var actual_contact: Vector3=batch.multimesh.get_instance_transform(particle).origin
                                    check(actual_contact.distance_to(expected_dust_v24(model,dust_side,0.4))<0.0001,
                                        "V24 cached dust anchor matches animated sole")
                    check(Infantry.set_damage(model,3) and Models.pose_model(role,model,"idle",0.4),"equipment smoke pose")
                    var smoke: MultiMeshInstance3D=model.get_node_or_null(Finish.FX_V10) as MultiMeshInstance3D
                    check(smoke!=null and smoke.visible and smoke.multimesh.visible_instance_count>0,
                        "D3 persistent equipment smoke")
                    if smoke!=null:
                        check(model.has_meta(Finish.SMOKE_V63)==detailed,"V63 detailed-only smoke change")
                        if detailed:
                            var v63_lobes: Array[Vector2]=[]
                            var v63_pool: MultiMesh=smoke.multimesh
                            for v63_i in range(v63_pool.visible_instance_count):
                                var v63_tf: Transform3D=v63_pool.get_instance_transform(v63_i)
                                var v63_color: Color=v63_pool.get_instance_color(v63_i)
                                v63_lobes.append(Vector2(v63_tf.origin.y,v63_tf.basis.y.length()*0.5))
                                check(v63_tf.basis.y.length()>v63_tf.basis.x.length() and v63_color.r<0.49 and v63_color.a==1.0,"V63 opaque darker smoke lobe")
                            v63_lobes.sort_custom(func(a: Vector2,b: Vector2)->bool: return a.x<b.x)
                            check(v63_lobes.size()==4,"V63 same four detailed smoke instances")
                            for v63_i in range(1,v63_lobes.size()):
                                check(v63_lobes[v63_i].x-v63_lobes[v63_i-1].x<v63_lobes[v63_i].y+v63_lobes[v63_i-1].y,"V63 vertically overlapping plume lobes")
                        check(Models.pose_model(role,model,"hit_explosive",0.4) and
                            smoke.multimesh.visible_instance_count==smoke.multimesh.instance_count,
                            "V24 mixed D3 smoke plus explosive effects use fixed capacity")
                        check(Infantry.set_damage(model,4) and Models.pose_model(role,model,"attack",0.4),
                            "V24 destroyed pose remains valid")
                        check(smoke.multimesh.visible_instance_count==(smoke.multimesh.instance_count >> 1),
                            "V24 destroyed model shows smoke only")
                        var destroyed_flash: Node3D=model.find_child("V2_DestelloDisparo3D",true,false) as Node3D
                        check(destroyed_flash!=null and not destroyed_flash.visible,
                            "V24 destroyed model cannot show attack flash")
                        var wreck_nodes: Array[Node3D]=[]
                        var wreck_transforms: Array[Transform3D]=[]
                        for wreck_name in ["Infanteria_3D","TorsoRig","CabezaRig","ArmamentoRig",
                                "BrazoRig_-1","BrazoRig_1","PiernaRig_-1","PiernaRig_1",
                                "V11_RodillaRig_-1","V11_RodillaRig_1"]:
                            var wreck_part: Node3D=model.find_child(wreck_name,true,false) as Node3D
                            if wreck_part!=null:
                                wreck_nodes.append(wreck_part)
                                wreck_transforms.append(wreck_part.transform)
                        check(wreck_nodes.size()==10,"V25.2 full destroyed rig sampled")
                        for wreck_action in ["idle","move","run","aim","attack","capture","work","repair","hit_bullet","hit_explosive"]:
                            check(Models.pose_model(role,model,wreck_action,0.62),
                                "V25.2 destroyed pose accepts preview request")
                            for wreck_index in range(wreck_nodes.size()):
                                check(wreck_nodes[wreck_index].transform.is_equal_approx(wreck_transforms[wreck_index]),
                                    "V25.2 destroyed rig remains static "+wreck_action)
                            check(Infantry.damage_stage(model)==4 and family_grip_contact(model,-1) and
                                family_grip_contact(model,1),"V25.2 persistent D4 and hand contact")
                            if role in ["infantry_logistic","infantry_medic"]:
                                var v52_service: Node3D=model.find_child(Finish.SERVICE_RIG,true,false) as Node3D
                                check(v52_service!=null and not v52_service.visible and not bool(model.get_meta(Finish.SERVICE_FLAG,false)),"V52 destroyed specialist cannot activate service tool")
                                check(v50_hand_holder(model,-1,false) and v50_hand_holder(model,1,false),"V52 destroyed specialist keeps complete weapon grips")
                        check(smoke.visible and smoke.multimesh.visible_instance_count==(smoke.multimesh.instance_count >> 1),
                            "V25.2 destroyed rig still has independent smoke")
                    Models.restore_model_pose(role,model)
                    check(smoke!=null and not smoke.visible and smoke.multimesh.visible_instance_count==0,
                        "D0 clears effect batch without resource churn")
                    if Specialist.supports(role):
                        check(bool(model.get_meta(Specialist.KIT_V5,false)),
                            "specialist kit revision present")
                        check(str(model.get_meta(Specialist.KIT_V9,""))==role,
                            "V9 unique specialist silhouette")
                        check(str(model.get_meta(Specialist.KIT_V14,""))==role,"V14 individual accessory finish")
                        check(str(model.get_meta(Specialist.KIT_V20,""))==role,"V20 specialist accessory identity")
                        var premium: bool=bool(model.get_meta("tarvoka_infantry_v2_hero",false))
                        var v64_expected: bool=premium and role=="infantry_medic"
                        check(int(model.get_meta(Specialist.MEDIC_V64,0))==(4 if v64_expected else 0),"V64 only detailed medic case finish")
                        check(int(model.get_meta(Specialist.MEDIC_SEAMS_V81,0))==(2 if v64_expected else 0),"V81 exclusive detailed medical case seam scope")
                        if v64_expected:
                            var v64_bag: MeshInstance3D=model.find_child("V4_KitMedicoVerde",true,false) as MeshInstance3D
                            var v64_roll: MeshInstance3D=model.find_child("V4_VendaEsteril",true,false) as MeshInstance3D
                            check(v64_bag!=null and v64_roll!=null and v64_roll.mesh is ArrayMesh and closed_solid(v64_roll.mesh),"V64 closed shaped sterile roll")
                            if v64_roll!=null:
                                check(v64_roll.mesh.get_aabb().size.y<=0.26001 and v64_roll.mesh.get_aabb().size.x<=0.18001,"V64 preserves original roll envelope")
                            for v64_side in [-1,1]:
                                var v64_seam: MeshInstance3D=model.find_child("V64_MedicalCaseSeam_%d"%v64_side,true,false) as MeshInstance3D
                                var v64_band: MeshInstance3D=model.find_child("V64_MedicalRollBand_%d"%v64_side,true,false) as MeshInstance3D
                                check(v64_seam!=null and v64_bag!=null and v64_seam.get_parent()==v64_bag and closed_solid(v64_seam.mesh),"V64 actual closed case seam")
                                check(v64_band!=null and v64_roll!=null and v64_band.get_parent()==v64_roll and closed_solid(v64_band.mesh),"V64 retaining band on existing sterile roll pivot")
                                if v64_seam!=null and v64_bag!=null:
                                    var v64_inner: bool=false
                                    var v64_outer: bool=false
                                    var v64_fit: bool=true
                                    var v64_cache: Dictionary={}
                                    for v64_point in v64_seam.mesh.get_faces():
                                        var v64_key:=Vector2(v64_point.x,v64_point.y)
                                        if not v64_cache.has(v64_key):
                                            v64_cache[v64_key]=Finish.kit_rear_surface(v64_bag.mesh,v64_key.x,v64_key.y)
                                        var v64_delta: float=v64_point.z-float(v64_cache[v64_key])
                                        v64_fit=v64_fit and is_finite(v64_delta) and v64_delta>= -0.0042 and v64_delta<=0.0122 and absf(v64_point.x)>0.15
                                        v64_inner=v64_inner or v64_delta< -0.001
                                        v64_outer=v64_outer or v64_delta>0.001
                                    check(v64_fit and v64_inner and v64_outer,"V81 seams physically seated and leave central medical cross clear")
                                    check(bool(v64_seam.get_meta("tarvoka_v81_continuous_seam",false)) and v64_seam.mesh.get_faces().size()==288 and int(v64_seam.get_meta("tarvoka_v64_surface_samples",0))==34,"V81 96 sealed triangles with eight longitudinal stations")
                                    var v81_faces: PackedVector3Array=v64_seam.mesh.get_faces()
                                    var v81_exposed: int=0
                                    var v81_clear: bool=true
                                    for v81_i in range(0,v81_faces.size(),3):
                                        var v81_a: Vector3=v81_faces[v81_i]
                                        var v81_b: Vector3=v81_faces[v81_i+1]
                                        var v81_c: Vector3=v81_faces[v81_i+2]
                                        var v81_outer: bool=true
                                        for v81_vertex in [v81_a,v81_b,v81_c]:
                                            var v81_xy:=Vector2(v81_vertex.x,v81_vertex.y)
                                            v81_outer=v81_outer and v81_vertex.z-float(v64_cache[v81_xy])>=0.001
                                        if not v81_outer:
                                            continue
                                        v81_exposed+=1
                                        for v81_sample in [(v81_a+v81_b+v81_c)/3.0,(v81_a+v81_b)*0.5,(v81_b+v81_c)*0.5,(v81_c+v81_a)*0.5]:
                                            var v81_surface: float=Finish.kit_rear_surface(v64_bag.mesh,v81_sample.x,v81_sample.y)
                                            v81_clear=v81_clear and is_finite(v81_surface) and v81_sample.z-v81_surface>0.001
                                    check(v81_exposed==48 and v81_clear,"V81 all exposed seam faces clear actual case at centers and midpoints")
                                if v64_band!=null:
                                    check(is_equal_approx(v64_band.position.y,float(v64_side)*0.060) and v64_band.mesh.get_aabb().size.x<=0.18001,"V64 band stays within original roll envelope")
                                for v64_part in [v64_seam,v64_band]:
                                    if v64_part!=null:
                                        var v64_mat: StandardMaterial3D=v64_part.material_override as StandardMaterial3D
                                        check(v64_mat!=null and v64_mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and v64_part.has_meta(Finish.STAGE_MATS),"V64 opaque finish and reversible damage palette")
                        else:
                            check(model.find_child("V64_MedicalCaseSeam_1",true,false)==null and model.find_child("V64_MedicalRollBand_1",true,false)==null,"V64 no added meshes in tactical or other roles")
                        var v65_expected: bool=premium and role=="infantry_medic"
                        check(int(model.get_meta(Specialist.MEDIC_SERVICE_V65,0))==(2 if v65_expected else 0),"V65 exclusive detailed medical service finish")
                        if v65_expected:
                            var v65_pouch: MeshInstance3D=model.find_child("V6_MedicalPouch",true,false) as MeshInstance3D
                            var v65_rig: Node3D=model.find_child(Finish.SERVICE_RIG,true,false) as Node3D
                            for v65_label in ["V6_MedicalBandage","V65_MedicalPouchClosure"]:
                                var v65_relief: MeshInstance3D=model.find_child(v65_label,true,false) as MeshInstance3D
                                check(v65_relief!=null and v65_pouch!=null and v65_rig!=null and v65_relief.get_parent()==v65_rig and closed_solid(v65_relief.mesh),"V65 closed relief attached to original service rig")
                                if v65_relief==null or v65_pouch==null:
                                    continue
                                var v65_fit: bool=true
                                var v65_inner: bool=false
                                var v65_outer: bool=false
                                var v65_cache: Dictionary={}
                                for v65_point in v65_relief.mesh.get_faces():
                                    var v65_local: Vector3=v65_pouch.transform.affine_inverse()*v65_point
                                    var v65_key:=Vector2(v65_local.x,v65_local.y)
                                    if not v65_cache.has(v65_key):
                                        v65_cache[v65_key]=Finish.boot_front_surface_v32(v65_pouch.mesh,v65_key.x,v65_key.y)
                                    var v65_delta: float=v65_local.z-float(v65_cache[v65_key])
                                    v65_fit=v65_fit and is_finite(v65_delta) and absf(v65_delta)<=0.0042
                                    v65_inner=v65_inner or v65_delta>0.001
                                    v65_outer=v65_outer or v65_delta< -0.001
                                check(v65_fit and v65_inner and v65_outer,"V65 every relief vertex physically seated in pouch")
                                var v65_mat: StandardMaterial3D=v65_relief.material_override as StandardMaterial3D
                                check(v65_mat!=null and v65_mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and v65_relief.has_meta(Finish.STAGE_MATS),"V65 opaque service relief with damage palette")
                            check(Models.pose_model(role,model,"work",0.5) and v65_rig!=null and v65_rig.visible and family_grip_contact(model,1) and v54_prop_contact(model,1,true),"V65 actual work pose maintains original tool contact")
                            Models.restore_model_pose(role,model)
                            check(v65_rig!=null and not v65_rig.visible and family_grip_contact(model,1),"V65 tool hides and grip restores")
                        else:
                            check(model.find_child("V65_MedicalPouchClosure",true,false)==null,"V65 does not add parts in other roles or mobile")
                        var v66_expected: bool=premium and role=="infantry_medic"
                        check(int(model.get_meta(Specialist.MEDIC_WAIST_V66,0))==(2 if v66_expected else 0),"V66 only detailed medic hip pouch")
                        check(int(model.get_meta(Specialist.MEDIC_WAIST_V84,0))==(2 if v66_expected else 0),"V84 exclusive detailed waist reliefs")
                        var v66_pouch: MeshInstance3D=model.find_child("V4_BotiquinCintura",true,false) as MeshInstance3D
                        for v66_label in ["V66_MedicHipFlap","V66_MedicHipLatch"]:
                            var v66_part: MeshInstance3D=model.find_child(v66_label,true,false) as MeshInstance3D
                            check((v66_part!=null)==v66_expected,"V66 exact scope "+v66_label)
                            if v66_part==null or v66_pouch==null:
                                continue
                            check(v66_part.get_parent()==v66_pouch and closed_solid(v66_part.mesh) and int(v66_part.get_meta("tarvoka_v66_samples",0))>12,"V66 closed detail follows actual hip pouch")
                            var v66_fit: bool=true
                            var v66_inner: bool=false
                            var v66_outer: bool=false
                            var v66_cache: Dictionary={}
                            for v66_point in v66_part.mesh.get_faces():
                                var v66_key:=Vector2(v66_point.y,v66_point.z)
                                if not v66_cache.has(v66_key):
                                    v66_cache[v66_key]=Specialist.medic_waist_surface_v66(v66_pouch.mesh,v66_key.x,v66_key.y)
                                var v66_delta: float=v66_point.x-float(v66_cache[v66_key])
                                v66_fit=v66_fit and is_finite(v66_delta) and v66_delta>=-0.0042 and v66_delta<=0.0102
                                v66_inner=v66_inner or v66_delta< -0.001
                                v66_outer=v66_outer or v66_delta>0.001
                            check(v66_fit and v66_inner and v66_outer,"V84 actual side relief contact at every vertex")
                            check(bool(v66_part.get_meta("tarvoka_v84_waist_bevel",false)) and int(v66_part.get_meta("tarvoka_v66_samples",0))==34 and v66_part.mesh.get_faces().size()==288,"V84 original two closed 96-triangle reliefs, 34 surface samples")
                            var v84_faces: PackedVector3Array=v66_part.mesh.get_faces()
                            var v84_exposed: int=0
                            var v84_clear: bool=true
                            for v84_i in range(0,v84_faces.size(),3):
                                var v84_a: Vector3=v84_faces[v84_i]
                                var v84_b: Vector3=v84_faces[v84_i+1]
                                var v84_c: Vector3=v84_faces[v84_i+2]
                                var v84_outer: bool=true
                                for v84_vertex in [v84_a,v84_b,v84_c]:
                                    var v84_yz:=Vector2(v84_vertex.y,v84_vertex.z)
                                    v84_outer=v84_outer and v84_vertex.x-float(v66_cache[v84_yz])>=0.001
                                if not v84_outer:
                                    continue
                                v84_exposed+=1
                                for v84_sample in [(v84_a+v84_b+v84_c)/3.0,(v84_a+v84_b)*0.5,(v84_b+v84_c)*0.5,(v84_c+v84_a)*0.5]:
                                    var v84_surface: float=Specialist.medic_waist_surface_v66(v66_pouch.mesh,v84_sample.y,v84_sample.z)
                                    v84_clear=v84_clear and is_finite(v84_surface) and v84_sample.x-v84_surface>0.001
                            check(v84_exposed==48 and v84_clear,"V84 all exposed relief faces clear the actual pouch at centers and edge midpoints")
                            var v66_mat: StandardMaterial3D=v66_part.material_override as StandardMaterial3D
                            check(v66_mat!=null and v66_mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and v66_part.has_meta(Finish.STAGE_MATS),"V66 opaque material damage stages")
                        var v67_expected: bool=premium and role=="infantry_medic"
                        check(int(model.get_meta(Specialist.MEDIC_HELMET_V67,0))==(2 if v67_expected else 0),"V67 only detailed medic helmet identity")
                        check(int(model.get_meta(Specialist.MEDIC_HELMET_SURFACE_V68,0))==(2 if v67_expected else 0),"V68 only detailed medic curved helmet signs")
                        var v67_shell: MeshInstance3D=model.find_child("V2_CascoEsferoideCerrado",true,false) as MeshInstance3D
                        for v67_side in [-1,1]:
                            var v67_mark: MeshInstance3D=model.find_child("V67_MedicHelmetPlus_%d"%v67_side,true,false) as MeshInstance3D
                            check((v67_mark!=null)==v67_expected,"V67 exact side mark scope")
                            if v67_mark==null or v67_shell==null:
                                continue
                            check(v67_mark.get_parent()==v67_shell and closed_solid(v67_mark.mesh) and v67_mark.mesh.get_faces().size()==1440 and int(v67_mark.get_meta("tarvoka_v68_samples",0))>90,"V68 single subdivided sealed cross follows head shell")
                            var v67_fit: bool=true
                            var v67_inner: bool=false
                            var v67_outer: bool=false
                            var v67_cache: Dictionary={}
                            var v67_bounds: AABB=v67_shell.mesh.get_aabb()
                            for v67_point in v67_mark.mesh.get_faces():
                                var v67_key:=Vector2(v67_point.y,v67_point.z)
                                if not v67_cache.has(v67_key):
                                    v67_cache[v67_key]=Finish.side_surface_v34(v67_shell.mesh,v67_side,v67_key.x,v67_key.y)
                                var v67_delta: float=float(v67_side)*(v67_point.x-float(v67_cache[v67_key]))
                                v67_fit=v67_fit and is_finite(v67_delta) and absf(v67_delta)<=0.0051 and v67_point.y>v67_bounds.position.y+v67_bounds.size.y*0.59
                                v67_inner=v67_inner or v67_delta< -0.002
                                v67_outer=v67_outer or v67_delta>0.004
                            check(v67_fit and v67_inner and v67_outer,"V67 fitted mark above helmet ear and rail")
                            # A vertex-only test missed the V67 visual defect.
                            # Verify centers and edge midpoints of every
                            # outward triangle against the real helmet.
                            var v68_faces: PackedVector3Array=v67_mark.mesh.get_faces()
                            var v68_outer_triangles: int=0
                            var v68_clear: bool=true
                            for v68_i in range(0,v68_faces.size(),3):
                                var v68_a: Vector3=v68_faces[v68_i]
                                var v68_b: Vector3=v68_faces[v68_i+1]
                                var v68_c: Vector3=v68_faces[v68_i+2]
                                var v68_is_outer: bool=true
                                for v68_sample in [v68_a,v68_b,v68_c]:
                                    var v68_key:=Vector2(v68_sample.y,v68_sample.z)
                                    v68_is_outer=v68_is_outer and float(v67_side)*(v68_sample.x-float(v67_cache[v68_key]))>0.004
                                if not v68_is_outer:
                                    continue
                                v68_outer_triangles+=1
                                for v68_sample in [(v68_a+v68_b+v68_c)/3.0,(v68_a+v68_b)*0.5,(v68_b+v68_c)*0.5,(v68_c+v68_a)*0.5]:
                                    var v68_surface: float=Finish.side_surface_v34(v67_shell.mesh,v67_side,v68_sample.y,v68_sample.z)
                                    var v68_clearance: float=float(v67_side)*(v68_sample.x-v68_surface)
                                    v68_clear=v68_clear and is_finite(v68_clearance) and v68_clearance>0.001 and v68_clearance<0.007
                            check(v68_clear and v68_outer_triangles==192,"V68 all outer face interiors clear real curved helmet")
                            var v67_mat: StandardMaterial3D=v67_mark.material_override as StandardMaterial3D
                            check(v67_mat!=null and v67_mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and v67_mark.has_meta(Finish.STAGE_MATS),"V67 opaque helmet identity with damage stages")
                        var v69_expected: bool=premium and role=="infantry_medic"
                        check(int(model.get_meta(Specialist.MEDIC_COMMERCIAL_V69,0))==(2 if v69_expected else 0),"V69 commercial armor only detailed medic")
                        for v69_side in [-1,1]:
                            var v69_plate: MeshInstance3D=model.find_child("V69_ArmorForearm_%d"%v69_side,true,false) as MeshInstance3D
                            check((v69_plate!=null)==v69_expected,"V69 no leakage into other roles or tactical LOD")
                            if v69_plate==null:
                                continue
                            var v69_shell: MeshInstance3D=model.find_child("V2_AntebrazoCerrado_%d"%v69_side,true,false) as MeshInstance3D
                            check(v69_shell!=null and v69_plate.get_parent()==v69_shell and closed_solid(v69_plate.mesh) and v69_plate.has_meta(Finish.STAGE_MATS),"V69 sealed armor anchored to actual moving forearm")
                            if v69_shell==null:
                                continue
                            var v69_cache: Dictionary={}
                            var v69_fit: bool=true
                            var v69_in: bool=false
                            var v69_out: bool=false
                            for v69_point in v69_plate.mesh.get_faces():
                                var v69_key:=Vector2(v69_point.y,v69_point.z)
                                if not v69_cache.has(v69_key):
                                    v69_cache[v69_key]=Finish.side_surface_v34(v69_shell.mesh,v69_side,v69_key.x,v69_key.y)
                                var v69_delta: float=float(v69_side)*(v69_point.x-float(v69_cache[v69_key]))
                                v69_fit=v69_fit and is_finite(v69_delta) and absf(v69_delta)<=0.0121
                                v69_in=v69_in or v69_delta< -0.001
                                v69_out=v69_out or v69_delta>0.001
                            check(v69_fit and v69_in and v69_out,"V69 actual forearm contour seated and raised")
                            check(Models.pose_model(role,model,"work",0.5) and family_grip_contact(model,1) and v54_prop_contact(model,1,true),"V69 does not break medical assistance hand contact")
                            Models.restore_model_pose(role,model)
                        if v69_expected:
                            var v69_lens: MeshInstance3D=model.find_child("V2_VisorOpacoPBR",true,false) as MeshInstance3D
                            var v69_helmet: MeshInstance3D=model.find_child("V2_CascoEsferoideCerrado",true,false) as MeshInstance3D
                            var v69_mask: MeshInstance3D=model.find_child("V2_ProteccionBarbilla",true,false) as MeshInstance3D
                            check(v69_lens!=null and closed_solid(v69_lens.mesh) and v69_lens.mesh.get_aabb().size.x/v69_lens.mesh.get_aabb().size.y>3.5,"V69 panoramic lower-profile opaque lens")
                            check(v69_helmet!=null and v69_helmet.get_meta("tarvoka_v26_base_paint",Color.BLACK).is_equal_approx(Color("#d0dad8")),"V91 light medical ceramic helmet with preserved faction blend")
                            check(v69_mask!=null and v69_mask.mesh.get_aabb().size.x>=0.38 and closed_solid(v69_mask.mesh),"V69 wider sealed protective jaw")
                        var v70_expected: bool=premium and role=="infantry_medic"
                        check(int(model.get_meta(Specialist.MEDIC_CASE_V70,0))==(2 if v70_expected else 0),"V70 case hardware only detailed medic")
                        var v70_collar: MeshInstance3D=model.find_child("CuelloProtegido",true,false) as MeshInstance3D
                        check(v70_collar!=null and bool(v70_collar.get_meta("tarvoka_v70_collar",false))==v70_expected,"V70 collar isolated by role and LOD")
                        check(v70_collar!=null and bool(v70_collar.get_meta("tarvoka_medic_collar_seated_v89",false))==v70_expected,"V89 neck isolation by role and LOD")
                        if v70_expected:
                            var v70_chest: MeshInstance3D=model.find_child("V2_CorazaPectoralHermetica",true,false) as MeshInstance3D
                            check(v70_chest!=null and v70_chest.get_meta("tarvoka_v26_base_paint",Color.BLACK).is_equal_approx(Color("#7d918d")),"V70 actual chest contrast")
                            check(v70_collar!=null and closed_solid(v70_collar.mesh) and v70_collar.mesh.get_aabb().size.x>=0.40 and v70_collar.has_meta(Finish.STAGE_MATS),"V70 solid staged neck protection")
                        for v70_side in [-1,1]:
                            var v70_latch: MeshInstance3D=model.find_child("V70_MedicCaseLatch_%d"%v70_side,true,false) as MeshInstance3D
                            check((v70_latch!=null)==v70_expected,"V70 no case hardware in other roles or tactical LOD")
                            if v70_latch!=null:
                                var v70_bag: MeshInstance3D=model.find_child("V4_KitMedicoVerde",true,false) as MeshInstance3D
                                check(v70_bag!=null and v70_latch.get_parent()==v70_bag.get_parent() and closed_solid(v70_latch.mesh) and v70_latch.has_meta(Finish.STAGE_MATS) and str(v70_latch.get_meta("tarvoka_v42_surface",""))=="V4_KitMedicoVerde" and bool(v70_latch.get_meta("tarvoka_v42_rear",false)),"V70 two physical staged fasteners fitted to medical case")
                        var v71_expected: bool=premium and role=="infantry_medic"
                        var v71_frame: MeshInstance3D=model.find_child("V71_MedicOpticsFrame",true,false) as MeshInstance3D
                        var v71_lens: MeshInstance3D=model.find_child("V2_VisorOpacoPBR",true,false) as MeshInstance3D
                        check((v71_frame!=null)==v71_expected and int(model.get_meta("tarvoka_medic_optics_v71",0))==(2 if v71_expected else 0),"V71 integrated optics restricted to hero medic")
                        check(v71_lens!=null and bool(v71_lens.get_meta("tarvoka_v71_conformal_optics",false))==v71_expected,"V71 actual fitted lens identity")
                        if v71_expected:
                            var v71_shell: MeshInstance3D=model.find_child("V2_CascoEsferoideCerrado",true,false) as MeshInstance3D
                            check(v71_frame!=null and v71_lens!=null and v71_shell!=null,"V71 complete real optical assembly")
                            if v71_frame!=null and v71_lens!=null and v71_shell!=null:
                                check(v71_frame.get_parent()==v71_shell.get_parent() and v71_lens.get_parent()==v71_shell.get_parent(),"V71 assembly follows actual head motion")
                                check(v71_frame.mesh.get_aabb().size.x>v71_lens.mesh.get_aabb().size.x and v71_frame.mesh.get_aabb().size.y>v71_lens.mesh.get_aabb().size.y,"V71 frame surrounds lens")
                                for v71_part in [v71_frame,v71_lens]:
                                    check(closed_solid(v71_part.mesh) and v71_part.has_meta(Finish.STAGE_MATS),"V71 watertight staged optic assembly")
                                    var v71_cache: Dictionary={}
                                    var v71_fit: bool=true
                                    var v71_inner: bool=false
                                    var v71_outer: bool=false
                                    for v71_point in v71_part.mesh.get_faces():
                                        var v71_local: Vector3=v71_shell.transform.affine_inverse()*v71_point
                                        var v71_key:=Vector2(v71_local.x,v71_local.y)
                                        if not v71_cache.has(v71_key):
                                            v71_cache[v71_key]=Finish.boot_front_surface_v32(v71_shell.mesh,v71_key.x,v71_key.y)
                                        var v71_delta: float=float(v71_cache[v71_key])-v71_local.z
                                        v71_fit=v71_fit and is_finite(v71_delta) and absf(v71_delta)<=0.0392
                                        v71_inner=v71_inner or v71_delta< -0.001
                                        v71_outer=v71_outer or v71_delta>0.001
                                    check(v71_fit and v71_inner and v71_outer,"V71 every real optical vertex fitted to shell")
                        var v91_expected: bool=premium and role=="infantry_medic"
                        check(int(model.get_meta(Finish.MEDIC_FACE_V91,0))==(8 if v91_expected else 0),"V91 face restricted to detailed medical model")
                        var v91_triangles: int=0
                        for v91_name in Finish.MEDIC_FACE_PARTS_V91:
                            var v91_part: MeshInstance3D=model.find_child(v91_name,true,false) as MeshInstance3D
                            check((v91_part!=null)==v91_expected,"V91 face isolation "+v91_name)
                            if v91_part==null:
                                continue
                            var v91_support: MeshInstance3D=model.find_child(str(v91_part.get_meta("tarvoka_v91_support","")),true,false) as MeshInstance3D
                            check(v91_part.get_parent().name=="CabezaRig" and closed_solid(v91_part.mesh) and v91_face_contact(v91_part,v91_support),"V91 closed seated facial relief "+v91_name)
                            v91_triangles+=v91_part.mesh.get_faces().size()/3
                            var v91_mat: StandardMaterial3D=v91_part.material_override as StandardMaterial3D
                            var v91_optic: bool=v91_name.begins_with("V91_MedicEye_") or v91_name.begins_with("V91_MedicVent_")
                            check(v91_mat!=null and v91_mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and v91_mat.albedo_color.a==1.0 and v91_part.has_meta(Finish.STAGE_MATS),"V91 opaque staged face "+v91_name)
                            if v91_optic and v91_mat!=null and v91_part.has_meta(Finish.STAGE_MATS):
                                var v91_stages: Array=v91_part.get_meta(Finish.STAGE_MATS)
                                check(v91_mat.emission_enabled and v91_mat.emission_energy_multiplier<=0.5 and not v91_stages[4].emission_enabled,"V91 restrained optical illumination extinguishes at destroyed stage")
                            if v91_name=="V91_MedicEye_1":
                                var v91_pos: Vector3=v91_part.position
                                v91_part.position.z-=0.12
                                check(not v91_face_contact(v91_part,v91_support),"V91 rejects floating optic")
                                v91_part.position=v91_pos
                        check(v91_triangles==(720 if v91_expected else 0),"V91 exact bounded face geometry budget")
                        check(int(model.get_meta(Finish.MEDIC_FACE_V92,0))==(2 if v91_expected else 0),"V92 ear rings isolated to detailed medic")
                        var v92_shell: MeshInstance3D=model.find_child("V2_CascoEsferoideCerrado",true,false) as MeshInstance3D
                        var v92_mask: MeshInstance3D=model.find_child("V2_ProteccionBarbilla",true,false) as MeshInstance3D
                        check(v92_mask!=null and bool(v92_mask.get_meta("tarvoka_medic_jaw_v92",false))==v91_expected,"V92 jaw isolation")
                        if v91_expected:
                            check(v92_shell!=null and v92_shell.mesh.get_faces().size()==1344 and closed_solid(v92_shell.mesh),"V92 32-sector closed medical helmet")
                            check(v92_mask!=null and is_equal_approx(v92_mask.mesh.get_aabb().end.y,0.222) and closed_solid(v92_mask.mesh),"V92 integrated upper jaw remains closed")
                        for v92_side in [-1,1]:
                            var v92_ring: MeshInstance3D=model.find_child("V92_MedicEarRing_%d"%v92_side,true,false) as MeshInstance3D
                            check((v92_ring!=null)==v91_expected,"V92 two real lateral rings")
                            if v92_ring==null:
                                continue
                            var v92_ear: MeshInstance3D=model.find_child("V2_OrejeraMoldeada_%d"%v92_side,true,false) as MeshInstance3D
                            check(v92_ear!=null and v92_ring.get_parent()==v92_ear.get_parent() and closed_solid(v92_ring.mesh) and v92_ring.mesh.get_faces().size()==576,"V92 closed annular shell with fixed 192 triangles")
                            if v92_ear==null:
                                continue
                            var v92_cache: Dictionary={}
                            var v92_fit: bool=true
                            var v92_inner: bool=false
                            var v92_outer: bool=false
                            var v92_relative: Transform3D=v92_ear.transform.affine_inverse()*v92_ring.transform
                            for v92_vertex in v92_ring.mesh.get_faces():
                                var v92_local: Vector3=v92_relative*v92_vertex
                                var v92_key:=Vector2(v92_local.y,v92_local.z)
                                if not v92_cache.has(v92_key):
                                    v92_cache[v92_key]=Finish.side_surface_v34(v92_ear.mesh,v92_side,v92_local.y,v92_local.z)
                                var v92_delta: float=float(v92_side)*(v92_local.x-float(v92_cache[v92_key]))
                                v92_fit=v92_fit and is_finite(v92_delta) and v92_delta>=-0.0033 and v92_delta<=0.0073
                                v92_inner=v92_inner or v92_delta< -0.001
                                v92_outer=v92_outer or v92_delta>0.001
                            check(v92_fit and v92_inner and v92_outer,"V92 entire ear ring fitted to real module")
                            var v92_mat: StandardMaterial3D=v92_ring.material_override as StandardMaterial3D
                            check(v92_mat!=null and v92_mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and v92_mat.emission_enabled and v92_ring.has_meta(Finish.STAGE_MATS),"V92 opaque staged ear ring")
                        check(int(model.get_meta(Finish.MEDIC_LEGACY_CLEARANCE_V93,0))==(3 if v91_expected else 0),"V93 only detailed medic removes redundant legacy head renderers")
                        for v93_label in Finish.MEDIC_LEGACY_HEAD_V93:
                            var v93_legacy: MeshInstance3D=model.find_child(v93_label,true,false) as MeshInstance3D
                            if v91_expected:
                                check(v93_legacy!=null and v93_legacy.mesh!=null and not v93_legacy.visible and bool(v93_legacy.get_meta("tarvoka_medic_legacy_head_hidden_v93",false)),"V93 hides but preserves original "+v93_label)
                            elif v93_legacy!=null:
                                check(not v93_legacy.has_meta("tarvoka_medic_legacy_head_hidden_v93"),"V93 no change to other roles/LOD "+v93_label)
                        if v91_expected and faction==0:
                            for v93_side in [-1,1]:
                                check(v93_ear_exposure(model,v93_side)==48,"V93 all 48 outward ring triangle centroids visible from true side")
                                var v93_old_ear: MeshInstance3D=model.find_child("Orejeras_%d"%v93_side,true,false) as MeshInstance3D
                                if v93_old_ear!=null:
                                    v93_old_ear.show()
                                    check(v93_ear_exposure(model,v93_side)<48,"V93 negative control detects real legacy ear occlusion")
                                    v93_old_ear.hide()
                                    check(v93_ear_exposure(model,v93_side)==48,"V93 clearance recovers after legacy ear hidden")
                            for v93_stage in [3,4,0]:
                                check(Infantry.set_damage(model,v93_stage) and Models.pose_model(role,model,"idle",0.0),"V93 damage preserves head selection")
                                for v93_label in Finish.MEDIC_LEGACY_HEAD_V93:
                                    var v93_old: MeshInstance3D=model.find_child(v93_label,true,false) as MeshInstance3D
                                    check(v93_old!=null and not v93_old.visible,"V93 hidden legacy part does not return during damage")
                            Models.restore_model_pose(role,model)
                        var v72_expected: bool=premium and role=="infantry_medic"
                        check(int(model.get_meta("tarvoka_medic_armor_v72",0))==(3 if v72_expected else 0),"V72 sculpt only detailed medical role")
                        var v72_chest: MeshInstance3D=model.find_child("V2_CorazaPectoralHermetica",true,false) as MeshInstance3D
                        check(v72_chest!=null and v72_chest.has_meta("tarvoka_v72_original_bounds")==v72_expected,"V72 chest exclusive to hero medic")
                        if v72_expected and v72_chest!=null:
                            var v72_before: AABB=v72_chest.get_meta("tarvoka_v72_original_bounds")
                            var v72_after: AABB=v72_chest.mesh.get_aabb()
                            check(v72_before.size.is_equal_approx(v72_after.size) and v72_before.get_center().is_equal_approx(v72_after.get_center()) and closed_solid(v72_chest.mesh) and v72_chest.mesh.get_faces().size()==1080 and v72_chest.has_meta(Finish.STAGE_MATS),"V72 closed contoured chest retains original envelope and stages")
                        for v72_side in [-1,1]:
                            var v72_shoulder: MeshInstance3D=model.find_child("Hombrera_%d"%v72_side,true,false) as MeshInstance3D
                            check(v72_shoulder!=null and bool(v72_shoulder.get_meta("tarvoka_v72_shoulder",false))==v72_expected,"V72 shoulder isolated by role and LOD")
                            if v72_expected and v72_shoulder!=null:
                                var v72_bounds: AABB=v72_shoulder.mesh.get_aabb()
                                check(v72_bounds.size.x>=0.319 and v72_bounds.size.x<=0.322 and v72_bounds.size.z>=0.313 and v72_bounds.size.z<=0.316 and v72_shoulder.mesh.get_faces().size()==1440 and closed_solid(v72_shoulder.mesh) and v72_shoulder.has_meta(Finish.STAGE_MATS),"V72 protective shoulder retains ten-ring budget and wider real silhouette")
                        var v73_expected: bool=premium and role=="infantry_medic"
                        check(int(model.get_meta("tarvoka_medic_legs_v73",0))==(6 if v73_expected else 0),"V73 six revised existing parts only in hero medic")
                        for v73_side in [-1,1]:
                            var v73_suffix: String="_%d"%v73_side
                            for v73_prefix in ["Rodillera","V16_ArmorShin","V2_BotaMoldeada"]:
                                var v73_part: MeshInstance3D=model.find_child(v73_prefix+v73_suffix,true,false) as MeshInstance3D
                                check((v73_part!=null and bool(v73_part.get_meta("tarvoka_v73_leg_finish",false)))==v73_expected,"V73 no lower armor changes in other roles or LOD8")
                                if not v73_expected or v73_part==null:
                                    continue
                                check(closed_solid(v73_part.mesh) and v73_part.has_meta(Finish.STAGE_MATS),"V73 closed staged lower armor")
                                if v73_prefix=="Rodillera":
                                    check(v73_part.mesh.get_aabb().size.x>=0.255 and v73_part.mesh.get_aabb().size.z<0.085 and v73_part.mesh.get_faces().size()==840,"V73 broad low profile knee protection")
                                elif v73_prefix=="V16_ArmorShin":
                                    var v73_calf: MeshInstance3D=model.find_child("V2_PantorrillaTaper"+v73_suffix,true,false) as MeshInstance3D
                                    check(v73_calf!=null and v73_calf.get_parent()==v73_part.get_parent() and v73_part.mesh.get_aabb().size.y>=0.243,"V73 full shin plate follows knee articulation")
                                    if v73_calf!=null:
                                        var v73_cache: Dictionary={}
                                        var v73_fit: bool=true
                                        var v73_inner: bool=false
                                        var v73_outer: bool=false
                                        for v73_point in v73_part.mesh.get_faces():
                                            var v73_local: Vector3=v73_calf.transform.affine_inverse()*v73_point
                                            var v73_key:=Vector2(v73_local.x,v73_local.y)
                                            if not v73_cache.has(v73_key):
                                                v73_cache[v73_key]=Finish.boot_front_surface_v32(v73_calf.mesh,v73_key.x,v73_key.y)
                                            var v73_delta: float=float(v73_cache[v73_key])-v73_local.z
                                            v73_fit=v73_fit and is_finite(v73_delta) and absf(v73_delta)<=0.0322
                                            v73_inner=v73_inner or v73_delta< -0.001
                                            v73_outer=v73_outer or v73_delta>0.001
                                        check(v73_fit and v73_inner and v73_outer,"V73 shin vertices continuously follow actual calf")
                                else:
                                    var v73_palette: Array=v73_part.get_meta(Finish.STAGE_MATS,[])
                                    check(v73_palette.size()==5 and (v73_palette[0] as StandardMaterial3D).albedo_color.is_equal_approx(Color("#344640")),"V73 darker boot finish and five reversible states")
                        var v74_expected: bool=premium and role=="infantry_medic"
                        check(int(model.get_meta("tarvoka_medic_caps_v74",0))==(2 if v74_expected else 0),"V74 two protective caps restricted to medical hero")
                        for v74_side in [-1,1]:
                            var v74_suffix: String="_%d"%v74_side
                            var v74_cap: MeshInstance3D=model.find_child("V74_MedicKneeCap"+v74_suffix,true,false) as MeshInstance3D
                            check((v74_cap!=null)==v74_expected,"V74 no extra knee meshes in other roles or LOD8")
                            if not v74_expected or v74_cap==null:
                                continue
                            var v74_pad: MeshInstance3D=model.find_child("Rodillera"+v74_suffix,true,false) as MeshInstance3D
                            check(v74_pad!=null and v74_cap.get_parent()==v74_pad.get_parent() and v74_cap.mesh is ArrayMesh and closed_solid(v74_cap.mesh) and v74_cap.mesh.get_faces().size()==576 and v74_cap.has_meta(Finish.STAGE_MATS),"V74 closed cap on actual articulated knee with five damage states")
                            if v74_pad==null:
                                continue
                            var v74_palette: Array=v74_cap.get_meta(Finish.STAGE_MATS,[])
                            var v74_backing: Array=v74_pad.get_meta(Finish.STAGE_MATS,[])
                            check(v74_palette.size()==5 and v74_backing.size()==5 and (v74_palette[0] as StandardMaterial3D).albedo_color.is_equal_approx(Color("#a0b1ac")) and (v74_backing[0] as StandardMaterial3D).albedo_color.is_equal_approx(Color("#344640")),"V74 clear ceramic versus flexible backing")
                            var v74_cache: Dictionary={}
                            var v74_fit: bool=true
                            var v74_inner: bool=false
                            var v74_outer: bool=false
                            for v74_point in v74_cap.mesh.get_faces():
                                var v74_local: Vector3=v74_pad.transform.affine_inverse()*v74_point
                                var v74_key:=Vector2(v74_local.x,v74_local.y)
                                if not v74_cache.has(v74_key):
                                    v74_cache[v74_key]=Finish.boot_front_surface_v32(v74_pad.mesh,v74_key.x,v74_key.y)
                                var v74_delta: float=float(v74_cache[v74_key])-v74_local.z
                                v74_fit=v74_fit and is_finite(v74_delta) and absf(v74_delta)<=0.0182
                                v74_inner=v74_inner or v74_delta< -0.001
                                v74_outer=v74_outer or v74_delta>0.001
                            check(v74_fit and v74_inner and v74_outer,"V74 cap embedded and raised on actual pad, no floating armor")
                        var v75_expected: bool=premium and role=="infantry_medic"
                        check(int(model.get_meta(Specialist.MEDIC_HARNESS_V75,0))==(4 if v75_expected else 0),"V75 dual load-bearing harness only detailed medic")
                        var v75_right: MeshInstance3D=model.find_child("V75_MedicHarnessRight",true,false) as MeshInstance3D
                        check((v75_right!=null)==v75_expected,"V75 right strap absent from tactical LOD and other roles")
                        for v75_side in [-1,1]:
                            var v75_buckle: MeshInstance3D=model.find_child("V75_MedicHarnessBuckle_%d"%v75_side,true,false) as MeshInstance3D
                            check((v75_buckle!=null)==v75_expected,"V75 new buckle only medical hero")
                            if not v75_expected:
                                continue
                            var v75_strap: MeshInstance3D=model.find_child("V9_MedicalHarness" if v75_side<0 else "V75_MedicHarnessRight",true,false) as MeshInstance3D
                            var v75_chest: MeshInstance3D=model.find_child("V2_CorazaPectoralHermetica",true,false) as MeshInstance3D
                            check(v75_strap!=null and v75_buckle!=null and v75_chest!=null,"V75 actual harness assembly")
                            if v75_strap==null or v75_buckle==null or v75_chest==null:
                                continue
                            check(v75_strap.get_parent()==v75_chest.get_parent() and v75_buckle.get_parent()==v75_strap.get_parent() and closed_solid(v75_strap.mesh) and closed_solid(v75_buckle.mesh) and v75_strap.mesh.get_faces().size()==360 and v75_buckle.mesh.get_faces().size()==384 and v75_strap.has_meta(Finish.STAGE_MATS) and v75_buckle.has_meta(Finish.STAGE_MATS),"V75 sealed actual torso harness, 120+128 triangles and damage stages")
                            check(str(v75_buckle.get_meta("tarvoka_v42_surface",""))==str(v75_strap.name) and int(v75_strap.get_meta("tarvoka_v75_samples",0))>30,"V75 buckle attached to real fitted strap")
                            for v75_pair in [[v75_strap,v75_chest,0.0192],[v75_buckle,v75_strap,0.0042]]:
                                var v75_piece: MeshInstance3D=v75_pair[0]
                                var v75_shell: MeshInstance3D=v75_pair[1]
                                var v75_cache: Dictionary={}
                                var v75_fit: bool=true
                                var v75_inner: bool=false
                                var v75_outer: bool=false
                                for v75_point in v75_piece.mesh.get_faces():
                                    var v75_local: Vector3=v75_shell.transform.affine_inverse()*v75_point
                                    var v75_key:=Vector2(v75_local.x,v75_local.y)
                                    if not v75_cache.has(v75_key):
                                        v75_cache[v75_key]=Finish.boot_front_surface_v32(v75_shell.mesh,v75_key.x,v75_key.y)
                                    var v75_delta: float=float(v75_cache[v75_key])-v75_local.z
                                    v75_fit=v75_fit and is_finite(v75_delta) and absf(v75_delta)<=float(v75_pair[2])
                                    v75_inner=v75_inner or v75_delta< -0.001
                                    v75_outer=v75_outer or v75_delta>0.001
                                check(v75_fit and v75_inner and v75_outer,"V75 all strap and buckle vertices attached to real shell")
                        var v76_expected: bool=premium and role=="infantry_medic"
                        check(int(model.get_meta(Specialist.MEDIC_CASE_V76,0))==(4 if v76_expected else 0),"V76 case protection only detailed medic")
                        for v76_side in [-1,1]:
                            var v76_rail: MeshInstance3D=model.find_child("V76_MedicCaseRail_%d"%v76_side,true,false) as MeshInstance3D
                            check((v76_rail!=null)==v76_expected,"V76 no new case rails on tactical LOD or other roles")
                            if not v76_expected or v76_rail==null:
                                continue
                            var v76_bag: MeshInstance3D=model.find_child("V4_KitMedicoVerde",true,false) as MeshInstance3D
                            var v76_seam: MeshInstance3D=model.find_child("V64_MedicalCaseSeam_%d"%v76_side,true,false) as MeshInstance3D
                            check(v76_bag!=null and v76_seam!=null and v76_rail.get_parent()==v76_bag and v76_seam.get_parent()==v76_bag and closed_solid(v76_rail.mesh) and v76_rail.mesh.get_faces().size()==384 and v76_rail.has_meta(Finish.STAGE_MATS) and int(v76_rail.get_meta("tarvoka_v76_samples",0))>12,"V76 actual sealed 128-triangle rail on original case pivot")
                            if v76_bag==null or v76_seam==null:
                                continue
                            var v76_palette: Array=v76_rail.get_meta(Finish.STAGE_MATS,[])
                            var v76_seam_palette: Array=v76_seam.get_meta(Finish.STAGE_MATS,[])
                            check(v76_palette.size()==5 and v76_seam_palette.size()==5 and bool(v76_seam.get_meta("tarvoka_v76_contrast_seam",false)) and (v76_palette[0] as StandardMaterial3D).albedo_color.is_equal_approx(Color("#7b8d84")) and (v76_seam_palette[0] as StandardMaterial3D).albedo_color.is_equal_approx(Color("#273d36")),"V76 contrasting opaque protective and textile materials in all damage states")
                            var v76_cache: Dictionary={}
                            var v76_fit: bool=true
                            var v76_inner: bool=false
                            var v76_outer: bool=false
                            for v76_point in v76_rail.mesh.get_faces():
                                var v76_key:=Vector2(v76_point.x,v76_point.y)
                                if not v76_cache.has(v76_key):
                                    v76_cache[v76_key]=Finish.kit_rear_surface(v76_bag.mesh,v76_key.x,v76_key.y)
                                var v76_delta: float=v76_point.z-float(v76_cache[v76_key])
                                v76_fit=v76_fit and is_finite(v76_delta) and absf(v76_delta)<=0.0212 and absf(v76_point.y)>=0.219 and absf(v76_point.x)<=0.136
                                v76_inner=v76_inner or v76_delta< -0.001
                                v76_outer=v76_outer or v76_delta>0.010
                            check(v76_fit and v76_inner and v76_outer,"V76 rail every vertex seated outside medical cross, latch and seam zones")
                        var v82_expected: bool=premium and role=="infantry_medic"
                        var v82_badge: MeshInstance3D=model.find_child("V2_FaccionMochilaDorsal",true,false) as MeshInstance3D
                        check(int(model.get_meta(Specialist.MEDIC_DORSAL_V82,0))==(1 if v82_expected else 0),"V82 dorsal marker exclusive to detailed medic")
                        check((v82_badge!=null and bool(v82_badge.get_meta(Specialist.MEDIC_DORSAL_V82,false)))==v82_expected,"V82 no marker revision on other roles or tactical LOD8")
                        if v82_expected and v82_badge!=null:
                            var v82_pack: MeshInstance3D=model.find_child("V2_MochilaOrganica",true,false) as MeshInstance3D
                            var v82_case: MeshInstance3D=model.find_child("V4_KitMedicoVerde",true,false) as MeshInstance3D
                            var v82_mat: StandardMaterial3D=v82_badge.material_override as StandardMaterial3D
                            check(v82_pack!=null and v82_case!=null and v82_badge.get_parent()==v82_pack.get_parent() and v82_badge.get_parent()==v82_case.get_parent() and closed_solid(v82_badge.mesh) and v82_badge.mesh.get_faces().size()==144 and int(v82_badge.get_meta("tarvoka_v82_dorsal_samples",0))==25,"V82 sealed 48-triangle original dorsal identifier")
                            check(v82_badge.position.is_equal_approx(Vector3(0,0.145,0.509)) and v82_badge.scale.is_equal_approx(Vector3.ONE) and v82_mat!=null and v82_mat.albedo_color.is_equal_approx(Models.faction_paint_color(faction)) and v82_mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"V82 original pivot and exact opaque faction paint")
                            if v82_pack!=null and v82_case!=null and v82_badge.mesh!=null:
                                var v82_into_pack: Transform3D=v82_pack.transform.affine_inverse()*v82_badge.transform
                                var v82_into_case: Transform3D=v82_case.transform.affine_inverse()*v82_badge.transform
                                var v82_faces: PackedVector3Array=v82_badge.mesh.get_faces()
                                var v82_cache: Dictionary={}
                                var v82_front: int=0
                                var v82_back: int=0
                                var v82_fit: bool=true
                                for i82 in range(0,v82_faces.size(),3):
                                    var a82: Vector3=v82_into_pack*v82_faces[i82]
                                    var b82: Vector3=v82_into_pack*v82_faces[i82+1]
                                    var c82: Vector3=v82_into_pack*v82_faces[i82+2]
                                    var v82_above: bool=true
                                    var v82_below: bool=true
                                    for v82_p in [a82,b82,c82]:
                                        var v82_key:=Vector2(v82_p.x,v82_p.y)
                                        if not v82_cache.has(v82_key):
                                            v82_cache[v82_key]=Finish.kit_rear_surface(v82_pack.mesh,v82_key.x,v82_key.y)
                                        var v82_d: float=v82_p.z-float(v82_cache[v82_key])
                                        v82_fit=v82_fit and is_finite(v82_d) and absf(v82_d)<=0.0152
                                        v82_above=v82_above and v82_d>0.014
                                        v82_below=v82_below and v82_d< -0.005
                                    if v82_above:
                                        v82_front+=1
                                    if v82_below:
                                        v82_back+=1
                                    for v82_q in [(a82+b82+c82)/3.0,(a82+b82)*0.5,(b82+c82)*0.5,(c82+a82)*0.5]:
                                        var v82_probe: float=Finish.kit_rear_surface(v82_pack.mesh,v82_q.x,v82_q.y)
                                        var v82_gap: float=v82_q.z-v82_probe
                                        v82_fit=v82_fit and is_finite(v82_gap) and v82_gap>=-0.016 and v82_gap<=0.0152
                                        if v82_above:
                                            v82_fit=v82_fit and v82_gap>0.004
                                        if v82_below:
                                            v82_fit=v82_fit and v82_gap< -0.005
                                    for v82_raw in [v82_faces[i82],v82_faces[i82+1],v82_faces[i82+2]]:
                                        v82_fit=v82_fit and (v82_into_case*v82_raw).x>v82_case.mesh.get_aabb().end.x+0.01
                                check(v82_front==12 and v82_back==12 and v82_fit,"V82 exposed cap clear, buried cap seated, all vertices clear of medical case")
                        var v83_expected: bool=premium and role=="infantry_medic"
                        var v83_closure: MeshInstance3D=model.find_child("V2_CierreMochila",true,false) as MeshInstance3D
                        check(int(model.get_meta(Specialist.MEDIC_PACK_CLOSURE_V83,0))==(1 if v83_expected else 0),"V83 exclusive medical backpack closure")
                        check((v83_closure!=null and bool(v83_closure.get_meta(Specialist.MEDIC_PACK_CLOSURE_V83,false)))==v83_expected,"V83 not leaked to other roles or LOD8")
                        if v83_expected and v83_closure!=null:
                            var v83_pack: MeshInstance3D=model.find_child("V2_MochilaOrganica",true,false) as MeshInstance3D
                            var v83_case: MeshInstance3D=model.find_child("V4_KitMedicoVerde",true,false) as MeshInstance3D
                            check(v83_pack!=null and v83_case!=null and v83_closure.get_parent()==v83_pack.get_parent() and v83_closure.get_parent()==v83_case.get_parent() and closed_solid(v83_closure.mesh) and v83_closure.mesh.get_faces().size()==576 and int(v83_closure.get_meta("tarvoka_v83_closure_samples",0))>=48 and v83_closure.has_meta(Finish.STAGE_MATS) and v83_closure.position.is_equal_approx(Vector3(0,-0.135,0.513)),"V83 sealed original closure and staged PBR on original pivot")
                            if v83_pack!=null and v83_case!=null and v83_closure.mesh!=null:
                                var v83_into_pack: Transform3D=v83_pack.transform.affine_inverse()*v83_closure.transform
                                var v83_into_case: Transform3D=v83_case.transform.affine_inverse()*v83_closure.transform
                                var v83_faces: PackedVector3Array=v83_closure.mesh.get_faces()
                                var v83_cache: Dictionary={}
                                var v83_front: int=0
                                var v83_back: int=0
                                var v83_fit: bool=true
                                for i83 in range(0,v83_faces.size(),3):
                                    var a83: Vector3=v83_into_pack*v83_faces[i83]
                                    var b83: Vector3=v83_into_pack*v83_faces[i83+1]
                                    var c83: Vector3=v83_into_pack*v83_faces[i83+2]
                                    var v83_above: bool=true
                                    var v83_below: bool=true
                                    for v83_p in [a83,b83,c83]:
                                        var v83_key:=Vector2(v83_p.x,v83_p.y)
                                        if not v83_cache.has(v83_key):
                                            v83_cache[v83_key]=Finish.kit_rear_surface(v83_pack.mesh,v83_key.x,v83_key.y)
                                        var v83_delta: float=v83_p.z-float(v83_cache[v83_key])
                                        v83_fit=v83_fit and is_finite(v83_delta) and v83_delta>=-0.0096 and v83_delta<=0.0176
                                        v83_above=v83_above and v83_delta>=0.006
                                        v83_below=v83_below and v83_delta<=0.002
                                    if v83_above:
                                        v83_front+=1
                                    if v83_below:
                                        v83_back+=1
                                    for v83_q in [(a83+b83+c83)/3.0,(a83+b83)*0.5,(b83+c83)*0.5,(c83+a83)*0.5]:
                                        var v83_probe: float=Finish.kit_rear_surface(v83_pack.mesh,v83_q.x,v83_q.y)
                                        var v83_gap: float=v83_q.z-v83_probe
                                        v83_fit=v83_fit and is_finite(v83_gap) and v83_gap>=-0.012 and v83_gap<=0.0176
                                        if v83_above:
                                            v83_fit=v83_fit and v83_gap>0.006
                                        if v83_below:
                                            v83_fit=v83_fit and v83_gap< -0.001
                                    for v83_raw in [v83_faces[i83],v83_faces[i83+1],v83_faces[i83+2]]:
                                        v83_fit=v83_fit and (v83_into_case*v83_raw).x>v83_case.mesh.get_aabb().end.x+0.02
                                check(v83_front==60 and v83_back==60 and v83_fit,"V83 closure actual exposed faces, buried rear and clearance from case")
                        var v85_expected: bool=premium and role=="infantry_medic"
                        check(int(model.get_meta(Specialist.MEDIC_STRAP_IDS_V85,0))==(2 if v85_expected else 0),"V85 fitted strap identifiers only on detailed medic")
                        for v85_side in [-1,1]:
                            var v85_badge: MeshInstance3D=model.find_child("V2_FaccionCincha_%d"%v85_side,true,false) as MeshInstance3D
                            check((v85_badge!=null and bool(v85_badge.get_meta(Specialist.MEDIC_STRAP_IDS_V85,false)))==v85_expected,"V85 no strap marker revision in other roles or LOD8")
                            if not v85_expected or v85_badge==null:
                                continue
                            var v85_strap: MeshInstance3D=model.find_child("V2_CinchaPortaequipo_%d"%v85_side,true,false) as MeshInstance3D
                            var v85_pack: MeshInstance3D=model.find_child("V2_MochilaOrganica",true,false) as MeshInstance3D
                            var v85_case: MeshInstance3D=model.find_child("V4_KitMedicoVerde",true,false) as MeshInstance3D
                            var v85_mat: StandardMaterial3D=v85_badge.material_override as StandardMaterial3D
                            check(v85_strap!=null and v85_pack!=null and v85_case!=null and v85_strap.get_parent()==v85_badge.get_parent() and closed_solid(v85_badge.mesh) and v85_badge.mesh.get_faces().size()==36 and str(v85_badge.get_meta("tarvoka_v85_strap_surface",""))==str(v85_strap.name),"V85 original sealed 12-triangle tag on actual strap")
                            check(v85_badge.position.is_equal_approx(Vector3(float(v85_side)*0.27,0.24,0.321)) and v85_mat!=null and v85_mat.albedo_color.is_equal_approx(Models.faction_paint_color(faction)) and v85_mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"V85 unchanged pivot and exact opaque faction color")
                            if v85_strap==null or v85_pack==null or v85_case==null or v85_badge.mesh==null:
                                continue
                            var v85_to_strap: Transform3D=v85_strap.transform.affine_inverse()*v85_badge.transform
                            var v85_to_pack: Transform3D=v85_pack.transform.affine_inverse()*v85_badge.transform
                            var v85_to_case: Transform3D=v85_case.transform.affine_inverse()*v85_badge.transform
                            var v85_faces: PackedVector3Array=v85_badge.mesh.get_faces()
                            var v85_front: int=0
                            var v85_back: int=0
                            var v85_fit: bool=true
                            for v85_i in range(0,v85_faces.size(),3):
                                var v85_a: Vector3=v85_faces[v85_i]
                                var v85_b: Vector3=v85_faces[v85_i+1]
                                var v85_c: Vector3=v85_faces[v85_i+2]
                                var v85_above: bool=true
                                var v85_below: bool=true
                                for v85_p in [v85_a,v85_b,v85_c]:
                                    var v85_local: Vector3=v85_to_strap*v85_p
                                    var v85_d: float=v85_local.z-Finish.kit_rear_surface(v85_strap.mesh,v85_local.x,v85_local.y)
                                    v85_fit=v85_fit and is_finite(v85_d) and absf(v85_d)<=0.0062
                                    v85_above=v85_above and v85_d>0.0055
                                    v85_below=v85_below and v85_d< -0.0035
                                if v85_above:
                                    v85_front+=1
                                if v85_below:
                                    v85_back+=1
                                for v85_q in [v85_a,v85_b,v85_c,(v85_a+v85_b+v85_c)/3.0,(v85_a+v85_b)*0.5,(v85_b+v85_c)*0.5,(v85_c+v85_a)*0.5]:
                                    var v85_local: Vector3=v85_to_strap*v85_q
                                    var v85_gap: float=v85_local.z-Finish.kit_rear_surface(v85_strap.mesh,v85_local.x,v85_local.y)
                                    var v85_pack_point: Vector3=v85_to_pack*v85_q
                                    v85_fit=v85_fit and is_finite(v85_gap) and v85_gap>=-0.0062 and v85_gap<=0.0062 and not is_finite(Finish.kit_rear_surface(v85_pack.mesh,v85_pack_point.x,v85_pack_point.y)) and (v85_to_case*v85_q).y>v85_case.mesh.get_aabb().end.y+0.008
                                    if v85_above:
                                        v85_fit=v85_fit and v85_gap>0.0035
                                    if v85_below:
                                        v85_fit=v85_fit and v85_gap< -0.0035
                            check(v85_front==2 and v85_back==2 and v85_fit,"V85 two exposed and two buried cap faces, all probes clear of backpack and medical case")
                        var v77_expected: bool=premium and role=="infantry_medic"
                        check(int(model.get_meta(Specialist.MEDIC_SHOULDERS_V77,0))==(4 if v77_expected else 0),"V77 scope only medic LOD13")
                        check(int(model.get_meta(Specialist.MEDIC_SHOULDERS_V78,0))==(4 if v77_expected else 0),"V78 exact LOD13 medic scope")
                        check(int(model.get_meta(Specialist.MEDIC_SHOULDERS_V79,0))==(4 if v77_expected else 0),"V79 exact LOD13 medic scope")
                        check(int(model.get_meta(Finish.MEDIC_SLEEVES_V80,0))==(2 if v77_expected else 0),"V80 exact LOD13 medic sleeve scope")
                        for v77_side in [-1,1]:
                            var v80_sleeve: MeshInstance3D=model.find_child("V2_MangaCerrada_%d"%v77_side,true,false) as MeshInstance3D
                            check((v80_sleeve!=null and bool(v80_sleeve.get_meta("tarvoka_v80_tucked_sleeve",false)))==v77_expected,"V80 no proximal sleeve deformation in other roles or LOD8")
                            if v77_expected and v80_sleeve!=null and v80_sleeve.mesh!=null:
                                var v80_shell: MeshInstance3D=model.find_child("Hombrera_%d"%v77_side,true,false) as MeshInstance3D
                                check(v80_shell!=null and v80_shell.mesh!=null and v80_shell.get_parent()==v80_sleeve.get_parent() and closed_solid(v80_sleeve.mesh) and v80_sleeve.mesh.get_faces().size()==960,"V80 sealed original sleeve topology on original arm rig")
                                if v80_shell!=null and v80_shell.mesh!=null:
                                    var v80_faces: PackedVector3Array=v80_sleeve.mesh.get_faces()
                                    var v80_xf: Transform3D=v80_shell.transform.affine_inverse()*v80_sleeve.transform
                                    for v80_i in range(v80_faces.size()):
                                        v80_faces[v80_i]=v80_xf*v80_faces[v80_i]
                                    var v80_count: int=0
                                    var v80_clear: bool=true
                                    for v80_y in [-0.025,-0.01,0.005,0.025,0.05]:
                                        for v80_x in [-0.105,-0.07,-0.035,0.0,0.035,0.07,0.105]:
                                            var v80_xy:=Vector2(v80_x,v80_y)
                                            var v80_front: float=sleeve_outer_v79(v80_faces,v80_xy,-1)
                                            var v80_back: float=sleeve_outer_v79(v80_faces,v80_xy,1)
                                            if not is_finite(v80_front) or not is_finite(v80_back):
                                                continue
                                            var v80_shell_front: float=Finish.boot_front_surface_v32(v80_shell.mesh,v80_x,v80_y)
                                            var v80_shell_back: float=Finish.kit_rear_surface(v80_shell.mesh,v80_x,v80_y)
                                            v80_count+=1
                                            v80_clear=v80_clear and is_finite(v80_shell_front) and is_finite(v80_shell_back) and v80_front-v80_shell_front>0.003 and v80_shell_back-v80_back>0.003
                                    check(v80_count>=25 and v80_clear,"V80 upper textile physically inside both sides of actual shoulder crown")
                            for v77_face in [-1,1]:
                                var v77_plate: MeshInstance3D=model.find_child("V77_ArmorShoulder_%d_%d"%[v77_side,v77_face],true,false) as MeshInstance3D
                                check((v77_plate!=null)==v77_expected,"V77 no shoulder layers on LOD8 or other roles")
                                if not v77_expected or v77_plate==null:
                                    continue
                                var v77_shell: MeshInstance3D=model.find_child("Hombrera_%d"%v77_side,true,false) as MeshInstance3D
                                check(v77_shell!=null and v77_plate.get_parent()==v77_shell and closed_solid(v77_plate.mesh) and v77_plate.mesh.get_faces().size()==576 and int(v77_plate.get_meta("tarvoka_v77_samples",0))>30,"V77 sealed 192-triangle layer on real moving shoulder shell")
                                if v77_shell==null:
                                    continue
                                var v77_palette: Array=v77_plate.get_meta(Finish.STAGE_MATS,[])
                                check(v77_palette.size()==5,"V77 reversible five-stage armor material")
                                if v77_palette.size()==5:
                                    for v77_mat in v77_palette:
                                        var v77_pbr: StandardMaterial3D=v77_mat as StandardMaterial3D
                                        check(v77_pbr!=null and v77_pbr.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and v77_pbr.albedo_color.a>=0.999,"V77 all damage states opaque")
                                    check((v77_palette[0] as StandardMaterial3D).albedo_color.is_equal_approx(Color("#52666a")),"V77 slate ceramic contrast")
                                var v79_sleeve: MeshInstance3D=model.find_child("V2_MangaCerrada_%d"%v77_side,true,false) as MeshInstance3D
                                check(v79_sleeve!=null and v79_sleeve.mesh is ArrayMesh and v79_sleeve.get_parent()==v77_shell.get_parent(),"V79 true articulated sibling sleeve")
                                if v79_sleeve==null or v79_sleeve.mesh==null:
                                    continue
                                var v79_faces: PackedVector3Array=v79_sleeve.mesh.get_faces()
                                var v79_xf: Transform3D=v77_shell.transform.affine_inverse()*v79_sleeve.transform
                                for v79_i in range(v79_faces.size()):
                                    v79_faces[v79_i]=v79_xf*v79_faces[v79_i]
                                var v79_cache: Dictionary={}
                                var v79_support: Dictionary={}
                                var v77_cache: Dictionary={}
                                var v77_fit: bool=true
                                var v77_inner: bool=false
                                var v77_outer: bool=false
                                for v77_point in v77_plate.mesh.get_faces():
                                    var v77_key:=Vector2(v77_point.x,v77_point.y)
                                    if not v77_cache.has(v77_key):
                                        v77_cache[v77_key]=Finish.boot_front_surface_v32(v77_shell.mesh,v77_key.x,v77_key.y) if v77_face<0 else Finish.kit_rear_surface(v77_shell.mesh,v77_key.x,v77_key.y)
                                    if not v79_cache.has(v77_key):
                                        v79_cache[v77_key]=sleeve_outer_v79(v79_faces,v77_key,v77_face)
                                    var v79_shell_z: float=v77_cache[v77_key]
                                    var v79_sleeve_z: float=v79_cache[v77_key]
                                    if float(v77_face)*(v79_sleeve_z-v79_shell_z)>0.001:
                                        v79_support[v77_key]=true
                                    var v79_outer: float=maxf(v79_shell_z,v79_sleeve_z) if v77_face>0 else minf(v79_shell_z,v79_sleeve_z)
                                    var v77_delta: float=(v77_point.z-v79_outer)*float(v77_face)
                                    v77_fit=v77_fit and is_finite(v77_delta) and absf(v77_delta)<=0.0222 and absf(v77_point.z-v79_shell_z)<=0.050 and absf(v77_point.x)<=0.0912
                                    v77_inner=v77_inner or v77_delta< -0.001
                                    v77_outer=v77_outer or v77_delta>0.010
                                check(v77_fit and v77_inner and v77_outer,"V79 plate seated on combined real arm envelope within 0.05 shoulder offset")
                                check(bool(v77_plate.get_meta("tarvoka_v79_envelope",false)) and (int(v77_plate.get_meta("tarvoka_v79_sleeve_samples",0))>0)==(v77_face>0) and (v79_support.size()>0)==(v77_face>0),"V79 actual rear sleeve supports plate; front remains on ceramic shell")
                                check(bool(v77_plate.get_meta("tarvoka_v78_rim",false)) and int(v77_plate.get_meta("tarvoka_v77_samples",0))==49,"V78 regular three-ring contour with fixed 192-triangle budget")
                                var v78_faces: PackedVector3Array=v77_plate.mesh.get_faces()
                                var v78_external: int=0
                                var v78_clear: bool=true
                                for v78_idx in range(0,v78_faces.size(),3):
                                    var v78_a: Vector3=v78_faces[v78_idx]
                                    var v78_b: Vector3=v78_faces[v78_idx+1]
                                    var v78_c: Vector3=v78_faces[v78_idx+2]
                                    var v78_top: bool=true
                                    for v78_vertex in [v78_a,v78_b,v78_c]:
                                        var v78_key:=Vector2(v78_vertex.x,v78_vertex.y)
                                        var v79_top_surface: float=maxf(float(v77_cache[v78_key]),float(v79_cache[v78_key])) if v77_face>0 else minf(float(v77_cache[v78_key]),float(v79_cache[v78_key]))
                                        v78_top=v78_top and (v78_vertex.z-v79_top_surface)*float(v77_face)>=0.009
                                    if not v78_top:
                                        continue
                                    v78_external+=1
                                    for v78_sample in [(v78_a+v78_b+v78_c)/3.0,(v78_a+v78_b)*0.5,(v78_b+v78_c)*0.5,(v78_c+v78_a)*0.5]:
                                        var v78_xy:=Vector2(v78_sample.x,v78_sample.y)
                                        if not v77_cache.has(v78_xy):
                                            v77_cache[v78_xy]=Finish.boot_front_surface_v32(v77_shell.mesh,v78_xy.x,v78_xy.y) if v77_face<0 else Finish.kit_rear_surface(v77_shell.mesh,v78_xy.x,v78_xy.y)
                                        var v78_clearance: float=(v78_sample.z-float(v77_cache[v78_xy]))*float(v77_face)
                                        if not v79_cache.has(v78_xy):
                                            v79_cache[v78_xy]=sleeve_outer_v79(v79_faces,v78_xy,v77_face)
                                        var v79_sleeve_clearance: float=(v78_sample.z-float(v79_cache[v78_xy]))*float(v77_face)
                                        v78_clear=v78_clear and is_finite(v78_clearance) and v78_clearance>0.001 and v79_sleeve_clearance>0.001
                                check(v78_external==80 and v78_clear,"V79 all 80 exposed faces clear actual shoulder AND sleeve at centers and edge midpoints")
                        var v86_expected: bool=premium and role=="infantry_medic"
                        check(int(model.get_meta(Specialist.MEDIC_FRONT_PLATES_V86,0))==(3 if v86_expected else 0),"V86 exact detailed medical front scope")
                        var v86_specs: Array[Dictionary]=[
                            {"part":"V2_FaccionPechoArticulada","shell":"V2_CorazaPectoralHermetica","triangles":48,"caps":12,"outer":0.012,"inner":0.006},
                            {"part":"V4_InsigniaMedicaFaccion","shell":"V2_FaccionPechoArticulada","triangles":12,"caps":2,"outer":0.016,"inner":0.008}]
                        for v86_spec in v86_specs:
                            var v86_part: MeshInstance3D=model.find_child(str(v86_spec["part"]),true,false) as MeshInstance3D
                            check((v86_part!=null and bool(v86_part.get_meta(Specialist.MEDIC_FRONT_PLATES_V86,false)))==v86_expected,"V86 only detailed medical faction plates")
                            if not v86_expected or v86_part==null:
                                continue
                            var v86_shell: MeshInstance3D=model.find_child(str(v86_spec["shell"]),true,false) as MeshInstance3D
                            var v86_mat: StandardMaterial3D=v86_part.material_override as StandardMaterial3D
                            check(v86_shell!=null and v86_part.get_parent()==v86_shell.get_parent() and closed_solid(v86_part.mesh) and v86_part.mesh.get_faces().size()==int(v86_spec["triangles"])*3 and str(v86_part.get_meta("tarvoka_v86_front_surface",""))==str(v86_shell.name),"V86 closed original faction plate on its actual supporting surface")
                            check(v86_mat!=null and v86_mat.albedo_color.is_equal_approx(Models.faction_paint_color(faction)) and v86_mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"V86 exact opaque faction color preserved")
                            if str(v86_spec["part"])=="V4_InsigniaMedicaFaccion":
                                check(v86_part.position.is_equal_approx(Vector3(0,0.22,-0.389)),"V86 original medical identifier pivot")
                            if v86_shell==null or v86_part.mesh==null:
                                continue
                            var v86_into: Transform3D=v86_shell.transform.affine_inverse()*v86_part.transform
                            var v86_faces: PackedVector3Array=v86_part.mesh.get_faces()
                            var v86_outer: float=float(v86_spec["outer"])
                            var v86_inner: float=float(v86_spec["inner"])
                            var v86_visible_caps: int=0
                            var v86_buried_caps: int=0
                            var v86_fit: bool=true
                            for v86_i in range(0,v86_faces.size(),3):
                                var v86_a: Vector3=v86_into*v86_faces[v86_i]
                                var v86_b: Vector3=v86_into*v86_faces[v86_i+1]
                                var v86_c: Vector3=v86_into*v86_faces[v86_i+2]
                                var v86_front: bool=true
                                var v86_back: bool=true
                                for v86_p in [v86_a,v86_b,v86_c]:
                                    var v86_delta: float=Finish.boot_front_surface_v32(v86_shell.mesh,v86_p.x,v86_p.y)-v86_p.z
                                    v86_fit=v86_fit and is_finite(v86_delta) and v86_delta>=-v86_inner-0.0002 and v86_delta<=v86_outer+0.0002
                                    v86_front=v86_front and v86_delta>v86_outer-0.0002
                                    v86_back=v86_back and v86_delta< -v86_inner+0.0002
                                if v86_front:
                                    v86_visible_caps+=1
                                if v86_back:
                                    v86_buried_caps+=1
                                for v86_q in [(v86_a+v86_b+v86_c)/3.0,(v86_a+v86_b)*0.5,(v86_b+v86_c)*0.5,(v86_c+v86_a)*0.5]:
                                    var v86_gap: float=Finish.boot_front_surface_v32(v86_shell.mesh,v86_q.x,v86_q.y)-v86_q.z
                                    v86_fit=v86_fit and is_finite(v86_gap)
                                    if v86_front:
                                        v86_fit=v86_fit and v86_gap>0.003
                                    if v86_back:
                                        v86_fit=v86_fit and v86_gap< -0.004
                            check(v86_fit and v86_visible_caps==int(v86_spec["caps"]) and v86_buried_caps==int(v86_spec["caps"]),"V86 exposed and embedded caps remain physically seated at face centers and edge midpoints")
                        var v86_backing: MeshInstance3D=model.find_child("V44_MedicalBacking",true,false) as MeshInstance3D
                        check((v86_backing!=null and bool(v86_backing.get_meta(Specialist.MEDIC_FRONT_PLATES_V86,false)))==v86_expected,"V86 exact medical backing scope")
                        if v86_expected and v86_backing!=null:
                            var v86_plate: MeshInstance3D=model.find_child("V4_InsigniaMedicaFaccion",true,false) as MeshInstance3D
                            check(v86_plate!=null and closed_solid(v86_backing.mesh) and v86_backing.mesh.get_faces().size()==384 and str(v86_backing.get_meta("tarvoka_v86_front_surface",""))==str(v86_plate.name),"V86 original sealed backing retained")
                            if v86_plate!=null and v86_backing.mesh!=null:
                                var v86_to_plate: Transform3D=v86_plate.transform.affine_inverse()*v86_backing.transform
                                var v86_backing_fit: bool=true
                                var v86_backing_inside: bool=false
                                var v86_backing_outside: bool=false
                                for v86_raw in v86_backing.mesh.get_faces():
                                    var v86_point: Vector3=v86_to_plate*v86_raw
                                    var v86_relief: float=Finish.boot_front_surface_v32(v86_plate.mesh,v86_point.x,v86_point.y)-v86_point.z
                                    v86_backing_fit=v86_backing_fit and is_finite(v86_relief) and v86_relief>=-0.0062 and v86_relief<=0.0032
                                    v86_backing_inside=v86_backing_inside or v86_relief< -0.001
                                    v86_backing_outside=v86_backing_outside or v86_relief>0.001
                                check(v86_backing_fit and v86_backing_inside and v86_backing_outside,"V86 every original backing vertex is seated on actual fitted medical plate")
                        var v44_expected: bool=premium and role=="infantry_medic"
                        check(bool(model.get_meta(Specialist.MEDICAL_FRONT_V44,false))==v44_expected,
                            "V44 exact medic hero scope")
                        var v44_back: MeshInstance3D=model.find_child("V44_MedicalBacking",true,false) as MeshInstance3D
                        check((v44_back!=null)==v44_expected,"V44 one backing only in detailed medic")
                        if v44_back!=null:
                            var v44_plate: MeshInstance3D=model.find_child("V4_InsigniaMedicaFaccion",true,false) as MeshInstance3D
                            var v44_material: StandardMaterial3D=v44_back.material_override as StandardMaterial3D
                            check(v44_plate!=null and v44_back.get_parent()==v44_plate.get_parent() and
                                closed_solid(v44_back.mesh) and v44_back.mesh.get_faces().size()==384 and
                                v44_material!=null and v44_material.albedo_color.is_equal_approx(Color("#233c34")) and
                                v44_material.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,
                                "V44 closed contrast backing on the real upper faction plate")
                            if v44_plate!=null:
                                var v44_contact: Vector3=v44_back.get_meta("tarvoka_v44_contact",Vector3.INF)
                                var v44_local: Vector3=v44_plate.transform.affine_inverse()*v44_back.position
                                check(is_equal_approx(v44_contact.z,Finish.boot_front_surface_v32(v44_plate.mesh,0.0,0.0)) and
                                    v44_local.is_equal_approx(v44_contact+Vector3(0,0,0.0015)) and
                                    v44_back.mesh.get_aabb().size.x<v44_plate.mesh.get_aabb().size.x and
                                    v44_back.mesh.get_aabb().size.y<v44_plate.mesh.get_aabb().size.y,
                                    "V44 seated backing leaves faction surround")
                                var v44_paint: StandardMaterial3D=v44_plate.material_override as StandardMaterial3D
                                check(v44_paint!=null and v44_paint.albedo_color.is_equal_approx(Models.faction_paint_color(faction)),
                                    "V44 original exact faction plate retained")
                            for v44_label in ["V9_MedicalFrontVertical","V9_MedicalFrontHorizontal"]:
                                var v44_mark: MeshInstance3D=model.find_child(v44_label,true,false) as MeshInstance3D
                                check(v44_mark!=null and str(v44_mark.get_meta("tarvoka_v42_surface",""))=="V44_MedicalBacking",
                                    "V44 actual white front relief on new backing")
                        var v42_expected: bool=premium and role=="infantry_medic"
                        check(int(model.get_meta(Specialist.MEDICAL_MARKS_V42,0))==(4 if v42_expected else 0),
                            "V42 medical relief exact scope")
                        if v42_expected:
                            for v42_label in ["V4_MarcaMedicaVertical","V4_MarcaMedicaHorizontal","V9_MedicalFrontVertical","V9_MedicalFrontHorizontal"]:
                                var v42_mark: MeshInstance3D=model.find_child(v42_label,true,false) as MeshInstance3D
                                check(v42_mark!=null and v42_mark.has_meta("tarvoka_v42_surface") and
                                    closed_solid(v42_mark.mesh),"V42 closed actual medical mark")
                                if v42_mark==null or not v42_mark.has_meta("tarvoka_v42_surface"):
                                    continue
                                var v42_shell: MeshInstance3D=model.find_child(str(v42_mark.get_meta("tarvoka_v42_surface")),true,false) as MeshInstance3D
                                var v42_rear: bool=bool(v42_mark.get_meta("tarvoka_v42_rear",false))
                                var v42_mat: StandardMaterial3D=v42_mark.material_override as StandardMaterial3D
                                check(v42_shell!=null and v42_shell.get_parent()==v42_mark.get_parent() and
                                    v42_mat!=null and v42_mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,
                                    "V42 original rig and opaque medical mark")
                                if v42_shell==null:
                                    continue
                                var v42_fit: bool=true
                                var v42_inner: bool=false
                                var v42_outer: bool=false
                                var v42_cache: Dictionary={}
                                var v42_points: PackedVector3Array=v42_mark.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
                                for v42_point in v42_points:
                                    var v42_local: Vector3=v42_shell.transform.affine_inverse()*v42_point
                                    var v42_key:=Vector2(v42_local.x,v42_local.y)
                                    if not v42_cache.has(v42_key):
                                        v42_cache[v42_key]=Finish.kit_rear_surface(v42_shell.mesh,v42_key.x,v42_key.y) if v42_rear else Finish.boot_front_surface_v32(v42_shell.mesh,v42_key.x,v42_key.y)
                                    var v42_delta: float=(v42_local.z-float(v42_cache[v42_key]))*(1.0 if v42_rear else -1.0)
                                    v42_fit=v42_fit and is_finite(v42_delta) and absf(v42_delta)<=0.0042
                                    v42_inner=v42_inner or v42_delta< -0.001
                                    v42_outer=v42_outer or v42_delta>0.001
                                check(v42_fit and v42_inner and v42_outer and v42_points.size()==384,
                                    "V42 every vertex follows surface, embedded and raised")
                        var v40_expected: bool=premium and role in Specialist.SIGNATURE_ROLES_V40
                        check(model.has_meta(Specialist.SIGNATURE_V40)==v40_expected,
                            "V40 exact specialist and LOD scope")
                        if v40_expected:
                            var v40_kit: MeshInstance3D=model.find_child(str(Specialist.KIT_V9_MAIN[role]),true,false) as MeshInstance3D
                            check(v40_kit!=null and v40_kit.has_meta("tarvoka_v40_original_bounds") and
                                closed_solid(v40_kit.mesh) and v40_kit.has_meta(Finish.STAGE_MATS),
                                "V40 closed staged primary signature kit")
                            if v40_kit!=null and v40_kit.has_meta("tarvoka_v40_original_bounds"):
                                var v40_before: AABB=v40_kit.get_meta("tarvoka_v40_original_bounds")
                                var v40_after: AABB=v40_kit.mesh.get_aabb()
                                check(v40_kit.mesh.get_faces().size()==1296 and
                                    is_equal_approx(v40_after.size.z,v40_before.size.z) and
                                    v40_after.size.y>v40_before.size.y and
                                    v40_after.size.y<v40_before.size.y+0.05,
                                    "V40 432 triangles, same depth and modest height refinement")
                                var v40_width: float=0.70 if role=="infantry_sniper" else 0.48
                                check(is_equal_approx(v40_after.size.x,v40_width) and
                                    v40_kit.get_parent().name=="TorsoRig",
                                    "V40 intended silhouette width and original torso pivot")
                                check(is_equal_approx(Finish.kit_rear_surface(v40_kit.mesh,0.0,0.0),
                                    v40_before.end.z),
                                    "V40 retains rear center plane for medical mark and seams")
                        var accessory_names: Array=Specialist.KIT_PARTS_V20[role]
                        check(int(model.get_meta(Specialist.KIT_COUNT_V20,-1))==(accessory_names.size() if premium else 0),
                            "V20 same accessory nodes, tactical untouched")
                        for label in accessory_names:
                            var sculpted_accessory: MeshInstance3D=model.find_child(str(label),true,false) as MeshInstance3D
                            if not premium:
                                check(sculpted_accessory==null or not sculpted_accessory.has_meta(Specialist.KIT_V20),
                                    "V20 tactical mesh unchanged")
                            else:
                                check(sculpted_accessory!=null and sculpted_accessory.has_meta(Specialist.KIT_V20) and
                                    closed_solid(sculpted_accessory.mesh) and sculpted_accessory.has_meta(Finish.STAGE_MATS),
                                    "V20 closed staged specialist accessory "+str(label))
                                if sculpted_accessory!=null and sculpted_accessory.has_meta("tarvoka_v20_original_bounds"):
                                    var original_bounds: AABB=sculpted_accessory.get_meta("tarvoka_v20_original_bounds")
                                    var actual_bounds: AABB=sculpted_accessory.mesh.get_aabb()
                                    check(actual_bounds.size.is_equal_approx(original_bounds.size) and
                                        actual_bounds.get_center().is_equal_approx(original_bounds.get_center()),
                                        "V20 exact accessory envelope")
                        var surface_name: String=str(Specialist.KIT_V9_MAIN[role]) if role!="infantry_commando" else "V9_FS24_Radio"
                        var accessory: MeshInstance3D=model.find_child(surface_name,true,false) as MeshInstance3D
                        check(accessory!=null and accessory.has_meta(Finish.STAGE_MATS) and
                            closed_solid(accessory.mesh),"specialist kit participates in opaque material damage")
                        if accessory!=null and accessory.has_meta(Finish.STAGE_MATS):
                            var original: Material=accessory.material_override
                            check(Infantry.set_damage(model,3) and Models.pose_model(role,model,"idle",0.0) and
                                accessory.material_override!=original,"specialist kit weathers at D3")
                            Models.restore_model_pose(role,model)
                            check(accessory.material_override==original,"specialist restores exact material")
                        var signature: MeshInstance3D=model.find_child(str(Specialist.KIT_V9_MAIN[role]),true,false) as MeshInstance3D
                        check(signature!=null and signature.visible and signature.mesh is ArrayMesh and closed_solid(signature.mesh),
                            "V9 true closed primary kit geometry")
                        var legacy: Dictionary={"infantry_sniper":["MiraPrecisionBase","CanonPrecisionBase"],
                            "infantry_commando":["AntenaComandoBase"],"infantry_logistic":["CargaLogisticaBase"],
                            "infantry_medic":["BotiquinMedicoBase","IdentificadorMedicoBase"]}
                        for old_name in legacy[role]:
                            var old_kit: Node3D=model.find_child(old_name,true,false) as Node3D
                            check(old_kit!=null and not old_kit.visible,"no overlapping legacy accessory "+str(old_name))
                        if role=="infantry_commando" and bool(model.get_meta("tarvoka_infantry_v2_hero",false)):
                            for side in [-1,1]:
                                var shoulder: Node3D=model.find_child("V4_HombreraEspecial_%d"%side,true,false) as Node3D
                                check(shoulder!=null and str(shoulder.get_parent().name)=="BrazoRig_%d"%side,
                                    "FS24 extra protection follows articulated arm")
                        for part in model.find_children("V4_*","MeshInstance3D",true,false):
                            if part.has_meta(Specialist.KIT_V5):
                                var gear_mesh: MeshInstance3D=part as MeshInstance3D
                                check(gear_mesh.mesh is ArrayMesh and closed_solid(gear_mesh.mesh),
                                    "rounded specialist cargo is a closed physical volume")
                # Real LOD8 tactical paint must be MUCH broader than tiny
                # hero emblems, and must match one of the eight official
                # palettes exactly (not a guessed or invented highlight).
                var tactical: bool=not bool(model.get_meta(
                    "tarvoka_infantry_v2_hero",false))
                check(bool(model.get_meta(
                    "tarvoka_infantry_v3_tactical_identity",false))==tactical,
                    "tactical color passes exist ONLY on the Android LOD8")
                var identifiers: Array[String]=[
                    "V3_IdentidadPechoMapa","V3_IdentidadMochilaMapa",
                    "V3_IdentidadFrenteCascoMapa",
                    "V3_IdentidadMangaMapa_-1","V3_IdentidadMangaMapa_1",
                    "V3_IdentidadRodillaMapa_-1","V3_IdentidadRodillaMapa_1"]
                for marker_name in identifiers:
                    var badge: MeshInstance3D=model.find_child(
                        marker_name,true,false) as MeshInstance3D
                    check((badge!=null)==tactical,
                        "no missing tactical badge or needless hero draw "+marker_name)
                    if badge!=null:
                        var badge_mat: StandardMaterial3D=(
                            badge.material_override as StandardMaterial3D)
                        check(badge_mat!=null and
                            badge_mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and
                            badge_mat.albedo_color.is_equal_approx(
                                Models.faction_paint_color(faction)),
                            "exact opaque faction identity on "+marker_name)
                for side in [-1,1]:
                    for name in ["V2_MusloTaper_%d","V2_PantorrillaTaper_%d",
                            "V2_MangaCerrada_%d","V2_AntebrazoCerrado_%d",
                            "V2_BotaMoldeada_%d","V2_PalmaGuante_%d"]:
                        check(model.find_child(name%side,true,false)!=null,
                            "no anatomical seam gaps on "+(name%side))
                var visor: MeshInstance3D=model.find_child(
                    "V2_VisorOpacoPBR",true,false) as MeshInstance3D
                var mat: StandardMaterial3D=visor.material_override as StandardMaterial3D if visor!=null else null
                check(mat!=null and mat.roughness<0.15 and
                    mat.clearcoat_enabled and
                    mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,
                    "opaque highly reflective PBR visor, not transparent black")
                var chest: MeshInstance3D=model.find_child(
                    "V2_FaccionPechoArticulada",true,false) as MeshInstance3D
                var paint: StandardMaterial3D=chest.material_override as StandardMaterial3D if chest!=null else null
                check(paint!=null and paint.albedo_color.is_equal_approx(
                    Models.faction_paint_color(faction)),
                    "visible high contrast faction chest paint on both LODs")
                var old_pack: Node3D=model.find_child("MochilaRigida",true,false) as Node3D
                check(old_pack!=null and not old_pack.visible,
                    "giant old V1 box backpack is hidden")
                var old_chest: Node3D=model.find_child("CorazaFrontal",true,false) as Node3D
                check(old_chest!=null and not old_chest.visible,
                    "flat square chest plate replaced instead of overlaid")
                var receipt_pose_started: int=Time.get_ticks_usec()
                var receipt_pose_ok: bool=Models.pose_model(role,model,"move",0.27)
                var receipt_pose_us: int=Time.get_ticks_usec()-receipt_pose_started
                var receipt_id: String=receipt_key(role,faction,13 if model==hero else 8)
                family_receipts[receipt_id]["move_pose_us"]=receipt_pose_us
                check(receipt_pose_ok,"V2 physical walking pose runs")
                var arm: Node3D=model.find_child("BrazoRig_1",true,false) as Node3D
                if model.has_meta(Finish.FIT_V15):
                    check(arm!=null and family_grip_contact(model,1),"V15 real solved right grip")
                elif role=="infantry_engineer" and model.has_meta(EngineerHands.COMPACT_ARMS):
                    check(engineer_grip_contact(model,1),"G05 compact right arm reaches its actual grip")
                else:
                    check(arm!=null and arm.rotation_degrees.x>35,
                        "hands held up near weapon, no hanging floating-arm bug")
                var weapon: Node3D=model.find_child("ArmamentoRig",true,false) as Node3D
                check(weapon!=null and weapon.rotation_degrees.y>55,
                    "weapon no longer points horizontally to the side")
                check(Models.pose_model(role,model,"attack",0.5),
                    "V2 weapon recoil integrated")
                var flash: MeshInstance3D=model.find_child(
                    "V2_DestelloDisparo3D",true,false) as MeshInstance3D
                check(flash!=null and flash.visible,
                    "real moving muzzle flash mounted at weapon muzzle")
                if flash!=null and role=="infantry_sniper":
                    check(is_equal_approx(flash.position.x,1.355),"sniper visual flash follows specialist mesh")
                if flash!=null and role=="infantry_commando":
                    check(is_equal_approx(flash.position.x,1.21),"FS24 visual flash follows specialist mesh")
                var brass: MeshInstance3D=model.find_child(
                    "V2_CasquilloFisico",true,false) as MeshInstance3D
                if bool(model.get_meta("tarvoka_infantry_v2_hero",false)) and role!="infantry_antitank":
                    check(brass!=null and brass.visible,
                        "native shell ejection follows shot in detailed LOD")
                else:
                    check(brass==null,
                        "mobile LOD and rocket launcher avoid extra casings")
                var left: Node3D=model.find_child("BrazoRig_-1",true,false) as Node3D
                if model.has_meta(Finish.FIT_V15):
                    check(left!=null and family_grip_contact(model,-1) and family_grip_contact(model,1),
                        "both V15 solved shoulders maintain actual grips during recoil")
                elif role=="infantry_engineer" and model.has_meta(EngineerHands.COMPACT_ARMS):
                    check(engineer_grip_contact(model,-1) and engineer_grip_contact(model,1),
                        "G05 both compact arms maintain their actual recoil grips")
                else:
                    check(left!=null and left.rotation_degrees.z>30 and
                        arm.rotation_degrees.z< -20,
                        "both shoulders converge hands on actual rifle grips")
                check(Models.pose_model(role,model,"idle",0.0) and
                    flash!=null and not flash.visible,
                    "shot flash ends cleanly after attack, never stuck on")

                check(Models.pose_model(role,model,"capture",0.5),
                    "V2 capture posture integrated")
                check(Infantry.set_damage(model,4) and
                    Models.pose_model(role,model,"idle",0.1),
                    "damage and V2 pose integrate")
                var mark: Node3D=model.find_child("V2_CicatrizCasco",true,false) as Node3D
                check(mark!=null and mark.visible,"high damage reveals 3D helmet scar")
                Models.restore_model_pose(role,model)
                check(Infantry.damage_stage(model)==0 and
                    mark!=null and not mark.visible,
                    "restoring model clears physical damage")
            # Genuine Godot images for the same camera/scene: 6 variants front
            # and rear, plus 7 extra faction profiles of G01.
            if faction==0 or (role=="line" and faction>0):
                view.add_child(hero)
                if role=="infantry_logistic" and faction==0:
                    check_logistic_canteen_motion_v95(hero)
                hero.rotation_degrees.y=180
                await save_frame(view,"v2_%s_f%d_front"%[role,faction])
                if faction==0:
                    hero.rotation_degrees.y=0
                    await save_frame(view,"v2_%s_f%d_back"%[role,faction])
                    if role in Finish.FAMILY_ANATOMY_ROLES or role=="infantry_engineer":
                        # V41: six additional views per official model.
                        # Isolated viewport, unchanged model, identical scale.
                        var v41_camera: Transform3D=camera.transform
                        var v41_size: float=camera.size
                        var v41_rotation: Vector3=hero.rotation_degrees
                        camera.size=3.6
                        for v41_angle in [45,135,225,315]:
                            hero.rotation_degrees.y=v41_angle
                            await save_frame(view,"v41_%s_diagonal_%d"%[role,v41_angle])
                        hero.rotation_degrees.y=0
                        camera.position=Vector3(0,5.0,0)
                        camera.look_at(Vector3(0,1.0,0),Vector3.FORWARD)
                        camera.size=2.4
                        await save_frame(view,"v41_%s_top"%role)
                        # Explicit underside fill is enabled only for this
                        # inspection, never in existing comparison images.
                        var v41_fill:=DirectionalLight3D.new()
                        v41_fill.rotation_degrees=Vector3(90,0,0)
                        v41_fill.light_energy=1.15
                        view.add_child(v41_fill)
                        camera.position=Vector3(0,-4.0,0)
                        camera.look_at(Vector3(0,1.0,0),Vector3.FORWARD)
                        await save_frame(view,"v41_%s_bottom"%role)
                        v41_fill.free()
                        camera.transform=v41_camera
                        camera.size=v41_size
                        hero.rotation_degrees=v41_rotation
                    if role in Finish.FAMILY_ANATOMY_ROLES:
                        camera.size=2.75
                        for angle in [90,180,270]:
                            hero.rotation_degrees.y=angle
                            await save_frame(view,"v5_%s_detail_%d"%[role,angle])
                        if Specialist.supports(role):
                            camera.size=1.65
                            camera.position=Vector3(2.2,2.1,3.4)
                            camera.look_at(Vector3(0,1.25,0),Vector3.UP)
                            hero.rotation_degrees.y=0
                            await save_frame(view,"v9_%s_kit_rear"%role)
                            hero.rotation_degrees.y=180
                            await save_frame(view,"v9_%s_kit_front"%role)
                            camera.size=1.65
                            hero.rotation_degrees.y=45
                            await save_frame(view,"v20_%s_accessory_rear_angle"%role)
                            hero.rotation_degrees.y=135
                            if role in ["infantry_logistic","infantry_medic"]:
                                check(Models.pose_model(role,hero,"work",0.5),"V20 service prop capture")
                            await save_frame(view,"v20_%s_accessory_front_angle"%role)
                            Models.restore_model_pose(role,hero)
                        camera.size=1.25
                        camera.position=Vector3(1.35,2.6,2.1)
                        camera.look_at(Vector3(0,1.95,0),Vector3.UP)
                        hero.rotation_degrees.y=180
                        await save_frame(view,"v6_%s_helmet"%role)
                        camera.size=3.6
                        camera.position=Vector3(2.5,2.35,4.2)
                        camera.look_at(Vector3(0,1.0,0),Vector3.UP)
                        if role in ["infantry_logistic","infantry_medic"]:
                            check(Models.pose_model(role,hero,"work",0.5),"specialist service animation")
                            await save_frame(view,"v6_%s_service"%role)
                            Models.restore_model_pose(role,hero)
                        for phase in [0.25,0.5]:
                            check(Models.pose_model(role,hero,"move",phase),"V11 actual gait capture")
                            hero.rotation_degrees.y=90
                            await save_frame(view,"v11_%s_gait_%d"%[role,roundi(phase*100)])
                            Models.restore_model_pose(role,hero)
                        for action in ["run","aim"]:
                            check(Models.pose_model(role,hero,action,0.5),"V12 action capture")
                            hero.rotation_degrees.y=120
                            await save_frame(view,"v12_%s_%s"%[role,action])
                            Models.restore_model_pose(role,hero)
                        camera.size=1.45
                        camera.position=Vector3(2.2,2.0,3.4)
                        camera.look_at(Vector3(0,1.35,0),Vector3.UP)
                        hero.rotation_degrees.y=0
                        await save_frame(view,"v14_%s_material_rear"%role)
                        hero.rotation_degrees.y=180
                        await save_frame(view,"v14_%s_material_front"%role)
                        if role=="infantry_logistic":
                            var v94_camera: Transform3D=camera.transform
                            var v94_size: float=camera.size
                            var v94_rotation: Vector3=hero.rotation_degrees
                            var v94_pack: Node3D=hero.find_child("V4_BolsaSuministros",true,false) as Node3D
                            check(v94_pack!=null,"V94 rear pack macro target")
                            if v94_pack!=null:
                                hero.rotation_degrees.y=0
                                var v94_center: Vector3=v94_pack.global_position
                                camera.size=0.92
                                for v94_side in [-1,0,1]:
                                    camera.position=v94_center+hero.global_transform.basis*Vector3(float(v94_side)*1.35,0.10,2.6)
                                    camera.look_at(v94_center,Vector3.UP)
                                    await save_frame(view,"v94_logistic_pack_%d"%v94_side)
                                var v95_left: Node3D=hero.find_child("V4_CantimploraSuministro_-1",true,false) as Node3D
                                var v95_right: Node3D=hero.find_child("V4_CantimploraSuministro_1",true,false) as Node3D
                                check(v95_left!=null and v95_right!=null,"V95 real canteen macro targets")
                                if v95_left!=null and v95_right!=null:
                                    var v95_center: Vector3=(v95_left.global_position+v95_right.global_position)*0.5
                                    camera.size=0.76
                                    for v95_side in [-1,0,1]:
                                        camera.position=v95_center+hero.global_transform.basis*Vector3(float(v95_side)*1.2,-0.05,2.4)
                                        camera.look_at(v95_center,Vector3.UP)
                                        await save_frame(view,"v95_logistic_canteens_%d"%v95_side)
                            camera.transform=v94_camera
                            camera.size=v94_size
                            hero.rotation_degrees=v94_rotation
                        if role=="infantry_medic":
                            # V44: real close inspection from the front at rest
                            # and during normal aim/service poses, not proxies.
                            var v44_camera: Transform3D=camera.transform
                            var v44_size: float=camera.size
                            var v44_rotation: Vector3=hero.rotation_degrees
                            camera.size=1.40
                            camera.position=Vector3(0,1.92,4.2)
                            camera.look_at(Vector3(0,1.48,0),Vector3.UP)
                            for v44_angle in [150,180,210]:
                                hero.rotation_degrees.y=v44_angle
                                await save_frame(view,"v44_medic_front_%d"%v44_angle)
                            hero.rotation_degrees.y=180
                            for v44_action in ["aim","work"]:
                                check(Models.pose_model(role,hero,v44_action,0.5),"V44 actual medical pose")
                                await save_frame(view,"v44_medic_front_%s"%v44_action)
                                Models.restore_model_pose(role,hero)
                            camera.transform=v44_camera
                            camera.size=v44_size
                            hero.rotation_degrees=v44_rotation
                        camera.size=2.0
                        camera.position=Vector3(3.4,1.65,0)
                        camera.look_at(Vector3(0,1.15,0),Vector3.UP)
                        hero.rotation_degrees.y=0
                        await save_frame(view,"v15_%s_arm_rest"%role)
                        check(Models.pose_model(role,hero,"aim",0.5),"V15 aim side capture")
                        await save_frame(view,"v15_%s_arm_aim"%role)
                        Models.restore_model_pose(role,hero)
                        # Same real camera and lighting for rear shell and leg finish.
                        camera.size=1.25
                        camera.position=Vector3(1.4,2.7,3.0)
                        camera.look_at(Vector3(0,1.92,0),Vector3.UP)
                        hero.rotation_degrees.y=0
                        await save_frame(view,"v16_%s_rear_helmet"%role)
                        camera.size=1.50
                        camera.position=Vector3(2.1,1.35,3.2)
                        camera.look_at(Vector3(0,0.62,0),Vector3.UP)
                        hero.rotation_degrees.y=180
                        await save_frame(view,"v16_%s_shin_waist"%role)
                        camera.size=1.45
                        camera.position=Vector3(2.2,2.0,3.4)
                        camera.look_at(Vector3(0,1.22,0.24),Vector3.UP)
                        hero.rotation_degrees.y=0
                        await save_frame(view,"v17_%s_kit_rear"%role)
                        hero.rotation_degrees.y=25
                        await save_frame(view,"v17_%s_kit_angle"%role)
                        # Same camera, same lighting, pristine and worn optics.
                        camera.size=1.10
                        camera.position=Vector3(1.4,2.45,3.2)
                        camera.look_at(Vector3(0,1.92,0),Vector3.UP)
                        hero.rotation_degrees.y=180
                        Models.restore_model_pose(role,hero)
                        await save_frame(view,"v18_%s_optic_d0"%role)
                        check(Infantry.set_damage(hero,3) and Models.pose_model(role,hero,"idle",0.0),
                            "V18 worn lens capture")
                        await save_frame(view,"v18_%s_optic_d3"%role)
                        Models.restore_model_pose(role,hero)
                        # Close views of actual extremities rather than
                        # another wide full-body screenshot.
                        hero.rotation_degrees.y=140
                        camera.size=1.25
                        camera.position=Vector3(2.2,1.75,3.4)
                        camera.look_at(Vector3(0,1.15,0),Vector3.UP)
                        await save_frame(view,"v13_%s_gloves"%role)
                        # V48 macro centered on actual animated palm.
                        var v48_camera: Transform3D=camera.transform
                        var v48_size: float=camera.size
                        var v48_rotation: Vector3=hero.rotation_degrees
                        hero.rotation_degrees.y=180
                        camera.size=0.66
                        for v48_action in ["idle","aim"]:
                            check(Models.pose_model(role,hero,v48_action,0.5),"V48 real hand pose")
                            for v48_side in [-1,1]:
                                var v48_palm: Node3D=hero.find_child("V2_PalmaGuante_%d"%v48_side,true,false) as Node3D
                                check(v48_palm!=null,"V48 actual animated palm")
                                if v48_palm==null:
                                    continue
                                var v48_center: Vector3=v48_palm.global_position
                                camera.position=v48_center+hero.global_transform.basis*Vector3(float(v48_side)*1.2,0.22,-0.85)
                                camera.look_at(v48_center,Vector3.UP)
                                await save_frame(view,"v48_%s_%s_hand_%d"%[role,v48_action,v48_side])
                            Models.restore_model_pose(role,hero)
                        if role in ["infantry_medic","infantry_logistic"]:
                            check(Models.pose_model(role,hero,"work",0.5),"V48 real service grip")
                            var v48_service_palm: Node3D=hero.find_child("V2_PalmaGuante_1",true,false) as Node3D
                            check(v48_service_palm!=null,"V48 actual service palm")
                            if v48_service_palm!=null:
                                var v48_service_center: Vector3=v48_service_palm.global_position
                                camera.position=v48_service_center+hero.global_transform.basis*Vector3(1.1,0.30,-0.90)
                                camera.look_at(v48_service_center,Vector3.UP)
                                await save_frame(view,"v48_%s_service_hand"%role)
                            Models.restore_model_pose(role,hero)
                        # V57 actual moving wrist macro captures.
                        camera.size=1.05
                        for v57_action in ["run","attack"]:
                            check(Models.pose_model(role,hero,v57_action,0.34),"V57 moving wrist pose")
                            for v57_side in [-1,1]:
                                var v57_palm: Node3D=hero.find_child("V2_PalmaGuante_%d"%v57_side,true,false) as Node3D
                                var v57_link: Node3D=hero.find_child("V2_AntebrazoCerrado_%d"%v57_side,true,false) as Node3D
                                check(v57_palm!=null and v57_link!=null,"V57 animated extremity nodes")
                                if v57_palm==null or v57_link==null:
                                    continue
                                var v57_center: Vector3=(v57_palm.global_position+v57_link.global_position)*0.5
                                camera.position=v57_center+hero.global_transform.basis*Vector3(float(v57_side)*1.2,0.5,-0.8)
                                camera.look_at(v57_center,Vector3.UP)
                                await save_frame(view,"v57_%s_%s_wrist_%d"%[role,v57_action,v57_side])
                            Models.restore_model_pose(role,hero)
                        # V61 dedicated oblique waist inspection.
                        var v61_belt_node: Node3D=hero.find_child("FaccionCinturon",true,false) as Node3D
                        check(v61_belt_node!=null,"V61 actual waist plate capture")
                        if v61_belt_node!=null:
                            var v61_center: Vector3=v61_belt_node.global_position
                            camera.size=0.68
                            camera.position=v61_center+hero.global_transform.basis*Vector3(0.95,0.1,-1.4)
                            camera.look_at(v61_center,Vector3.UP)
                            await save_frame(view,"v61_%s_belt"%role)
                        if role=="infantry_medic":
                            hero.rotation_degrees.y=0.0
                            camera.size=0.90
                            for v64_label in ["V4_KitMedicoVerde","V4_VendaEsteril"]:
                                var v64_focus: Node3D=hero.find_child(v64_label,true,false) as Node3D
                                check(v64_focus!=null,"V64 actual medic kit close-up")
                                if v64_focus!=null:
                                    var v64_center: Vector3=v64_focus.global_position
                                    camera.position=v64_center+Vector3(0.65,0.25,2.2)
                                    camera.look_at(v64_center,Vector3.UP)
                                    await save_frame(view,"v64_medic_"+v64_label)
                        if role=="infantry_medic":
                            hero.rotation_degrees.y=180.0
                            check(Models.pose_model(role,hero,"work",0.5),"V65 medical service pose")
                            var v65_pouch_focus: Node3D=hero.find_child("V6_MedicalPouch",true,false) as Node3D
                            check(v65_pouch_focus!=null,"V65 held case closeup")
                            if v65_pouch_focus!=null:
                                var v65_center: Vector3=v65_pouch_focus.global_position
                                camera.size=0.60
                                camera.position=v65_center+hero.global_transform.basis*Vector3(0.55,0.22,-2.0)
                                camera.look_at(v65_center,Vector3.UP)
                                await save_frame(view,"v65_medic_held_case")
                            Models.restore_model_pose(role,hero)
                        if role=="infantry_medic":
                            var v66_focus: Node3D=hero.find_child("V4_BotiquinCintura",true,false) as Node3D
                            check(v66_focus!=null,"V66 native side pouch capture")
                            if v66_focus!=null:
                                var v66_center: Vector3=v66_focus.global_position
                                camera.size=0.70
                                camera.position=v66_center+hero.global_transform.basis*Vector3(2.0,0.26,-0.50)
                                camera.look_at(v66_center,Vector3.UP)
                                await save_frame(view,"v66_medic_hip_pouch")
                        if role=="infantry_medic":
                            var v67_head: Node3D=hero.find_child("V2_CascoEsferoideCerrado",true,false) as Node3D
                            check(v67_head!=null,"V67 real helmet inspection")
                            if v67_head!=null:
                                var v67_center: Vector3=v67_head.to_global(Vector3(0,0.43,0))
                                camera.size=0.86
                                for v67_side in [-1,1]:
                                    camera.position=v67_center+hero.global_transform.basis*Vector3(float(v67_side)*2.0,0.20,-0.36)
                                    camera.look_at(v67_center,Vector3.UP)
                                    await save_frame(view,"v67_medic_helmet_%d"%v67_side)
                        if role=="infantry_medic":
                            var v69_torso: Node3D=hero.find_child("TorsoRig",true,false) as Node3D
                            if v69_torso!=null:
                                var v69_center: Vector3=v69_torso.global_position+Vector3(0,0.35,0)
                                camera.size=1.9
                                camera.position=v69_center+hero.global_transform.basis*Vector3(1.5,0.18,-2.2)
                                camera.look_at(v69_center,Vector3.UP)
                                await save_frame(view,"v69_medic_commercial_upper")
                                check(Models.pose_model(role,hero,"work",0.5),"V69 commercial assistance pose")
                                await save_frame(view,"v69_medic_commercial_work")
                                # Full-body reference frame and transition samples on the same camera.
                                camera.size=2.85
                                var v87_center: Vector3=v69_torso.global_position+Vector3(0,-0.21,0)
                                camera.position=v87_center+hero.global_transform.basis*Vector3(1.5,0.32,-3.0)
                                camera.look_at(v87_center,Vector3.UP)
                                for v87_phase in [0.15,0.5,0.85]:
                                    check(Models.pose_model(role,hero,"work",v87_phase),"V87 actual medical service trajectory")
                                    await save_frame(view,"v87_medic_service_%02d"%roundi(v87_phase*100))
                                # Same rig, three near-profile samples reveal waist, neck and hand continuity.
                                camera.position=v87_center+hero.global_transform.basis*Vector3(3.0,0.32,-0.65)
                                camera.look_at(v87_center,Vector3.UP)
                                for v88_phase in [0.15,0.5,0.85]:
                                    check(Models.pose_model(role,hero,"work",v88_phase),"V88 near-profile medical attention")
                                    await save_frame(view,"v88_medic_attention_%02d"%roundi(v88_phase*100))
                                Models.restore_model_pose(role,hero)
                                var v89_head: Node3D=hero.find_child("CabezaRig",true,false) as Node3D
                                if v89_head!=null:
                                    camera.size=0.82
                                    var v89_neck_center: Vector3=v89_head.to_global(Vector3(0,0.015,0))
                                    camera.position=v89_neck_center+hero.global_transform.basis*Vector3(0.7,0.02,-2.4)
                                    camera.look_at(v89_neck_center,Vector3.UP)
                                    await save_frame(view,"v89_medic_neck_rest")
                                    check(Models.pose_model(role,hero,"work",0.5),"V89 neck during assistance")
                                    v89_neck_center=v89_head.to_global(Vector3(0,0.015,0))
                                    camera.position=v89_neck_center+hero.global_transform.basis*Vector3(2.4,0.02,-0.35)
                                    camera.look_at(v89_neck_center,Vector3.UP)
                                    await save_frame(view,"v89_medic_neck_service_profile")
                                    camera.position=v89_neck_center+hero.global_transform.basis*Vector3(-0.7,0.02,2.4)
                                    camera.look_at(v89_neck_center,Vector3.UP)
                                    await save_frame(view,"v89_medic_neck_service_rear")
                                Models.restore_model_pose(role,hero)
                                var v90_hips: Node3D=hero.find_child("CaderaRig",true,false) as Node3D
                                if v90_hips!=null:
                                    camera.size=1.12
                                    var v90_center: Vector3=v90_hips.global_position+Vector3(0,0.12,0)
                                    camera.position=v90_center+hero.global_transform.basis*Vector3(2.6,0.10,-0.55)
                                    camera.look_at(v90_center,Vector3.UP)
                                    for v90_action in ["work","run","capture"]:
                                        check(Models.pose_model(role,hero,v90_action,0.5),"V90 waist inspection "+v90_action)
                                        await save_frame(view,"v90_medic_waist_"+v90_action)
                                Models.restore_model_pose(role,hero)
                                camera.size=1.9
                                camera.position=v69_center+hero.global_transform.basis*Vector3(1.0,0.18,2.2)
                                camera.look_at(v69_center,Vector3.UP)
                                await save_frame(view,"v70_medic_case_hardware_rear")
                            var v71_head: Node3D=hero.find_child("CabezaRig",true,false) as Node3D
                            if v71_head!=null:
                                var v71_center: Vector3=v71_head.to_global(Vector3(0,0.30,0))
                                camera.size=0.90
                                camera.position=v71_center+hero.global_transform.basis*Vector3(0.65,0.05,-2.4)
                                camera.look_at(v71_center,Vector3.UP)
                                await save_frame(view,"v71_medic_conformal_optics")
                                camera.size=0.74
                                for v91_side in [0,-1,1]:
                                    camera.position=v71_center+hero.global_transform.basis*Vector3(float(v91_side)*1.8,0.02,-2.4)
                                    camera.look_at(v71_center,Vector3.UP)
                                    await save_frame(view,"v91_medic_face_%d"%v91_side)
                                camera.size=0.78
                                for v92_side in [-1,1]:
                                    camera.position=v71_center+hero.global_transform.basis*Vector3(float(v92_side)*2.8,0.02,-0.20)
                                    camera.look_at(v71_center,Vector3.UP)
                                    await save_frame(view,"v92_medic_ear_%d"%v92_side)
                                for v93_side in [-1,1]:
                                    camera.position=v71_center+hero.global_transform.basis*Vector3(float(v93_side)*2.8,0,0)
                                    camera.look_at(v71_center,Vector3.UP)
                                    await save_frame(view,"v93_medic_clear_ear_%d"%v93_side)
                                    var v93_old_ear: MeshInstance3D=hero.find_child("Orejeras_%d"%v93_side,true,false) as MeshInstance3D
                                    if v93_old_ear!=null:
                                        v93_old_ear.show()
                                        await save_frame(view,"v93_medic_legacy_occlusion_%d"%v93_side)
                                        v93_old_ear.hide()
                            if v69_torso!=null:
                                var v72_center: Vector3=v69_torso.global_position+Vector3(0,0.05,0)
                                camera.size=1.48
                                camera.position=v72_center+hero.global_transform.basis*Vector3(-1.5,0.22,-2.0)
                                camera.look_at(v72_center,Vector3.UP)
                                await save_frame(view,"v72_medic_shoulders_chest")
                            var v73_center: Vector3=hero.global_position+Vector3(0,0.65,0)
                            camera.size=1.68
                            camera.position=v73_center+hero.global_transform.basis*Vector3(0.9,0.12,-2.5)
                            camera.look_at(v73_center,Vector3.UP)
                            await save_frame(view,"v73_medic_lower_armor")
                            var v74_center: Vector3=hero.global_position+Vector3(0,0.44,0)
                            camera.size=1.0
                            camera.position=v74_center+hero.global_transform.basis*Vector3(0.45,0.1,-2.5)
                            camera.look_at(v74_center,Vector3.UP)
                            await save_frame(view,"v74_medic_knee_caps")
                            if v69_torso!=null:
                                var v75_center: Vector3=v69_torso.global_position+Vector3(0,0.05,0)
                                camera.size=1.36
                                camera.position=v75_center+hero.global_transform.basis*Vector3(-0.8,0.24,-2.5)
                                camera.look_at(v75_center,Vector3.UP)
                                await save_frame(view,"v75_medic_load_harness")
                            var v76_bag: Node3D=hero.find_child("V4_KitMedicoVerde",true,false) as Node3D
                            if v76_bag!=null:
                                var v76_center: Vector3=v76_bag.global_position
                                camera.size=1.05
                                camera.position=v76_center+hero.global_transform.basis*Vector3(-0.5,0.15,2.4)
                                camera.look_at(v76_center,Vector3.UP)
                                await save_frame(view,"v76_medic_protected_case")
                            if v69_torso!=null:
                                var v77_center: Vector3=v69_torso.global_position+Vector3(0,0.17,0)
                                camera.size=1.42
                                for v77_face in [-1,1]:
                                    camera.position=v77_center+hero.global_transform.basis*Vector3(0.45,0.19,float(v77_face)*2.5)
                                    camera.look_at(v77_center,Vector3.UP)
                                    await save_frame(view,"v77_medic_shoulder_layers_%d"%v77_face)
                            for v78_side in [-1,1]:
                                var v78_shoulder: Node3D=hero.find_child("Hombrera_%d"%v78_side,true,false) as Node3D
                                if v78_shoulder!=null:
                                    var v78_center: Vector3=v78_shoulder.global_position
                                    camera.size=0.60
                                    camera.position=v78_center+v78_shoulder.global_transform.basis*Vector3(float(v78_side)*0.55,0.20,2.2)
                                    camera.look_at(v78_center,Vector3.UP)
                                    await save_frame(view,"v78_medic_shoulder_rear_macro_%d"%v78_side)
                        camera.transform=v48_camera
                        camera.size=v48_size
                        hero.rotation_degrees=v48_rotation
                        camera.size=1.15
                        camera.position=Vector3(2.2,0.85,3.4)
                        camera.look_at(Vector3(0,0.35,0),Vector3.UP)
                        await save_frame(view,"v13_%s_boots"%role)
                        camera.size=3.6
                        camera.position=Vector3(2.5,2.35,4.2)
                        camera.look_at(Vector3(0,1.0,0),Vector3.UP)
                        hero.rotation_degrees.y=180
                        for action in ["hit_bullet","hit_explosive"]:
                            check(Models.pose_model(role,hero,action,0.4),"V10 actual impact render")
                            await save_frame(view,"v10_%s_%s"%[role,action])
                            Models.restore_model_pose(role,hero)
                        for action in ["move","hit_explosive"]:
                            check(Models.pose_model(role,hero,action,0.60),"V22 late effect sample")
                            await save_frame(view,"v22_%s_%s_late"%[role,action])
                            Models.restore_model_pose(role,hero)
                        for damage in [2,3,4]:
                            check(Infantry.set_damage(hero,damage) and Models.pose_model(role,hero,"idle",0.0),
                                "V7 damage capture")
                            if damage==4:
                                var v63_head: Node3D=hero.find_child("CabezaRig",true,false) as Node3D
                                var v63_left: Node3D=hero.find_child("V2_Suela_-1",true,false) as Node3D
                                var v63_right: Node3D=hero.find_child("V2_Suela_1",true,false) as Node3D
                                check(v63_head!=null and v63_left!=null and v63_right!=null,"V63 actual wreck framing anchors")
                                if v63_head!=null and v63_left!=null and v63_right!=null:
                                    var v63_center: Vector3=(v63_head.global_position+(v63_left.global_position+v63_right.global_position)*0.5)*0.5
                                    camera.position=v63_center+Vector3(3.3,1.6,4.2)
                                    camera.look_at(v63_center,Vector3.UP)
                            await save_frame(view,"v7_%s_damage_%d"%[role,damage])
                            camera.position=Vector3(2.5,2.35,4.2)
                            camera.look_at(Vector3(0,1.0,0),Vector3.UP)
                        Models.restore_model_pose(role,hero)
                hero.get_parent().remove_child(hero)
            # Tactical camera uses the SAME real renderer with reduced
            # visible model size, NOT a second artist-only 3D fake.
            if faction==0:
                view.add_child(mobile)
                camera.size=8.4
                mobile.rotation_degrees.y=180
                await save_frame(view,"v3_tactical_%s_f0"%role)
                mobile.get_parent().remove_child(mobile)
                camera.size=3.6
            hero.free()
            mobile.free()
    # All six approved models, identical faction, camera, ground and scale.
    # Real 3D lineup makes relative size and silhouettes directly inspectable.
    var lineup: Array[Node3D]=[]
    var official: Array[String]=["line","infantry_commando","infantry_sniper",
        "infantry_logistic","infantry_medic","infantry_engineer"]
    for i in range(official.size()):
        var unit: Node3D=Models.build(official[i],0,true,13)
        check(unit!=null and unit.scale.is_equal_approx(Vector3.ONE*0.83),
            "lineup uses canonical scale "+official[i])
        if unit==null:
            continue
        unit.position.x=(float(i)-2.5)*1.55
        unit.rotation_degrees.y=180
        view.add_child(unit)
        lineup.append(unit)
    camera.size=8.7
    camera.position=Vector3(0,2.0,11.0)
    camera.look_at(Vector3(0,1.0,0),Vector3.UP)
    await save_frame(view,"v15_six_official_front")
    for unit in lineup:
        unit.rotation_degrees.y=0
    await save_frame(view,"v15_six_official_rear")
    for unit in lineup:
        unit.free()
    check(rendered==327,"327 real 3D comparison / tactical frames (324 V94 + 3 V95 canteen macros)")
    check(family_receipts.size()==160,"performance receipt includes every model configuration")
    for receipt in family_receipts.values():
        check(receipt.has("move_pose_us"),"receipt includes existing movement pose "+str(receipt.get("role","")))
    var receipt_file: FileAccess=FileAccess.open(OUT+"/family-performance.json",FileAccess.WRITE)
    if receipt_file!=null:
        receipt_file.store_string(JSON.stringify({"schema":1,"configurations":family_receipts.size(),
            "measurement":"software CI; visible rest geometry, active albedo/normal decoded image payload, CPU build and single existing pose; not GPU memory or device FPS",
            "models":family_receipts},"  "))
        receipt_file.close()
    else:
        check(false,"write family performance receipt")
    # Art-only variants must never enter the tactical roster.
    for role in ["infantry_urban","infantry_defense",
            "infantry_antitank","infantry_engineer",
            "infantry_sniper","infantry_logistic","infantry_medic",
            "infantry_commando"]:
        check(not Arsenal.valid(role),"no accidental battle-role unlock "+role)
    if failed>0:
        push_error("FAIL INFANTRY V2 NATIVE 3D: %d failures"%failed)
        quit(1)
    else:
        print("PASS INFANTRY V2 NATIVE 3D: 160 models (6 core + 4 legacy), 8 factions, 2 LOD, 327 true PNG")
        quit(0)
