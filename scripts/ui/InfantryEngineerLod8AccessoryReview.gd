extends RefCounted
class_name TarvokaEngineerLod8AccessoryReview

# Measured LOD8-only secondary accessory optimization. The QA baseline
# explicitly disables installation. No detail-model or gameplay changes.
const V13=preload("res://scripts/ui/InfantryEngineerSmoothV13.gd")
const V17=preload("res://scripts/ui/InfantryEngineerOuterArmorV17.gd")
const PARTS: Array[String]=[
    "V2_OrejeraMoldeada_-1","V2_OrejeraMoldeada_1",
    "V7_ProteccionOido_-1","V7_ProteccionOido_1",
    "V9_CubiertaAuricularPerfil_-1","V9_CubiertaAuricularPerfil_1",
    "V7_PunteraBotaReforzada_-1","V7_PunteraBotaReforzada_1"]
const ORIGINAL_TRIANGLES: int=252
const EXPECTED_SAVING: int=480
const CACHE_LIMIT: int=16
static var _shared_replacements: Dictionary={}
static var _shared_hits: int=0

static func cache_stats()->Dictionary:
    return {"entries":_shared_replacements.size(),"hits":_shared_hits,"limit":CACHE_LIMIT}

# Cache only geometry with per-instance materials. No faction or damage
# material is retained by a shared mesh. Exact parameter keys avoid
# approximate geometry matches; unsupported resources remain private.
static func _cache_key(part: MeshInstance3D,original: Mesh,rings: Array)->String:
    if part.material_override==null or original.surface_get_material(0)!=null:
        return ""
    if original is SphereMesh:
        var sphere: SphereMesh=original as SphereMesh
        return Marshalls.raw_to_base64(var_to_bytes(["sphere",sphere.radius,
            sphere.height,sphere.radial_segments,sphere.rings,sphere.is_hemisphere,
            sphere.flip_faces,sphere.add_uv2,sphere.uv2_padding,sphere.custom_aabb]))
    if original is ArrayMesh:
        return Marshalls.raw_to_base64(var_to_bytes(["lathe",rings,0.0,12]))
    return ""


static func profile(label: String)->Array:
    if label.begins_with("V7_ProteccionOido_"):
        return [Vector3(0.030,-0.134,0.080),Vector3(0.055,-0.105,0.116),
            Vector3(0.060,-0.015,0.125),Vector3(0.056,0.095,0.110),
            Vector3(0.030,0.134,0.070)]
    if label.begins_with("V9_CubiertaAuricularPerfil_"):
        return [Vector3(0.022,-0.100,0.052),Vector3(0.043,-0.073,0.087),
            Vector3(0.047,0.006,0.100),Vector3(0.042,0.070,0.084),
            Vector3(0.021,0.100,0.052)]
    return []

