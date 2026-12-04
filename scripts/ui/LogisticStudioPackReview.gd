extends RefCounted
class_name TarvokaLogisticStudioPackReview

# Isolated V94.5 pack refinement; the medical V93 snapshot remains exact.
static func _node(model: Node3D,label: String) -> Node3D:
    return model.find_child(label,true,false) as Node3D

# V94: replace the three existing flat logistic rear markers with
# watertight surface-fitted meshes. No new nodes, no change to LOD8,
# no changes to tactical stats or the medical V93 snapshot.
const LOGISTIC_PACK_V94 := "tarvoka_logistic_pack_fit_v94"
const LOGISTIC_PACK_NAMES_V94 := ["V4_EtiquetaLogistica","V9_CargaCincha_-1","V9_CargaCincha_1"]

static func _logistic_quad_v94(tool: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,d: Vector3)->void:
    for vertex in [a,b,c,a,c,d]:
        tool.add_vertex(vertex)

# V94.5: Mesh.get_faces() uses Godot's TriangleMesh, whose vertices are
# snapped to 0.0001 units. Read the actual unindexed render surface.
static func _logistic_render_triangles_v94(mesh: Mesh)->PackedVector3Array:
    if not mesh is ArrayMesh or mesh.get_surface_count()!=1 or mesh.surface_get_primitive_type(0)!=Mesh.PRIMITIVE_TRIANGLES:
        return PackedVector3Array()
    var arrays: Array=mesh.surface_get_arrays(0)
    var indices: Variant=arrays[Mesh.ARRAY_INDEX]
    if indices is PackedInt32Array and not (indices as PackedInt32Array).is_empty():
        return PackedVector3Array()
    var vertices: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
    if vertices.is_empty() or vertices.size()%3!=0:
        return PackedVector3Array()
    return vertices

# V94.4: vertical projection in mesh-local XY. Explicit edge inclusion
# avoids relying on engine ray/triangle boundary precision. Max Z is the
# real rear shell; no clamping to an imaginary box or silent fallback.
static func _logistic_shell_plane_v94(faces: PackedVector3Array,x: float,y: float)->float:
    if not is_finite(x) or not is_finite(y) or faces.size()%3!=0:
        return -INF
    var rear: float=-INF
    for i in range(0,faces.size(),3):
        var a: Vector3=faces[i]
        var b: Vector3=faces[i+1]
        var c: Vector3=faces[i+2]
        var ux: float=b.x-a.x
        var uy: float=b.y-a.y
        var uz: float=b.z-a.z
        var vx: float=c.x-a.x
        var vy: float=c.y-a.y
        var vz: float=c.z-a.z
        var nz: float=ux*vy-uy*vx
        if absf(nz)<0.0000000001:
            continue
        var px: float=x-a.x
        var py: float=y-a.y
        var direction: float=signf(nz)
        var eps: float=absf(nz)*0.00001
        var edge_ab: float=ux*py-uy*px
        var edge_bc: float=(c.x-b.x)*(y-b.y)-(c.y-b.y)*(x-b.x)
        var edge_ca: float=(a.x-c.x)*(y-c.y)-(a.y-c.y)*(x-c.x)
        if direction*edge_ab < -eps or direction*edge_bc < -eps or direction*edge_ca < -eps:
            continue
        var nx: float=uy*vz-uz*vy
        var ny: float=uz*vx-ux*vz
        var hit: float=a.z-(nx*px+ny*py)/nz
        if is_finite(hit):
            rear=maxf(rear,hit)
    return rear

