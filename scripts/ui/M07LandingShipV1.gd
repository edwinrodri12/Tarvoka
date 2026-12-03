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
const HULL_LOWER := Color("#34434e")
const SIDE_Z := [-1.36,-1.05,-0.65,0.66,0.765]
const SIDE_X := [0.70,0.80,0.85,0.85,0.82]
# Access panels must be fitted on one flat hull section, not folded over chines.
const HATCH_CENTERS := [-1.205,-0.85,-0.45,0.02,0.48]
const HATCH_HALF_WIDTH: float=0.10

# Meshes contain only immutable geometry. Node transforms, visibility and
# material overrides remain per instance; no faction or damage in cache keys.
static var _boxes: Dictionary={}
static var _cylinders: Dictionary={}
static var _solids: Dictionary={}
static var _plumes: Dictionary={}
static var _hull_mesh: ArrayMesh
static var _effect_meshes: Dictionary={}
static var _wake_meshes: Dictionary={}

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
    var shape: BoxMesh=_boxes.get(size) as BoxMesh
    if shape==null:
        shape=BoxMesh.new()
        shape.size=size
        _boxes[size]=shape
    return _mesh(parent,label,shape,material,pos)

static func _cylinder(parent: Node3D, label: String, pos: Vector3, radius: float, length: float, sides: int, material: Material) -> MeshInstance3D:
    var key:=Vector3(radius,length,float(sides))
    var shape: CylinderMesh=_cylinders.get(key) as CylinderMesh
    if shape==null:
        shape=CylinderMesh.new()
        shape.top_radius=radius
        shape.bottom_radius=radius
        shape.height=length
        shape.radial_segments=sides
        shape.rings=0
        _cylinders[key]=shape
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

static func _hull_face(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward: Vector3) -> void:
    # Continuous lower-hull finish, including bow/stern caps. Vertex color
    # avoids another overlapping hull mesh and additional material surface.
    # Avoid a ternary array literal: Godot 4.3 returns an untyped Array
    # here at runtime, even when all three elements are Vector3.
    if (b-a).cross(c-a).dot(outward)>0.0:
        _hull_vertex(tool,a)
        _hull_vertex(tool,c)
        _hull_vertex(tool,b)
    else:
        _hull_vertex(tool,a)
        _hull_vertex(tool,b)
        _hull_vertex(tool,c)

static func _hull_vertex(tool: SurfaceTool,v: Vector3) -> void:
    tool.set_color(HULL_LOWER.lerp(STEEL,smoothstep(0.015,0.28,v.y)))
    tool.add_vertex(v)

static func _hull(parent: Node3D, material: Material) -> MeshInstance3D:
    # Closed beveled cross sections: broad bow, shallow bilge, tapered stern.
    if _hull_mesh!=null:
        return _mesh(parent,"CascoBiselado",_hull_mesh,material,Vector3.ZERO)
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
            _hull_face(tool,a,b,c,outward)
            _hull_face(tool,a,c,d,outward)
    for i in [0,rings.size()-1]:
        var ring: PackedVector3Array = rings[i]
        var outward := Vector3(0,0,-1 if i==0 else 1)
        for j in range(1,7):
            _hull_face(tool,ring[0],ring[j],ring[j+1],outward)
    tool.generate_normals()
    var generated: ArrayMesh=tool.commit()
    # Do not poison all subsequent faction/LOD builds with an empty resource.
    if generated.get_surface_count()==1 and generated.get_faces().size()==276:
        _hull_mesh=generated
    else:
        push_error("M07 hull generation failed: expected one surface and 92 triangles")
    return _mesh(parent,"CascoBiselado",generated,material,Vector3.ZERO)

static func side_outer(z: float) -> float:
    if z<=SIDE_Z[0]:
        return SIDE_X[0]
    for i in range(1,SIDE_Z.size()):
        if z<=SIDE_Z[i]:
            return lerpf(SIDE_X[i-1],SIDE_X[i],inverse_lerp(SIDE_Z[i-1],SIDE_Z[i],z))
    return SIDE_X[SIDE_X.size()-1]

