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

# Continuous restrained paint wear, not faction-specific camouflage.
# Values are shared by all faction colors, and do not change geometry.
# Return albedo and roughness offsets; the height atlas remains intact.

# Candidate successor: make welded plates legible at tactical viewing size
# using only the existing atlas pixels. The relief, UVs and triangle budget
# are unchanged. Narrow dark joins have an adjacent light metal lip; deck
# lanes gain restrained longitudinal wear without painting over faction color.
static func _plate_detail(kind:String,zone:int,x:int,y:int)->Vector2:
    var u:float=float(x)/119.0
    var v:float=float(y)/119.0
    if kind=="deck":
        # The top faces use a broad service-wear footprint that survives
        # downsampling: two traffic lanes, restrained perimeter grime and
        # two transverse plate joints. Keep side-facing tiles unchanged.
        if zone==2:
            var distance:float=minf(absf(u-0.32),absf(u-0.68))
            var lanes:float=1.0-smoothstep(0.028,0.105,distance)
            var traffic:float=lanes*(0.82+0.18*cos(TAU*(v*2.2+0.17)))
            var perimeter:float=1.0-smoothstep(0.025,0.12,minf(u,1.0-u))
            var joint:float=maxf(_ridge(v,0.25,0.016),_ridge(v,0.75,0.016))
            return Vector2(-0.16*traffic-0.055*perimeter-0.095*joint,
                -0.075*traffic+0.04*perimeter+0.045*joint)
        var tracks:float=maxf(_ridge(u,0.32,0.065),_ridge(u,0.68,0.065))
        var wear:float=tracks*(0.65+0.35*cos(TAU*(v*2.2+0.17)))
        # Worn tracks retain their roughness response but use a restrained
        # darker albedo. Brightening the already light tread clips detail.
        return Vector2(-0.036*wear,-0.045*wear)
    var seam:float=0.0
    var lip:float=0.0
    # Scalar evaluation avoids allocating a typed array for every texel.
    if zone==0:
        var stagger:float=0.035 if v>0.55 else 0.0
        if kind=="hull":
            seam=maxf(maxf(_ridge(u,0.18+stagger,0.017),_ridge(u,0.39+stagger,0.017)),
                maxf(_ridge(u,0.63+stagger,0.017),_ridge(u,0.84+stagger,0.017)))
            lip=maxf(maxf(_ridge(u,0.18+stagger-0.021,0.012),_ridge(u,0.39+stagger-0.021,0.012)),
                maxf(_ridge(u,0.63+stagger-0.021,0.012),_ridge(u,0.84+stagger-0.021,0.012)))
        else:
            seam=maxf(_ridge(u,0.29+stagger,0.017),_ridge(u,0.71+stagger,0.017))
            lip=maxf(_ridge(u,0.29+stagger-0.021,0.012),_ridge(u,0.71+stagger-0.021,0.012))
    elif zone==1:
        seam=maxf(_ridge(u,0.33,0.017),_ridge(u,0.67,0.017))
        lip=maxf(_ridge(u,0.33-0.021,0.012),_ridge(u,0.67-0.021,0.012))
    if zone==0 or zone==2:
        var center:float=0.55 if zone==0 else 0.50
        seam=maxf(seam,_ridge(v,center,0.017))
        lip=maxf(lip,_ridge(v,center-0.021,0.012))
    var runoff:float=0.0 if zone==2 else pow(0.5+0.5*sin(TAU*(u*11.3+float(zone)*0.31)),12.0)*smoothstep(0.35,0.92,v)
    return Vector2(-0.085*seam+0.048*lip-0.032*runoff,0.045*seam-0.055*lip+0.024*runoff)

