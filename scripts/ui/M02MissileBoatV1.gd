extends RefCounted
## M02 original fictional naval game model; all dimensions are artistic units.
## Independent candidate: no simulation rules or shared Studio changes.
const REVISION: String = "1.4.6"
const Style = preload("res://scripts/ui/VisualStyle.gd")
const FLAG: String = "m02_art_revision"
static var _meshes: Dictionary = {}
static var _contacts: Dictionary = {}
static var _inspection_textures: Dictionary = {}


static func lod_for(detail: int) -> int:
    return 13 if detail >= 13 else (8 if detail >= 8 else 6)

static func _paint(faction: int) -> Color:
    return Color("#526674").lerp(Style.faction_color(faction), 0.82) if faction >= 0 and faction < Style.FACTIONS.size() else Color("#526674")

static func _mat(color: Color, metal: float, rough: float) -> StandardMaterial3D:
    var m := StandardMaterial3D.new()
    m.albedo_color = color
    m.metallic = metal
    m.roughness = rough
    return m

# Three distinct, tileable surface treatments for close inspection only.
# All materials remain opaque and share one cached texture per treatment.
static func _inspection_texture(kind: String) -> ImageTexture:
    if not _inspection_textures.has(kind):
        var image:=Image.create(64,64,false,Image.FORMAT_RGB8)
        for y in range(64):
            for x in range(64):
                var u: float=float(x)/64.0
                var v: float=float(y)/64.0
                var fine: float=0.5+0.5*sin(TAU*(13.0*u+7.0*v))*cos(TAU*(9.0*u-11.0*v))
                var broad: float=0.5+0.5*cos(TAU*2.0*u)*cos(TAU*2.0*v)
                var value: float=0.91+0.035*fine+0.055*broad
                match kind:
                    "steel":
                        var brush: float=0.5+0.5*cos(TAU*(24.0*v+0.10*sin(TAU*2.0*u)))
                        value=0.82+0.10*brush+0.05*broad+0.03*fine
                    "deck":
                        var ribs: float=maxf(0.0,cos(TAU*4.0*(u+v)))*maxf(0.0,cos(TAU*4.0*(u-v)))
                        value=0.79+0.13*ribs+0.05*broad+0.03*fine
                image.set_pixel(x,y,Color(value,value,value))
        image.generate_mipmaps()
        _inspection_textures[kind]=ImageTexture.create_from_image(image)
    return _inspection_textures[kind] as ImageTexture

static func _inspection_finish_material(material: StandardMaterial3D,kind: String,scale: float) -> void:
    material.albedo_texture=_inspection_texture(kind)
    material.uv1_triplanar=true
    material.uv1_scale=Vector3.ONE*scale

# Cross sections are convex and ordered around the transverse perimeter.
# Explicit clockwise triangle winding, with outward flat normals.
static func _tri(s: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward: Vector3) -> void:
    var normal := (c-a).cross(b-a).normalized()
    if normal.dot(outward) < 0.0:
        var swap := b
        b = c
        c = swap
        normal = -normal
    for vertex in [a,b,c]:
        s.set_normal(normal)
        s.add_vertex(vertex)

static func _section(z: float, width: float, low: float, high: float) -> Array[Vector3]:
    var middle := lerpf(low,high,0.47)
    return [Vector3(-width*0.56,low,z),Vector3(width*0.56,low,z),Vector3(width,middle,z),
        Vector3(width*0.88,high,z),Vector3(-width*0.88,high,z),Vector3(-width,middle,z)]

# Smooth only along a strip of the hull; the six transverse structural
# chines and both end caps retain independent normals and exact positions.
static func _strip_normal(a: Vector3,b: Vector3,c: Vector3,d: Vector3,outward: Vector3) -> Vector3:
    var normal: Vector3=((c-a).cross(b-a)+(d-a).cross(c-a)).normalized()
    return normal if normal.dot(outward)>=0.0 else -normal

static func _tri_smooth(s: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,na: Vector3,nb: Vector3,nc: Vector3,outward: Vector3) -> void:
    if (c-a).cross(b-a).dot(outward)<0.0:
        var swap: Vector3=b
        b=c
        c=swap
        swap=nb
        nb=nc
        nc=swap
    s.set_normal(na)
    s.add_vertex(a)
    s.set_normal(nb)
    s.add_vertex(b)
    s.set_normal(nc)
    s.add_vertex(c)

static func _loft(key: String, rows: Array, smooth_length: bool=false) -> ArrayMesh:
    if _meshes.has(key):
        return _meshes[key] as ArrayMesh
    var rings: Array = []
    for row in rows:
        rings.append(_section(row[0],row[1],row[2],row[3]))
    var strip_normals: Array=[]
    if smooth_length:
        for i in range(rings.size()-1):
            var first: Array=rings[i]
            var second: Array=rings[i+1]
            var center:=Vector3.ZERO
            for vertex in first+second:
                center+=vertex
            center/=12.0
            var normals: Array[Vector3]=[]
            for j in range(6):
                var k: int=(j+1)%6
                var a: Vector3=first[j]
                var b: Vector3=first[k]
                var c: Vector3=second[k]
                var d: Vector3=second[j]
                normals.append(_strip_normal(a,b,c,d,(a+b+c+d)*0.25-center))
            strip_normals.append(normals)
    var s := SurfaceTool.new()
    s.begin(Mesh.PRIMITIVE_TRIANGLES)
    for i in range(rings.size()-1):
        var first: Array = rings[i]
        var second: Array = rings[i+1]
        var center := Vector3.ZERO
        for v in first+second:
            center += v
        center /= 12.0
        for j in range(6):
            var k := (j+1)%6
            var a: Vector3 = first[j]
            var b: Vector3 = first[k]
            var c: Vector3 = second[k]
            var d: Vector3 = second[j]
            var outward := (a+b+c+d)*0.25-center
            if smooth_length:
                var current: Vector3=strip_normals[i][j]
                var previous: Vector3=strip_normals[maxi(0,i-1)][j]
                var following: Vector3=strip_normals[mini(strip_normals.size()-1,i+1)][j]
                var near_normal: Vector3=(previous+current).normalized()
                var far_normal: Vector3=(current+following).normalized()
                _tri_smooth(s,a,b,c,near_normal,near_normal,far_normal,outward)
                _tri_smooth(s,a,c,d,near_normal,far_normal,far_normal,outward)
            else:
                _tri(s,a,b,c,outward)
                _tri(s,a,c,d,outward)
    for end in [0,rings.size()-1]:
        var ring: Array = rings[end]
        var center := Vector3.ZERO
        for v in ring:
            center += v
        center /= 6.0
        var outward := Vector3.FORWARD if end==0 else Vector3.BACK
        for j in range(6):
            _tri(s,center,ring[j],ring[(j+1)%6],outward)
    var mesh := s.commit()
    _meshes[key] = mesh
    return mesh