# Watertight tapered sidewall, paint band and top cap use one common
# profile; no straight panels floating away from the narrowed bow.
static func _side_band(parent: Node3D, label: String, side: int, y: float, height: float,
        thickness: float, offset: float, material: Material,
        z_start: float=-1.36,z_end: float=0.765) -> MeshInstance3D:
    var origin:=Vector3(float(side)*0.76,y,0.0)
    var key: String="band:%d:%.9f:%.9f:%.9f:%.9f:%.9f"%[side,height,thickness,offset,z_start,z_end]
    if _solids.has(key):
        return _mesh(parent,label,_solids[key] as Mesh,material,origin)
    var stations: Array[float]=[z_start]
    for station in SIDE_Z:
        var z: float=float(station)
        if z>z_start and z<z_end:
            stations.append(z)
    stations.append(z_end)
    var rings: Array[PackedVector3Array]=[]
    for z in stations:
        var outer: float=float(side)*(side_outer(z)+offset)-origin.x
        var inner: float=outer-float(side)*thickness
        rings.append(PackedVector3Array([
            Vector3(inner,-height*0.5,z),Vector3(outer,-height*0.5,z),
            Vector3(outer,height*0.5,z),Vector3(inner,height*0.5,z)]))
    var tool:=SurfaceTool.new()
    tool.begin(Mesh.PRIMITIVE_TRIANGLES)
    tool.set_smooth_group(-1)
    var normals: Array[Vector3]=[Vector3.DOWN,Vector3(float(side),0,0),Vector3.UP,Vector3(-float(side),0,0)]
    for i in range(rings.size()-1):
        for j in range(4):
            var k: int=(j+1)%4
            _face(tool,rings[i][j],rings[i][k],rings[i+1][k],normals[j])
            _face(tool,rings[i][j],rings[i+1][k],rings[i+1][j],normals[j])
    for i in [0,rings.size()-1]:
        var cap: Vector3=Vector3(0,0,-1 if i==0 else 1)
        _face(tool,rings[i][0],rings[i][1],rings[i][2],cap)
        _face(tool,rings[i][0],rings[i][2],rings[i][3],cap)
    tool.generate_normals()
    var mesh: ArrayMesh=tool.commit()
    _solids[key]=mesh
    return _mesh(parent,label,mesh,material,origin)

# Solid chamfered superstructure with planar glazing attachment surfaces.
static func _chamfered(parent: Node3D, label: String, pos: Vector3, size: Vector3, cut: float, material: Material) -> MeshInstance3D:
    var key: String="chamfer:%.9f:%.9f:%.9f:%.9f"%[size.x,size.y,size.z,cut]
    if _solids.has(key):
        return _mesh(parent,label,_solids[key] as Mesh,material,pos)
    var x: float=size.x*0.5
    var z: float=size.z*0.5
    var y: float=size.y*0.5
    var c: float=minf(cut,minf(x,z)*0.45)
    var outline: PackedVector2Array=PackedVector2Array([
        Vector2(-x+c,-z),Vector2(x-c,-z),Vector2(x,-z+c),Vector2(x,z-c),
        Vector2(x-c,z),Vector2(-x+c,z),Vector2(-x,z-c),Vector2(-x,-z+c)])
    var lo:=PackedVector3Array()
    var hi:=PackedVector3Array()
    for v in outline:
        lo.append(Vector3(v.x,-y,v.y))
        hi.append(Vector3(v.x,y,v.y))
    var tool:=SurfaceTool.new()
    tool.begin(Mesh.PRIMITIVE_TRIANGLES)
    tool.set_smooth_group(-1)
    for i in range(8):
        var j: int=(i+1)%8
        var outward: Vector3=(lo[i]+lo[j]+hi[i]+hi[j])*0.25
        _face(tool,lo[i],lo[j],hi[j],outward)
        _face(tool,lo[i],hi[j],hi[i],outward)
    for i in range(1,7):
        _face(tool,lo[0],lo[i],lo[i+1],Vector3.DOWN)
        _face(tool,hi[0],hi[i],hi[i+1],Vector3.UP)
    tool.generate_normals()
    var mesh: ArrayMesh=tool.commit()
    _solids[key]=mesh
    return _mesh(parent,label,mesh,material,pos)

