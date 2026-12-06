extends RefCounted
class_name TarvokaInfantryGuardLod8Review

# Opt-in, map-local sharing of the existing V2/V3 Guard sculpt. Never
# share its materials, rigs, imported geometry or mutable mesh channels.
const MAX_ENTRIES: int=128
const MAX_BYTES: int=2*1024*1024

static func new_pool()->Dictionary:
    return {"buckets":{},"entries":0,"bytes":0,"hits":0}

static func _geometry_key(mesh: ArrayMesh)->Array:
    var version: Dictionary=Engine.get_version_info()
    if int(version.get("major",0))!=4 or int(version.get("minor",0))!=3:
        return []
    if mesh==null or mesh.get_surface_count()!=1 or mesh.get_blend_shape_count()!=0 or mesh.shadow_mesh!=null or mesh.custom_aabb!=AABB() or mesh.resource_local_to_scene or not mesh.resource_path.is_empty() or mesh.surface_get_material(0)!=null or mesh.surface_get_primitive_type(0)!=Mesh.PRIMITIVE_TRIANGLES:
        return []
    var raw: Variant=mesh.get("_surfaces")
    if not raw is Array or raw.size()!=1 or not raw[0] is Dictionary or not raw[0].get("vertex_data") is PackedByteArray:
        return []
    var row: Dictionary=raw[0]
    for name in ["skin_data","bone_aabbs","blend_shapes","lods","material"]:
        if row.has(name):
            return []
    return [row,mesh.get_aabb(),mesh.surface_get_name(0),mesh.resource_name]

static func _plain_metadata(model: Node3D)->bool:
    var nodes: Array[Node]=[model]
    nodes.append_array(model.find_children("*","",true,false))
    for node in nodes:
        for key in node.get_meta_list():
            var value: Variant=node.get_meta(key)
            if value is Object or value is Array or value is Dictionary or value is Callable:
                return false
    return true

static func share_arrays(model: Node3D,pool: Dictionary)->Dictionary:
    if not is_instance_valid(model) or str(model.get_meta("tarvoka_infantry_role",""))!="line" or int(model.get_meta("tarvoka_infantry_lod",0))!=8 or not bool(model.get_meta("tarvoka_infantry_sculpt_finish_v2",false)) or bool(model.get_meta("tarvoka_infantry_v2_hero",true)) or not _plain_metadata(model):
        return {}
    var selected: int=0
    var reused: int=0
    for item in model.find_children("*","MeshInstance3D",true,false):
        var part: MeshInstance3D=item as MeshInstance3D
        if not part.mesh is ArrayMesh or part.material_override==null:
            continue
        var mesh: ArrayMesh=part.mesh as ArrayMesh
        var key: Array=_geometry_key(mesh)
        if key.is_empty():
            continue
        selected+=1
        var code: int=hash(key)
        var bucket: Array=pool["buckets"].get(code,[])
        var found: bool=false
        for row in bucket:
            if row["key"]==key:
                var other: ArrayMesh=row["mesh"] as ArrayMesh
                # Hash is only a lookup; exact encoded and decoded geometry
                # must agree, including order, normals and surface metadata.
                if other.get_faces()!=mesh.get_faces() or other.surface_get_arrays(0)!=mesh.surface_get_arrays(0):
                    continue
                part.mesh=other
                reused+=1
                found=true
                break
        if not found:
            var bytes: int=var_to_bytes(key).size()
            if int(pool["entries"])>=MAX_ENTRIES or int(pool["bytes"])+bytes>MAX_BYTES:
                continue
            bucket.append({"key":key,"mesh":mesh})
            pool["buckets"][code]=bucket
            pool["entries"]=int(pool["entries"])+1
            pool["bytes"]=int(pool["bytes"])+bytes
    pool["hits"]=int(pool["hits"])+reused
    return {"selected":selected,"reused":reused}

# V1 impact chips lie behind the V2 front armor. Reuse the original
# physical chip nodes, seat their rotated footprints on the actual plate
# surface and preserve D0 visibility and the authoritative stage owner.
static func seat_damage(model: Node3D)->bool:
    var plate: MeshInstance3D=model.find_child("V3_IdentidadPechoMapa",true,false) as MeshInstance3D
    var impacts: Node3D=model.find_child("DaniosFisicos",true,false) as Node3D
    if plate==null or impacts==null or plate.get_parent()!=impacts.get_parent() or impacts.transform!=Transform3D.IDENTITY or plate.mesh==null:
        return false
    var faces: PackedVector3Array=plate.mesh.get_faces()
    var positions: Array[Vector2]=[Vector2(-0.10,0.185),Vector2(0.10,0.185),Vector2(-0.10,0.135),Vector2(0.10,0.135)]
    var changes: Array[Dictionary]=[]
    for stage in range(1,5):
        var chip: MeshInstance3D=impacts.get_node_or_null("Impacto_%d"%stage) as MeshInstance3D
        if chip==null or not chip.mesh is BoxMesh or int(chip.get_meta("min_damage_stage",0))!=stage:
            return false
        var box: BoxMesh=chip.mesh as BoxMesh
        var at: Vector2=positions[stage-1]
        var factor: Vector3=Vector3(0.35,0.65,1.0)
        var heights: Array[float]=[]
        for x in [-1.0,1.0]:
            for y in [-1.0,1.0]:
                var offset: Vector3=chip.basis*(Vector3(x*box.size.x*0.5,y*box.size.y*0.5,0)*factor)
                var origin:=Vector3(at.x+offset.x,at.y+offset.y,-2.0)
                var nearest: float=INF
                for i in range(0,faces.size(),3):
                    var hit: Variant=Geometry3D.ray_intersects_triangle(origin,Vector3.BACK,plate.transform*faces[i],plate.transform*faces[i+1],plate.transform*faces[i+2])
                    if hit is Vector3:
                        nearest=minf(nearest,(hit as Vector3).z)
                if not is_finite(nearest):
                    return false
                heights.append(nearest)
        var front: float=heights.min()
        if float(heights.max())-front>0.003:
            return false
        changes.append({"chip":chip,"scale":factor,"position":Vector3(at.x,at.y,front-box.size.z*0.5+0.003)})
    for change in changes:
        var chip: MeshInstance3D=change["chip"] as MeshInstance3D
        chip.position=change["position"]
        chip.scale=change["scale"]
    model.set_meta("tarvoka_guard_damage_seated",true)
    return true
