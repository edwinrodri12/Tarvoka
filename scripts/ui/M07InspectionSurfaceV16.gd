extends RefCounted
class_name TarvokaM07InspectionSurfaceV16

# Native padded UV atlases. One shared texture set per finish, not per
# faction. Geometry positions, triangle winding and vertex colors survive.
# All changes are limited to the opt-in inspection candidate.
const TILE:int=128
const PAD:int=4
const WIDTH:int=384
static var _geometry:Dictionary={}
static var _maps:Dictionary={}

static func _ridge(value:float,center:float,width:float)->float:
    return 1.0-smoothstep(0.0,width,absf(value-center))

static func _height(kind:String,zone:int,x:int,y:int)->float:
    var u:float=float(clampi(x,0,119))/119.0
    var v:float=float(clampi(y,0,119))/119.0
    var grain:float=float(posmod(x*29+y*53+x*y*11,127))/126.0
    var h:float=0.50+(grain-0.5)*0.018
    if kind=="deck":
        # Staggered rounded lozenge tread. Avoid a grid of geometry or
        # repetitive heavy seams on the open cargo floor.
        var row:int=floori(float(y)/12.0)
        var tx:float=float(posmod(x+6*posmod(row,2),12))-5.5
        var ty:float=float(posmod(y,12))-5.5
        var a:float=tx+ty*0.42
        var distance:float=absf(a)/3.5+absf(ty)/4.5
        return h+0.22*(1.0-smoothstep(0.55,1.12,distance))
    var seam:float=0.0
    if zone==0:
        # Longitudinal plating divisions. Slightly stagger upper/lower
        # seams rather than drawing a black checkerboard.
        # Godot 4.3 returns an untyped Array from the old ternary
        # literal. Direct scalar operations preserve the intended height
        # field without runtime type conversion or per-texel allocations.
        var stagger:float=0.035 if v>0.55 else 0.0
        if kind=="hull":
            seam=maxf(maxf(_ridge(u,0.18+stagger,0.011),_ridge(u,0.39+stagger,0.011)),
                maxf(_ridge(u,0.63+stagger,0.011),_ridge(u,0.84+stagger,0.011)))
        else:
            seam=maxf(_ridge(u,0.29+stagger,0.011),_ridge(u,0.71+stagger,0.011))
        seam=maxf(seam,_ridge(v,0.55,0.011))
    elif zone==1:
        seam=maxf(_ridge(u,0.33,0.013),_ridge(u,0.67,0.013))
    else:
        seam=_ridge(v,0.50,0.009)
    return h-0.12*seam

static func _texels(kind:String)->Array[ImageTexture]:
    if _maps.has(kind):
        return _maps[kind]
    var albedo:=Image.create(WIDTH,TILE,false,Image.FORMAT_RGB8)
    var roughness:=Image.create(WIDTH,TILE,false,Image.FORMAT_RGB8)
    var normal:=Image.create(WIDTH,TILE,false,Image.FORMAT_RGB8)
    for zone in range(3):
        # Cache each authored height once in 64-bit precision. The same
        # clamped sample coordinates and arithmetic produce the same
        # color/roughness/normal texels as direct repeated evaluation.
        var heights:=PackedFloat64Array()
        heights.resize(120*120)
        for sy in range(120):
            for sx in range(120):
                heights[sy*120+sx]=_height(kind,zone,sx,sy)
        for y in range(TILE):
            var sy:int=clampi(y-PAD,0,119)
            var row:int=sy*120
            var above:int=clampi(sy+1,0,119)*120
            var below:int=clampi(sy-1,0,119)*120
            for x in range(TILE):
                # Four pixels of duplicated actual edge padding.
                var sx:int=clampi(x-PAD,0,119)
                var h:float=heights[row+sx]
                var dx:float=(heights[row+clampi(sx+1,0,119)]-heights[row+clampi(sx-1,0,119)])*0.5
                var dy:float=(heights[above+sx]-heights[below+sx])*0.5
                var n:=Vector3(-dx*2.5,dy*2.5,1.0).normalized()
                var grain:float=float(posmod(sx*73+sy*151+sx*sy*17,251))/250.0
                var shade:float=clampf(0.955+(grain-0.5)*0.035+(h-0.5)*0.37,0.78,1.0)
                var rough:float=clampf((0.91 if kind=="deck" else 0.82)+(grain-0.5)*0.05-(h-0.5)*0.18,0.60,0.98)
                var target:int=zone*TILE+x
                albedo.set_pixel(target,y,Color(shade,shade,shade))
                roughness.set_pixel(target,y,Color(rough,rough,rough))
                normal.set_pixel(target,y,Color(n.x*0.5+0.5,n.y*0.5+0.5,n.z*0.5+0.5))
    var result:Array[ImageTexture]=[]
    for image in [albedo,roughness,normal]:
        image.generate_mipmaps()
        result.append(ImageTexture.create_from_image(image))
    _maps[kind]=result
    return result