static func _logistic_pack_grid_v94(pack: MeshInstance3D,target: MeshInstance3D,
        xs: PackedFloat32Array,ys: PackedFloat32Array)->ArrayMesh:
    var nx: int=xs.size()
    var ny: int=ys.size()
    if pack==null or target==null or pack.mesh==null or nx<2 or ny<2:
        return null
    for axis in [xs,ys]:
        for i in range(axis.size()):
            if not is_finite(axis[i]) or (i>0 and axis[i]<=axis[i-1]):
                return null
    if pack.get_parent()!=target.get_parent() or absf(target.transform.basis.determinant())<0.000001:
        return null
    var shell_faces: PackedVector3Array=_logistic_render_triangles_v94(pack.mesh)
    if shell_faces.is_empty():
        return null
    var into_target: Transform3D=target.transform.affine_inverse()*pack.transform
    var outer:=PackedVector3Array()
    var inner:=PackedVector3Array()
    for y in ys:
        for x in xs:
            var rear: float=_logistic_shell_plane_v94(shell_faces,x,y)
            if not is_finite(rear):
                return null
            outer.append(into_target*Vector3(x,y,rear+0.012))
            inner.append(into_target*Vector3(x,y,rear-0.006))
    var tool:=SurfaceTool.new()
    tool.begin(Mesh.PRIMITIVE_TRIANGLES)
    # Godot clockwise winding viewed from the positive Z rear.
    for j in range(ny-1):
        for i in range(nx-1):
            var a: int=j*nx+i
            var b: int=a+nx
            var c: int=b+1
            var d: int=a+1
            _logistic_quad_v94(tool,outer[a],outer[b],outer[c],outer[d])
            _logistic_quad_v94(tool,inner[a],inner[d],inner[c],inner[b])
    var border:=PackedInt32Array()
    for j in range(ny):
        border.append(j*nx)
    for i in range(1,nx):
        border.append((ny-1)*nx+i)
    for j in range(ny-2,-1,-1):
        border.append(j*nx+nx-1)
    for i in range(nx-2,0,-1):
        border.append(i)
    for k in range(border.size()):
        var a: int=border[k]
        var b: int=border[(k+1)%border.size()]
        _logistic_quad_v94(tool,outer[a],inner[a],inner[b],outer[b])
    tool.generate_normals()
    return tool.commit()

static func refine_logistic_pack_v94(model: Node3D,role: String,hero: bool)->bool:
    if role!="infantry_logistic" or not hero:
        return true
    var pack: MeshInstance3D=_node(model,"V4_BolsaSuministros") as MeshInstance3D
    if pack==null or not pack.mesh is ArrayMesh or not pack.visible:
        return false
    var parts: Array[MeshInstance3D]=[]
    var meshes: Array[ArrayMesh]=[]
    for index in range(LOGISTIC_PACK_NAMES_V94.size()):
        var part: MeshInstance3D=_node(model,LOGISTIC_PACK_NAMES_V94[index]) as MeshInstance3D
        if part==null or not part.mesh is BoxMesh or part.mesh.get_faces().size()!=36 or part.get_parent()!=pack.get_parent() or part.material_override==null:
            return false
        # Badge lies below the existing upper flap; straps bypass both
        # latches and flap laterally. Exact faction material is retained.
        var xs:=PackedFloat32Array([-0.165,-0.08,0,0.08,0.165])
        var ys:=PackedFloat32Array([-0.015,0.04,0.105])
        if index>0:
            var x: float=-0.22 if index==1 else 0.22
            xs=PackedFloat32Array([x-0.020,x,x+0.020])
            ys=PackedFloat32Array([-0.225,-0.17,-0.13,-0.07,0.02,0.11,0.18,0.225])
        var mesh: ArrayMesh=_logistic_pack_grid_v94(pack,part,xs,ys)
        # A closed double-sided grid with perimeter walls has 4*(nx*ny-1)
        # triangles, or 12*(nx*ny-1) triangle vertices. Derive from the
        # actual coordinates, not a manually transcribed grid dimension.
        var expected_vertices: int=12*(xs.size()*ys.size()-1)
        if mesh==null or _logistic_render_triangles_v94(mesh).size()!=expected_vertices:
            return false
        parts.append(part)
        meshes.append(mesh)
    # Commit all three only after every projection succeeds.
    for index in range(parts.size()):
        parts[index].mesh=meshes[index]
        parts[index].set_meta(LOGISTIC_PACK_V94,true)
    model.set_meta(LOGISTIC_PACK_V94,3)
    return true