static func prepare(model: Node3D, share_resources: bool=false)->Dictionary:
    if not V17.has_model(model) or bool(model.get_meta("tarvoka_engineer_v17_hero",true)) or not bool(model.get_meta("tarvoka_engineer_v17_visible",false)):
        return {}
    var result: Dictionary={}
    var saving: int=0
    for label in PARTS:
        var part: MeshInstance3D=model.find_child(label,true,false) as MeshInstance3D
        if part==null or part.mesh==null or not part.visible or part.mesh.get_surface_count()!=1:
            return {}
        var original: Mesh=part.mesh
        if int(original.get_faces().size()/3)!=ORIGINAL_TRIANGLES:
            return {}
        var replacement: Mesh=null
        var rings: Array=profile(label)
        var cache_key: String=_cache_key(part,original,rings) if share_resources else ""
        if rings.is_empty():
            if not original is SphereMesh:
                return {}
            var sphere: SphereMesh=original as SphereMesh
            if sphere.radial_segments!=14 or sphere.rings!=8 or sphere.is_hemisphere:
                return {}
            if not cache_key.is_empty() and _shared_replacements.has(cache_key):
                replacement=_shared_replacements[cache_key] as Mesh
                _shared_hits+=1
            else:
                var reduced: SphereMesh=sphere.duplicate() as SphereMesh
                reduced.radial_segments=12
                reduced.rings=6
                replacement=reduced
        else:
            if not original is ArrayMesh:
                return {}
            # Fail closed if approved art changed since the measured baseline.
            var reference: ArrayMesh=V13._lathe_uncached(rings,false)
            if original.surface_get_arrays(0)!=reference.surface_get_arrays(0):
                return {}
            if not cache_key.is_empty() and _shared_replacements.has(cache_key):
                replacement=_shared_replacements[cache_key] as Mesh
                _shared_hits+=1
            else:
                var reduced: ArrayMesh=V13._lathe_uncached(rings,false,0.0,12)
                reduced.surface_set_material(0,original.surface_get_material(0))
                replacement=reduced
        if replacement==null or replacement.get_surface_count()!=1:
            return {}
        var count: int=int(replacement.get_faces().size()/3)
        if count!=(168 if rings.is_empty() else 216):
            return {}
        if not cache_key.is_empty() and not _shared_replacements.has(cache_key) and _shared_replacements.size()<CACHE_LIMIT:
            _shared_replacements[cache_key]=replacement
        saving+=ORIGINAL_TRIANGLES-count
        result[label]={"part":part,"before":original,"after":replacement}
    return result if saving==EXPECTED_SAVING else {}

static func switch(plan: Dictionary,candidate: bool)->bool:
    if plan.size()!=PARTS.size():
        return false
    var from_key: String="before" if candidate else "after"
    var to_key: String="after" if candidate else "before"
    # Validate every entry before touching any part: no partial replacement.
    for label in PARTS:
        if not plan.has(label):
            return false
        var entry: Dictionary=plan[label]
        var part: MeshInstance3D=entry.get("part") as MeshInstance3D
        if not is_instance_valid(part) or str(part.name)!=label or part.mesh!=entry.get(from_key) or not entry.get(to_key) is Mesh:
            return false
    for label in PARTS:
        var entry: Dictionary=plan[label]
        (entry["part"] as MeshInstance3D).mesh=entry[to_key] as Mesh
    return true

const INSTALLED: String="tarvoka_engineer_lod8_accessory_optimized"

# Install only after the complete V17 factory finish. Its historical
# comparison must restore the correct real resources, not undo the LOD.
# Preflight every metadata pair before changing any node.
static func install(model: Node3D)->bool:
    if model==null or model.has_meta(INSTALLED):
        return false
    var plan: Dictionary=prepare(model,true)
    if plan.size()!=PARTS.size():
        return false
    var states: Dictionary={}
    for label in PARTS:
        var entry: Dictionary=plan[label]
        var part: MeshInstance3D=entry["part"] as MeshInstance3D
        if part.has_meta(V17.OLD)!=part.has_meta(V17.NEW):
            return false
        var previous: Dictionary
        var latest: Dictionary
        if part.has_meta(V17.NEW):
            var raw: Variant=part.get_meta(V17.NEW)
            var old_raw: Variant=part.get_meta(V17.OLD)
            if not raw is Dictionary or not old_raw is Dictionary:
                return false
            latest=(raw as Dictionary).duplicate()
            previous=(old_raw as Dictionary).duplicate()
            if latest.get("mesh")!=entry["before"] or latest.get("scale")!=part.scale or latest.get("position")!=part.position:
                return false
        else:
            previous={"mesh":part.mesh,"scale":part.scale,"position":part.position}
            latest=previous.duplicate()
        latest["mesh"]=entry["after"]
        states[label]={"previous":previous,"latest":latest}
    if not switch(plan,true):
        return false
    for label in PARTS:
        var part: MeshInstance3D=plan[label]["part"] as MeshInstance3D
        part.set_meta(V17.OLD,states[label]["previous"])
        part.set_meta(V17.NEW,states[label]["latest"])
    model.set_meta(INSTALLED,EXPECTED_SAVING)
    return true
