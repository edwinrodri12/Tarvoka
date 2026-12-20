extends RefCounted

# Infantry head V5 (Edwin, 19-dic: "all their heads do not look good").
# Candidate pass over the existing CabezaRig pieces of the native infantry
# family. It only replaces MESHES of existing nodes: names, parents,
# transforms, materials (faction colour included), visibility and every
# runtime lookup stay exactly as they were, so poses, damage, faction
# identity, ground contact and batching keep working.
#
# - Flat boxes in front of the face (visor, helmet brim, faction front strip,
#   jaw guard, reinforced visor, chin strap) become curved shells with
#   rounded edges, wrapped around the head's vertical axis. Same width,
#   height, thickness and centre.
# - The flat black ear discs become smaller rounded pucks set into the
#   helmet.
# - The skin sphere gets a jaw, chin and nose instead of a round blob.
# The engineer keeps its own V17 head (different shell, own mesh pipeline).

const FLAG := "tarvoka_infantry_head_v5"
# Head axis (CabezaRig local, front is -Z): face sphere and helmet shell.
const FACE_AXIS_Z := -0.01
const HELMET_AXIS_Z := 0.02
const WRAPPED := {
    "V2_VisorOpacoPBR": FACE_AXIS_Z,
    "VisorSellado": FACE_AXIS_Z,
    "ProteccionMandibula": FACE_AXIS_Z,
    "VisorCascoReforzado": FACE_AXIS_Z,
    "Barbiquejo": FACE_AXIS_Z,
    "V2_BordeFrontalCasco": HELMET_AXIS_Z,
    "ViseraBlindada": HELMET_AXIS_Z,
    "V3_IdentidadFrenteCascoMapa": HELMET_AXIS_Z,
}
const EAR_PREFIXES := ["V2_OrejeraMoldeada_", "Orejeras_"]
const EAR_RADIUS := 0.082
const EAR_THICKNESS := 0.052
# The cup is pushed outward so it reaches the L13 mount (V2_OrejerasFijacion,
# 0.05 outside the ear centre), which becomes a small rounded cap on it.
const EAR_OUTSET := 0.022
const MOUNT_PREFIX := "V2_OrejerasFijacion_"
const MOUNT_RADIUS := 0.05
const MOUNT_THICKNESS := 0.02

static var _mesh_cache: Dictionary = {}

static func supports(model: Node3D) -> bool:
    if model == null or model.find_child("CabezaRig", true, false) == null:
        return false
    return str(model.get_meta("tarvoka_infantry_role", "")) != "infantry_engineer"

static func apply(model: Node3D) -> int:
    if not supports(model) or bool(model.get_meta(FLAG, false)):
        return 0
    var head: Node3D = model.find_child("CabezaRig", true, false) as Node3D
    var changed := 0
    for child in head.get_children():
        var part := child as MeshInstance3D
        if part == null or part.mesh == null:
            continue
        var label := str(part.name)
        if WRAPPED.has(label) and part.mesh is BoxMesh:
            var box: BoxMesh = part.mesh
            part.mesh = _wrapped_box(box.size, float(WRAPPED[label]) - part.position.z)
            changed += 1
        elif _is_ear(label) and part.mesh is SphereMesh:
            var side: float = signf(part.position.x)
            part.mesh = _puck(part.scale, EAR_RADIUS, EAR_THICKNESS, side * EAR_OUTSET)
            changed += 1
        elif label.begins_with(MOUNT_PREFIX) and part.mesh is BoxMesh:
            part.mesh = _puck(part.scale, MOUNT_RADIUS, MOUNT_THICKNESS, 0.0)
            changed += 1
        elif label == "Cabeza" and part.mesh is SphereMesh:
            part.mesh = _face(part.scale)
            changed += 1
    model.set_meta(FLAG, true)
    return changed

static func _is_ear(label: String) -> bool:
    for prefix in EAR_PREFIXES:
        if label.begins_with(prefix):
            return true
    return false

static func _cached(key: String, builder: Callable) -> ArrayMesh:
    if not _mesh_cache.has(key):
        _mesh_cache[key] = builder.call()
    return _mesh_cache[key]