# Project sealed decorative panels onto the actual support triangles.
# The two skins and their perimeter form a closed mesh. No flat decal,
# transparency or depth-offset shader is needed.
static func _surface_point(support: Mesh, u: float, v: float, side: int) -> Vector3:
    var start := Vector3(u,v,-3.0) if side==0 else Vector3(side*2.0,v,u)
    var direction := Vector3.BACK if side==0 else Vector3(-side,0,0)
    if side==2:
        start=Vector3(u,3.0,v)
        direction=Vector3.DOWN
    var faces := support.get_faces()
    var best := INF
    var result := Vector3(INF,INF,INF)
    for i in range(0,faces.size(),3):
        var hit: Variant = Geometry3D.ray_intersects_triangle(start,direction,faces[i],faces[i+1],faces[i+2])
        if hit is Vector3:
            var p: Vector3 = hit
            var distance := start.distance_squared_to(p)
            if distance < best:
                best = distance
                result = p
    return result

static func _panel(key: String, support: Mesh, side: int, bounds: Rect2, columns: int, rows: int) -> ArrayMesh:
    if _meshes.has(key):
        return _meshes[key] as ArrayMesh
    var outward := Vector3.FORWARD if side==0 else Vector3(side,0,0)
    if side==2:
        outward=Vector3.UP
    var front: Array[Vector3] = []
    var back: Array[Vector3] = []
    for y in range(rows+1):
        for x in range(columns+1):
            var u := bounds.position.x+bounds.size.x*float(x)/columns
            var v := bounds.position.y+bounds.size.y*float(y)/rows
            var p := _surface_point(support,u,v,side)
            if not p.is_finite():
                push_error("M02 panel projection failed: "+key)
                return null
            front.append(p+outward*0.012)
            back.append(p-outward*0.016)
    var s := SurfaceTool.new()
    s.begin(Mesh.PRIMITIVE_TRIANGLES)
    var stride := columns+1
    for y in range(rows):
        for x in range(columns):
            var a := y*stride+x
            var b := a+1
            var c := b+stride
            var d := a+stride
            _tri(s,front[a],front[b],front[c],outward)
            _tri(s,front[a],front[c],front[d],outward)
            _tri(s,back[a],back[b],back[c],-outward)
            _tri(s,back[a],back[c],back[d],-outward)
    var perimeter: Array[int] = []
    for x in range(columns+1):
        perimeter.append(x)
    for y in range(1,rows+1):
        perimeter.append(y*stride+columns)
    for x in range(columns-1,-1,-1):
        perimeter.append(rows*stride+x)
    for y in range(rows-1,0,-1):
        perimeter.append(y*stride)
    for i in range(perimeter.size()):
        var a := perimeter[i]
        var b := perimeter[(i+1)%perimeter.size()]
        var rim := (front[b]-front[a]).cross(outward)
        # Front panels use x/y coordinates, side panels z/y; their winding differs.
        if side==1 or side==0 or side==2:
            rim = -rim
        _tri(s,front[a],back[a],back[b],rim)
        _tri(s,front[a],back[b],front[b],rim)
    var mesh := s.commit()
    _meshes[key] = mesh
    return mesh

static func _fitted_part(parent: Node3D, label: String, key: String, support: Mesh, side: int,
        bounds: Rect2, columns: int, rows: int, mat: Material) -> void:
    var mesh := _panel(key,support,side,bounds,columns,rows)
    if mesh==null:
        return
    var part := _part(parent,label,mesh,mat)
    part.set_meta("m02_fitted_panel",true)

# Contact is sampled around the entire circular post footprint, not just
# its centre. Cached per artistic variant, so fleets never repeat ray work.
static func _rail_foot(key: String,hull: Mesh,deck: Mesh,x: float,z: float) -> float:
    if _contacts.has(key):
        return float(_contacts[key])
    var lowest:=INF
    for offset in [Vector2.ZERO,Vector2(0.023,0),Vector2(-0.023,0),Vector2(0,0.023),Vector2(0,-0.023)]:
        var hull_hit:=_surface_point(hull,x+offset.x,z+offset.y,2)
        var deck_hit:=_surface_point(deck,x+offset.x,z+offset.y,2)
        var top: float=-INF
        if hull_hit.is_finite():
            top=hull_hit.y
        if deck_hit.is_finite():
            top=maxf(top,deck_hit.y)
        if not is_finite(top):
            push_error("M02 unsupported rail post: "+key)
            return NAN
        lowest=minf(lowest,top)
    _contacts[key]=lowest-0.008
    return float(_contacts[key])

static func _node(parent: Node3D, label: String, at: Vector3 = Vector3.ZERO) -> Node3D:
    var n := Node3D.new()
    n.name = label
    n.position = at
    parent.add_child(n)
    return n

static func _part(parent: Node3D, label: String, mesh: Mesh, mat: Material, at: Vector3 = Vector3.ZERO) -> MeshInstance3D:
    var n := MeshInstance3D.new()
    n.name = label
    n.mesh = mesh
    n.material_override = mat
    n.position = at
    parent.add_child(n)
    return n

static func _box(parent: Node3D, label: String, at: Vector3, extent: Vector3, mat: Material) -> MeshInstance3D:
    var key := "box:"+str(extent)
    if not _meshes.has(key):
        var mesh := BoxMesh.new()
        mesh.size = extent
        _meshes[key] = mesh
    return _part(parent,label,_meshes[key],mat,at)

