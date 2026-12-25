extends RefCounted
class_name TarvokaCampaignPublicProps3D

# Visual-only mission objects. Never insert these into field.units, the
# tactical roster, save data or the generic battle action controllers.
# Every item is passed by the mission's existing public presentation.
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const KINDS := ["rubble","convoy","civilians"]
static var _materials: Dictionary = {}
static var _meshes: Dictionary = {}

static func _material(color: Color, roughness: float = 0.84) -> StandardMaterial3D:
    var key: String = color.to_html()+":"+str(roughness)
    if not _materials.has(key):
        var material := StandardMaterial3D.new()
        material.albedo_color = color
        material.roughness = roughness
        _materials[key] = material
    return _materials[key] as StandardMaterial3D

static func _box(parent: Node3D, name: String, position: Vector3, extent: Vector3, color: Color, roughness: float = 0.84) -> MeshInstance3D:
    var key: String = "box:"+str(extent)
    if not _meshes.has(key):
        var mesh := BoxMesh.new()
        mesh.size = extent
        _meshes[key] = mesh
    var node := MeshInstance3D.new()
    node.name = name
    node.mesh = _meshes[key] as Mesh
    node.material_override = _material(color,roughness)
    node.position = position
    parent.add_child(node)
    return node

static func _round(parent: Node3D, name: String, position: Vector3, radius: float, height: float, color: Color, segments: int, horizontal: bool = false) -> MeshInstance3D:
    var key: String = "cylinder:"+str(radius)+":"+str(height)+":"+str(segments)
    if not _meshes.has(key):
        var mesh := CylinderMesh.new()
        mesh.top_radius = radius
        mesh.bottom_radius = radius
        mesh.height = height
        mesh.radial_segments = segments
        _meshes[key] = mesh
    var node := MeshInstance3D.new()
    node.name = name
    node.mesh = _meshes[key] as Mesh
    node.material_override = _material(color)
    node.position = position
    if horizontal:
        node.rotation.z = PI*0.5
    parent.add_child(node)
    return node

static func _rubble(root: Node3D, quality: bool) -> void:
    # A low, broad obstruction, never an extra impassable gameplay tile.
    var stone := Color("#796f62")
    var debris := Color("#a1957e")
    var slabs: int = 7 if quality else 4
    for i in range(slabs):
        var angle: float = float(i)*2.399963
        var distance: float = 0.13+float(i%3)*0.19
        var position := Vector3(cos(angle)*distance,0.09+float(i%2)*0.04,sin(angle)*distance)
        var block := _box(root,"Fragmento%d"%i,position,Vector3(0.42,0.18+float(i%3)*0.07,0.35),stone.lerp(debris,float(i%3)*0.24))
        block.rotation = Vector3(float(i%3)*0.12,angle,float(i%2)*0.19)
    var plank := _box(root,"Viga",Vector3(0.0,0.18,0.05),Vector3(1.24,0.11,0.15),Color("#72513c"))
    plank.rotation.y = 0.39
    if quality:
        for side in [-1,1]:
            _box(root,"Arista%d"%side,Vector3(side*0.38,0.15,-0.18),Vector3(0.14,0.10,0.48),Color("#b8a68b")).rotation.y = side*0.6

static func _convoy(root: Node3D, quality: bool) -> void:
    # Neutral civilian freight vehicle; no gun, faction emblem or armor.
    var cab := Color("#b9b8a3")
    var cargo := Color("#b1a483")
    var frame := Color("#343d40")
    var glass := Color("#456575")
    _box(root,"Chasis",Vector3(0,0.22,0),Vector3(0.72,0.14,1.62),frame)
    _box(root,"Cabina",Vector3(0,0.48,-0.57),Vector3(0.75,0.50,0.55),cab)
    _box(root,"Capo",Vector3(0,0.37,-0.89),Vector3(0.70,0.24,0.15),cab)
    _box(root,"Parabrisas",Vector3(0,0.58,-0.851),Vector3(0.57,0.22,0.025),glass,0.32)
    _box(root,"Caja",Vector3(0,0.50,0.29),Vector3(0.78,0.55,1.10),cargo)
    _box(root,"Techo",Vector3(0,0.79,0.29),Vector3(0.81,0.05,1.12),cargo.lightened(0.13))
    _box(root,"Parachoques",Vector3(0,0.22,-0.96),Vector3(0.81,0.09,0.10),frame)
    for side in [-1,1]:
        _box(root,"Ventana%d"%side,Vector3(side*0.381,0.59,-0.57),Vector3(0.025,0.20,0.30),glass,0.34)
        _box(root,"Faro%d"%side,Vector3(side*0.24,0.36,-0.97),Vector3(0.12,0.09,0.026),Color("#e9d9a4"))
        for axle in [-0.60,0.58]:
            var wheel := Vector3(side*0.39,0.19,axle)
            _round(root,"Rueda",wheel,0.19,0.13,Color("#25282a"),16 if quality else 10,true)
            if quality:
                _round(root,"Buje",wheel+Vector3(side*0.072,0,0),0.083,0.025,Color("#8f9793"),12,true)
        if quality:
            for i in range(3):
                _box(root,"Refuerzo",Vector3(side*0.399,0.5,-0.10+0.35*i),Vector3(0.035,0.48,0.05),cargo.darkened(0.17))
            _box(root,"Espejo",Vector3(side*0.48,0.57,-0.72),Vector3(0.10,0.11,0.04),frame)
    _box(root,"JuntaPuertas",Vector3(0,0.50,0.848),Vector3(0.023,0.50,0.024),frame)