# Godot front faces are clockwise: (c - a) x (b - a) must agree with the
# intended outward normal; flip the triangle otherwise.
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3,
        na: Vector3, nb: Vector3, nc: Vector3) -> void:
    if (c - a).cross(b - a).dot(na + nb + nc) < 0.0:
        var tp := b
        b = c
        c = tp
        var tn := nb
        nb = nc
        nc = tn
    st.set_normal(na)
    st.add_vertex(a)
    st.set_normal(nb)
    st.add_vertex(b)
    st.set_normal(nc)
    st.add_vertex(c)

# Rounded-rectangle cross-section (u = radial depth, v = height) with its
# outward 2D normals, counter-clockwise.
static func _profile(half_u: float, half_v: float, corner: float, steps: int) -> Array:
    var pts: Array = []
    var centers := [Vector2(half_u - corner, half_v - corner), Vector2(-half_u + corner, half_v - corner),
        Vector2(-half_u + corner, -half_v + corner), Vector2(half_u - corner, -half_v + corner)]
    for q in range(4):
        for s in range(steps + 1):
            var angle: float = (float(q) + float(s) / float(steps)) * PI * 0.5
            var n := Vector2(cos(angle), sin(angle))
            pts.append([centers[q] + n * corner, n])
    return pts

# A box of the given size bent around a vertical axis `axis_z` units behind
# its centre (node-local). At the centre line it keeps the original front
# position; width is measured along the arc.
static func _wrapped_box(size: Vector3, axis_z: float) -> ArrayMesh:
    var key := "wrap:%s:%.4f" % [str(size), axis_z]
    return _cached(key, func() -> ArrayMesh: return _build_wrapped(size, axis_z))

static func _build_wrapped(size: Vector3, axis_z: float) -> ArrayMesh:
    var radius: float = maxf(axis_z, size.z)
    var half_angle: float = clampf(size.x * 0.5 / radius, 0.05, 1.45)
    var corner: float = minf(size.z, size.y) * 0.45
    var profile: Array = _profile(size.z * 0.5, size.y * 0.5, corner, 2)
    var segments := 8
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var rings: Array = []
    for i in range(segments + 1):
        var theta: float = lerpf(-half_angle, half_angle, float(i) / float(segments))
        var ring: Array = []
        for pt in profile:
            var p2: Vector2 = pt[0]
            var n2: Vector2 = pt[1]
            var r: float = radius + p2.x
            ring.append([Vector3(r * sin(theta), p2.y, axis_z - r * cos(theta)),
                Vector3(n2.x * sin(theta), n2.y, -n2.x * cos(theta)).normalized()])
        rings.append(ring)
    var count: int = profile.size()
    for i in range(segments):
        for k in range(count):
            var k2: int = (k + 1) % count
            var a: Array = rings[i][k]
            var b: Array = rings[i + 1][k]
            var c: Array = rings[i + 1][k2]
            var d: Array = rings[i][k2]
            _tri(st, a[0], b[0], c[0], a[1], b[1], c[1])
            _tri(st, a[0], c[0], d[0], a[1], c[1], d[1])
    # End caps, flat, facing along the arc tangent.
    for end in [0, segments]:
        var theta: float = -half_angle if end == 0 else half_angle
        var tangent := Vector3(cos(theta), 0.0, sin(theta)) * (-1.0 if end == 0 else 1.0)
        var center := Vector3(radius * sin(theta), 0.0, axis_z - radius * cos(theta))
        for k in range(count):
            var k2: int = (k + 1) % count
            _tri(st, center, rings[end][k][0], rings[end][k2][0], tangent, tangent, tangent)
    return st.commit()

# Rounded puck around the local X axis, real size, stored in the node's
# pre-scale space (normals adjusted for the non-uniform node scale).
static func _puck(node_scale: Vector3, radius: float, thickness: float, offset_x: float) -> ArrayMesh:
    var key := "puck:%s:%.4f:%.4f:%.4f" % [str(node_scale), radius, thickness, offset_x]
    return _cached(key, func() -> ArrayMesh: return _build_puck(node_scale, radius, thickness, offset_x))

