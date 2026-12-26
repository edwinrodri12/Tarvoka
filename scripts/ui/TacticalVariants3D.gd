extends RefCounted

# Inherit chassis and pose pivots, never mutate meshes/materials from the
# shared template. New equipment is cached as a small set of static batches.
const Models = preload("res://scripts/ui/UnitModels3D.gd")
const Cache = preload("res://scripts/ui/UnitModelTemplateCache.gd")
const Batcher = preload("res://scripts/ui/StaticMeshBatcher.gd")
const ROLES := ["bulwark","ifv","artillery","spg","sam"]
const STEEL := Color("#637582")
const EDGE := Color("#a9bac3")
const DARK := Color("#1e2a35")
const SIGHT := Color("#77d4da")
const SIGNAL := Color("#efab42")

static func apply(model:Node3D,role:String,faction:int)->Node3D:
    if not is_instance_valid(model) or role not in ROLES or model.has_meta("equipment_role"):
        return model
    var pivot:Node3D
    var kit:String=role
    match role:
        "bulwark":
            # Heavy infantry since 24-dic (Edwin: the barracks trains it).
            pivot=model.find_child("TorsoRig",true,false)
        "ifv":
            pivot=model.find_child("EstacionRemotaP06",true,false)
            if not pivot:
                pivot=model.find_child("P06V8_TorretaRemota",true,false)
        "artillery","spg":
            pivot=model.find_child("G11_ElevacionLanzador",true,false)
            if not pivot:
                pivot=model.find_child("CestaLanzacohetesElevada",true,false)
                kit+="_mobile"
        "sam":
            pivot=model.find_child("G13_ElevacionCanones",true,false)
    if not pivot:
        push_error("Missing equipment pivot for "+role)
        return model
    if role in ["artillery","spg","sam"]:
        # Keep the factory's pitch, yaw and chassis animation nodes intact.
        # The launcher salvo shows its own rockets and flashes while firing:
        # under a hidden parent they stay hidden on a gun or a missile rack.
        var retired:=Node3D.new()
        retired.name="ArmamentoRetirado"
        retired.hide()
        for child in pivot.get_children():
            if child is Node3D:
                pivot.remove_child(child)
                retired.add_child(child)
        pivot.add_child(retired)
    _mount(pivot,kit,faction)
    model.set_meta("equipment_role",role)
    return model

static func _mount(pivot:Node3D,kit:String,faction:int)->void:
    var module:=Cache.cached("variant/%s/%d"%[kit,faction],func()->Node3D:
        return _build(kit,Models.faction_paint_color(faction)))
    pivot.add_child(module)

static func _plate(parent:Node3D,pos:Vector3,size:Vector3,color:Color,angle:float=0)->void:
    var piece:=MeshInstance3D.new()
    piece.mesh=Models._patrol_beveled_box(size)
    piece.material_override=_material(color)
    piece.rotation_degrees.x=angle
    piece.position=pos
    parent.add_child(piece)

static var _materials:Dictionary={}
static func _material(color:Color)->StandardMaterial3D:
    if not _materials.has(color):
        var mat:=StandardMaterial3D.new()
        mat.albedo_color=color
        mat.metallic=0.32
        mat.roughness=0.58
        _materials[color]=mat
    return _materials[color]

# Barrel axis faces the same local -Z as the hull.
static func _tube(parent:Node3D,pos:Vector3,radius:float,length:float,color:Color,tip:float=-1.0)->void:
    var piece:=MeshInstance3D.new()
    var mesh:=CylinderMesh.new()
    mesh.top_radius=radius if tip<0 else tip
    mesh.bottom_radius=radius
    mesh.height=length
    mesh.radial_segments=12
    mesh.rings=0
    piece.mesh=mesh
    piece.material_override=_material(color)
    piece.rotation_degrees.x=-90
    piece.position=pos
    parent.add_child(piece)