static var _deck_finish: ImageTexture

static func _deck_surface() -> ImageTexture:
    # Small repeatable neutral anti-slip finish, shared across all factions.
    if _deck_finish!=null:
        return _deck_finish
    var image:=Image.create(64,64,false,Image.FORMAT_RGB8)
    for y in range(64):
        for x in range(64):
            var stripe: int=posmod(x+4*floori(float(y)/8.0),8)
            var raised: bool=(stripe in [1,2]) and posmod(y,8) in [2,3,4,5]
            var shade: float=0.96 if raised else 0.82
            image.set_pixel(x,y,Color(shade,shade,shade))
    image.generate_mipmaps()
    _deck_finish=ImageTexture.create_from_image(image)
    return _deck_finish

static func build(faction: int=-1, detail: int=8) -> Node3D:
    var root := Node3D.new()
    root.name = "Modelo3D_M07"
    root.set_meta("m07_art_revision","1.5")
    root.set_meta("m07_lod",detail)
    var hull := _group(root,"Buque")
    var paint: Color = Style.faction_color(faction) if faction>=0 and faction<Style.FACTIONS.size() else STEEL
    var steel := _mat(STEEL,0.68,0.24)
    var deck := _mat(DECK,0.88)
    var dark := _mat(DARK,0.76)
    var painted := _mat(paint,0.63,0.22)
    var glass := _mat(GLASS,0.28,0.38)
    var ramp_mat := _mat(RAMP,0.83)
    var accent := _mat(ACCENT,0.75)
    if detail>=8:
        for mat in [deck,ramp_mat]:
            mat.albedo_texture=_deck_surface()
            mat.uv1_triplanar=true
            mat.uv1_scale=Vector3(3.0,3.0,3.0)
            mat.uv1_triplanar_sharpness=6.0
    var hull_mat:=_mat(Color.WHITE,0.72,0.24)
    hull_mat.vertex_color_use_as_albedo=true
    _hull(hull,hull_mat)
    _box(hull,"CubiertaCarga",Vector3(0,0.48,-0.40),Vector3(1.08,0.055,2.32),deck)
    for side in [-1,1]:
        var sign: float = float(side)
        _side_band(hull,"Borda_%d"%side,side,0.61,0.33,0.18,0.0,steel)
        _side_band(hull,"BandaFaccion_%d"%side,side,0.655,0.13,0.018,0.010,painted)
        _box(hull,"Pasillo_%d"%side,Vector3(sign*0.61,0.51,-0.22),Vector3(0.14,0.045,1.80),dark)
        _box(hull,"GuiaCarga_%d"%side,Vector3(sign*0.51,0.514,-0.29),Vector3(0.025,0.018,1.91),accent)
        _box(hull,"HombroProa_%d"%side,Vector3(sign*0.62,0.61,-1.40),Vector3(0.18,0.33,0.30),steel)
    # Bridge and service deck leave the forward hold clearly unobstructed.
    _chamfered(hull,"BloquePopa",Vector3(0,0.685,1.01),Vector3(1.35,0.47,0.92),0.075,steel)
    _chamfered(hull,"Puente",Vector3(0.13,1.09,1.01),Vector3(0.88,0.37,0.63),0.045,painted)
    _chamfered(hull,"TechoPuente",Vector3(0.13,1.31,1.01),Vector3(0.95,0.09,0.70),0.055,steel)
    for n in range(3):
        _box(hull,"CristalFrontal_%d"%n,Vector3(-0.13+0.26*n,1.12,0.688),Vector3(0.22,0.16,0.018),glass)
    for side in [-1,1]:
        _box(hull,"CristalLateral_%d"%side,Vector3(0.13+float(side)*0.446,1.12,1.0),Vector3(0.018,0.16,0.42),glass)
        _box(hull,"CristalPopa_%d"%side,Vector3(0.13+float(side)*0.14,1.12,1.332),Vector3(0.22,0.16,0.018),glass)
    _box(hull,"EscotillaServicio",Vector3(-0.53,0.94,1.10),Vector3(0.24,0.06,0.39),dark)
    _cylinder(hull,"Mastil",Vector3(0.13,1.48,1.06),0.045,0.29,8,dark)
    var radar := _group(hull,"Radar",Vector3(0.13,1.64,1.06))
    _box(radar,"Antena",Vector3.ZERO,Vector3(0.37,0.07,0.10),steel)
    _box(radar,"Panel",Vector3(0,0,-0.057),Vector3(0.32,0.052,0.014),dark)
    # Real hinge at the deck edge; plate rotates as one rigid mesh group.
    var gate := _group(hull,"Rampa",Vector3(0,0.465,-1.56))
    _box(gate,"Plataforma",Vector3(0,0,-0.34),Vector3(1.08,0.085,0.68),ramp_mat)
    _box(gate,"IdentidadProa",Vector3(0,-0.048,-0.34),Vector3(0.82,0.014,0.31),painted)
    for side in [-1,1]:
        _box(gate,"Refuerzo_%d"%side,Vector3(float(side)*0.49,0.055,-0.34),Vector3(0.07,0.055,0.66),steel)
    # Fixed hinge barrels straddle the plate; they never rotate with it.
    for side in [-1,1]:
        var hinge := _cylinder(hull,"Bisagra_%d"%side,Vector3(float(side)*0.545,0.465,-1.56),0.055,0.13,8,dark)
        hinge.rotation.z=PI*0.5
    if detail>=8:
        for n in range(5):
            _box(gate,"Travesano_%d"%n,Vector3(0,0.05,-0.10-0.12*n),Vector3(0.86,0.025,0.035),dark)
        for side in [-1,1]:
            for n in range(3 if detail<13 else 5):
                var z: float=HATCH_CENTERS[n*2 if detail<13 else n]
                _side_band(hull,"Registro_%d_%d"%[side,n],side,0.54,0.12,0.018,0.004,dark,z-HATCH_HALF_WIDTH,z+HATCH_HALF_WIDTH)
        for n in range(2):
            _box(hull,"Ventilacion_%d"%n,Vector3(-0.48,0.965,0.82+0.28*n),Vector3(0.19,0.10,0.20),steel)
    if detail>=13:
        for side in [-1,1]:
            var sign: float=float(side)
            _side_band(hull,"RemateBorda_%d"%side,side,0.782,0.025,0.16,-0.010,dark)
            for i in range(3):
                var z: float=-1.04+0.72*i
                _box(hull,"PuntoAmarre_%d_%d"%[side,i],Vector3(sign*(side_outer(z)-0.09),0.81,z),Vector3(0.09,0.04,0.07),steel)
        _box(hull,"MarcoServicio",Vector3(-0.36,0.70,0.544),Vector3(0.31,0.32,0.025),dark)
        _box(hull,"PuertaServicio",Vector3(-0.36,0.70,0.528),Vector3(0.25,0.26,0.018),steel)
        _box(hull,"ManijaServicio",Vector3(-0.28,0.70,0.514),Vector3(0.035,0.022,0.016),accent)
        for side in [-1,1]:
            var mount:=_cylinder(hull,"AntenaBase_%d"%side,Vector3(0.13+float(side)*0.32,1.363,1.22),0.036,0.035,8,dark)
            _cylinder(hull,"AntenaRadio_%d"%side,mount.position+Vector3(0,0.115,0),0.012,0.22,6,steel)
    for side in [-1,1]:
        var hub := _group(hull,"Propulsor_%d"%side,Vector3(float(side)*0.37,0.06,1.62))
        var housing := _cylinder(hub,"Soporte",Vector3(0,0,-0.085),0.10,0.14,8,dark)
        housing.rotation.x=PI*0.5
        var rotor := _group(hub,"Rotor",Vector3(0,0,0.035))
        var axle := _cylinder(rotor,"Eje",Vector3.ZERO,0.065,0.16,8,dark)
        axle.rotation.x=PI*0.5
        for n in range(3):
            var angle: float=TAU*float(n)/3.0
            var blade := _box(rotor,"Pala_%d"%n,Vector3(-sin(angle)*0.105,cos(angle)*0.105,0),Vector3(0.075,0.18,0.038),steel)
            blade.rotation.z=angle
    var wake := _group(root,"Estela",Vector3(0,0,1.60))
    var foam_mat:=_mat(Color.WHITE,0.94,0.0)
    foam_mat.vertex_color_use_as_albedo=true
    for side in [-1,1]:
        _wake_strip(wake,side,foam_mat)
    _build_damage(hull,detail)
    _build_impacts(hull,detail)
    set_damage(root,0)
    pose(root,"idle",0.0)
    return root

