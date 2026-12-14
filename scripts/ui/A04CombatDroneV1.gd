extends RefCounted
## Original fictional A04 reusable combat drone. Art-space geometry only:
## no tactical statistics, real engineering dimensions or gameplay authority.
const REVISION: String = "1.0.0"
const FLAG: String = "a04_art_revision"
const Style=preload("res://scripts/ui/VisualStyle.gd")
static var _meshes: Dictionary={}

static func lod_for(detail:int)->int:
    return 13 if detail>=13 else (8 if detail>=8 else 6)

static func _mat(color:Color,metal:float,rough:float)->StandardMaterial3D:
    var m:=StandardMaterial3D.new()
    m.albedo_color=color
    m.metallic=metal
    m.roughness=rough
    m.transparency=BaseMaterial3D.TRANSPARENCY_DISABLED
    m.cull_mode=BaseMaterial3D.CULL_BACK
    return m

# Use Godot's clockwise front winding with an explicitly outward normal.
static func _tri(t:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,outward:Vector3)->void:
    var normal:Vector3=(b-a).cross(c-a).normalized()
    var reverse:bool=normal.dot(outward)>0.0
    var order:Array[Vector3]=[a,c,b] if reverse else [a,b,c]
    if not reverse:
        normal=-normal
    for p in order:
        t.set_normal(normal)
        t.add_vertex(p)

# Closed elliptical lofts with identical outline stations at every LOD.
# The colored tip is a material region of the same surface, not a floating decal.
static func _loft(stations:Array,segments:int,axis:int,tip:bool=false)->ArrayMesh:
    var rings:Array=[]
    var centers:Array[Vector3]=[]
    for station in stations:
        var center:Vector3=station[0]
        var span:Vector2=station[1]
        var ring:=PackedVector3Array()
        for i in range(segments):
            var angle:float=TAU*float(i)/float(segments)
            var p:=Vector3(cos(angle)*span.x,sin(angle)*span.y,0.0)
            if axis==0:
                p=Vector3(0.0,sin(angle)*span.y,cos(angle)*span.x)
            ring.append(center+p)
        centers.append(center)
        rings.append(ring)
    var shell:=SurfaceTool.new()
    shell.begin(Mesh.PRIMITIVE_TRIANGLES)
    var trim:=SurfaceTool.new()
    trim.begin(Mesh.PRIMITIVE_TRIANGLES)
    for j in range(rings.size()-1):
        var a:PackedVector3Array=rings[j]
        var b:PackedVector3Array=rings[j+1]
        var out:SurfaceTool=trim if tip and j==rings.size()-2 else shell
        var middle:Vector3=(centers[j]+centers[j+1])*0.5
        for i in range(segments):
            var k:int=(i+1)%segments
            var radial:Vector3=(a[i]+a[k]+b[i]+b[k])*0.25-middle
            if axis==0:
                radial.x=0.0
            else:
                radial.z=0.0
            _tri(out,a[i],b[i],b[k],radial)
            _tri(out,a[i],b[k],a[k],radial)
    var first:PackedVector3Array=rings[0]
    var last:PackedVector3Array=rings[-1]
    var direction:Vector3=(centers[-1]-centers[0]).normalized()
    # Cap normals follow the loft axis, not the sweep of the centerline.
    if axis==0:
        direction=Vector3.RIGHT*signf(direction.x)
    else:
        direction=Vector3.BACK*signf(direction.z)
    for i in range(segments):
        var k:int=(i+1)%segments
        _tri(shell,centers[0],first[i],first[k],-direction)
        _tri(trim if tip else shell,centers[-1],last[i],last[k],direction)
    shell.index()
    var mesh:ArrayMesh=shell.commit()
    if tip:
        trim.index()
        trim.commit(mesh)
    return mesh