static func _build(kit:String,paint:Color)->Node3D:
    var root:=Node3D.new()
    root.name="Equipo_"+kit
    match kit.trim_suffix("_mobile"):
        "bulwark":
            # Ballistic shield from shin to eyes, on the arm that does not
            # fire, plus heavy shoulder plates that read from above.
            var shield:=Node3D.new()
            shield.position=Vector3(-0.40,-0.30,-0.74)
            shield.rotation_degrees=Vector3(4,12,0)
            root.add_child(shield)
            _plate(shield,Vector3.ZERO,Vector3(0.80,1.62,0.08),STEEL)
            for side in [-1,1]:
                _plate(shield,Vector3(side*0.40,0,0.04),Vector3(0.09,1.62,0.15),EDGE)
            _plate(shield,Vector3(0,0.80,0.01),Vector3(0.80,0.09,0.13),EDGE)
            _plate(shield,Vector3(0,-0.80,0.01),Vector3(0.80,0.09,0.13),EDGE)
            _plate(shield,Vector3(0,0.50,-0.05),Vector3(0.54,0.20,0.05),DARK)
            _plate(shield,Vector3(0,0.50,-0.08),Vector3(0.45,0.11,0.02),SIGHT)
            _plate(shield,Vector3(0,-0.10,-0.06),Vector3(0.62,0.74,0.05),paint)
            _plate(shield,Vector3(0,-0.10,-0.09),Vector3(0.62,0.09,0.03),STEEL)
            for side in [-1,1]:
                _plate(root,Vector3(side*0.50,0.36,0),Vector3(0.36,0.13,0.50),STEEL)
                _plate(root,Vector3(side*0.50,0.43,0),Vector3(0.26,0.04,0.38),paint)
        "ifv":
            # Taller remote station with coaxial barrel, cheek pods and optics.
            _plate(root,Vector3(0,0.36,0),Vector3(0.73,0.42,0.75),STEEL)
            _plate(root,Vector3(0,0.57,0),Vector3(0.69,0.075,0.66),paint)
            _plate(root,Vector3(0.1,0.66,-0.15),Vector3(0.29,0.18,0.24),DARK)
            _plate(root,Vector3(0.1,0.68,-0.27),Vector3(0.21,0.09,0.035),SIGHT)
            _tube(root,Vector3(-0.02,0.28,-0.97),0.093,1.48,DARK)
            _tube(root,Vector3(-0.02,0.28,-0.69),0.132,0.77,STEEL)
            _tube(root,Vector3(-0.02,0.28,-1.64),0.12,0.16,EDGE)
            for side in [-1,1]:
                _plate(root,Vector3(side*0.49,0.34,-0.02),Vector3(0.31,0.32,0.96),DARK)
                _plate(root,Vector3(side*0.49,0.49,-0.04),Vector3(0.29,0.07,0.72),paint)
                _tube(root,Vector3(side*0.49,0.34,-0.52),0.12,0.065,EDGE)
                _tube(root,Vector3(side*0.49,0.34,-0.56),0.087,0.025,DARK)
        "artillery":
            _plate(root,Vector3(0,0,0),Vector3(1.3,0.39,0.75),STEEL)
            for side in [-1,1]:
                var x:float=side*0.39
                _tube(root,Vector3(x,0.13,-0.1),0.341,1.81,paint)
                for z in [-0.83,0.12,0.66]:
                    _tube(root,Vector3(x,0.13,z),0.37,0.115,DARK)
                _tube(root,Vector3(x,0.13,-1),0.36,0.13,EDGE)
                _tube(root,Vector3(x,0.13,-1.07),0.286,0.04,DARK)
                _tube(root,Vector3(x,0.13,-1.15),0.18,0.23,SIGNAL,0.022)
            root.rotation_degrees.x=64 if kit.ends_with("_mobile") else 19
        "spg":
            _plate(root,Vector3(0,0,0.11),Vector3(1.18,0.68,1.06),STEEL)
            _plate(root,Vector3(0,0.32,0.1),Vector3(1.11,0.14,0.97),paint)
            for side in [-1,1]:
                _plate(root,Vector3(side*0.57,0,0.08),Vector3(0.18,0.54,0.99),paint)
                _tube(root,Vector3(side*0.25,0.06,-0.63),0.093,0.78,EDGE)
            _tube(root,Vector3(0,0,-1.53),0.113,2.43,DARK)
            _tube(root,Vector3(0,0,-0.77),0.21,0.84,STEEL)
            _tube(root,Vector3(0,0,-1.68),0.16,0.46,paint)
            _plate(root,Vector3(0,0,-2.74),Vector3(0.37,0.29,0.43),STEEL)
            _tube(root,Vector3(0,0,-2.95),0.10,0.04,DARK)
            for z in [-2.8,-2.66]:
                _plate(root,Vector3(0,0,z),Vector3(0.385,0.16,0.07),DARK)
            root.rotation_degrees.x=49 if kit.ends_with("_mobile") else 4
        "sam":
            # Four elevated launch canisters on the existing radar vehicle.
            _plate(root,Vector3(0,0.12,0),Vector3(1.27,0.31,0.56),STEEL)
            for x in [-0.525,-0.175,0.175,0.525]:
                _tube(root,Vector3(x,0.31,-0.52),0.158,1.86,paint)
                for z in [-1.31,-0.47,0.34]:
                    _tube(root,Vector3(x,0.31,z),0.175,0.09,DARK)
                _tube(root,Vector3(x,0.31,-1.45),0.16,0.1,EDGE)
                _tube(root,Vector3(x,0.31,-1.59),0.126,0.21,SIGNAL,0.02)
            root.rotation_degrees.x=39
    Batcher.batch(root)
    return root