# Tapered curved water-surface ribbon with a restrained color gradient.
# Two shared-material meshes, no particle system or alpha sorting.
static func _wake_strip(parent: Node3D, side: int, material: Material) -> void:
    if _wake_meshes.has(side):
        _mesh(parent,"Espuma_%d"%side,_wake_meshes[side] as Mesh,material,Vector3.ZERO)
        return
    var tool:=SurfaceTool.new()
    tool.begin(Mesh.PRIMITIVE_TRIANGLES)
    var centers: Array[float]=[0.37,0.40,0.46,0.55,0.65]
    var widths: Array[float]=[0.025,0.085,0.095,0.058,0.012]
    var lengths: Array[float]=[0.0,0.13,0.31,0.53,0.75]
    var colors: Array[Color]=[Color("#d2e7e9"),Color("#c6dfe2"),Color("#9fbfc8"),Color("#6f929e"),Color("#527985")]
    for i in range(lengths.size()-1):
        var a:=Vector3(float(side)*centers[i]-widths[i],0.075,lengths[i])
        var b:=Vector3(float(side)*centers[i]+widths[i],0.075,lengths[i])
        var c:=Vector3(float(side)*centers[i+1]+widths[i+1],0.075,lengths[i+1])
        var d:=Vector3(float(side)*centers[i+1]-widths[i+1],0.075,lengths[i+1])
        # Clockwise when viewed from above.
        for item in [[a,colors[i]],[b,colors[i]],[c,colors[i+1]],[a,colors[i]],[c,colors[i+1]],[d,colors[i+1]]]:
            tool.set_color(item[1])
            tool.add_vertex(item[0])
    tool.generate_normals()
    var mesh: ArrayMesh=tool.commit()
    _wake_meshes[side]=mesh
    _mesh(parent,"Espuma_%d"%side,mesh,material,Vector3.ZERO)

