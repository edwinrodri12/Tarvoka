extends RefCounted

# Studio V6 tree forms retained through V18b, imported without spawning
# individual scenes. Reduced profile keeps the silhouettes and pigments.
static var _meshes: Dictionary = {}

static func _triangle(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3,
        tint_a: Color, tint_b: Color, tint_c: Color) -> void:
    tool.set_color(tint_a)
    tool.add_vertex(a)
    tool.set_color(tint_b)
    tool.add_vertex(b)
    tool.set_color(tint_c)
    tool.add_vertex(c)

static func _quad_mesh(tool: SurfaceTool, a: Vector3,
        b: Vector3, c: Vector3, d: Vector3,
        col: Color) -> void:
    _triangle(tool,a,b,c,col.darkened(0.13),col,col.lightened(0.12))
    _triangle(tool,a,c,d,col.darkened(0.13),col.lightened(0.12),col)

static func tree_geometry(kind: int, scene: int, high_quality: bool) -> ArrayMesh:
    # All vertices for a tree are submitted to one material / mesh surface.
    # Species 0: fir; 1: irregular pine; 2: broadleaf river woodland.
    var key := Vector3i(kind,scene,int(high_quality))
    if _meshes.has(key):
        return _meshes[key]
    var tool := SurfaceTool.new()
    tool.begin(Mesh.PRIMITIVE_TRIANGLES)
    var bark: Color = Color("#675c4b")
    var leaves: Color = (
        Color("#3c6854") if kind == 0 else
        Color("#4c7653") if kind == 1 else
        Color("#547957") if scene == 2 else Color("#627d4b"))
    # 6-sided trunk, rendered on the same draw surface as the foliage.
    var edges: int = 7 if high_quality else 5
    var trunk_h: float = 0.72 if kind != 2 else 1.03
    for i in range(edges):
        var theta: float = TAU*float(i)/float(edges)
        var next_theta: float = TAU*float(i+1)/float(edges)
        var a := Vector3(cos(theta)*0.083,0.01,sin(theta)*0.083)
        var b := Vector3(cos(next_theta)*0.083,0.01,sin(next_theta)*0.083)
        _quad_mesh(tool,a,b,b+Vector3.UP*trunk_h,
            a+Vector3.UP*trunk_h,bark)
    if kind < 2:
        for layer in range(3):
            var base_h: float = 0.37+float(layer)*0.40
            var tip_h: float = base_h+(0.75 if kind == 0 else 0.55)
            var radius: float = (0.53 if kind == 0 else 0.68)*(1.0-float(layer)*0.21)
            var tip := Vector3(
                (-0.11 if kind == 1 else 0.0)*float(layer)/3.0,
                tip_h,0.04*float(layer))
            var sides: int = 8 if high_quality else 5
            for i in range(sides):
                var a: float = TAU*float(i)/float(sides)
                var b: float = TAU*float(i+1)/float(sides)
                var p := Vector3(cos(a)*radius,base_h,sin(a)*radius)
                var q := Vector3(cos(b)*radius,base_h,sin(b)*radius)
                _triangle(tool,p,q,tip,
                    leaves.darkened(0.07*float(i%3)),
                    leaves.lightened(0.08*float((i+1)%3)),
                    leaves.lightened(0.15))
    else:
        # A broadleaf silhouette uses two offset crowns and a rounded
        # faceted canopy, avoiding a row of conifer triangles in the delta.
        for crown in range(2):
            var offset_x: float = -0.26 if crown == 0 else 0.30
            var crown_h: float = 1.20 if crown == 0 else 1.38
            var radius: float = 0.57 if crown == 0 else 0.49
            var upper := Vector3(offset_x,crown_h+0.54,0.0)
            var lower := Vector3(offset_x,crown_h-0.34,0.0)
            var sides: int = 9 if high_quality else 5
            for i in range(sides):
                var a: float = TAU*float(i)/float(sides)
                var b: float = TAU*float(i+1)/float(sides)
                var p := Vector3(offset_x+radius*cos(a),crown_h,0.82*radius*sin(a))
                var q := Vector3(offset_x+radius*cos(b),crown_h,0.82*radius*sin(b))
                var color: Color = leaves.lightened(0.06*float(i%3))
                _triangle(tool,upper,p,q,color.lightened(0.16),color,color.darkened(0.06))
                _triangle(tool,lower,q,p,color.darkened(0.13),color,color)
    tool.generate_normals()
    var mesh: ArrayMesh = tool.commit()
    var material := StandardMaterial3D.new()
    material.vertex_color_use_as_albedo = true
    material.roughness = 0.94
    material.cull_mode = BaseMaterial3D.CULL_DISABLED
    mesh.surface_set_material(0,material)
    _meshes[key] = mesh
    return mesh