static func _mesh(kind:String,lod:int)->ArrayMesh:
    var key:String="%s:%d"%[kind,lod]
    if _meshes.has(key):
        return _meshes[key]
    var n:int=24 if lod==13 else (16 if lod==8 else 12)
    var result:ArrayMesh
    if kind=="body":
        result=_loft([
            [Vector3(0,0.97,-1.86),Vector2(0.035,0.035)],
            [Vector3(0,0.99,-1.50),Vector2(0.25,0.15)],
            [Vector3(0,1.04,-0.88),Vector2(0.56,0.25)],
            [Vector3(0,1.08,-0.12),Vector2(0.67,0.30)],
            [Vector3(0,1.03,0.70),Vector2(0.56,0.23)],
            [Vector3(0,1.02,1.24),Vector2(0.36,0.15)],
            [Vector3(0,1.02,1.48),Vector2(0.21,0.10)]
        ],n,2)
    elif kind=="left" or kind=="right":
        var side:float=-1.0 if kind=="left" else 1.0
        result=_loft([
            [Vector3(side*0.36,1.00,-0.02),Vector2(1.07,0.145)],
            [Vector3(side*0.83,1.02,0.12),Vector2(0.90,0.125)],
            [Vector3(side*1.48,1.08,0.30),Vector2(0.66,0.090)],
            [Vector3(side*2.07,1.17,0.55),Vector2(0.42,0.060)],
            [Vector3(side*2.48,1.23,0.78),Vector2(0.23,0.036)],
            [Vector3(side*2.64,1.24,0.88),Vector2(0.08,0.022)]
        ],12 if lod==13 else (10 if lod==8 else 8),0,true)
    elif kind=="spine":
        result=_loft([
            [Vector3(0,1.27,-0.78),Vector2(0.065,0.025)],
            [Vector3(0,1.32,-0.22),Vector2(0.21,0.065)],
            [Vector3(0,1.29,0.42),Vector2(0.19,0.045)],
            [Vector3(0,1.17,0.92),Vector2(0.10,0.03)]
        ],8 if lod<13 else 12,2)
    elif kind=="sensor":
        result=_loft([
            [Vector3(0,0.79,-1.23),Vector2(0.10,0.075)],
            [Vector3(0,0.75,-1.05),Vector2(0.15,0.10)],
            [Vector3(0,0.78,-0.80),Vector2(0.12,0.075)]
        ],8 if lod<13 else 12,2)
    else:
        # Solid dark aft panel intentionally has no open/cut geometry.
        result=_loft([
            [Vector3(0,1.02,1.28),Vector2(0.24,0.115)],
            [Vector3(0,1.02,1.52),Vector2(0.20,0.095)]
        ],n,2)
    _meshes[key]=result
    return result

static func _part(parent:Node3D,kind:String,lod:int,material:Material,trim:Material=null)->MeshInstance3D:
    var p:=MeshInstance3D.new()
    p.name=kind
    p.mesh=_mesh(kind,lod)
    p.set_surface_override_material(0,material)
    if p.mesh.get_surface_count()>1:
        p.set_surface_override_material(1,trim)
    parent.add_child(p)
    return p

static func has_model(root:Node3D)->bool:
    return is_instance_valid(root) and root.get_meta(FLAG,"")==REVISION and root.has_node("Airframe/body") and root.has_node("Airframe/left") and root.has_node("Airframe/right")

static func build(faction:int,detail:int)->Node3D:
    var actor:=Node3D.new()
    actor.name="A04_UCAV"
    var lod:int=lod_for(detail)
    actor.set_meta(FLAG,REVISION)
    actor.set_meta("a04_lod",lod)
    actor.set_meta("a04_faction",faction)
    actor.set_meta("a04_role","ucav")
    var body:=Node3D.new()
    body.name="Airframe"
    actor.add_child(body)
    var shell:=_mat(Color("#78868f"),0.28,0.60)
    var accent:=_mat(Style.faction_color(faction) if faction>=0 else Color("#89a8b5"),0.25,0.44)
    var graphite:=_mat(Color("#28353d"),0.15,0.77)
    var optical:=_mat(Color("#355d69"),0.28,0.28)
    _part(body,"body",lod,shell)
    _part(body,"left",lod,shell,accent)
    _part(body,"right",lod,shell,accent)
    _part(body,"spine",lod,accent)
    _part(body,"sensor",lod,optical)
    _part(body,"aft",lod,graphite)
    return actor

# Reversible visual-only first motion pass; later confirmed combat animation
# must consume the game's actual authoritative receipts, never alter rules.
static func pose(root:Node3D,kind:String,phase:float)->bool:
    if not has_model(root) or kind not in ["idle","move","impact"] or not is_finite(phase) or phase<0.0 or phase>1.0:
        return false
    var body:=root.get_node("Airframe") as Node3D
    body.position=Vector3.ZERO
    body.rotation=Vector3.ZERO
    if kind=="move":
        body.position.y=0.12*sin(PI*phase)
        body.rotation.z=0.16*sin(TAU*phase)
    elif kind=="impact":
        body.rotation.z=0.22*sin(PI*phase)
        body.position.x=0.09*sin(PI*phase)
    return true