static func _civilians(root: Node3D, quality: bool) -> void:
    # Symbolic group of three unarmed people, not a claim about headcount.
    # No uniforms, weapons or tactical faction coloring.
    var colors: Array[Color] = [Color("#7b968b"),Color("#c0a67c"),Color("#8c9ba6")]
    for i in range(3):
        var person := Node3D.new()
        person.name = "Civil%d"%i
        person.position = Vector3(float(i-1)*0.43,0,0.12 if i==1 else -0.12)
        root.add_child(person)
        var cloth: Color = colors[i]
        var skin := Color("#b9967e")
        _round(person,"Torso",Vector3(0,0.42,0),0.115,0.29,cloth,12 if quality else 8)
        var head := MeshInstance3D.new()
        var key: String = "head:"+str(quality)
        if not _meshes.has(key):
            var sphere := SphereMesh.new()
            sphere.radius = 0.085
            sphere.height = 0.17
            sphere.radial_segments = 12 if quality else 8
            sphere.rings = 6 if quality else 4
            _meshes[key] = sphere
        head.name = "Cabeza"
        head.mesh = _meshes[key] as Mesh
        head.material_override = _material(skin)
        head.position.y = 0.66
        person.add_child(head)
        for side in [-1,1]:
            _round(person,"Pierna",Vector3(side*0.06,0.16,0),0.048,0.28,Color("#4d5359"),8)
            _round(person,"Brazo",Vector3(side*0.135,0.39,0),0.035,0.25,cloth,8).rotation.z = side*0.12
            if quality:
                _box(person,"Zapato",Vector3(side*0.06,0.035,-0.026),Vector3(0.09,0.07,0.16),Color("#343637"))

static func build(parent: Node3D, cells: Dictionary, props: Array, quality: bool) -> int:
    var count := 0
    for item in props:
        if not item is Dictionary:
            continue
        var cell: Variant = item.get("cell")
        var kind: String = str(item.get("kind",""))
        if not cell is Vector2i or kind not in KINDS or not cells.has(cell):
            continue
        # Public mission knowledge may show a remembered objective label,
        # but a physical prop is only emitted on a currently visible tile.
        if not bool(cells[cell].get("visible",false)):
            continue
        var prop := Node3D.new()
        prop.name = "MissionProp%d"%count
        prop.position = Terrain.world_at(cell)+Vector3.UP*Terrain.model_surface_y(cells,cell)
        prop.set_meta("mission_prop_kind",kind)
        prop.set_meta("mission_prop_id",str(item.get("id","")))
        prop.set_meta("mission_prop_cell",cell)
        prop.set_meta("visual_only",true)
        match kind:
            "rubble": _rubble(prop,quality)
            "convoy": _convoy(prop,quality)
            "civilians": _civilians(prop,quality)
        parent.add_child(prop)
        count += 1
    return count

# Capture only roots that actually existed in the previous public scene.
# No raw mission, unseen actor or inferred route can enter this snapshot.
static func public_positions(parent: Node3D) -> Dictionary:
    var result: Dictionary = {}
    if not is_instance_valid(parent):
        return result
    for child in parent.get_children():
        if not child is Node3D:
            continue
        var id: String = str(child.get_meta("mission_prop_id",""))
        var kind: String = str(child.get_meta("mission_prop_kind",""))
        var cell: Variant = child.get_meta("mission_prop_cell",null)
        if not id.is_empty() and kind in ["convoy","civilians"] and cell is Vector2i:
            result[id] = {"kind":kind,"cell":cell}
    return result

static func animate_public_steps(parent: Node3D, cells: Dictionary, previous: Dictionary, battery: bool) -> void:
    if battery or not is_instance_valid(parent) or not parent.is_inside_tree():
        return
    for child in parent.get_children():
        if not child is Node3D:
            continue
        var id: String = str(child.get_meta("mission_prop_id",""))
        if not previous.has(id):
            continue
        var record: Dictionary = previous[id]
        if record.get("kind","")!=child.get_meta("mission_prop_kind",""):
            continue
        var origin: Vector2i = record["cell"]
        var destination: Vector2i = child.get_meta("mission_prop_cell")
        # Animate only a known single cardinal step between currently
        # visible ground cells. No invented travel paths or fog reveal.
        if absi(origin.x-destination.x)+absi(origin.y-destination.y)!=1:
            continue
        if not cells.has(origin) or not cells.has(destination):
            continue
        if not bool(cells[origin].get("visible",false)) or not bool(cells[destination].get("visible",false)):
            continue
        if cells[origin].get("kind")=="water" or cells[destination].get("kind")=="water":
            continue
        var actor: Node3D = child
        var end: Vector3 = actor.position
        actor.position = Terrain.world_at(origin)+Vector3.UP*Terrain.model_surface_y(cells,origin)
        actor.set_meta("mission_motion_origin",origin)
        actor.set_meta("mission_motion_active",true)
        var motion: Tween = actor.create_tween()
        motion.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
        motion.tween_property(actor,"position",end,0.36)
        motion.finished.connect(func():
            if is_instance_valid(actor):
                actor.position = end
                actor.set_meta("mission_motion_active",false))