static func _uv_shell(raw:Mesh)->ArrayMesh:
    if _geometry.has(raw):
        return _geometry[raw] as ArrayMesh
    if raw.get_surface_count()!=1:
        return null
    var arrays:Array=raw.surface_get_arrays(0)
    var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
    var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
    var colors:PackedColorArray=arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR]!=null else PackedColorArray()
    var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
    var count:int=vertices.size() if indices.is_empty() else indices.size()
    var bounds:AABB=raw.get_aabb()
    if normals.size()!=vertices.size() or count%3!=0 or minf(bounds.size.x,minf(bounds.size.y,bounds.size.z))<=0.0:
        return null
    var t:=SurfaceTool.new()
    t.begin(Mesh.PRIMITIVE_TRIANGLES)
    for i in range(0,count,3):
        var ai:int=i if indices.is_empty() else indices[i]
        var bi:int=i+1 if indices.is_empty() else indices[i+1]
        var ci:int=i+2 if indices.is_empty() else indices[i+2]
        var direction:Vector3=(vertices[bi]-vertices[ai]).cross(vertices[ci]-vertices[ai]).abs()
        var zone:int=0 if direction.x>=direction.y and direction.x>=direction.z else (1 if direction.z>=direction.y else 2)
        for j in [ai,bi,ci]:
            var p:Vector3=vertices[j]
            var q:Vector3=(p-bounds.position)/bounds.size
            var uv:=Vector2(q.z,1.0-q.y) if zone==0 else (Vector2(q.x,1.0-q.y) if zone==1 else Vector2(q.x,q.z))
            # Sample texel centers strictly inside the padded tile.
            t.set_uv(Vector2((float(zone*TILE+PAD)+0.5+119.0*uv.x)/float(WIDTH),(float(PAD)+0.5+119.0*uv.y)/float(TILE)))
            t.set_normal(normals[j])
            t.set_color(colors[j] if colors.size()==vertices.size() else Color.WHITE)
            t.add_vertex(p)
    t.generate_tangents()
    var mesh:ArrayMesh=t.commit()
    if mesh.get_surface_count()!=1 or mesh.get_faces()!=raw.get_faces():
        push_error("M07 UV finish failed to preserve exact geometry")
        return null
    _geometry[raw]=mesh
    return mesh

static func apply(root:Node3D)->void:
    if root.get_meta("m07_finish_candidate","")!="1.6-inspection" or root.has_meta("m07_uv_finish_candidate"):
        return
    var ship:Node3D=root.get_node("Buque")
    var config:Dictionary={"CascoBiselado":"hull","BloquePopa":"armor","Puente":"armor","TechoPuente":"armor","CubiertaCarga":"deck","Rampa/Plataforma":"deck"}
    # Validate all six replacements before mutating any actual part.
    var pending:Array[Dictionary]=[]
    for label in config:
        var part:=ship.get_node_or_null(label) as MeshInstance3D
        if part==null or part.mesh==null or not part.material_override is StandardMaterial3D:
            return
        var mapped:=_uv_shell(part.mesh)
        if mapped==null:
            return
        var mat:StandardMaterial3D=(part.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
        var kind:String=config[label]
        var maps:Array[ImageTexture]=_texels(kind)
        mat.albedo_texture=maps[0]
        mat.roughness_texture=maps[1]
        mat.normal_enabled=true
        mat.normal_texture=maps[2]
        mat.normal_scale=0.46 if kind=="deck" else 0.35
        mat.uv1_triplanar=false
        mat.uv1_scale=Vector3.ONE
        mat.uv1_offset=Vector3.ZERO
        pending.append({"part":part,"mesh":mapped,"material":mat})
    for row in pending:
        var part:MeshInstance3D=row["part"]
        part.mesh=row["mesh"]
        part.material_override=row["material"]
    root.set_meta("m07_uv_finish_candidate","1.6")