static func _rod(parent: Node3D, label: String, at: Vector3, radius: float, height: float, mat: Material, lod: int) -> MeshInstance3D:
    var sides := 12 if lod==13 else (8 if lod==8 else 6)
    var key := "rod:%s:%s:%d"%[radius,height,sides]
    if not _meshes.has(key):
        var mesh := CylinderMesh.new()
        mesh.top_radius = radius
        mesh.bottom_radius = radius
        mesh.height = height
        mesh.radial_segments = sides
        mesh.rings = 0
        _meshes[key] = mesh
    return _part(parent,label,_meshes[key],mat,at)

static func _orb(parent: Node3D, label: String, at: Vector3, extent: Vector3, mat: Material, lod: int) -> MeshInstance3D:
    var key := "orb:%d"%lod
    if not _meshes.has(key):
        var mesh := SphereMesh.new()
        mesh.radius = 0.5
        mesh.height = 1.0
        mesh.radial_segments = 12 if lod==13 else 6
        mesh.rings = 6 if lod==13 else 3
        _meshes[key] = mesh
    var n := _part(parent,label,_meshes[key],mat,at)
    n.scale = extent
    return n

# Opaque closed effects for inspection only. Art-space profiles are shared
# across emitters, with fixed irregular contours rather than spherical beads.
static func _smoke_normal(point: Vector3) -> Vector3:
    return Vector3(point.x,point.y*0.85,point.z).normalized()

static func _inspection_fx_mesh(sharp: bool) -> ArrayMesh:
    var key: String="burst-v143" if sharp else "smoke-v145"
    if _meshes.has(key):
        return _meshes[key] as ArrayMesh
    var profile: Array=[[-0.22,0.29],[0.0,0.50],[0.22,0.29]] if sharp else [[-0.34,0.29],[-0.10,0.46],[0.15,0.43],[0.34,0.26]]
    var sides: int=12 if sharp else 10
    var rings: Array=[]
    for i in range(profile.size()):
        var ring: Array[Vector3]=[]
        for j in range(sides):
            var angle: float=TAU*float(j)/sides
            var irregular: float=1.0+0.14*sin(3.0*angle+0.7*i)+0.07*cos(5.0*angle-0.5*i)
            if sharp:
                irregular=(1.0 if j%2==0 else 0.59) if i==1 else (1.0 if j%2==0 else 0.86)
            var radius: float=float(profile[i][1])*irregular
            ring.append(Vector3(radius*cos(angle),float(profile[i][0]),radius*sin(angle)))
        rings.append(ring)
    var surface:=SurfaceTool.new()
    surface.begin(Mesh.PRIMITIVE_TRIANGLES)
    for i in range(rings.size()-1):
        for j in range(sides):
            var k: int=(j+1)%sides
            var a: Vector3=rings[i][j]
            var b: Vector3=rings[i][k]
            var c: Vector3=rings[i+1][k]
            var d: Vector3=rings[i+1][j]
            var out: Vector3=(a+b+c+d)*0.25
            out.y=0.0
            if sharp:
                _tri(surface,a,b,c,out)
                _tri(surface,a,c,d,out)
            else:
                _tri_smooth(surface,a,b,c,_smoke_normal(a),_smoke_normal(b),_smoke_normal(c),out)
                _tri_smooth(surface,a,c,d,_smoke_normal(a),_smoke_normal(c),_smoke_normal(d),out)
    for end in [0,rings.size()-1]:
        var pole:=Vector3(0,-0.5 if end==0 else 0.5,0)
        var out:=Vector3.DOWN if end==0 else Vector3.UP
        for j in range(sides):
            var a: Vector3=rings[end][j]
            var b: Vector3=rings[end][(j+1)%sides]
            if sharp:
                _tri(surface,pole,a,b,out)
            else:
                _tri_smooth(surface,pole,a,b,_smoke_normal(pole),_smoke_normal(a),_smoke_normal(b),out)
    var result:=surface.commit()
    _meshes[key]=result
    return result

static func _fx_volume(parent: Node3D,label: String,at: Vector3,extent: Vector3,mat: Material,lod: int,sharp: bool=false) -> MeshInstance3D:
    if lod!=13:
        return _orb(parent,label,at,extent,mat,lod)
    var part:=_part(parent,label,_inspection_fx_mesh(sharp),mat,at)
    part.scale=extent
    return part

# Inspection-only sculpted surface finish. Every piece is a closed panel
# projected onto the actual support, with a small intentional relief depth.
# The two tactical LODs never allocate this geometry.
static func _finish_panel(parent: Node3D,label: String,support: MeshInstance3D,side: int,bounds: Rect2,columns: int,rows: int,material: Material,offset: float=0.0) -> void:
    var mesh:=_panel("finish-v130:"+label,support.mesh,side,bounds,columns,rows)
    if mesh==null:
        return
    var outward: Vector3=Vector3.UP if side==2 else (Vector3.FORWARD if side==0 else Vector3(side,0,0))
    var part:=_part(parent,label,mesh,material,outward*offset)
    part.set_meta("m02_finish_surface",true)
    part.set_meta("m02_finish_support",str(support.name))
    part.set_meta("m02_finish_side",side)
    part.set_meta("m02_finish_offset",offset)

# One batched closed hexagonal hardware mesh per support. Both rings and
# caps are projected onto the actual support, rather than a floating decal.
static func _inspection_fasteners(parent: Node3D,label: String,support: MeshInstance3D,side: int,centers: Array,radius: float,bottom: float,top: float,material: Material) -> void:
    var key: String="hardware-v146:"+label
    if not _meshes.has(key):
        var surface:=SurfaceTool.new()
        surface.begin(Mesh.PRIMITIVE_TRIANGLES)
        var outward: Vector3=Vector3.UP if side==2 else Vector3(side,0,0)
        for center in centers:
            var uv: Vector2=center
            var lo: Array[Vector3]=[]
            var hi: Array[Vector3]=[]
            for j in range(6):
                var angle: float=TAU*float(j)/6.0
                var direction:=Vector2(cos(angle),sin(angle))
                var a: Vector2=uv+direction*radius
                var b: Vector2=uv+direction*radius*0.82
                var low: Vector3=_surface_point(support.mesh,a.x,a.y,side)
                var high: Vector3=_surface_point(support.mesh,b.x,b.y,side)
                if not low.is_finite() or not high.is_finite():
                    push_error("M02 hardware projection failed: "+label)
                    return
                lo.append(low+outward*bottom)
                hi.append(high+outward*top)
            var middle: Vector3=_surface_point(support.mesh,uv.x,uv.y,side)
            if not middle.is_finite():
                push_error("M02 hardware center failed: "+label)
                return
            for j in range(6):
                var k: int=(j+1)%6
                var radial: Vector3=(lo[j]+lo[k])*0.5-middle
                radial-=outward*radial.dot(outward)
                _tri(surface,lo[j],lo[k],hi[k],radial)
                _tri(surface,lo[j],hi[k],hi[j],radial)
                _tri(surface,middle+outward*bottom,lo[j],lo[k],-outward)
                _tri(surface,middle+outward*top,hi[j],hi[k],outward)
        _meshes[key]=surface.commit()
    var part:=_part(parent,label,_meshes[key],material)
    part.set_meta("m02_hardware",true)
    part.set_meta("m02_hardware_support",str(support.name))
    part.set_meta("m02_hardware_side",side)
    part.set_meta("m02_hardware_depths",Vector2(bottom,top))
    part.set_meta("m02_hardware_count",centers.size())