static func pose(root: Node3D, action: String, phase: float) -> bool:
    if root==null or not root.has_meta("m07_art_revision") or not is_finite(phase):
        return false
    if action not in ["idle","move","deploy","recover"]:
        return false
    if int(root.get_meta("m07_damage",0))==4:
        return false
    var t: float=clampf(phase,0.0,1.0)
    var hull := root.get_node("Buque") as Node3D
    var ramp := hull.get_node("Rampa") as Node3D
    var deployment: float = t if action=="deploy" else 1.0-t if action=="recover" else 0.0
    ramp.rotation.x=lerpf(PI*0.5,0.0,smoothstep(0.0,1.0,deployment))
    (hull.get_node("Radar") as Node3D).rotation.y=TAU*t
    for side in [-1,1]:
        (hull.get_node("Propulsor_%d/Rotor"%side) as Node3D).rotation.z=float(side)*TAU*t if action=="move" else 0.0
    var wake:=root.get_node("Estela") as Node3D
    # A cyclic navigation pose includes its endpoints; no one-frame wake flash.
    wake.visible=action=="move"
    wake.scale=Vector3(1.0+0.08*sin(TAU*t),1.0,1.0+0.15*sin(TAU*t)) if action=="move" else Vector3.ONE
    root.set_meta("m07_ramp_phase",deployment)
    return true