static func _build_puck(node_scale: Vector3, radius: float, thickness: float, offset_x: float) -> ArrayMesh:
    # Small caps (mounts) need fewer facets than the cups.
    var small: bool = radius < EAR_RADIUS
    var profile: Array = _profile(thickness * 0.5, radius * 0.5, thickness * 0.42, 1 if small else 2)
    var slices := 10 if small else 12
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var rings: Array = []
    for i in range(slices + 1):
        var phi: float = TAU * float(i) / float(slices)
        var ring: Array = []
        for pt in profile:
            # Profile u -> X (thickness), v -> radius offset from EAR_RADIUS/2.
            var p2: Vector2 = pt[0]
            var n2: Vector2 = pt[1]
            var rho: float = radius * 0.5 + p2.y
            var pos := Vector3(p2.x + offset_x, rho * cos(phi), rho * sin(phi))
            var nrm := Vector3(n2.x, n2.y * cos(phi), n2.y * sin(phi))
            ring.append([pos / node_scale, (nrm * node_scale).normalized()])
        rings.append(ring)
    var count: int = profile.size()
    for i in range(slices):
        for k in range(count):
            var k2: int = (k + 1) % count
            var a: Array = rings[i][k]
            var b: Array = rings[i + 1][k]
            var c: Array = rings[i + 1][k2]
            var d: Array = rings[i][k2]
            _tri(st, a[0], b[0], c[0], a[1], b[1], c[1])
            _tri(st, a[0], c[0], d[0], a[1], c[1], d[1])
    return st.commit()

# Unit sphere (radius 0.5, the SphereMesh space the node scale expects)
# with a jaw, chin and nose. Front is -Z; real proportions come from the
# node scale, so features are placed in real units and divided back.
static func _face(node_scale: Vector3) -> ArrayMesh:
    var key := "face:%s" % str(node_scale)
    return _cached(key, func() -> ArrayMesh: return _build_face(node_scale))

static func _bump(x: float, y: float, cx: float, cy: float, sx: float, sy: float) -> float:
    return exp(-(pow((x - cx) / sx, 2.0) + pow((y - cy) / sy, 2.0)))

static func _build_face(node_scale: Vector3) -> ArrayMesh:
    var rings := 12
    var slices := 20
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var grid: Array = []
    for j in range(rings + 1):
        var lat: float = PI * float(j) / float(rings)  # 0 top .. PI bottom
        var row: Array = []
        for i in range(slices + 1):
            var lon: float = TAU * float(i) / float(slices)
            var p := Vector3(sin(lat) * sin(lon), cos(lat), -sin(lat) * cos(lon)) * 0.5
            # Real-space coordinates of this point on the head.
            var real := p * node_scale
            var front: float = clampf(-p.z / 0.5, 0.0, 1.0)
            var low: float = smoothstep(-0.05, -0.5, p.y)
            # Jaw: narrower towards the chin, mostly at the sides.
            real.x *= lerpf(1.0, 0.74, low)
            real.z *= lerpf(1.0, 0.86, low * (1.0 - front))
            # Chin forward, nose under the visor line, slight cheekbones.
            real.z -= 0.022 * _bump(real.x, real.y, 0.0, -0.175, 0.05, 0.035) * front
            real.z -= 0.024 * _bump(real.x, real.y, 0.0, -0.085, 0.018, 0.03) * front
            real.z -= 0.010 * (_bump(real.x, real.y, -0.075, -0.06, 0.035, 0.03) + _bump(real.x, real.y, 0.075, -0.06, 0.035, 0.03)) * front
            row.append(real / node_scale)
        grid.append(row)
    for j in range(rings):
        for i in range(slices):
            var a: Vector3 = grid[j][i]
            var b: Vector3 = grid[j][i + 1]
            var c: Vector3 = grid[j + 1][i + 1]
            var d: Vector3 = grid[j + 1][i]
            for tri in [[a, b, c], [a, c, d]]:
                var t0: Vector3 = tri[0]
                var t1: Vector3 = tri[1]
                var t2: Vector3 = tri[2]
                if (t1 - t0).cross(t2 - t0).length_squared() < 1e-14:
                    continue
                _tri(st, t0, t1, t2, t0.normalized(), t1.normalized(), t2.normalized())
    st.index()
    st.generate_normals()
    return st.commit()