static func _weather(kind:String,zone:int,x:int,y:int)->Vector2:
    var u:float=float(x)/119.0
    var v:float=float(y)/119.0
    var mottling:float=sin(TAU*(u*1.7+v*0.83+float(zone)*0.21))*sin(TAU*(v*1.13-u*0.39))
    if kind=="deck":
        var traffic:float=1.0-smoothstep(0.12,0.44,absf(u-0.5))
        var wear:float=traffic*(0.65+0.35*cos(TAU*(v*1.2+0.13)))
        return Vector2(0.045*wear+0.012*mottling,-0.075*wear)+_plate_detail(kind,zone,x,y)
    var edge:float=1.0-smoothstep(0.025,0.12,minf(v,1.0-v))
    var wash:float=smoothstep(0.48,1.0,v) if zone!=2 else 0.0
    var streak:float=pow(0.5+0.5*sin(TAU*(u*8.7+float(zone)*0.27)),8.0)*wash
    var panel:float=0.5+0.5*sin(TAU*(u*2.4+float(zone)*0.19))
    return Vector2(-0.075*edge-0.055*wash-0.045*streak+0.028*mottling+0.025*panel,
        0.075*edge+0.055*wash+0.035*streak-0.035*panel)+_plate_detail(kind,zone,x,y)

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
                var wear:Vector2=_weather(kind,zone,sx,sy)
                var shade:float=clampf(0.955+(grain-0.5)*0.035+(h-0.5)*0.37+wear.x,0.66,1.0)
                var rough:float=clampf((0.91 if kind=="deck" else 0.82)+(grain-0.5)*0.05-(h-0.5)*0.18+wear.y,0.60,0.98)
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

# Opaque stylized bridge glazing with a broad sky reflection and dark
# perimeter. Each existing pane keeps its exact closed geometry.
static var _glass_atlas:ImageTexture

static func _glazing()->ImageTexture:
    if _glass_atlas!=null:
        return _glass_atlas
    var image:=Image.create(WIDTH,TILE,false,Image.FORMAT_RGB8)
    for zone in range(3):
        for y in range(TILE):
            var v:float=float(clampi(y-PAD,0,119))/119.0
            for x in range(TILE):
                var u:float=float(clampi(x-PAD,0,119))/119.0
                var border:float=smoothstep(0.01,0.075,minf(minf(u,1.0-u),minf(v,1.0-v)))
                var sky:float=1.0-smoothstep(0.17,0.85,v)
                var reflection:float=1.0-smoothstep(0.025,0.19,absf(v-(0.19+0.18*u)))
                var color:Color=Color("#203b49").lerp(Color("#557c8d"),sky*0.72)
                color=color.lerp(Color("#7c9ba6"),reflection*0.23)
                color=Color("#1a303c").lerp(color,border)
                image.set_pixel(zone*TILE+x,y,color)
    image.generate_mipmaps()
    _glass_atlas=ImageTexture.create_from_image(image)
    return _glass_atlas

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
    # Add the seven glass panes to the same transactional preflight.
    for label in ["CristalFrontal_0","CristalFrontal_1","CristalFrontal_2",
        "CristalLateral_-1","CristalLateral_1","CristalPopa_-1","CristalPopa_1"]:
        var part:=ship.get_node_or_null(label) as MeshInstance3D
        if part==null or part.mesh==null or not part.material_override is StandardMaterial3D:
            return
        var mapped:=_uv_shell(part.mesh)
        if mapped==null:
            return
        var mat:StandardMaterial3D=(part.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
        mat.albedo_color=Color.WHITE
        mat.albedo_texture=_glazing()
        mat.roughness=0.29
        mat.metallic=0.27
        mat.uv1_triplanar=false
        mat.uv1_scale=Vector3.ONE
        mat.uv1_offset=Vector3.ZERO
        pending.append({"part":part,"mesh":mapped,"material":mat})
    for row in pending:
        var part:MeshInstance3D=row["part"]
        part.mesh=row["mesh"]
        part.material_override=row["material"]
    root.set_meta("m07_uv_finish_candidate","1.6")
    root.set_meta("m07_material_polish","1.6-weather-glass")