static func _apply_surface_finish(body: Node3D,cabin: Node3D,hull: MeshInstance3D,deck: MeshInstance3D,bridge: MeshInstance3D,roof: MeshInstance3D,dark: Material,steel: Material) -> void:
    var hull_finish:=_node(body,"InspectionHullFinish")
    var cabin_finish:=_node(cabin,"InspectionCabinFinish")
    var hardware:=_mat(Color("#9ba5aa"),0.44,0.58)
    for side in [-1,1]:
        _finish_panel(hull_finish,"Belt_%d"%side,hull,side,Rect2(-1.60,0.055,3.40,0.10),32,4,dark)
        _finish_panel(hull_finish,"RubRail_%d"%side,hull,side,Rect2(-1.45,0.395,3.20,0.035),16,1,steel)
        _finish_panel(hull_finish,"ServiceBase_%d"%side,hull,side,Rect2(1.30,0.22,0.44,0.14),3,2,dark)
        _finish_panel(hull_finish,"ServiceInset_%d"%side,hull,side,Rect2(1.33,0.245,0.38,0.09),3,2,steel,0.008)
        _finish_panel(cabin_finish,"SideSill_%d"%side,bridge,side,Rect2(-0.84,0.925,0.61,0.035),3,1,steel)
        _finish_panel(cabin_finish,"SideHeader_%d"%side,bridge,side,Rect2(-0.84,1.14,0.61,0.03),3,1,steel)
    _finish_panel(hull_finish,"BowHatch",deck,2,Rect2(-0.18,-1.92,0.36,0.44),2,2,dark)
    _finish_panel(hull_finish,"BowLid",deck,2,Rect2(-0.145,-1.885,0.29,0.37),2,2,steel,0.008)
    _finish_panel(hull_finish,"BowGrip",deck,2,Rect2(-0.10,-1.66,0.20,0.035),1,1,dark,0.013)
    _finish_panel(cabin_finish,"RoofHatch",roof,2,Rect2(-0.22,-0.76,0.44,0.36),2,2,dark)
    _finish_panel(cabin_finish,"RoofInset",roof,2,Rect2(-0.19,-0.73,0.38,0.30),2,2,steel,0.008)
    _finish_panel(cabin_finish,"FrontSill",bridge,0,Rect2(-0.275,0.955,0.55,0.035),2,1,steel)
    _finish_panel(cabin_finish,"FrontHeader",bridge,0,Rect2(-0.275,1.15,0.55,0.025),2,1,steel)
    # Narrow fitted inspection plates on the exposed forward walkway and hull.
    for side in [-1,1]:
        var x: float=-0.30 if side==-1 else 0.19
        _finish_panel(hull_finish,"WalkPlate_%d"%side,deck,2,Rect2(x,-1.48,0.11,0.18),2,2,steel)
        _finish_panel(hull_finish,"HullAccess_%d"%side,hull,side,Rect2(0.62,0.17,0.36,0.10),4,2,steel)
        # Recessed service detailing beneath the glazing, clear of its frame.
        _finish_panel(cabin_finish,"CabinServiceBase_%d"%side,bridge,side,Rect2(-0.65,0.68,0.34,0.15),3,2,dark)
        _finish_panel(cabin_finish,"CabinServiceInset_%d"%side,bridge,side,Rect2(-0.62,0.705,0.28,0.10),2,2,steel,0.006)
        # Aft walkway texture plates sit outside the central stern deck.
        var walk_x: float=-0.44 if side==-1 else 0.35
        _finish_panel(hull_finish,"AftWalk_%d"%side,deck,2,Rect2(walk_x,1.61,0.09,0.24),2,2,steel)
    _finish_panel(cabin_finish,"MastSeat",roof,2,Rect2(-0.13,-0.34,0.26,0.18),2,2,dark)
    for side in [-1,1]:
        _inspection_fasteners(hull_finish,"HullFasteners_%d"%side,hull,side,[Vector2(1.37,0.29),Vector2(1.67,0.29)],0.020,0.014,0.032,hardware)
        _inspection_fasteners(cabin_finish,"CabinFasteners_%d"%side,bridge,side,[Vector2(-0.59,0.73),Vector2(-0.37,0.73),Vector2(-0.59,0.78),Vector2(-0.37,0.78)],0.014,0.011,0.029,hardware)
    _inspection_fasteners(hull_finish,"BowFasteners",deck,2,[Vector2(-0.10,-1.84),Vector2(0.10,-1.84),Vector2(-0.10,-1.56),Vector2(0.10,-1.56)],0.017,0.014,0.031,hardware)
    _inspection_fasteners(cabin_finish,"RoofFasteners",roof,2,[Vector2(-0.145,-0.685),Vector2(0.145,-0.685),Vector2(-0.145,-0.475),Vector2(0.145,-0.475)],0.018,0.014,0.031,hardware)