# Preserve a receipt of the exact resources and local anchors after verifying
# the real geometry once. Edition checks are cheap during camera updates.
const LOGISTIC_RECEIPT_V94 := "tarvoka_logistic_physical_receipt_v94"

static func seal_logistic_pack_v94(model: Node3D)->bool:
    if model==null or int(model.get_meta(LOGISTIC_PACK_V94,0))!=3:
        return false
    var pack: MeshInstance3D=_node(model,"V4_BolsaSuministros") as MeshInstance3D
    if pack==null or not pack.mesh is ArrayMesh or not pack.visible:
        return false
    var shell: PackedVector3Array=_logistic_render_triangles_v94(pack.mesh)
    if shell.is_empty():
        return false
    var receipt: Dictionary={"pack":pack.mesh.get_instance_id(),"pack_transform":pack.transform}
    for index in range(LOGISTIC_PACK_NAMES_V94.size()):
        var part: MeshInstance3D=_node(model,LOGISTIC_PACK_NAMES_V94[index]) as MeshInstance3D
        if part==null or not part.mesh is ArrayMesh or not part.visible or part.get_parent()!=pack.get_parent():
            return false
        var relative: Transform3D=pack.transform.affine_inverse()*part.transform
        var samples: Dictionary={}
        var outer: int=0
        var inner: int=0
        for vertex in _logistic_render_triangles_v94(part.mesh):
            var point: Vector3=relative*vertex
            var xy:=Vector2(point.x,point.y)
            if not samples.has(xy):
                samples[xy]=_logistic_shell_plane_v94(shell,point.x,point.y)
            var z: float=samples[xy]
            if not is_finite(z):
                return false
            if absf(point.z-z-0.012)<=0.00004:
                outer+=1
            elif absf(point.z-z+0.006)<=0.00004:
                inner+=1
            else:
                return false
        var count: int=84 if index==0 else 138
        if outer!=count or inner!=count:
            return false
        receipt[str(part.name)]={"mesh":part.mesh.get_instance_id(),"transform":part.transform}
    model.set_meta(LOGISTIC_RECEIPT_V94,receipt)
    return true

# Presentation receipt: a stale marker alone cannot certify the visible kit.
static func logistic_pack_visible_v94(model: Node3D)->bool:
    if model==null or int(model.get_meta(LOGISTIC_PACK_V94,0))!=3:
        return false
    var pack: MeshInstance3D=_node(model,"V4_BolsaSuministros") as MeshInstance3D
    if pack==null or not pack.mesh is ArrayMesh or not pack.visible:
        return false
    var receipt: Dictionary=model.get_meta(LOGISTIC_RECEIPT_V94,{})
    if receipt.get("pack",0)!=pack.mesh.get_instance_id() or not pack.transform.is_equal_approx(receipt.get("pack_transform",Transform3D.IDENTITY)):
        return false
    for index in range(LOGISTIC_PACK_NAMES_V94.size()):
        var part: MeshInstance3D=_node(model,LOGISTIC_PACK_NAMES_V94[index]) as MeshInstance3D
        if part==null or not part.visible or part.get_parent()!=pack.get_parent() or not part.mesh is ArrayMesh or part.mesh.surface_get_array_len(0)!=(168 if index==0 else 276):
            return false
        var saved: Dictionary=receipt.get(str(part.name),{})
        if saved.get("mesh",0)!=part.mesh.get_instance_id() or not part.transform.is_equal_approx(saved.get("transform",Transform3D.IDENTITY)):
            return false
        var mat: StandardMaterial3D=part.material_override as StandardMaterial3D
        if mat==null or mat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or mat.albedo_color.a<0.999:
            return false
    return true