# V1.5: lobed, wind-curved smoke with an opaque charcoal-to-ash gradient.
# Same closed-ring topology and vertex budget; no texture, alpha or extra nodes.
static func _plume_mesh(sides: int) -> ArrayMesh:
    if _plumes.has(sides):
        return _plumes[sides] as ArrayMesh
    var heights: Array[float]=[0.0,0.10,0.24,0.40,0.58,0.78,0.94,1.05]
    var widths: Array[float]=[0.045,0.085,0.135,0.112,0.18,0.155,0.20,0.065]
    var rings: Array[PackedVector3Array]=[]
    var centers: Array[Vector3]=[]
    for i in range(heights.size()):
        var h: float=heights[i]
        var center:=Vector3(0.075*h+0.045*sin(6.0*h)*h,h,0.25*h*h)
        centers.append(center)
        var ring:=PackedVector3Array()
        for j in range(sides):
            var a: float=TAU*float(j)/float(sides)+0.12*sin(1.2*i)
            var radius: float=widths[i]*(1.0+0.18*sin(3.0*a+0.83*i)+0.08*cos(2.0*a-0.61*i))
            ring.append(center+Vector3(cos(a)*radius,0.0,sin(a)*radius))
        rings.append(ring)
    var tool:=SurfaceTool.new()
    tool.begin(Mesh.PRIMITIVE_TRIANGLES)
    tool.set_smooth_group(0)
    for i in range(rings.size()-1):
        for j in range(sides):
            var k: int=(j+1)%sides
            var a: Vector3=rings[i][j]
            var b: Vector3=rings[i][k]
            var c: Vector3=rings[i+1][k]
            var d: Vector3=rings[i+1][j]
            var outward: Vector3=(a+b+c+d-centers[i]*2.0-centers[i+1]*2.0)*0.25
            _plume_face(tool,a,b,c,outward)
            _plume_face(tool,a,c,d,outward)
    for i in [0,rings.size()-1]:
        for j in range(sides):
            _plume_face(tool,centers[i],rings[i][j],rings[i][(j+1)%sides],Vector3.DOWN if i==0 else Vector3.UP)
    tool.generate_normals()
    tool.index()
    var mesh: ArrayMesh=tool.commit()
    _plumes[sides]=mesh
    return mesh

static func _plume_vertex(tool: SurfaceTool,v: Vector3) -> void:
    var base: Color=Color("#30343a").lerp(Color("#737b83"),smoothstep(0.0,1.05,v.y))
    var variation: float=0.5+0.5*sin(10.0*v.x+7.0*v.z+12.0*v.y)
    tool.set_color(base.lerp(base.lightened(0.12),variation))
    tool.add_vertex(v)

static func _plume_face(tool: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,outward: Vector3) -> void:
    _plume_vertex(tool,a)
    if (b-a).cross(c-a).dot(outward)>0.0:
        _plume_vertex(tool,c)
        _plume_vertex(tool,b)
    else:
        _plume_vertex(tool,b)
        _plume_vertex(tool,c)

static func _effect_shape(key: String) -> Mesh:
    if _effect_meshes.has(key):
        return _effect_meshes[key] as Mesh
    var result: Mesh
    if key=="flame":
        var cone:=CylinderMesh.new()
        cone.top_radius=0.012
        cone.bottom_radius=0.08
        cone.height=0.25
        cone.radial_segments=6
        cone.rings=0
        result=cone
    else:
        var sphere:=SphereMesh.new()
        sphere.radius=0.15 if key=="core" else 0.12
        sphere.height=sphere.radius*2.0
        sphere.radial_segments=8 if key=="core" else 6
        sphere.rings=3 if key=="core" else 2
        result=sphere
    _effect_meshes[key]=result
    return result