# Local equipment supports follow the hull through all actions. The raised
# pod bases intentionally penetrate the deck and housing, not float above it.
static func _inspection_equipment(pod: Node3D,housing: MeshInstance3D,side: int,steel: Material,dark: Material) -> void:
    for i in range(2):
        _box(pod,"MountFoot_%d"%i,Vector3(0,-0.075,-0.26+0.53*i),Vector3(0.28,0.17,0.17),steel)
    _finish_panel(pod,"PodForward_%d"%side,housing,2,Rect2(-0.11,-0.28,0.22,0.16),2,2,dark)
    _finish_panel(pod,"PodAft_%d"%side,housing,2,Rect2(-0.13,0.18,0.26,0.21),2,2,dark)
    _finish_panel(pod,"PodService_%d"%side,housing,side,Rect2(-0.19,0.16,0.38,0.08),3,2,dark)
    _inspection_fasteners(pod,"PodFasteners_%d"%side,housing,2,[Vector2(-0.09,0.34),Vector2(0.09,0.34)],0.018,0.006,0.025,steel)

# Low, closed tapered foam crests instead of detached oval volumes.
# The tactical effects are deliberately left byte-for-byte equivalent.
static func _inspection_foam() -> ArrayMesh:
    return _loft("inspection_foam_v141",[
        [-0.50,0.10,-0.22,0.08],[-0.28,0.46,-0.32,0.50],
        [0.13,0.37,-0.24,0.32],[0.50,0.055,-0.08,0.025]])

static func _wake_rest(part: MeshInstance3D,side: int,index: int,inspection: bool) -> void:
    if inspection:
        part.position=Vector3(side*(0.49+0.17*index),0.025,1.93+0.38*index)
        part.scale=Vector3(0.24-0.025*index,0.035-0.004*index,0.70-0.035*index)
    else:
        part.position=Vector3(side*(0.55+0.19*index),0.025,1.86+0.41*index)
        part.scale=Vector3(0.16,0.035,0.54)
    part.rotation.y=0.0

