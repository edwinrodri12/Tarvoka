extends RefCounted
class_name TarvokaInfantryGuardGripReview

# Isolated tactical Guard art review. Preserve the original closed meshes,
# materials and pivots; solve the existing forearm between elbow and palm.
const Models=preload("res://scripts/ui/UnitModels3D.gd")
const FLAG: String="tarvoka_guard_grips_review"
const ELBOW:=Vector3(0,-0.49,0.005)
const REST_GUN:=Vector3(0.23,-0.09,-0.48)
const COMPACT_GUN:=Vector3(0.04,0.015,-0.29)
const LOWER_REACH: float=0.38

static func _parts(model: Node3D)->Dictionary:
    if not is_instance_valid(model) or str(model.get_meta("tarvoka_infantry_role",""))!="line" or not bool(model.get_meta("tarvoka_infantry_sculpt_finish_v2",false)) or bool(model.get_meta("tarvoka_infantry_v2_hero",true)):
        return {}
    var gun: Node3D=model.find_child("ArmamentoRig",true,false) as Node3D
    var torso: Node3D=model.find_child("TorsoRig",true,false) as Node3D
    if gun==null or torso==null or gun.get_parent()!=torso:
        return {}
    var rows: Array[Dictionary]=[]
    for side in [-1,1]:
        var arm: Node3D=model.find_child("BrazoRig_%d"%side,true,false) as Node3D
        var palm: MeshInstance3D=model.find_child("V2_PalmaGuante_%d"%side,true,false) as MeshInstance3D
        var forearm: MeshInstance3D=model.find_child("V2_AntebrazoCerrado_%d"%side,true,false) as MeshInstance3D
        var grip: MeshInstance3D=gun.get_node_or_null("V2_Empunadura" if side>0 else "V2_GuardamanosFusil") as MeshInstance3D
        if arm==null or palm==null or forearm==null or grip==null or arm.get_parent()!=torso or forearm.get_parent()!=arm or not forearm.mesh is ArrayMesh or not grip.mesh is BoxMesh or palm.mesh==null:
            return {}
        if palm.get_parent()!=(gun if model.has_meta(FLAG) else arm):
            return {}
        var bounds: AABB=forearm.mesh.get_aabb()
        if bounds.size.y<=0.0:
            return {}
        rows.append({"side":side,"arm":arm,"palm":palm,"forearm":forearm,"grip":grip,"bounds":bounds})
    return {"gun":gun,"rows":rows}

static func _target(row: Dictionary)->Vector3:
    var grip: MeshInstance3D=row["grip"] as MeshInstance3D
    return grip.transform*Vector3(0,-0.025,-0.035) if int(row["side"])>0 else grip.transform*Vector3(0,-0.085,-0.035)

static func _solve(parts: Dictionary,gun_position: Vector3,gun_rotation: Vector3)->Array[Dictionary]:
    var gun_basis:=Basis.from_euler(gun_rotation)
    var gun_transform:=Transform3D(gun_basis,gun_position)
    var edits: Array[Dictionary]=[]
    for row in parts["rows"]:
        var arm: Node3D=row["arm"] as Node3D
        var target: Vector3=_target(row)
        var reach: Vector3=gun_transform*target-arm.position
        var distance: float=reach.length()
        var upper: float=ELBOW.length()
        if distance<0.15 or distance>upper+0.48:
            return []
        var axis: Vector3=reach/distance
        var lower: float=maxf(LOWER_REACH,distance-upper+0.025)
        var projection: float=clampf((upper*upper+distance*distance-lower*lower)/(2.0*distance),-upper*0.97,upper*0.97)
        var pole:=Vector3(float(row["side"]),-0.6,0.25)
        pole-=axis*pole.dot(axis)
        if pole.length_squared()<0.0001:
            return []
        var elbow_direction: Vector3=(axis*projection+pole.normalized()*sqrt(maxf(0.0,upper*upper-projection*projection))).normalized()
        var reference:=Quaternion.from_euler(Vector3(deg_to_rad(15.0),0,deg_to_rad(-8.0*float(row["side"]))))
        var rotation: Quaternion=Quaternion((reference*ELBOW).normalized(),elbow_direction)*reference
        var wrist: Vector3=Basis(rotation).inverse()*reach
        var segment: Vector3=ELBOW-wrist
        if segment.length()<0.12 or segment.length()>0.50:
            return []
        var bounds: AABB=row["bounds"]
        var basis:=Basis(Quaternion(Vector3.UP,segment.normalized()))*Basis.from_scale(Vector3(1.0,segment.length()/bounds.size.y,1.0))
        var forearm_transform:=Transform3D(basis,(ELBOW+wrist)*0.5-basis*bounds.get_center())
        edits.append({"row":row,"rotation":rotation,"target":target,"forearm":forearm_transform})
    return edits

static func _install(parts: Dictionary,edits: Array[Dictionary],gun_position: Vector3,gun_rotation: Vector3)->void:
    var gun: Node3D=parts["gun"] as Node3D
    gun.position=gun_position
    gun.rotation=gun_rotation
    for edit in edits:
        var row: Dictionary=edit["row"]
        var arm: Node3D=row["arm"] as Node3D
        var palm: MeshInstance3D=row["palm"] as MeshInstance3D
        var forearm: MeshInstance3D=row["forearm"] as MeshInstance3D
        arm.quaternion=edit["rotation"]
        if palm.get_parent()!=gun:
            palm.get_parent().remove_child(palm)
            gun.add_child(palm)
        palm.position=edit["target"]
        palm.rotation=Vector3.ZERO
        forearm.transform=edit["forearm"]

static func apply(model: Node3D)->bool:
    var parts: Dictionary=_parts(model)
    if parts.is_empty() or model.has_meta(FLAG):
        return false
    var rotation:=Vector3(deg_to_rad(-6.0),deg_to_rad(96.0),0)
    var edits: Array[Dictionary]=_solve(parts,COMPACT_GUN,rotation)
    if edits.size()!=2:
        return false
    _install(parts,edits,COMPACT_GUN,rotation)
    model.set_meta(FLAG,true)
    return true

static func pose(model: Node3D,kind: String,progress: float,heading: Vector2i=Vector2i(0,-1))->bool:
    if not is_finite(progress) or progress<0.0 or progress>1.0 or kind not in ["idle","move","aim","attack","capture","work","repair","damage","damaged","hit_bullet","hit_explosive"]:
        return false
    var parts: Dictionary=_parts(model)
    if parts.is_empty() or not model.has_meta(FLAG) or not Models.pose_model("line",model,kind,progress,heading):
        return false
    var gun: Node3D=parts["gun"] as Node3D
    var position: Vector3=gun.position-REST_GUN+COMPACT_GUN
    var rotation: Vector3=gun.rotation
    rotation.y=deg_to_rad(96.0)
    var edits: Array[Dictionary]=_solve(parts,position,rotation)
    if edits.size()!=2:
        return false
    _install(parts,edits,position,rotation)
    return true