static func _build_damage(hull: Node3D, detail: int) -> void:
    # Preallocated visual groups. No new mesh/material allocation per animation.
    var fx := _group(hull,"Dano")
    var scar := _mat(Color("#22282a"),0.96,0.0)
    var ember := _mat(Color("#d56b2c"),0.82,0.0)
    ember.emission_enabled=true
    ember.emission=Color("#f49a3f")
    ember.emission_energy_multiplier=0.75
    var smoke := _mat(Color.WHITE,0.99,0.0)
    smoke.vertex_color_use_as_albedo=true
    for side in [-1,1]:
        _box(fx,"Marca_%d"%side,Vector3(float(side)*0.86,0.64,0.12),Vector3(0.022,0.17,0.27),scar)
    var fire := _group(fx,"Fuego",Vector3(-0.48,0.94,0.91))
    for i in range(2 if detail<8 else 3):
        var flame := _mesh(fire,"Llama_%d"%i,_effect_shape("flame"),ember,Vector3(0.075*i,0.10,0.035*i))
        flame.rotation.z=0.10*float(i-1)
    var plume := _group(fx,"Humo",Vector3(-0.44,1.06,0.93))
    _mesh(plume,"NubeContinua",_plume_mesh(8 if detail<13 else 12),smoke,Vector3.ZERO)
    var wreck := _group(fx,"Restos")
    _box(wreck,"PanelCaido",Vector3(0.27,0.56,0.22),Vector3(0.32,0.055,0.24),scar).rotation.y=0.35

static func set_damage(root: Node3D, stage: int, sink_phase: float=0.0) -> bool:
    if root==null or not root.has_meta("m07_art_revision") or stage<0 or stage>4 or not is_finite(sink_phase):
        return false
    var hull := root.get_node("Buque") as Node3D
    var fx := hull.get_node("Dano") as Node3D
    root.set_meta("m07_damage",stage)
    root.set_meta("m07_sink_phase",clampf(sink_phase,0.0,1.0) if stage==4 else 0.0)
    hull.position=Vector3.ZERO
    hull.rotation=Vector3.ZERO
    hull.visible=true
    _reset_impact(hull)
    for side in [-1,1]:
        (fx.get_node("Marca_%d"%side) as Node3D).visible=stage>=1
    (fx.get_node("Fuego") as Node3D).visible=stage in [2,3]
    (fx.get_node("Humo") as Node3D).visible=stage in [2,3]
    (fx.get_node("Restos") as Node3D).visible=stage>=3
    var severity: float=1.25 if stage==3 else 1.0
    var fire:=fx.get_node("Fuego") as Node3D
    fire.scale=Vector3(1.0,severity,1.0)
    _flicker_flames(fire,0.0,false)
    (fx.get_node("Humo") as Node3D).scale=Vector3(1.0,severity,1.0)
    (fx.get_node("Humo") as Node3D).rotation=Vector3.ZERO
    if stage==4:
        var t: float=clampf(sink_phase,0.0,1.0)
        var wake:=root.get_node("Estela") as Node3D
        wake.hide()
        wake.scale=Vector3.ONE
        (hull.get_node("Rampa") as Node3D).rotation.x=PI*0.5
        (hull.get_node("Radar") as Node3D).rotation.y=0.0
        for side in [-1,1]:
            (hull.get_node("Propulsor_%d/Rotor"%side) as Node3D).rotation.z=0.0
        root.set_meta("m07_ramp_phase",0.0)
        hull.position.y=-2.2*smoothstep(0.0,1.0,t)
        hull.rotation.z=0.32*t
        hull.rotation.x=-0.18*t
        hull.visible=t<1.0
    else:
        pose(root,"idle",0.0)
    return true

static func animate_damage(root: Node3D, phase: float) -> bool:
    if root==null or not root.has_meta("m07_art_revision") or not is_finite(phase):
        return false
    var stage: int=int(root.get_meta("m07_damage",0))
    if stage not in [2,3]:
        return false
    var t: float=fposmod(phase,1.0)*TAU
    var fx := root.get_node("Buque/Dano") as Node3D
    var severity: float=1.0 if stage==2 else 1.25
    var fire:=fx.get_node("Fuego") as Node3D
    fire.scale=Vector3(1.0,severity*(1.0+0.13*sin(t)),1.0)
    _flicker_flames(fire,t,true)
    var plume:=fx.get_node("Humo") as Node3D
    plume.scale=Vector3(1.0+0.04*sin(t),severity*(1.0+0.10*cos(t)),1.0-0.04*sin(t))
    plume.rotation=Vector3(0.04*cos(t),0.0,0.06*sin(t))
    return true