static func build(faction: int = -1, detail: int = 13) -> Node3D:
    if faction < -1 or faction >= Style.FACTIONS.size():
        return null
    var lod := lod_for(detail)
    var root := Node3D.new()
    root.name = "M02LanchaMisilera"
    root.set_meta(FLAG,REVISION)
    root.set_meta("m02_lod",lod)
    root.set_meta("m02_faction",faction)
    var paint := _mat(_paint(faction),0.22,0.72)
    var steel := _mat(Color("#46535a"),0.46,0.62)
    var deck := _mat(Color("#353f43"),0.16,0.86)
    var dark := _mat(Color("#20282e"),0.08,0.91)
    var glass := _mat(Color("#263d49"),0.30,0.28)
    var accent := _mat(Color("#b8a279"),0.08,0.66)
    if lod==13:
        steel.albedo_color=Color("#657278")
        steel.metallic=0.55
        steel.roughness=0.52
        deck.albedo_color=Color("#4b5558")
        deck.roughness=0.78
        paint.roughness=0.64
        glass.albedo_color=Color("#344d5c")
        glass.roughness=0.22
        _inspection_finish_material(steel,"steel",2.8)
        _inspection_finish_material(deck,"deck",3.6)
        _inspection_finish_material(paint,"paint",1.8)
    root.set_meta("m02_paint",paint)
    var body := _node(root,"Body")
    var hull_rows: Array = [[-2.46,0.08,0.18,0.70],[-1.66,0.58,-0.13,0.60],[-0.75,0.78,-0.27,0.51],[0.82,0.80,-0.26,0.49],[2.20,0.57,-0.04,0.43]]
    if lod==13:
        hull_rows.insert(1,[-2.05,0.32,0.00,0.66])
        hull_rows.insert(4,[0.03,0.83,-0.28,0.50])
        hull_rows.insert(hull_rows.size()-1,[2.03,0.62,-0.08,0.45])
    var hull := _part(body,"Hull",_loft("hull:%d"%lod,hull_rows,lod==13),paint)
    var deck_part := _part(body,"Deck",_loft("deck",[[-2.18,0.14,0.59,0.66],[-1.52,0.49,0.53,0.60],[-0.65,0.70,0.48,0.55],[1.85,0.59,0.44,0.49],[2.08,0.49,0.43,0.48]]),deck)
    var cabin := _node(body,"Bridge")
    var bridge := _part(cabin,"Superstructure",_loft("bridge",[[-1.25,0.30,0.50,0.93],[-0.92,0.48,0.50,1.25],[-0.13,0.49,0.50,1.27],[0.38,0.38,0.50,0.90]]),paint)
    var roof := _part(cabin,"Roof",_loft("roof",[[-0.96,0.38,1.18,1.28],[-0.17,0.46,1.20,1.32],[0.23,0.34,1.11,1.21]]),steel)
    _fitted_part(cabin,"FrontGlazing","front-glass",bridge.mesh,0,Rect2(-0.255,0.99,0.51,0.16),1,1,glass)
    for side in [-1,1]:
        _fitted_part(cabin,"SideGlazing_%d"%side,"side-glass:%d"%side,bridge.mesh,side,Rect2(-0.82,0.96,0.57,0.18),2,1,glass)
    var sensor := _node(body,"Sensor",Vector3(0,1.28,-0.25))
    _rod(sensor,"Mast",Vector3(0,0.25,0),0.065,0.50,steel,lod)
    if lod==13:
        _rod(sensor,"MastCollar",Vector3(0,0.035,0),0.095,0.10,steel,lod)
        _part(sensor,"Scanner",_loft("scanner-v146",[[-0.075,0.14,-0.025,0.025],[-0.05,0.20,-0.045,0.045],[0.05,0.20,-0.045,0.045],[0.075,0.14,-0.025,0.025]]),dark,Vector3(0,0.52,0))
        _box(sensor,"ScannerCap",Vector3(0,0.565,0),Vector3(0.25,0.018,0.045),steel)
    else:
        _box(sensor,"Scanner",Vector3(0,0.52,0),Vector3(0.40,0.09,0.14),dark)
    # Abstract sealed pods are visual identifiers for the fictional game role.
    var equipment := _node(body,"Equipment",Vector3(0,0.48,0.89))
    for side in [-1,1]:
        var pod := _node(equipment,"Pod_%d"%side,Vector3(side*0.33,0.16,0.12))
        var housing := _part(pod,"Housing",_loft("pod",[[-0.49,0.18,0.0,0.29],[-0.32,0.24,0.0,0.34],[0.43,0.24,0.0,0.32],[0.55,0.18,0.0,0.26]]),steel)
        _box(pod,"Identification",Vector3(0,0.34,0.04),Vector3(0.30,0.035,0.17),accent)
        if lod>=8:
            _box(pod,"AccessCover",Vector3(0,0.17,0.55),Vector3(0.29,0.17,0.045),dark)
        if lod==13:
            _inspection_equipment(pod,housing,side,steel,dark)
    _box(body,"SternDeck",Vector3(0,0.54,1.83),Vector3(0.63,0.12,0.45),steel)
    if lod>=8:
        for side in [-1,1]:
            _fitted_part(body,"HullStripe_%d"%side,"stripe:%d:%d"%[lod,side],hull.mesh,side,Rect2(-0.65,0.32,1.77,0.06),16,4,accent)
            _fitted_part(cabin,"Frame_%d"%side,"frame:%d"%side,bridge.mesh,side,Rect2(-0.49,0.95,0.045,0.20),1,1,steel)
            cabin.get_node("Frame_%d"%side).position.x = side*0.008
            _box(body,"Vent_%d"%side,Vector3(side*0.34,0.60,0.42),Vector3(0.26,0.16,0.24),dark)
            var lamp_material:=_mat(Color("#b94036") if side==-1 else Color("#46a47b"),0.05,0.44)
            if lod==13:
                _box(body,"NavLampSeat_%d"%side,Vector3(side*0.46,1.14,-0.12),Vector3(0.07,0.095,0.13),dark)
                _part(body,"NavLamp_%d"%side,_loft("lamp-v146",[[-0.06,0.038,-0.032,0.032],[-0.04,0.055,-0.042,0.042],[0.04,0.055,-0.042,0.042],[0.06,0.038,-0.032,0.032]]),lamp_material,Vector3(side*0.51,1.14,-0.12))
            else:
                _box(body,"NavLamp_%d"%side,Vector3(side*0.49,1.14,-0.12),Vector3(0.11,0.085,0.12),lamp_material)
    if lod==13:
        for side in [-1,1]:
            for i in range(4):
                var x: float=side*0.50
                var z: float=-0.74+i*0.38
                _fitted_part(body,"DeckSeam_%d_%d"%[side,i],"deck-seam:%d:%d"%[side,i],deck_part.mesh,2,Rect2(x-0.06,z-0.0125,0.12,0.025),2,1,steel)
            for i in range(3):
                var x: float=side*0.50
                var z: float=1.32+i*0.25
                var foot: float=_rail_foot("rail:%d:%d"%[side,i],hull.mesh,deck_part.mesh,x,z)
                if is_finite(foot):
                    var top: float=0.805
                    _rod(body,"RailPost_%d_%d"%[side,i],Vector3(x,(top+foot)*0.5,z),0.023,top-foot,steel,lod)
            _box(body,"Rail_%d"%side,Vector3(side*0.50,0.80,1.57),Vector3(0.042,0.042,0.55),steel)
            for i in range(3):
                _box(cabin,"VentSlat_%d_%d"%[side,i],Vector3(side*0.37,0.79+i*0.055,0.28),Vector3(0.04,0.028,0.19),dark)
        _fitted_part(cabin,"FrontDivider","front-divider",bridge.mesh,0,Rect2(-0.019,0.98,0.038,0.18),1,1,steel)
        # Dividers overlay glass rather than sharing exactly the same depth.
        cabin.get_node("FrontDivider").position.z = -0.008
        for i in range(5):
            _box(body,"SternGrip_%d"%i,Vector3(0,0.61,1.66+i*0.075),Vector3(0.43,0.025,0.035),dark)
        _rod(sensor,"Antenna",Vector3(0.12,0.76,0.02),0.018,0.42,steel,lod)
        _apply_surface_finish(body,cabin,hull,deck_part,bridge,roof,dark,steel)
        root.set_meta("m02_finish_version","surface-v146")
    var damage := _node(body,"Damage")
    # D1 must read from either side, not just as a hidden deck mark.
    var scorch := _node(damage,"Scorch")
    _box(scorch,"DeckMark",Vector3(0.23,0.57,0.60),Vector3(0.31,0.045,0.40),dark)
    for side in [-1,1]:
        var stain := _panel("scorch:%d:%d"%[lod,side],hull.mesh,side,Rect2(-0.30,0.16,0.48,0.13),3,2)
        if stain!=null:
            _part(scorch,"HullMark_%d"%side,stain,dark)
    var smoke := _node(damage,"Smoke",Vector3(0,1.08,1.29))
    var smoke_mat := _mat(Color("#383c40"),0.0,1.0)
    _fx_volume(smoke,"PuffA",Vector3(0,0.21,0),Vector3(0.36,0.48,0.34),smoke_mat,lod)
    _fx_volume(smoke,"PuffB",Vector3(0.08,0.49,0.06),Vector3(0.43,0.48,0.40),smoke_mat,lod)
    # Extra overlapping smoke volumes are exclusive to the inspection model.
    if lod==13:
        var soot := _mat(Color("#292d31"),0.0,1.0)
        var ash := _mat(Color("#54595e"),0.0,1.0)
        _fx_volume(smoke,"PuffC",Vector3(-0.10,0.35,-0.07),Vector3(0.30,0.38,0.29),soot,lod)
        _fx_volume(smoke,"PuffD",Vector3(0.18,0.69,0.12),Vector3(0.37,0.40,0.35),ash,lod)
    # D3 flames sit above the fictional equipment, with smoke offset aft.
    # Two mirrored emitters keep the damaged state readable in 360 degrees.
    var fire := _node(damage,"Fire",Vector3(0,0.95,1.01))
    var flame_mat := _mat(Color("#f28b36"),0.0,0.95)
    flame_mat.emission_enabled = true
    flame_mat.emission = Color("#e85d23")
    if lod==13:
        # Closed tapered silhouette, shared by both emitters; no alpha sorting.
        var flame_shape := _loft("inspection_flame",[
            [-0.19,0.070,-0.065,0.065],
            [-0.09,0.135,-0.110,0.110],
            [0.08,0.100,-0.075,0.085],
            [0.25,0.018,-0.018,0.018]])
        var core := _mat(Color("#ffd27b"),0.0,0.9)
        core.emission_enabled = true
        core.emission = Color("#ffbc52")
        for side in [-1,1]:
            var tongue := _part(fire,"Flame_%d"%side,flame_shape,flame_mat,Vector3(side*0.34,0.20,0))
            tongue.rotation.x = -PI*0.5
            for face in [-1,1]:
                _orb(fire,"Core_%d_%d"%[side,face],Vector3(side*0.34,0.14,face*0.10),Vector3(0.13,0.21,0.10),core,lod)
    else:
        for side in [-1,1]:
            _orb(fire,"Flame_%d"%side,Vector3(side*0.34,0.20,0),Vector3(0.24,0.42,0.23),flame_mat,lod)
    var flash := _fx_volume(damage,"ActionFlash",Vector3(0,0.95,0.78),Vector3(0.18,0.18,0.18),flame_mat,lod,true)
    flash.visible = false
    # Water effects stay in actor space instead of inheriting hull roll or sinking.
    # Opaque low-profile foam meshes keep the Compatibility renderer path simple.
    var water := _node(root,"WaterFX")
    var wake := _node(water,"Wake")
    var foam := _mat(Color("#a8c5cd"),0.0,0.97)
    var ripple := _mat(Color("#71949f"),0.0,0.94)
    for side in [-1,1]:
        for i in range(4 if lod==13 else 2):
            if lod==13:
                var crest:=_part(wake,"Trail_%d_%d"%[side,i],_inspection_foam(),foam if i<2 else ripple)
                _wake_rest(crest,side,i,true)
            else:
                _orb(wake,"Trail_%d_%d"%[side,i],Vector3(side*(0.55+0.19*i),0.025,1.86+0.41*i),Vector3(0.16,0.035,0.54),foam if i==0 else ripple,lod)
    var disturbance := _node(water,"Disturbance")
    for i in range(8 if lod==13 else 4):
        if lod==13:
            _part(disturbance,"Foam_%d"%i,_inspection_foam(),foam if i%2==0 else ripple)
        else:
            _orb(disturbance,"Foam_%d"%i,Vector3.ZERO,Vector3(0.25,0.035,0.12),foam,lod)
    var impact := _fx_volume(damage,"ImpactFlash",Vector3(0.30,0.71,0.45),Vector3(0.40,0.34,0.40),_mat(Color("#f4c080"),0.0,0.90),lod,true)
    var impact_mat := impact.material_override as StandardMaterial3D
    impact_mat.emission_enabled = true
    impact_mat.emission = Color("#ff8b43")
    pose(root,"idle",0.0,0)
    return root

