extends RefCounted

# Experimental read-only tactical representation of existing support roles.
# Reuse their full approved exterior at LOD8. Not a new gameplay class,
# jammer mechanic, logistics order, optimization or Studio replacement.
const Models = preload("res://scripts/ui/UnitModels3D.gd")
const Arsenal = preload("res://scripts/core/ModernArsenal.gd")
const G15 = preload("res://scripts/ui/G15ElectronicWarfareV1.gd")
const G15Finish = preload("res://scripts/ui/G15Detail360V11.gd")
const G15Damage = preload("res://scripts/ui/G15AntennaFinishDamageV5.gd")
const G16 = preload("res://scripts/ui/G16ArmoredLogisticsV1.gd")
const G16Finish = preload("res://scripts/ui/G16DeployableSupplyHardwareV6.gd")
const G16Damage = preload("res://scripts/ui/G16PremiumMaterialsDamageV5.gd")
const FLAG := "tarvoka_support_tactical_preview"
const MAX_MODELS := 4
const FILL := 0.90
const GROUND_CLEARANCE := 0.015

static func role_art(role: String) -> String:
    match role:
        "ew":
            return "ew_mobile"
        "logistics":
            return "logistics_mobile"
    return ""

static func damage_stage(role: String,hp: int) -> int:
    var max_hp: int=int(Arsenal.profile(role).get("hp",0))
    if role_art(role).is_empty() or hp<=0 or max_hp<=0:
        return -1
    return clampi(int(floor(4.0*float(max_hp-hp)/float(max_hp))),0,3)

# Accumulate mesh AABB corners in model-local space; works before adding
# the root to the SceneTree. Excludes hidden rig groups and root scale.
static func _measure(node: Node,parent_transform: Transform3D,stats: Dictionary) -> void:
    var transform_here: Transform3D=parent_transform
    if node is Node3D:
        var spatial: Node3D=node as Node3D
        if not spatial.visible:
            return
        transform_here=parent_transform*spatial.transform
    if node is MeshInstance3D:
        var part: MeshInstance3D=node as MeshInstance3D
        if part.mesh!=null:
            var bounds: AABB=part.mesh.get_aabb()
            stats["mesh_nodes"]=int(stats["mesh_nodes"])+1
            stats["triangles"]=int(stats["triangles"])+int(part.mesh.get_faces().size()/3)
            for index in range(8):
                var point: Vector3=transform_here*bounds.get_endpoint(index)
                if not point.is_finite():
                    stats["invalid"]=true
                    return
                if not bool(stats["has_point"]):
                    stats["min"]=point
                    stats["max"]=point
                    stats["has_point"]=true
                else:
                    var low: Vector3=stats["min"]
                    var high: Vector3=stats["max"]
                    stats["min"]=low.min(point)
                    stats["max"]=high.max(point)
    for child: Node in node.get_children():
        _measure(child,transform_here,stats)

static func measure_local(model: Node3D) -> Dictionary:
    var stats: Dictionary={"has_point":false,"invalid":false,"mesh_nodes":0,"triangles":0}
    for child: Node in model.get_children():
        _measure(child,Transform3D.IDENTITY,stats)
    if not bool(stats["has_point"]) or bool(stats["invalid"]):
        return {}
    var low: Vector3=stats["min"]
    var high: Vector3=stats["max"]
    return {"bounds":AABB(low,high-low),"mesh_nodes":stats["mesh_nodes"],"triangles":stats["triangles"]}

static func build(role: String,faction: int,hp: int,cell_size: float) -> Node3D:
    var art: String=role_art(role)
    var damage: int=damage_stage(role,hp)
    if art.is_empty() or damage<0 or faction<0 or faction>=8 or not is_finite(cell_size) or cell_size<=0.0:
        return null
    var model: Node3D=Models.build(art,faction,true,8)
    if model==null:
        return null
    var valid: bool=false
    if role=="ew":
        valid=G15.has_model(model) and bool(model.get_meta(G15Finish.FLAG,false)) and G15Damage.set_damage(model,damage)
    elif role=="logistics":
        valid=G16.has_model(model) and G16Finish.has_model(model) and G16Damage.set_damage(model,damage)
    if not valid:
        model.free()
        return null
    var metrics: Dictionary=measure_local(model)
    if metrics.is_empty():
        model.free()
        return null
    var bounds: AABB=metrics["bounds"]
    var end: Vector3=bounds.end
    # Centered radius, not just width: keep asymmetrical silhouettes within
    # the cell even when their geometric center differs from the unit origin.
    var radius: float=maxf(maxf(absf(bounds.position.x),absf(end.x)),maxf(absf(bounds.position.z),absf(end.z)))
    if radius<=0.0 or int(metrics["triangles"])<=0:
        model.free()
        return null
    var fit: float=minf(model.scale.x,cell_size*FILL/(2.0*radius))
    if not is_finite(fit) or fit<=0.0:
        model.free()
        return null
    model.scale=Vector3.ONE*fit
    model.set_meta(FLAG,true)
    model.set_meta("support_preview_role",role)
    model.set_meta("support_preview_faction",faction)
    model.set_meta("support_preview_damage",damage)
    model.set_meta("support_preview_hp",hp)
    model.set_meta("support_preview_bounds",AABB(bounds.position*fit,bounds.size*fit))
    model.set_meta("support_preview_mesh_nodes",metrics["mesh_nodes"])
    model.set_meta("support_preview_triangles",metrics["triangles"])
    return model
