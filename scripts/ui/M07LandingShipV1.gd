extends RefCounted
class_name TarvokaM07LandingShipV1

# Original M07 visual-only candidate. -Z bow, +Z stern.
# All dimensions are game-space artistic proportions, not ship specifications.
# No transport capacity, rules, weapon or battle state lives here.
const Style = preload("res://scripts/ui/VisualStyle.gd")
const STEEL := Color("#71828c")
const DECK := Color("#46545d")
const DARK := Color("#25343e")
const GLASS := Color("#315e72")
const RAMP := Color("#7b898d")
const ACCENT := Color("#d2ad58")

static func _mat(color: Color, roughness: float, metallic: float=0.15) -> StandardMaterial3D:
    var mat := StandardMaterial3D.new()
    mat.albedo_color = color
    mat.roughness = roughness
    mat.metallic = metallic
    return mat

static func _mesh(parent: Node3D, label: String, shape: Mesh, material: Material, pos: Vector3) -> MeshInstance3D:
    var node := MeshInstance3D.new()
    node.name = label
    node.mesh = shape
    node.material_override = material
    node.position = pos
    parent.add_child(node)
    return node

static func _box(parent: Node3D, label: String, pos: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
    var shape := BoxMesh.new()
    shape.size = size
    return _mesh(parent,label,shape,material,pos)

static func _cylinder(parent: Node3D, label: String, pos: Vector3, radius: float, length: float, sides: int, material: Material) -> MeshInstance3D:
    var shape := CylinderMesh.new()
    shape.top_radius = radius
    shape.bottom_radius = radius
    shape.height = length
    shape.radial_segments = sides
    shape.rings = 0
    return _mesh(parent,label,shape,material,pos)

static func _group(parent: Node3D, label: String, pos: Vector3=Vector3.ZERO) -> Node3D:
    var node := Node3D.new()
    node.name = label
    node.position = pos
    parent.add_child(node)
    return node

static func _face(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward: Vector3) -> void:
    # Godot uses clockwise front faces. Keep every hull facet facing out.
    if (b-a).cross(c-a).dot(outward)>0.0:
        tool.add_vertex(a)
        tool.add_vertex(c)
        tool.add_vertex(b)
    else:
        tool.add_vertex(a)
        tool.add_vertex(b)
        tool.add_vertex(c)

static func _hull_ring(z: float, w: float, low: float, high: float) -> PackedVector3Array:
    return PackedVector3Array([
        Vector3(-w*0.73,low,z),Vector3(w*0.73,low,z),
        Vector3(w,low+0.10,z),Vector3(w,high-0.065,z),
        Vector3(w*0.90,high,z),Vector3(-w*0.90,high,z),
        Vector3(-w,high-0.065,z),Vector3(-w,low+0.10,z)])

static func _hull(parent: Node3D, material: Material) -> MeshInstance3D:
    # Closed beveled cross sections: broad bow, shallow bilge, tapered stern.
    var rings: Array[PackedVector3Array] = [
        _hull_ring(-1.56,0.61,0.12,0.46),
        _hull_ring(-1.26,0.83,-0.03,0.46),
        _hull_ring(-0.65,0.92,-0.12,0.46),
        _hull_ring(0.66,0.92,-0.12,0.46),
        _hull_ring(1.35,0.78,-0.06,0.46),
        _hull_ring(1.56,0.64,0.04,0.46)]
    var tool := SurfaceTool.new()
    tool.begin(Mesh.PRIMITIVE_TRIANGLES)
    tool.set_smooth_group(-1)
    for i in range(rings.size()-1):
        for j in range(8):
            var k: int = (j+1)%8
            var a: Vector3 = rings[i][j]
            var b: Vector3 = rings[i][k]
            var c: Vector3 = rings[i+1][k]
            var d: Vector3 = rings[i+1][j]
            var mid: Vector3 = (a+b+c+d)*0.25
            var outward := Vector3(mid.x,mid.y-0.22,0)
            _face(tool,a,b,c,outward)
            _face(tool,a,c,d,outward)
    for i in [0,rings.size()-1]:
        var ring: PackedVector3Array = rings[i]
        var outward := Vector3(0,0,-1 if i==0 else 1)
        for j in range(1,7):
            _face(tool,ring[0],ring[j],ring[j+1],outward)
    tool.generate_normals()
    return _mesh(parent,"CascoBiselado",tool.commit(),material,Vector3.ZERO)

static func build(faction: int=-1, detail: int=8) -> Node3D:
    var root := Node3D.new()
    root.name = "Modelo3D_M07"
    root.set_meta("m07_art_revision","1.0")
    root.set_meta("m07_lod",detail)
    var hull := _group(root,"Buque")
    var paint: Color = Style.faction_color(faction) if faction>=0 else STEEL
    var steel := _mat(STEEL,0.68,0.24)
    var deck := _mat(DECK,0.88)
    var dark := _mat(DARK,0.76)
    var painted := _mat(paint,0.63,0.22)
    var glass := _mat(GLASS,0.28,0.38)
    var ramp_mat := _mat(RAMP,0.83)
    var accent := _mat(ACCENT,0.75)
    _hull(hull,steel)
    _box(hull,"CubiertaCarga",Vector3(0,0.48,-0.32),Vector3(1.24,0.055,2.12),deck)
    for side in [-1,1]:
        var sign: float = float(side)
        _box(hull,"Borda_%d"%side,Vector3(sign*0.76,0.62,-0.30),Vector3(0.18,0.31,2.13),steel)
        _box(hull,"BandaFaccion_%d"%side,Vector3(sign*0.856,0.64,-0.30),Vector3(0.018,0.10,1.84),painted)
        _box(hull,"Pasillo_%d"%side,Vector3(sign*0.64,0.51,-0.28),Vector3(0.13,0.045,2.00),dark)
        _box(hull,"GuiaCarga_%d"%side,Vector3(sign*0.51,0.518,-0.29),Vector3(0.025,0.018,1.91),accent)
        _box(hull,"HombroProa_%d"%side,Vector3(sign*0.62,0.62,-1.40),Vector3(0.18,0.31,0.30),steel)
    # Bridge and service deck leave the forward hold clearly unobstructed.
    _box(hull,"BloquePopa",Vector3(0,0.69,1.01),Vector3(1.35,0.46,0.92),steel)
    _box(hull,"Puente",Vector3(0.13,1.09,1.01),Vector3(0.88,0.37,0.63),painted)
    _box(hull,"TechoPuente",Vector3(0.13,1.31,1.01),Vector3(0.95,0.09,0.70),steel)
    for n in range(3):
        _box(hull,"CristalFrontal_%d"%n,Vector3(-0.15+0.28*n,1.12,0.688),Vector3(0.23,0.16,0.018),glass)
    for side in [-1,1]:
        _box(hull,"CristalLateral_%d"%side,Vector3(0.13+float(side)*0.446,1.12,1.0),Vector3(0.018,0.16,0.42),glass)
    _box(hull,"EscotillaServicio",Vector3(-0.53,0.94,1.10),Vector3(0.24,0.06,0.39),dark)
    _cylinder(hull,"Mastil",Vector3(0.13,1.48,1.06),0.045,0.29,8,dark)
    var radar := _group(hull,"Radar",Vector3(0.13,1.64,1.06))
    _box(radar,"Antena",Vector3.ZERO,Vector3(0.37,0.07,0.10),steel)
    _box(radar,"Panel",Vector3(0,0,-0.057),Vector3(0.32,0.052,0.014),dark)
    # Real hinge at the deck edge; plate rotates as one rigid mesh group.
    var gate := _group(hull,"Rampa",Vector3(0,0.465,-1.56))
    _box(gate,"Plataforma",Vector3(0,0,-0.34),Vector3(1.16,0.085,0.68),ramp_mat)
    for side in [-1,1]:
        _box(gate,"Refuerzo_%d"%side,Vector3(float(side)*0.52,0.055,-0.34),Vector3(0.07,0.055,0.66),steel)
    if detail>=8:
        for n in range(5):
            _box(gate,"Travesano_%d"%n,Vector3(0,0.05,-0.10-0.12*n),Vector3(0.95,0.025,0.035),dark)
        for side in [-1,1]:
            for n in range(3 if detail<13 else 5):
                var z: float = -1.08+1.60*float(n)/float(2 if detail<13 else 4)
                _box(hull,"Registro_%d_%d"%[side,n],Vector3(float(side)*0.865,0.47,z),Vector3(0.018,0.12,0.20),dark)
        for n in range(2):
            _box(hull,"Ventilacion_%d"%n,Vector3(-0.48,0.99,0.82+0.28*n),Vector3(0.19,0.10,0.20),steel)
    for side in [-1,1]:
        var hub := _group(hull,"Propulsor_%d"%side,Vector3(float(side)*0.37,0.06,1.62))
        var axle := _cylinder(hub,"Eje",Vector3.ZERO,0.065,0.16,8,dark)
        axle.rotation.x=PI*0.5
        for n in range(3):
            var blade := _box(hub,"Pala_%d"%n,Vector3.ZERO,Vector3(0.08,0.31,0.038),steel)
            blade.rotation.z=TAU*float(n)/3.0
    var wake := _group(root,"Estela")
    for side in [-1,1]:
        var foam := _box(wake,"Espuma_%d"%side,Vector3(float(side)*0.40,0.075,1.83),Vector3(0.18,0.022,0.48),_mat(Color("#b0d0d4"),0.94))
        foam.rotation.y=float(side)*0.18
    pose(root,"idle",0.0)
    return root

static func pose(root: Node3D, action: String, phase: float) -> bool:
    if root==null or not root.has_meta("m07_art_revision") or not is_finite(phase):
        return false
    if action not in ["idle","move","deploy","recover"]:
        return false
    var t: float=clampf(phase,0.0,1.0)
    var hull := root.get_node("Buque") as Node3D
    var ramp := hull.get_node("Rampa") as Node3D
    var deployment: float = t if action=="deploy" else 1.0-t if action=="recover" else 0.0
    ramp.rotation.x=lerpf(PI*0.5,0.0,smoothstep(0.0,1.0,deployment))
    (hull.get_node("Radar") as Node3D).rotation.y=TAU*t
    for side in [-1,1]:
        (hull.get_node("Propulsor_%d"%side) as Node3D).rotation.z=float(side)*TAU*t if action=="move" else 0.0
    (root.get_node("Estela") as Node3D).visible=action=="move" and t>0.0 and t<1.0
    root.set_meta("m07_ramp_phase",deployment)
    return true