static func has_model(root: Node3D) -> bool:
    return is_instance_valid(root) and root.get_meta(FLAG,"")==REVISION and root.has_node("Body/Hull") and root.has_node("Body/Damage/Fire")

static func repaint(root: Node3D, faction: int) -> bool:
    if not has_model(root) or faction < -1 or faction >= Style.FACTIONS.size():
        return false
    var m := root.get_meta("m02_paint") as StandardMaterial3D
    if m==null:
        return false
    m.albedo_color = _paint(faction)
    root.set_meta("m02_faction",faction)
    return true

static func pose(root: Node3D, action: String, progress: float, stage: int = 0) -> bool:
    if not has_model(root) or not is_finite(progress) or not action in ["idle","move","attack","impact","sink"]:
        return false
    var t := clampf(progress,0.0,1.0)
    var d := clampi(stage,0,4)
    var inspection: bool=int(root.get_meta("m02_lod"))==13
    var body := root.get_node("Body") as Node3D
    var sensor := root.get_node("Body/Sensor") as Node3D
    var damage := root.get_node("Body/Damage") as Node3D
    var smoke := damage.get_node("Smoke") as Node3D
    var fire := damage.get_node("Fire") as Node3D
    var flash := damage.get_node("ActionFlash") as Node3D
    var impact := damage.get_node("ImpactFlash") as Node3D
    var wake := root.get_node("WaterFX/Wake") as Node3D
    var disturbance := root.get_node("WaterFX/Disturbance") as Node3D
    body.position = Vector3.ZERO
    body.rotation = Vector3.ZERO
    sensor.rotation.y = 0.0
    damage.get_node("Scorch").visible = d>=1
    smoke.visible = d>=2
    smoke.position = Vector3(0,1.08,1.29)
    fire.visible = d>=3
    fire.scale = Vector3.ONE
    flash.visible = false
    flash.scale = Vector3(0.18,0.18,0.18)
    impact.visible = false
    impact.scale = Vector3(0.40,0.34,0.40)
    if inspection:
        flash.rotation=Vector3.ZERO
        impact.rotation=Vector3.ZERO
    wake.visible = false
    disturbance.visible = false
    # Reset all moving meshes on every pose: no accumulated transforms on scrubbing.
    var puff_a := smoke.get_node("PuffA") as Node3D
    var puff_b := smoke.get_node("PuffB") as Node3D
    puff_a.position = Vector3(0,0.21,0)
    puff_b.position = Vector3(0.08,0.49,0.06)
    puff_a.scale = Vector3(0.36,0.48,0.34)
    puff_b.scale = Vector3(0.43,0.48,0.40)
    for trail in wake.get_children():
        var part := trail as MeshInstance3D
        var index := int(str(part.name).get_slice("_",2))
        var side := int(str(part.name).get_slice("_",1))
        _wake_rest(part,side,index,inspection)
    for foam_part in disturbance.get_children():
        var part := foam_part as MeshInstance3D
        part.position = Vector3.ZERO
        part.rotation = Vector3.ZERO
        part.scale = Vector3(0.18,0.035,0.58) if inspection else Vector3(0.25,0.035,0.12)
    if d>=4:
        body.rotation.z = 0.15
        body.position.y = -0.28
    match action:
        "move":
            body.rotation.z += sin(t*TAU)*0.09
            body.position.y += sin(t*TAU)*0.06
            sensor.rotation.y = t*TAU
            wake.visible = d<4
            for trail in wake.get_children():
                var part := trail as MeshInstance3D
                var index := int(str(part.name).get_slice("_",2))
                var side := int(str(part.name).get_slice("_",1))
                var wave := sin(t*TAU-index*1.3)
                if inspection:
                    # Shared drift keeps neighboring crests connected.
                    var drift: float=sin(t*TAU)
                    part.position.x += side*(0.025*wave+0.025*drift)
                    part.position.z += 0.035*wave+0.045*drift
                    part.scale.x *= 1.0+0.12*wave
                    part.rotation.y=side*(0.42+0.035*wave)
                else:
                    part.position.x += side*0.06*wave
                    part.position.z += 0.10*wave
                    part.scale.x *= 1.0+0.18*wave
                    part.rotation.y = side*0.28
        "attack":
            flash.visible = t>0.20 and t<0.42 and d<4
            var pulse := sin(clampf((t-0.20)/0.22,0.0,1.0)*PI)
            flash.scale *= 0.65+1.35*pulse
            if inspection:
                flash.scale *= 1.25
                flash.rotation=Vector3(0.20,t*TAU,0.15)
            body.rotation.x = -sin(t*PI)*0.045
        "impact":
            impact.visible = t>0.08 and t<0.34
            var pulse := sin(clampf((t-0.08)/0.26,0.0,1.0)*PI)
            impact.scale *= 0.45+1.0*pulse
            if inspection:
                impact.scale *= 1.12
                impact.rotation=Vector3(0.27,t*TAU,-0.16)
            body.rotation.z += sin(t*TAU)*0.12*(1.0-t)
            disturbance.visible = t>0.08 and t<0.70
        "sink":
            body.position.y -= 1.75*t
            body.rotation.z += 0.55*t
            disturbance.visible = t>0.05 and t<0.95
    if disturbance.visible:
        var amount := disturbance.get_child_count()
        var expansion := 0.75+0.80*t
        var envelope := maxf(0.08,sin(t*PI))
        for i in range(amount):
            var part := disturbance.get_child(i) as MeshInstance3D
            var angle := TAU*float(i)/float(amount)
            part.position = Vector3(cos(angle)*expansion,0.025,sin(angle)*expansion*1.65)
            if inspection:
                # Tangent to the expanding ellipse, with staggered lengths.
                part.rotation.y=atan2(-sin(angle),1.65*cos(angle))
                part.scale.z *= 1.0+0.15*float(i%2)
            else:
                part.rotation.y = -angle-PI*0.5
            part.scale *= envelope
    _damage_motion(smoke,fire,t)
    root.set_meta("m02_damage",d)
    return true