static func _flicker_flames(fire: Node3D,t: float,active: bool) -> void:
    # Staggered flicker; keep the bottom of each cone at its original height.
    for i in range(fire.get_child_count()):
        var flame:=fire.get_child(i) as MeshInstance3D
        var h: float=1.0+0.18*sin(t+2.1*i) if active else 1.0
        flame.scale=Vector3(1.0,h,1.0)
        var angle: float=flame.rotation.z
        var axis:=Vector3(-sin(angle),cos(angle),0.0)
        flame.position=Vector3(0.075*i,0.10,0.035*i)+axis*(0.125*(h-1.0))


static func _build_impacts(hull: Node3D, detail: int) -> void:
    # Stylized hit previews only: no gameplay event or weapon logic.
    var effects:=_group(hull,"Impactos")
    var hot:=_mat(Color("#ffbd58"),0.8,0.0)
    hot.emission_enabled=true
    hot.emission=Color("#ff9b36")
    hot.emission_energy_multiplier=1.2
    var ash:=_mat(Color("#62676b"),0.96,0.0)
    var flash:=_group(effects,"Destello")
    for i in range(4 if detail<13 else 6):
        var a: float=TAU*float(i)/float(4 if detail<13 else 6)
        var ray:=_box(flash,"Chispa_%d"%i,Vector3(cos(a)*0.09,sin(a)*0.09,0),Vector3(0.13,0.026,0.026),hot)
        ray.rotation.z=a
    var burst:=_group(effects,"Explosion")
    for i in range(3 if detail<13 else 5):
        var a: float=TAU*float(i)/float(3 if detail<13 else 5)
        _mesh(burst,"Volumen_%d"%i,_effect_shape("burst"),ash,Vector3(cos(a)*0.12,sin(a)*0.12,0.06))
    _mesh(effects,"Nucleo",_effect_shape("core"),hot,Vector3.ZERO)
    _reset_impact(hull)

static func _reset_impact(hull: Node3D) -> void:
    var fx:=hull.get_node("Impactos") as Node3D
    fx.hide()
    fx.position=Vector3.ZERO
    fx.rotation=Vector3.ZERO
    for child in fx.get_children():
        var n:=child as Node3D
        n.hide()
        n.scale=Vector3.ONE

static func pose_impact(root: Node3D, kind: String, phase: float, side: int=1) -> bool:
    if root==null or not root.has_meta("m07_art_revision") or not is_finite(phase):
        return false
    if kind not in ["bullet","explosive"] or side not in [-1,1] or int(root.get_meta("m07_damage",0))==4:
        return false
    var hull:=root.get_node("Buque") as Node3D
    _reset_impact(hull)
    var t: float=clampf(phase,0.0,1.0)
    if t>=1.0 or (kind=="bullet" and t>=0.35):
        return true
    var fx:=hull.get_node("Impactos") as Node3D
    fx.position=Vector3(float(side)*0.85,0.64,0.10)
    fx.rotation.y=float(side)*PI*0.5
    fx.show()
    var flash:=fx.get_node("Destello") as Node3D
    var core:=fx.get_node("Nucleo") as Node3D
    var burst:=fx.get_node("Explosion") as Node3D
    if kind=="bullet":
        flash.visible=t<0.35
        flash.scale=Vector3.ONE*(0.6+2.0*t)
    else:
        core.visible=t<0.45
        core.scale=Vector3.ONE*(0.65+1.8*t)
        burst.visible=t>0.05
        burst.scale=Vector3.ONE*(0.5+2.0*t)
        flash.visible=t<0.20
        flash.scale=Vector3.ONE*(1.0+t)
    return true