# Ambient motion modifies only existing smoke/fire transforms. No geometry,
# material, allocation, hull pose, or visibility change during idle playback.
static func _damage_motion(smoke: Node3D, fire: Node3D, phase: float) -> void:
    var wave:=sin(phase*TAU)
    if smoke.visible:
        var puff_a:=smoke.get_node("PuffA") as Node3D
        var puff_b:=smoke.get_node("PuffB") as Node3D
        var drift:=sin(phase*TAU+0.8)
        puff_a.position=Vector3(0,0.21,0)+Vector3(0.035*wave,0.05*wave,0.025*wave)
        puff_b.position=Vector3(0.08,0.49,0.06)+Vector3(0.065*drift,0.10*wave,0.05*wave)
        puff_a.scale=Vector3(0.36,0.48,0.34)*(1.0+0.10*wave)
        puff_b.scale=Vector3(0.43,0.48,0.40)*(1.0+0.12*drift)
        if smoke.has_node("PuffC"):
            var puff_c := smoke.get_node("PuffC") as Node3D
            var puff_d := smoke.get_node("PuffD") as Node3D
            var secondary := sin(phase*TAU+2.1)
            # Connected curved plume with the lowest pole embedded in the
            # aft housing. Keep the two tactical smoke poses unchanged.
            puff_a.position=Vector3(-0.21,0.09,0.02)+Vector3(0.02*wave,0.025*wave,0.02*wave)
            puff_a.scale=Vector3(0.42,0.55,0.40)*(1.0+0.07*wave)
            puff_b.position=Vector3(-0.10,0.35,0.10)+Vector3(0.035*drift,0.035*wave,0.025*wave)
            puff_b.scale=Vector3(0.48,0.51,0.45)*(1.0+0.09*drift)
            puff_c.position=Vector3(-0.25,0.25,-0.06)+Vector3(0.022*secondary,0.025*wave,0.02*secondary)
            puff_c.scale=Vector3(0.36,0.42,0.35)*(1.0+0.08*secondary)
            puff_d.position=Vector3(0.02,0.57,0.16)+Vector3(0.045*drift,0.05*secondary,0.025*wave)
            puff_d.scale=Vector3(0.44,0.45,0.41)*(1.0+0.09*wave)
            puff_a.rotation=Vector3(0.04*wave,0.18*wave,0.08*drift)
            puff_b.rotation=Vector3(0.06*secondary,0.65+0.24*drift,-0.12*wave)
            puff_c.rotation=Vector3(0.08*drift,1.30+0.20*secondary,0.12*wave)
            puff_d.rotation=Vector3(0.10*wave,2.10+0.23*wave,-0.14*secondary)
    if fire.visible:
        fire.scale=Vector3(1.0,1.0+0.12*wave,1.0)
        if fire.has_node("Core_-1_-1"):
            for side in [-1,1]:
                var pulse := sin(phase*TAU+side*0.9)
                var tongue := fire.get_node("Flame_%d"%side) as Node3D
                tongue.rotation.z = 0.12*pulse
                tongue.scale = Vector3(1.0+0.07*pulse,1.0,1.0+0.08*pulse)
                for face in [-1,1]:
                    var core := fire.get_node("Core_%d_%d"%[side,face]) as Node3D
                    core.scale = Vector3(0.13,0.21,0.10)*(1.0+0.10*pulse)

static func animate_ambient(root: Node3D, phase: float) -> bool:
    if not has_model(root) or not is_finite(phase):
        return false
    var stage:=int(root.get_meta("m02_damage",0))
    if stage<2 or stage>3:
        return false
    var smoke:=root.get_node("Body/Damage/Smoke") as Node3D
    var fire:=root.get_node("Body/Damage/Fire") as Node3D
    _damage_motion(smoke,fire,fposmod(phase,1.0))
    return true
