extends RefCounted
class_name TarvokaM03CorvetteV1

# Original game-space escort silhouette; bow -Z, stern +Z. Visual-only.
# Neither armament behavior, sonar, capture nor the commercial profile is defined here.
const Style=preload("res://scripts/ui/VisualStyle.gd")
const STEEL:=Color("#77868e")
const DARK:=Color("#303d46")
const DECK:=Color("#48575d")
const GLASS:=Color("#31586b")
const SAFETY:=Color("#b9a66d")
static var _geometry:Dictionary={}
# Static authored source meshes are immutable. Cache exact layouts,
# independent of faction materials, and never reuse a different transform.
static var _batch_cache:Dictionary={}
static var _batch_cache_hits:int=0
static var _batch_cache_misses:int=0
static var _deck_texture:ImageTexture
static var _deck_inspection_texture:ImageTexture
static var _drain_texture:ImageTexture
static var _steel_texture:ImageTexture
static var _roughness_texture:ImageTexture
static var _steel_normal:ImageTexture
static var _deck_normal:ImageTexture
static var _hull_finish_maps:Dictionary={}
static var _superstructure_maps:Dictionary={}
static var _glass_finish:ImageTexture
static var _service_maps:Dictionary={}
static var _shell_maps:Dictionary={}
static var _roof_finish_maps:Array[ImageTexture]=[]
static var _exhaust_maps:Array[ImageTexture]=[]
static var _smoke_texture:ImageTexture
static var _flame_texture:ImageTexture
static var _flash_texture:ImageTexture
static var _shock_texture:ImageTexture
static var _blast_texture:ImageTexture

static func _mat(color:Color, roughness:float=0.72, metallic:float=0.18)->StandardMaterial3D:
    var m:=StandardMaterial3D.new()
    m.albedo_color=color
    m.roughness=roughness
    m.metallic=metallic
    return m

static func _node(parent:Node3D,label:String,where:Vector3=Vector3.ZERO)->Node3D:
    var n:=Node3D.new()
    n.name=label
    n.position=where
    parent.add_child(n)
    return n

static func _put(parent:Node3D,label:String,mesh:Mesh,mat:Material,where:Vector3)->MeshInstance3D:
    var n:=MeshInstance3D.new()
    n.name=label
    n.mesh=mesh
    n.material_override=mat
    n.position=where
    parent.add_child(n)
    return n

static func _box(parent:Node3D,label:String,where:Vector3,size:Vector3,mat:Material)->MeshInstance3D:
    var key:String="box:"+str(size)
    var m:BoxMesh=_geometry.get(key) as BoxMesh
    if m==null:
        m=BoxMesh.new()
        m.size=size
        _geometry[key]=m
    return _put(parent,label,m,mat,where)

static func _round(parent:Node3D,label:String,where:Vector3,radius:float,height:float,sides:int,mat:Material,top:float=1.0)->MeshInstance3D:
    var key:String="round:"+str([radius,height,sides,top])
    var m:CylinderMesh=_geometry.get(key) as CylinderMesh
    if m==null:
        m=CylinderMesh.new()
        m.bottom_radius=radius
        m.top_radius=radius*top
        m.height=height
        m.radial_segments=sides
        m.rings=0
        _geometry[key]=m
    return _put(parent,label,m,mat,where)

# A hex head needs no redundant cap centre. 12 side triangles plus
# 4 per cap gives 20, rather than 24 on the original CylinderMesh.
# The external dimensions and mounting transforms are unchanged.
static func _fastener(parent:Node3D,label:String,where:Vector3,radius:float,height:float,mat:Material)->MeshInstance3D:
    var key:String="hex_head_v121:"+str([radius,height])
    var mesh:ArrayMesh=_geometry.get(key) as ArrayMesh
    if mesh==null:
        var low:=PackedVector3Array()
        var high:=PackedVector3Array()
        for i in range(6):
            var angle:float=TAU*float(i)/6.0
            var p:=Vector3(cos(angle)*radius,-height*0.5,sin(angle)*radius)
            low.append(p)
            high.append(p+Vector3.UP*height)
        var t:=SurfaceTool.new()
        t.begin(Mesh.PRIMITIVE_TRIANGLES)
        t.set_smooth_group(-1)
        for i in range(6):
            var j:int=(i+1)%6
            var radial:=Vector3(low[i].x+low[j].x,0,low[i].z+low[j].z)
            _face(t,low[i],low[j],high[j],radial,false)
            _face(t,low[i],high[j],high[i],radial,false)
        for i in range(1,5):
            _face(t,low[0],low[i],low[i+1],Vector3.DOWN,false)
            _face(t,high[0],high[i],high[i+1],Vector3.UP,false)
        t.generate_normals()
        mesh=t.commit()
        _geometry[key]=mesh
    return _put(parent,label,mesh,mat,where)

# Closed annular fitting with an intentional recessed bore. The hull
# under the fitting remains its own watertight mesh.
static func _annular(outer:Vector2,inner:Vector2,height:float,sides:int)->ArrayMesh:
    var key:String="annular:"+str([outer,inner,height,sides])
    if _geometry.has(key):
        return _geometry[key] as ArrayMesh
    var t:=SurfaceTool.new()
    t.begin(Mesh.PRIMITIVE_TRIANGLES)
    t.set_smooth_group(-1)
    for i in range(sides):
        var angle:float=TAU*float(i)/float(sides)
        var next:float=TAU*float(i+1)/float(sides)
        var u:=Vector2(cos(angle),sin(angle))
        var v:=Vector2(cos(next),sin(next))
        var a:=Vector3(u.x*outer.x,-height*0.5,u.y*outer.y)
        var b:=Vector3(v.x*outer.x,-height*0.5,v.y*outer.y)
        var c:=a+Vector3.UP*height
        var d:=b+Vector3.UP*height
        var e:=Vector3(u.x*inner.x,-height*0.5,u.y*inner.y)
        var f:=Vector3(v.x*inner.x,-height*0.5,v.y*inner.y)
        var g:=e+Vector3.UP*height
        var h:=f+Vector3.UP*height
        var radial:=Vector3(u.x+v.x,0,u.y+v.y)
        _face(t,a,b,d,radial,false)
        _face(t,a,d,c,radial,false)
        _face(t,e,f,h,-radial,false)
        _face(t,e,h,g,-radial,false)
        _face(t,c,d,h,Vector3.UP,false)
        _face(t,c,h,g,Vector3.UP,false)
        _face(t,a,b,f,Vector3.DOWN,false)
        _face(t,a,f,e,Vector3.DOWN,false)
    t.generate_normals()
    var mesh:ArrayMesh=t.commit()
    _geometry[key]=mesh
    return mesh

# Same radius, length and smooth radial side normals as the original
# octagonal cylinder. Triangulate each cap from its existing rim instead
# of a redundant centre, reducing 32 triangles to 28.
static func _compact_muzzle_collar()->ArrayMesh:
    const KEY: String="m03_compact_muzzle_collar_v133"
    if _geometry.has(KEY):
        return _geometry[KEY] as ArrayMesh
    var low:=PackedVector3Array()
    var high:=PackedVector3Array()
    for i in range(8):
        var angle:float=TAU*float(i)/8.0
        var p:=Vector3(cos(angle)*0.045,-0.024,sin(angle)*0.045)
        low.append(p)
        high.append(p+Vector3.UP*0.048)
    var t:=SurfaceTool.new()
    t.begin(Mesh.PRIMITIVE_TRIANGLES)
    for i in range(8):
        var j:int=(i+1)%8
        # Clockwise winding, explicit continuous radial normals.
        for p in [low[i],low[j],high[j],low[i],high[j],high[i]]:
            t.set_normal(Vector3(p.x,0.0,p.z).normalized())
            _vertex(t,p,false)
    for i in range(1,7):
        t.set_normal(Vector3.DOWN)
        _face(t,low[0],low[i],low[i+1],Vector3.DOWN,false)
        t.set_normal(Vector3.UP)
        _face(t,high[0],high[i],high[i+1],Vector3.UP,false)
    var mesh:ArrayMesh=t.commit()
    _geometry[KEY]=mesh
    return mesh

# Closed octagonal cup. 48 wall/rim triangles and six triangles on
# each cap (60 total); no added node and no redundant cap centres.
static func _recessed_muzzle()->ArrayMesh:
    const KEY: String="m03_recessed_muzzle_v133"
    if _geometry.has(KEY):
        return _geometry[KEY] as ArrayMesh
    var front:=PackedVector3Array()
    var back:=PackedVector3Array()
    var rim:=PackedVector3Array()
    var floor:=PackedVector3Array()
    for i in range(8):
        var angle:float=TAU*float(i)/8.0
        var direction:=Vector3(cos(angle),0.0,sin(angle))
        front.append(direction*0.026+Vector3.DOWN*0.006)
        back.append(direction*0.026+Vector3.UP*0.006)
        rim.append(direction*0.016+Vector3.DOWN*0.006)
        floor.append(direction*0.016+Vector3.UP*0.004)
    var t:=SurfaceTool.new()
    t.begin(Mesh.PRIMITIVE_TRIANGLES)
    t.set_smooth_group(-1)
    for i in range(8):
        var j:int=(i+1)%8
        var radial:=Vector3(front[i].x+front[j].x,0,front[i].z+front[j].z)
        _face(t,front[i],front[j],back[j],radial,false)
        _face(t,front[i],back[j],back[i],radial,false)
        _face(t,front[i],front[j],rim[j],Vector3.DOWN,false)
        _face(t,front[i],rim[j],rim[i],Vector3.DOWN,false)
        _face(t,rim[i],rim[j],floor[j],-radial,false)
        _face(t,rim[i],floor[j],floor[i],-radial,false)
    for i in range(1,7):
        _face(t,back[0],back[i],back[i+1],Vector3.UP,false)
        _face(t,floor[0],floor[i],floor[i+1],Vector3.DOWN,false)
    t.generate_normals()
    var mesh:ArrayMesh=t.commit()
    _geometry[KEY]=mesh
    return mesh

static func _ring(z:float,w:float,low:float,high:float)->PackedVector3Array:
    var span:float=high-low
    return PackedVector3Array([
        Vector3(-w*0.66,low,z),Vector3(w*0.66,low,z),
        Vector3(w,low+span*0.27,z),Vector3(w,high-span*0.20,z),
        Vector3(w*0.88,high,z),Vector3(-w*0.88,high,z),
        Vector3(-w,high-span*0.20,z),Vector3(-w,low+span*0.27,z)])

static func _vertex(tool:SurfaceTool,v:Vector3,paint_hull:bool)->void:
    tool.set_color(DARK.lerp(STEEL,smoothstep(-0.08,0.26,v.y)) if paint_hull else Color.WHITE)
    tool.add_vertex(v)

static func _face(tool:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,outward:Vector3,paint_hull:bool)->void:
    _vertex(tool,a,paint_hull)
    if (b-a).cross(c-a).dot(outward)>0.0:
        _vertex(tool,c,paint_hull)
        _vertex(tool,b,paint_hull)
    else:
        _vertex(tool,b,paint_hull)
        _vertex(tool,c,paint_hull)

static func _loft(key:String,rings:Array[PackedVector3Array],paint_hull:bool=false,compact_caps:bool=false)->ArrayMesh:
    # Convex eight-sided end planes require six triangles, not eight.
    # Only explicit inspection-only calls use this alternative topology.
    if compact_caps:
        key+=":compact_caps"
    if _geometry.has(key):
        return _geometry[key] as ArrayMesh
    var t:=SurfaceTool.new()
    t.begin(Mesh.PRIMITIVE_TRIANGLES)
    t.set_smooth_group(-1)
    for i in range(rings.size()-1):
        var center:Vector3=(rings[i][0]+rings[i][4]+rings[i+1][0]+rings[i+1][4])*0.25
        for k in range(8):
            var n:int=(k+1)%8
            var a:Vector3=rings[i][k]
            var b:Vector3=rings[i][n]
            var c:Vector3=rings[i+1][n]
            var d:Vector3=rings[i+1][k]
            var p:Vector3=(a+b+c+d)*0.25-center
            var outward:=Vector3(p.x,p.y,0)
            _face(t,a,b,c,outward,paint_hull)
            _face(t,a,c,d,outward,paint_hull)
    for i in [0,rings.size()-1]:
        var ring:PackedVector3Array=rings[i]
        if compact_caps:
            for k in range(1,7):
                _face(t,ring[0],ring[k],ring[k+1],Vector3.BACK if i>0 else Vector3.FORWARD,paint_hull)
        else:
            var center:=Vector3.ZERO
            for p in ring:
                center+=p/8.0
            for k in range(8):
                _face(t,center,ring[k],ring[(k+1)%8],Vector3.BACK if i>0 else Vector3.FORWARD,paint_hull)
    t.generate_normals()
    var mesh:ArrayMesh=t.commit()
    _geometry[key]=mesh
    return mesh

# One watertight hull skin. Vertex colours define the painted upper sheer,
# dark lower steel and non-slip deck without coplanar overlay geometry.
# The single mesh is shared by all eight factions; only material tint varies.
# One watertight hull, with an actual waterline division and neutral
# underwater paint. The split vertices lie on the original side plane.
# Authored strip normals follow the longitudinal curvature continuously.
# The deck edge and principal chines remain deliberate hard boundaries.
static func _hull_strip_normal(rings:Array[PackedVector3Array],station:int,band:int,vertex:int)->Vector3:
    var ring:PackedVector3Array=rings[station]
    var previous:PackedVector3Array=rings[maxi(station-1,0)]
    var following:PackedVector3Array=rings[mini(station+1,rings.size()-1)]
    var across:Vector3=ring[(band+1)%10]-ring[band]
    var along:Vector3=following[vertex]-previous[vertex]
    # Ring order is fixed: across x along is always the outward normal,
    # including the extremely narrow raked bow. No centroid heuristic.
    return across.cross(along).normalized()

static func _finish_hull_vertex(t:SurfaceTool,p:Vector3,band:int,normal:Vector3)->void:
    t.set_normal(normal)
    var c:Color=Color("#829198").lerp(Color("#d2dcdf"),smoothstep(-0.12,0.33,p.y))
    if band in [4,6]:
        c=Color.WHITE
    elif band==5:
        c=Color("#869398")
    elif band<0:
        c=c.lerp(Color.WHITE,smoothstep(0.30,0.43,p.y))
    t.set_color(c)
    # Face-local UVs: topsides longitudinal, deck/keel horizontal,
    # end caps transverse. All are nondegenerate, including raked ends.
    var u:float=(p.z+1.84)/3.56
    var v:float=(0.48-p.y)/0.61
    if band in [0,5]:
        u=(p.x+0.67)/1.34
        v=(p.z+1.84)/3.56
    elif band<0:
        u=(p.x+0.67)/1.34
    t.set_uv(Vector2(u,v))
    t.add_vertex(p)

static func _finish_hull_face(t:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,outward:Vector3,band:int,na:Vector3,nb:Vector3,nc:Vector3)->void:
    _finish_hull_vertex(t,a,band,na)
    if (b-a).cross(c-a).dot(outward)>0.0:
        _finish_hull_vertex(t,c,band,nc)
        _finish_hull_vertex(t,b,band,nb)
    else:
        _finish_hull_vertex(t,b,band,nb)
        _finish_hull_vertex(t,c,band,nc)

static func _waterline_ring(ring:PackedVector3Array)->PackedVector3Array:
    return PackedVector3Array([ring[0],ring[1],ring[2],ring[2].lerp(ring[3],0.36),ring[3],ring[4],ring[5],ring[6],ring[7].lerp(ring[6],0.36),ring[7]])

static func _finish_hull(original:Array[PackedVector3Array])->ArrayMesh:
    var key:String="hull_analytic_normals_v122"
    if _geometry.has(key):
        return _geometry[key] as ArrayMesh
    var rings:Array[PackedVector3Array]=[]
    for ring in original:
        rings.append(_waterline_ring(ring))
    var t:=SurfaceTool.new()
    t.begin(Mesh.PRIMITIVE_TRIANGLES)
    for i in range(rings.size()-1):
        var center:Vector3=(rings[i][0]+rings[i][5]+rings[i+1][0]+rings[i+1][5])*0.25
        for k in range(10):
            t.set_smooth_group(k)
            var n:int=(k+1)%10
            var a:Vector3=rings[i][k]
            var b:Vector3=rings[i][n]
            var c:Vector3=rings[i+1][n]
            var d:Vector3=rings[i+1][k]
            var p:Vector3=(a+b+c+d)*0.25-center
            var outward:=Vector3(p.x,p.y,0)
            var na:Vector3=_hull_strip_normal(rings,i,k,k)
            var nb:Vector3=_hull_strip_normal(rings,i,k,n)
            var nc:Vector3=_hull_strip_normal(rings,i+1,k,n)
            var nd:Vector3=_hull_strip_normal(rings,i+1,k,k)
            _finish_hull_face(t,a,b,c,outward,k,na,nb,nc)
            _finish_hull_face(t,a,c,d,outward,k,na,nc,nd)
    t.set_smooth_group(-1)
    for i in [0,rings.size()-1]:
        var ring:PackedVector3Array=rings[i]
        # On the waterline: the cap fan preserves the exact boundary
        # between the two paint finishes across the raked transom.
        var center:Vector3=(ring[3]+ring[8])*0.5
        var outward:Vector3=Vector3.BACK if i>0 else Vector3.FORWARD
        var cap_normal:Vector3=(ring[1]-ring[0]).cross(ring[2]-ring[0]).normalized()
        if cap_normal.dot(outward)<0.0:
            cap_normal=-cap_normal
        for k in range(10):
            _finish_hull_face(t,center,ring[k],ring[(k+1)%10],outward,-1,cap_normal,cap_normal,cap_normal)
    t.generate_tangents()
    var raw:ArrayMesh=t.commit()
    var arrays:Array=raw.surface_get_arrays(0)
    var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
    var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
    var colours:PackedColorArray=arrays[Mesh.ARRAY_COLOR]
    var uv:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
    var tangents:PackedFloat32Array=arrays[Mesh.ARRAY_TANGENT]
    var side_vertices:int=(rings.size()-1)*60
    var mesh:=ArrayMesh.new()
    # 0 = faction-painted topsides, 1 = deck, 2 = neutral lower hull.
    # Build surfaces without duplicating a single triangle.
    for surface in [0,1,2]:
        var sv:=PackedVector3Array()
        var sn:=PackedVector3Array()
        var sc:=PackedColorArray()
        var su:=PackedVector2Array()
        var st:=PackedFloat32Array()
        for i in range(vertices.size()):
            var side:bool=i<side_vertices
            var band:int=int(i/6)%10 if side else int((i-side_vertices)/3)%10
            var target:int=1 if side and band==5 else (2 if band in [0,1,2,8,9] else 0)
            if target==surface:
                sv.append(vertices[i])
                sn.append(normals[i])
                sc.append(colours[i])
                su.append(uv[i])
                for component in range(4):
                    st.append(tangents[i*4+component])
        var part:Array=[]
        part.resize(Mesh.ARRAY_MAX)
        part[Mesh.ARRAY_VERTEX]=sv
        part[Mesh.ARRAY_NORMAL]=sn
        part[Mesh.ARRAY_COLOR]=sc
        part[Mesh.ARRAY_TEX_UV]=su
        part[Mesh.ARRAY_TANGENT]=st
        mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,part)
    mesh.surface_set_name(0,"CascoPintado")
    mesh.surface_set_name(1,"CubiertaAntideslizante")
    mesh.surface_set_name(2,"ObraViva")
    _geometry[key]=mesh
    return mesh

# Closed longitudinal cabin and tapered mast. The exact existing side,
# rear ladder and radar attachment planes remain available to hardware.
static func _cabin_profile()->ArrayMesh:
    var rings:Array[PackedVector3Array]=[
        _ring(-0.625,0.36,-0.205,0.172),
        _ring(-0.54,0.44,-0.205,0.205),
        _ring(-0.43,0.455,-0.205,0.205),
        _ring(0.39,0.455,-0.205,0.205),
        _ring(0.53,0.425,-0.205,0.194),
        _ring(0.625,0.38,-0.205,0.17)]
    # Raked forward bulkhead, but keep the rear ladder, side access
    # panels, and the existing top bridge support on their exact planes.
    var front:PackedVector3Array=rings[0]
    for i in range(front.size()):
        var p:Vector3=front[i]
        p.z=lerpf(-0.65,-0.58,(p.y+0.205)/0.377)
        front[i]=p
    rings[0]=front
    return _cabin_uv_shell(_loft("cabin_raked_v119",rings,false,true))

# Project onto the dominant face plane, not a generic triplanar grain.
# Every triangle retains the original vertices, winding and flat normals.
# Three padded atlas zones: flanks, fore/aft bulkheads, upper/lower planes.
static func _cabin_uv_shell(raw:ArrayMesh,key:String="cabin_uv_shell_v128")->ArrayMesh:
    if _geometry.has(key):
        return _geometry[key] as ArrayMesh
    var arrays:Array=raw.surface_get_arrays(0)
    var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
    var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
    var bounds:AABB=raw.get_aabb()
    var t:=SurfaceTool.new()
    t.begin(Mesh.PRIMITIVE_TRIANGLES)
    for i in range(0,vertices.size(),3):
        var direction:Vector3=(vertices[i+1]-vertices[i]).cross(vertices[i+2]-vertices[i]).abs()
        var zone:int=0 if direction.x>=direction.y and direction.x>=direction.z else (1 if direction.z>=direction.y else 2)
        for j in range(3):
            var p:Vector3=vertices[i+j]
            var q:Vector3=(p-bounds.position)/bounds.size
            var uv:=Vector2(q.z,1.0-q.y) if zone==0 else (Vector2(q.x,1.0-q.y) if zone==1 else Vector2(q.x,q.z))
            t.set_normal(normals[i+j])
            t.set_color(Color.WHITE)
            t.set_uv(Vector2((float(zone)*128.0+4.0+120.0*uv.x)/384.0,(4.0+120.0*uv.y)/128.0))
            t.add_vertex(p)
    t.generate_tangents()
    var mesh:ArrayMesh=t.commit()
    _geometry[key]=mesh
    return mesh

# Six real longitudinal armour sections: a broad lower turret body,
# tapered upper front and rear and a chamfered shoulder.
static func _turret_profile()->ArrayMesh:
    var rings:Array[PackedVector3Array]=[
        _ring(-0.155,0.123,-0.095,0.061),
        _ring(-0.117,0.165,-0.095,0.091),
        _ring(-0.060,0.178,-0.095,0.095),
        _ring(0.070,0.175,-0.095,0.095),
        _ring(0.128,0.156,-0.095,0.086),
        _ring(0.155,0.128,-0.095,0.068)]
    return _loft("turret_sculpt_v114",rings,false,true)

# Lower roof edge remains attached to the bridge; the roof is an authored
# curved crown, with a distinct chamfer rather than a thick flat box.
static func _roof_profile()->ArrayMesh:
    var rings:Array[PackedVector3Array]=[
        _ring(-0.300,0.300,-0.0375,0.018),
        _ring(-0.252,0.372,-0.0375,0.035),
        _ring(-0.130,0.390,-0.0375,0.0375),
        _ring(0.180,0.388,-0.0375,0.0375),
        _ring(0.300,0.324,-0.0375,0.022)]
    return _loft("roof_sculpt_v114",rings,false,true)

static func _mast_profile()->ArrayMesh:
    var key:String="mast_profile_v110"
    if _geometry.has(key):
        return _geometry[key] as ArrayMesh
    var rings:Array[PackedVector3Array]=[
        _ring(-0.325,0.135,-0.135,0.135),
        _ring(-0.23,0.145,-0.14,0.14),
        _ring(-0.02,0.135,-0.13,0.13),
        _ring(0.16,0.116,-0.118,0.118),
        _ring(0.325,0.085,-0.085,0.085)]
    var raw:ArrayMesh=_loft("mast_profile_local_v110",rings,false,true)
    var arrays:Array=raw.surface_get_arrays(0)
    var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
    var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
    # Proper rotation preserves winding and places the loft on the Y axis.
    for i in range(vertices.size()):
        var v:Vector3=vertices[i]
        vertices[i]=Vector3(v.x,v.z,-v.y)
    for i in range(normals.size()):
        var n:Vector3=normals[i]
        normals[i]=Vector3(n.x,n.z,-n.y)
    arrays[Mesh.ARRAY_VERTEX]=vertices
    arrays[Mesh.ARRAY_NORMAL]=normals
    var result:=ArrayMesh.new()
    result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    _geometry[key]=result
    return result

static func _block(parent:Node3D,label:String,where:Vector3,size:Vector3,mat:Material,compact_caps:bool=false)->MeshInstance3D:
    var w:float=size.x*0.5
    var h:float=size.y*0.5
    var z:float=size.z*0.5
    var key:String="block:"+str(size)
    var rings:Array[PackedVector3Array]=[
        _ring(-z,w*0.84,-h,h*0.82),_ring(-z*0.77,w,-h,h),
        _ring(z*0.77,w,-h,h),_ring(z,w*0.84,-h,h*0.82)]
    return _put(parent,label,_loft(key,rings,false,compact_caps),mat,where)

# Original deterministic deck grain, no imported asset or runtime randomness.
static func _deck_grain()->ImageTexture:
    if _deck_texture!=null:
        return _deck_texture
    var image:=Image.create(64,64,false,Image.FORMAT_RGB8)
    for y in range(64):
        for x in range(64):
            var grain:float=float((x*17+y*31+(x*y)%23)%17)/255.0
            var value:float=0.87+grain
            if x%16==0 or y%16==0:
                value-=0.07
            image.set_pixel(x,y,Color(value,value,value))
    image.generate_mipmaps()
    _deck_texture=ImageTexture.create_from_image(image)
    return _deck_texture

# Inspection-only nonslip deck tiles with diagonal grip and drainage seams.
# Keep the neutral deck material tint, LOD8 grain and shared resources.
static func _deck_inspection_grain()->ImageTexture:
    if _deck_inspection_texture!=null:
        return _deck_inspection_texture
    var image:=Image.create(128,128,false,Image.FORMAT_RGB8)
    for y in range(128):
        for x in range(128):
            var u:float=float(x)
            var v:float=float(y)
            var seam:float=maxf(1.0-smoothstep(0.0,1.9,minf(fposmod(u,64.0),64.0-fposmod(u,64.0))),1.0-smoothstep(0.0,1.9,minf(fposmod(v,64.0),64.0-fposmod(v,64.0))))
            var grip:float=pow(maxf(0.0,cos((u+v)*TAU/16.0)*cos(v*TAU/16.0)),6.0)
            var grain:float=0.016*sin(u*1.7+v*2.1)+0.012*cos(u*2.4-v*0.9)
            var value:float=clampf(0.91+0.035*grip+grain-0.11*seam,0.74,0.98)
            image.set_pixel(x,y,Color(value,value,value))
    image.generate_mipmaps()
    _deck_inspection_texture=ImageTexture.create_from_image(image)
    return _deck_inspection_texture

# Opaque recessed-looking drain slots in an actual mounted cover plate.
# This is a surface texture, not a perforation through the hull.
static func _drain_grain()->ImageTexture:
    if _drain_texture!=null:
        return _drain_texture
    var image:=Image.create(192,128,false,Image.FORMAT_RGB8)
    for y in range(128):
        for x in range(192):
            var u:float=(float(x%64)+0.5)/64.0
            var v:float=(float(y%64)+0.5)/64.0
            var edge:float=minf(minf(u,1.0-u),minf(v,1.0-v))
            var slot:float=(1.0-smoothstep(0.14,0.20,absf(fposmod(v*5.0,1.0)-0.5)))*smoothstep(0.18,0.24,u)*(1.0-smoothstep(0.76,0.82,u))
            slot*=smoothstep(0.13,0.23,edge)
            var value:float=lerpf(0.66,0.17,slot)
            value=lerpf(0.86,value,smoothstep(0.025,0.10,edge))
            image.set_pixel(x,y,Color(value,value,value))
    image.generate_mipmaps()
    _drain_texture=ImageTexture.create_from_image(image)
    return _drain_texture

# Fine opaque mottling for the close inspection model. The tactical materials
# stay byte-identical and no per-instance textures or shader variants are made.
static func _steel_grain()->ImageTexture:
    if _steel_texture!=null:
        return _steel_texture
    var image:=Image.create(64,64,false,Image.FORMAT_RGB8)
    for y in range(64):
        for x in range(64):
            var grain:float=float((x*43+y*19+(x*y)%37)%23)/255.0
            var seam:float=0.05 if y%32==0 else 0.0
            var value:float=0.89+grain-seam
            image.set_pixel(x,y,Color(value,value,value))
    image.generate_mipmaps()
    _steel_texture=ImageTexture.create_from_image(image)
    return _steel_texture

# A separate mipmapped roughness map models paint grain without changing
# the faction swatch or allocating one texture per ship.
static func _roughness_grain()->ImageTexture:
    if _roughness_texture!=null:
        return _roughness_texture
    var image:=Image.create(64,64,false,Image.FORMAT_RGB8)
    for y in range(64):
        for x in range(64):
            var grain:float=float((x*37+y*29+x*y*3)%41)/255.0
            var value:float=0.72+grain
            if y%16==0:
                value-=0.11
            image.set_pixel(x,y,Color(value,value,value))
    image.generate_mipmaps()
    _roughness_texture=ImageTexture.create_from_image(image)
    return _roughness_texture

# Procedural tangent-space microrelief. A continuous shared normal map,
# not more physical mesh overlays; only inspection materials use it.
static func _finish_height(x:int,y:int,deck_finish:bool)->float:
    var px:float=TAU*float(posmod(x,64))/64.0
    var py:float=TAU*float(posmod(y,64))/64.0
    if deck_finish:
        # Staggered raised anti-slip lozenges plus subtle fine grain.
        var ridge:float=pow(maxf(0.0,cos(8.0*px+4.0*py)*cos(4.0*py)),6.0)
        return 0.42*ridge+0.025*sin(23.0*px+19.0*py)
    return 0.055*sin(17.0*px+11.0*py)+0.045*cos(13.0*px-19.0*py)+0.025*sin(29.0*py+7.0*px)

static func _finish_normal(deck_finish:bool)->ImageTexture:
    if deck_finish and _deck_normal!=null:
        return _deck_normal
    if not deck_finish and _steel_normal!=null:
        return _steel_normal
    var image:=Image.create(64,64,false,Image.FORMAT_RGB8)
    for y in range(64):
        for x in range(64):
            var dx:float=(_finish_height(x+1,y,deck_finish)-_finish_height(x-1,y,deck_finish))*0.58
            var dy:float=(_finish_height(x,y+1,deck_finish)-_finish_height(x,y-1,deck_finish))*0.58
            var n:Vector3=Vector3(-dx,-dy,1.0).normalized()
            image.set_pixel(x,y,Color(n.x*0.5+0.5,n.y*0.5+0.5,n.z*0.5+0.5))
    image.generate_mipmaps()
    var result:=ImageTexture.create_from_image(image)
    if deck_finish:
        _deck_normal=result
    else:
        _steel_normal=result
    return result

# Hull-space plating, directional drainage stains and coating wear.
# Values are authored in UV space, not world space, so paint follows
# the actual vessel from bow to stern and is shared across factions.
static func _hull_finish_sample(x:int,y:int,lower:bool)->Vector3:
    var xx:float=float(clampi(x,0,255))
    var yy:float=float(clampi(y,0,127))
    var row:int=int(yy/32.0)
    var offset:float=16.0*float(row%2)
    var seam_x:float=minf(fposmod(xx+offset,48.0),48.0-fposmod(xx+offset,48.0))
    var seam_y:float=minf(fposmod(yy,32.0),32.0-fposmod(yy,32.0))
    var weld:float=maxf(1.0-smoothstep(0.2,1.9,seam_x),1.0-smoothstep(0.15,1.6,seam_y))
    var panel:float=sin(float(row)*7.13+floor((xx+offset)/48.0)*4.2)
    var grain:float=0.5+0.24*sin(xx*1.77+yy*0.97)+0.16*cos(xx*0.57-yy*1.27)+0.10*sin(xx*2.29-yy*0.23)
    var streak:float=pow(maxf(0.0,cos(xx*0.19+0.12*sin(yy*0.08))),8.0)*smoothstep(0.0,17.0,fposmod(yy,32.0))
    var wear:float=0.0
    if lower:
        wear=0.10*smoothstep(56.0,106.0,yy)*(0.55+0.45*sin(xx*0.13+yy*0.11))
    var relief:float=0.20*weld+0.024*(grain-0.5)
    var value:float=clampf(0.92+0.035*panel+0.036*(grain-0.5)-0.105*weld-0.06*streak-wear,0.68,0.98)
    var rough:float=clampf((0.85 if lower else 0.76)+0.10*weld+0.06*streak+0.07*wear+0.04*(grain-0.5),0.60,0.97)
    return Vector3(relief,value,rough)

static func _apply_hull_finish(mat:StandardMaterial3D,lower:bool)->void:
    if not _hull_finish_maps.has(lower):
        var albedo:=Image.create(256,128,false,Image.FORMAT_RGB8)
        var rough:=Image.create(256,128,false,Image.FORMAT_RGB8)
        var normal:=Image.create(256,128,false,Image.FORMAT_RGB8)
        for y in range(128):
            for x in range(256):
                var p:Vector3=_hull_finish_sample(x,y,lower)
                var dx:float=(_hull_finish_sample(x+1,y,lower).x-_hull_finish_sample(x-1,y,lower).x)*0.55
                var dy:float=(_hull_finish_sample(x,y+1,lower).x-_hull_finish_sample(x,y-1,lower).x)*0.55
                var n:Vector3=Vector3(-dx,-dy,1.0).normalized()
                albedo.set_pixel(x,y,Color(p.y,p.y,p.y))
                rough.set_pixel(x,y,Color(p.z,p.z,p.z))
                normal.set_pixel(x,y,Color(n.x*0.5+0.5,n.y*0.5+0.5,n.z*0.5+0.5))
        var maps:Array[ImageTexture]=[]
        for image in [albedo,rough,normal]:
            image.generate_mipmaps()
            maps.append(ImageTexture.create_from_image(image))
        _hull_finish_maps[lower]=maps
    var maps:Array=_hull_finish_maps[lower]
    mat.albedo_texture=maps[0]
    mat.roughness_texture=maps[1]
    mat.roughness_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_RED
    mat.normal_enabled=true
    mat.normal_texture=maps[2]
    mat.normal_scale=0.76
    mat.uv1_triplanar=false
    mat.uv1_scale=Vector3.ONE
    mat.texture_repeat=false

# Restrained painted superstructure: larger sheet panels and fine
# drainage traces instead of the generic coarse steel grain.
# Inspection-only cached padded roof atlas. Geometry and hatch remain unchanged.
static func _roof_sample(u:float,v:float,zone:int)->Vector3:
    var seam:float=0.0
    var fastener:float=0.0
    var recess:float=0.0
    if zone==2:
        var edge:float=minf(minf(u,1.0-u),minf(v,1.0-v))
        seam=1.0-smoothstep(0.004,0.014,absf(edge-0.115))
        var inner:float=1.0-smoothstep(0.003,0.011,absf(edge-0.135))
        recess=maxf(seam,inner*0.48)
        for point in [Vector2(0.15,0.16),Vector2(0.50,0.13),Vector2(0.85,0.16),Vector2(0.87,0.50),Vector2(0.85,0.84),Vector2(0.50,0.87),Vector2(0.15,0.84),Vector2(0.13,0.50)]:
            var distance:float=Vector2(u,v).distance_to(point)
            fastener=maxf(fastener,(1.0-smoothstep(0.006,0.013,distance))*(1.0-0.38*(1.0-smoothstep(0.002,0.005,distance))))
    else:
        seam=1.0-smoothstep(0.006,0.020,absf(v-0.72))
        var division:float=1.0-smoothstep(0.004,0.015,absf(u-0.5))
        recess=maxf(seam,division*0.65)
        for x in [0.14,0.50,0.86]:
            fastener=maxf(fastener,1.0-smoothstep(0.010,0.020,Vector2(u,v).distance_to(Vector2(x,0.78))))
    var grain:float=0.005*sin(u*311.0+v*219.0)+0.004*cos(u*193.0-v*367.0)
    var tone:float=0.96-0.12*recess+0.045*fastener+grain
    var roughness:float=0.82+0.10*recess-0.05*fastener+grain
    return Vector3(clampf(tone,0.0,1.0),clampf(roughness,0.0,1.0),-0.075*recess+0.035*fastener+grain*0.10)

static func _roof_maps()->Array[ImageTexture]:
    if not _roof_finish_maps.is_empty():
        return _roof_finish_maps
    var albedo:=Image.create(384,128,false,Image.FORMAT_RGB8)
    var rough:=Image.create(384,128,false,Image.FORMAT_RGB8)
    var normal:=Image.create(384,128,false,Image.FORMAT_RGB8)
    var step:float=1.0/120.0
    for y in range(128):
        for x in range(384):
            var zone:int=int(float(x)/128.0)
            var u:float=clampf((float(x%128)-3.5)*step,0.0,1.0)
            var v:float=clampf((float(y)-3.5)*step,0.0,1.0)
            var d:Vector3=_roof_sample(u,v,zone)
            albedo.set_pixel(x,y,Color(d.x,d.x,d.x))
            rough.set_pixel(x,y,Color(d.y,d.y,d.y))
            var dx:float=_roof_sample(clampf(u+step,0.0,1.0),v,zone).z-_roof_sample(clampf(u-step,0.0,1.0),v,zone).z
            var dy:float=_roof_sample(u,clampf(v+step,0.0,1.0),zone).z-_roof_sample(u,clampf(v-step,0.0,1.0),zone).z
            var n:Vector3=Vector3(-dx*1.1,-dy*1.1,1.0).normalized()
            normal.set_pixel(x,y,Color(n.x*0.5+0.5,n.y*0.5+0.5,n.z*0.5+0.5))
    var result:Array[ImageTexture]=[]
    for image in [albedo,rough,normal]:
        image.generate_mipmaps()
        result.append(ImageTexture.create_from_image(image))
    _roof_finish_maps=result
    return _roof_finish_maps

static func _superstructure_finish(mat:StandardMaterial3D,roof:bool)->void:
    if not _superstructure_maps.has(roof):
        var albedo:=Image.create(128,128,false,Image.FORMAT_RGB8)
        var rough:=Image.create(128,128,false,Image.FORMAT_RGB8)
        for y in range(128):
            for x in range(128):
                var xx:float=float(x)
                var yy:float=float(y)
                var seam:float=1.0-smoothstep(0.0,1.7,minf(fposmod(xx,64.0),64.0-fposmod(xx,64.0)))
                var seam_y:float=1.0-smoothstep(0.0,1.4,minf(fposmod(yy,64.0),64.0-fposmod(yy,64.0)))
                var joint:float=maxf(seam,seam_y)
                var grain:float=0.012*sin(xx*2.1+yy*1.3)+0.008*cos(xx*0.91-yy*2.3)
                var drip:float=pow(maxf(0.0,cos(xx*TAU/32.0)),12.0)*smoothstep(3.0,24.0,fposmod(yy,64.0))*(1.0-smoothstep(45.0,63.0,fposmod(yy,64.0)))
                var tone:float=0.95+grain-0.055*joint-(0.012 if roof else 0.032)*drip
                var finish:float=(0.72 if roof else 0.65)+0.12*joint+0.035*drip+grain
                albedo.set_pixel(x,y,Color(tone,tone,tone))
                rough.set_pixel(x,y,Color(finish,finish,finish))
        var maps:Array[ImageTexture]=[]
        for image in [albedo,rough]:
            image.generate_mipmaps()
            maps.append(ImageTexture.create_from_image(image))
        _superstructure_maps[roof]=maps
    var maps:Array=_superstructure_maps[roof]
    _inspection_steel(mat)
    mat.albedo_texture=maps[0]
    mat.roughness_texture=maps[1]
    mat.normal_scale=0.18
    mat.uv1_scale=Vector3(1.6,1.6,1.6)

# Original opaque glazing with a subdued upper reflection band and
# dark edge, repeated per BoxMesh UV atlas cell. No transparent glass.
static func _glazing_finish()->ImageTexture:
    if _glass_finish!=null:
        return _glass_finish
    var image:=Image.create(192,128,false,Image.FORMAT_RGB8)
    for y in range(128):
        for x in range(192):
            var u:float=(float(x%64)+0.5)/64.0
            var v:float=(float(y%64)+0.5)/64.0
            var edge:float=smoothstep(0.0,0.09,minf(minf(u,1.0-u),minf(v,1.0-v)))
            var reflection:float=(1.0-smoothstep(0.13,0.42,v))*smoothstep(0.09,0.24,u)*(1.0-smoothstep(0.85,0.97,u))
            var diagonal:float=1.0-smoothstep(0.025,0.13,absf(v-(0.14+0.30*u)))
            var tint:Color=Color("#344d5b").lerp(Color("#9dbfcb"),0.57*reflection+0.16*diagonal)
            tint=Color("#263541").lerp(tint,edge)
            image.set_pixel(x,y,tint)
    image.generate_mipmaps()
    _glass_finish=ImageTexture.create_from_image(image)
    return _glass_finish

# Closed vent and access-door geometry already exists. Give the inspection
# version a dedicated opaque, mipmapped relief atlas rather than adding
# more coplanar meshes. Each BoxMesh face uses the same 64px tile.
static func _service_relief(u:float,v:float,vent:bool)->Vector2:
    var edge:float=minf(minf(u,1.0-u),minf(v,1.0-v))
    var seam:float=1.0-smoothstep(0.012,0.028,absf(edge-0.14))
    if vent:
        var inner:float=smoothstep(0.09,0.16,edge)
        var phase:float=fposmod(v*6.0,1.0)
        var slot:float=(1.0-smoothstep(0.13,0.29,absf(phase-0.23)))*inner
        var lip:float=(1.0-smoothstep(0.05,0.17,absf(phase-0.53)))*inner
        return Vector2(slot,0.15*lip-0.18*slot)
    var bolt:float=0.0
    for x in [0.08,0.92]:
        for y in [0.08,0.92]:
            bolt=maxf(bolt,1.0-smoothstep(0.019,0.039,Vector2(u-x,v-y).length()))
    return Vector2(seam,0.13*smoothstep(0.15,0.21,edge)-0.09*seam+0.12*bolt)

static func _service_finish(vent:bool)->StandardMaterial3D:
    if not _service_maps.has(vent):
        var albedo:=Image.create(192,128,false,Image.FORMAT_RGB8)
        var normal:=Image.create(192,128,false,Image.FORMAT_RGB8)
        var step:float=1.0/64.0
        for y in range(128):
            for x in range(192):
                var u:float=(float(x%64)+0.5)*step
                var v:float=(float(y%64)+0.5)*step
                var detail:Vector2=_service_relief(u,v,vent)
                var base:Color=Color("#53666f") if vent else Color("#76868d")
                var recess:Color=Color("#17242d") if vent else Color("#394b54")
                var tone:Color=base.lerp(recess,detail.x*0.92)
                tone=tone.lightened(maxf(0.0,detail.y)*0.65)
                albedo.set_pixel(x,y,tone)
                var dx:float=_service_relief(clampf(u+step,0.0,1.0),v,vent).y-_service_relief(clampf(u-step,0.0,1.0),v,vent).y
                var dy:float=_service_relief(u,clampf(v+step,0.0,1.0),vent).y-_service_relief(u,clampf(v-step,0.0,1.0),vent).y
                var n:Vector3=Vector3(-dx*1.25,-dy*1.25,1.0).normalized()
                normal.set_pixel(x,y,Color(n.x*0.5+0.5,n.y*0.5+0.5,n.z*0.5+0.5))
        var maps:Array[ImageTexture]=[]
        for image in [albedo,normal]:
            image.generate_mipmaps()
            maps.append(ImageTexture.create_from_image(image))
        _service_maps[vent]=maps
    var maps:Array=_service_maps[vent]
    var mat:=_mat(Color.WHITE,0.82 if vent else 0.72,0.12 if vent else 0.18)
    mat.albedo_texture=maps[0]
    mat.normal_enabled=true
    mat.normal_texture=maps[1]
    mat.normal_scale=0.55
    mat.texture_repeat=false
    return mat

# Large-scale panel placement is specific to each shell face. Longitudinal
# welds, a lower splash band and restrained weathering use the actual UVs,
# preserving the original faction tint and leaving the hull watertight.
static func _cabin_panel(u:float,v:float,zone:int,equipment:bool=false)->Vector3:
    # Bridge and mast use fewer, larger welded sheets at their scale.
    # The V1.28 cabin atlas is byte-for-byte the same calculation.
    var count:float=4.0 if zone==0 else (2.0 if zone==1 else 3.0)
    if equipment:
        count=2.0 if zone!=2 else 1.0
    var local:float=u*count
    var sx:float=1.0-smoothstep(0.006,0.017,absf(local-roundf(local))/count)
    var sy:float=1.0-smoothstep(0.006,0.018,minf(absf(v-0.18),absf(v-0.82)))
    var seam:float=maxf(sx,sy)
    var drip:float=pow(maxf(0.0,cos(u*TAU*count)),14.0)*smoothstep(0.18,0.42,v)*(1.0-smoothstep(0.78,0.98,v))
    var bolt:float=(1.0-smoothstep(0.008,0.018,absf(local-roundf(local))/count))*(1.0-smoothstep(0.009,0.021,minf(absf(v-0.14),absf(v-0.86))))
    var grain:float=0.009*sin(u*311.0+v*219.0)+0.006*cos(u*193.0-v*367.0)
    var splash:float=smoothstep(0.80,0.98,v) if zone!=2 else 0.0
    var tone:float=0.97-0.15*seam-0.05*drip-0.085*splash+0.08*bolt+grain
    if zone==2:
        tone-=0.035
    if equipment:
        # Slightly deeper coating along the shoulder and bottom edge.
        # Avoid coarse repeated grain and keep the painted faction tint.
        tone-=0.018+0.035*smoothstep(0.86,0.98,v)
    return Vector3(clampf(tone,0.0,1.0),clampf(0.84+0.11*seam+0.035*drip+grain,0.0,1.0),-0.12*seam+0.09*bolt+grain*0.20)

static func _cabin_shell_finish(mat:StandardMaterial3D,equipment:bool=false)->void:
    if not _shell_maps.has(equipment):
        var albedo:=Image.create(384,128,false,Image.FORMAT_RGB8)
        var rough:=Image.create(384,128,false,Image.FORMAT_RGB8)
        var normal:=Image.create(384,128,false,Image.FORMAT_RGB8)
        var step:float=1.0/120.0
        for y in range(128):
            for x in range(384):
                var zone:int=int(x/128)
                var u:float=clampf((float(x%128)-3.5)*step,0.0,1.0)
                var v:float=clampf((float(y)-3.5)*step,0.0,1.0)
                var detail:Vector3=_cabin_panel(u,v,zone,equipment)
                albedo.set_pixel(x,y,Color(detail.x,detail.x,detail.x))
                rough.set_pixel(x,y,Color(detail.y,detail.y,detail.y))
                var dx:float=_cabin_panel(clampf(u+step,0.0,1.0),v,zone,equipment).z-_cabin_panel(clampf(u-step,0.0,1.0),v,zone,equipment).z
                var dy:float=_cabin_panel(u,clampf(v+step,0.0,1.0),zone,equipment).z-_cabin_panel(u,clampf(v-step,0.0,1.0),zone,equipment).z
                var n:Vector3=Vector3(-dx*1.35,-dy*1.35,1.0).normalized()
                normal.set_pixel(x,y,Color(n.x*0.5+0.5,n.y*0.5+0.5,n.z*0.5+0.5))
        var maps:Array[ImageTexture]=[]
        for image in [albedo,rough,normal]:
            image.generate_mipmaps()
            maps.append(ImageTexture.create_from_image(image))
        _shell_maps[equipment]=maps
    var maps:Array=_shell_maps[equipment]
    mat.albedo_texture=maps[0]
    mat.roughness_texture=maps[1]
    mat.roughness_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_RED
    mat.normal_enabled=true
    mat.normal_texture=maps[2]
    mat.normal_scale=0.30 if equipment else 0.38
    mat.texture_repeat=false
    mat.roughness=0.94
    mat.metallic=0.10
    mat.metallic_specular=0.30

# V1.31: closed tapered exhaust body keeps every original vertex,
# index and normal. Remap the cylindrical side into a dedicated padded
# atlas region; caps use a separate opaque dark patch.
static func _exhaust_uv_shell(raw:Mesh)->ArrayMesh:
    var key:String="exhaust_uv_shell_v131"
    if _geometry.has(key):
        return _geometry[key] as ArrayMesh
    var arrays:Array=raw.surface_get_arrays(0)
    var positions:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
    var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
    var source_uv:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
    var uv:=PackedVector2Array()
    for i in range(positions.size()):
        var p:Vector3=positions[i]
        if absf(normals[i].y)>0.99:
            var x:float=clampf(p.x/0.174+0.5,0.0,1.0)
            var z:float=clampf(p.z/0.174+0.5,0.0,1.0)
            uv.append(Vector2((4.5+183.0*x)/192.0,(101.5+22.0*z)/128.0))
        else:
            var u:float=clampf(source_uv[i].x,0.0,1.0)
            var height:float=clampf(0.5-p.y/0.24,0.0,1.0)
            uv.append(Vector2((4.5+183.0*u)/192.0,(4.5+87.0*height)/128.0))
    arrays[Mesh.ARRAY_TEX_UV]=uv
    var mesh:=ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    _geometry[key]=mesh
    return mesh

static func _exhaust_finish()->StandardMaterial3D:
    if _exhaust_maps.is_empty():
        var albedo:=Image.create(192,128,false,Image.FORMAT_RGB8)
        var rough:=Image.create(192,128,false,Image.FORMAT_RGB8)
        for y in range(128):
            for x in range(192):
                var tone:=Color("#222a2e")
                var roughness:float=0.96
                if y<96:
                    var u:float=clampf((float(x)-4.0)/183.0,0.0,1.0)
                    var v:float=clampf((float(y)-4.0)/87.0,0.0,1.0)
                    # Soot is concentrated at the outlet, not uniformly
                    # painted over the entire stack. Periodic longitudinal
                    # streaks and a welded lower band read at inspection zoom.
                    var soot:float=(1.0-smoothstep(0.06,0.54,v))*(0.82+0.10*cos(u*TAU*7.0)+0.06*sin(u*TAU*13.0))
                    var heat:float=(1.0-smoothstep(0.12,0.29,absf(v-0.35)))*0.28
                    var weld:float=1.0-smoothstep(0.012,0.032,absf(v-0.75))
                    var long_seam:float=1.0-smoothstep(0.006,0.018,minf(minf(u,1.0-u),absf(u-0.5)))
                    var streak:float=0.5+0.5*cos(u*TAU*9.0+0.7*sin(v*TAU))
                    tone=Color("#59666b").lerp(Color("#67594b"),heat)
                    tone=tone.lerp(Color("#20272c"),clampf(soot,0.0,0.96))
                    tone=tone.darkened(0.17*maxf(weld,long_seam)+0.045*streak)
                    var edge:float=1.0-smoothstep(0.008,0.022,absf(v-0.778))
                    tone=tone.lightened(edge*0.13)
                    roughness=clampf(0.78+0.16*soot+0.04*weld+0.025*streak,0.0,1.0)
                albedo.set_pixel(x,y,tone)
                rough.set_pixel(x,y,Color(roughness,roughness,roughness))
        for image in [albedo,rough]:
            image.generate_mipmaps()
            _exhaust_maps.append(ImageTexture.create_from_image(image))
    var mat:=_mat(Color.WHITE,0.94,0.18)
    mat.albedo_texture=_exhaust_maps[0]
    mat.roughness_texture=_exhaust_maps[1]
    mat.roughness_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_RED
    mat.metallic_specular=0.32
    mat.texture_repeat=false
    return mat

static func _inspection_steel(mat:StandardMaterial3D)->void:
    mat.normal_enabled=true
    mat.normal_texture=_finish_normal(false)
    mat.normal_scale=0.48
    mat.albedo_texture=_steel_grain()
    mat.roughness_texture=_roughness_grain()
    mat.roughness_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_RED
    mat.uv1_triplanar=true
    mat.uv1_scale=Vector3(2.2,2.2,2.2)
    mat.uv1_triplanar_sharpness=5.0

# The midship hull side is one planar section (-0.77 <= z <= 0.58).
# Fit closed panel plates to its actual slope rather than floating above it.
# A closed rail segment oriented between two authored attachment points.
static func _beam(parent:Node3D,label:String,start:Vector3,end:Vector3,width:float,mat:Material)->MeshInstance3D:
    var direction:Vector3=end-start
    var part:=_box(parent,label,(start+end)*0.5,Vector3(width,width,direction.length()),mat)
    var up:Vector3=Vector3.FORWARD if absf(direction.normalized().dot(Vector3.UP))>0.95 else Vector3.UP
    part.basis=Basis.looking_at(direction,up)
    return part

static func _hull_plate(ship:Node3D,side:int,label:String,z:float,y:float,length:float,height:float,mat:Material,offset:float=0.003,thickness:float=0.014)->MeshInstance3D:
    var slope:float=(0.67-0.62)/(0.58+0.77)
    var x:float=0.62+(z+0.77)*slope
    var n:=_box(ship,label,Vector3(float(side)*(x+offset),y,z),Vector3(thickness,height,length),mat)
    n.rotation.y=float(side)*atan(slope)
    return n

static func _smoke_vertex(t:SurfaceTool,p:Vector3)->void:
    var tone:Color=Color("#292e32").lerp(Color("#899194"),smoothstep(0.0,0.93,p.y))
    var mottling:float=0.5+0.30*sin(16.0*p.x+10.0*p.z+17.0*p.y)+0.20*cos(27.0*p.z-7.0*p.y)
    t.set_color(tone.darkened(0.20).lerp(tone.lightened(0.14),clampf(mottling,0.0,1.0)))
    t.add_vertex(p)

static func _smoke_face(t:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,outward:Vector3)->void:
    _smoke_vertex(t,a)
    if (b-a).cross(c-a).dot(outward)>0.0:
        _smoke_vertex(t,c)
        _smoke_vertex(t,b)
    else:
        _smoke_vertex(t,b)
        _smoke_vertex(t,c)

# One continuous, closed lobed plume instead of four visibly stacked cones.
static func _smoke_mesh(sides:int)->ArrayMesh:
    var key:String="smoke:"+str(sides)
    if _geometry.has(key):
        return _geometry[key] as ArrayMesh
    var heights:Array[float]=[0.0,0.13,0.28,0.42,0.58,0.75,0.89]
    var radii:Array[float]=[0.048,0.112,0.175,0.133,0.218,0.173,0.048]
    if sides>=10:
        heights=[0.0,0.10,0.20,0.31,0.42,0.54,0.66,0.79,0.91]
        radii=[0.048,0.105,0.153,0.186,0.142,0.218,0.186,0.155,0.043]
    var rings:Array[PackedVector3Array]=[]
    var centers:Array[Vector3]=[]
    for i in range(heights.size()):
        var h:float=heights[i]
        var center:=Vector3(0.12*h+0.045*sin(11.0*h)*smoothstep(0.0,0.2,h),h,0.36*h*h+0.035*sin(8.0*h))
        centers.append(center)
        var ring:=PackedVector3Array()
        for j in range(sides):
            var angle:float=TAU*float(j)/float(sides)+0.11*sin(float(i))
            var radius:float=radii[i]*(1.0+0.22*sin(3.0*angle+0.93*i)+0.08*cos(5.0*angle-0.44*i))
            ring.append(center+Vector3(cos(angle)*radius,0,sin(angle)*radius))
        rings.append(ring)
    var t:=SurfaceTool.new()
    t.begin(Mesh.PRIMITIVE_TRIANGLES)
    t.set_smooth_group(0)
    for i in range(rings.size()-1):
        for j in range(sides):
            var k:int=(j+1)%sides
            var a:Vector3=rings[i][j]
            var b:Vector3=rings[i][k]
            var c:Vector3=rings[i+1][k]
            var d:Vector3=rings[i+1][j]
            var outward:Vector3=(a+b+c+d-centers[i]*2.0-centers[i+1]*2.0)*0.25
            _smoke_face(t,a,b,c,outward)
            _smoke_face(t,a,c,d,outward)
    for i in [0,rings.size()-1]:
        for j in range(sides):
            _smoke_face(t,centers[i],rings[i][j],rings[i][(j+1)%sides],Vector3.DOWN if i==0 else Vector3.UP)
    t.generate_normals()
    var result:ArrayMesh=t.commit()
    _geometry[key]=result
    return result

# Soft intentionally translucent FX only; physical meshes stay opaque.
# The shared texture and quad require no runtime particle allocations.
static func _soft_smoke_texture()->ImageTexture:
    if _smoke_texture!=null:
        return _smoke_texture
    var image:=Image.create(96,96,false,Image.FORMAT_RGBA8)
    for y in range(96):
        for x in range(96):
            var p:=Vector2((float(x)+0.5)/48.0-1.0,(float(y)+0.5)/48.0-1.0)
            var radius:float=p.length()
            var noise:float=0.055*sin(p.x*12.0+p.y*7.0)+0.045*cos(p.y*15.0-p.x*4.0)+0.035*sin((p.x-p.y)*23.0)
            var envelope:float=1.0-smoothstep(0.23,0.91,radius+noise)
            var wisps:float=0.80+0.12*sin(p.x*17.0+p.y*11.0)+0.08*cos(p.y*29.0+p.x*7.0)
            var alpha:float=clampf(envelope*wisps,0.0,0.92) if radius<0.99 else 0.0
            var gray:float=clampf(0.70+noise*1.6+0.08*cos(p.y*7.0-p.x*5.0),0.48,0.92)
            image.set_pixel(x,y,Color(gray,gray,gray,alpha))
    image.generate_mipmaps()
    _smoke_texture=ImageTexture.create_from_image(image)
    return _smoke_texture

static func _soft_smoke(parent:Node3D)->void:
    var quad:QuadMesh=_geometry.get("smoke_soft_quad") as QuadMesh
    if quad==null:
        quad=QuadMesh.new()
        quad.size=Vector2(0.56,0.56)
        _geometry["smoke_soft_quad"]=quad
    for i in range(6):
        var t:float=float(i)/5.0
        var mat:=_mat(Color(0.28+0.14*t,0.30+0.14*t,0.32+0.14*t,0.86-0.30*t),1.0,0.0)
        mat.albedo_texture=_soft_smoke_texture()
        mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
        mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
        mat.billboard_mode=BaseMaterial3D.BILLBOARD_ENABLED
        mat.billboard_keep_scale=true
        mat.depth_draw_mode=BaseMaterial3D.DEPTH_DRAW_DISABLED
        mat.cull_mode=BaseMaterial3D.CULL_DISABLED
        var p:=Vector3(0.045*sin(float(i)*2.2),0.03+0.105*i,0.03+0.085*i)
        var cloud:=_put(parent,"NubeSuave_%d"%i,quad,mat,p)
        cloud.scale=Vector3.ONE*(0.72+0.94*t)
        cloud.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        cloud.custom_aabb=AABB(Vector3(-0.41,-0.41,-0.41),Vector3(0.82,0.82,0.82))
        cloud.set_meta("m03_smoke_billboard",true)
        cloud.set_meta("m03_smoke_index",i)
        cloud.set_meta("m03_smoke_rest_pos",p)
        cloud.set_meta("m03_smoke_rest_scale",cloud.scale)
        cloud.set_meta("m03_smoke_rest_color",mat.albedo_color)

static func _soft_smoke_pose(group:Node3D,phase:float,rest:bool=false)->void:
    for item in group.get_children():
        var cloud:=item as MeshInstance3D
        if cloud==null or not cloud.get_meta("m03_smoke_billboard",false):
            continue
        var p:Vector3=cloud.get_meta("m03_smoke_rest_pos")
        var s:Vector3=cloud.get_meta("m03_smoke_rest_scale")
        var c:Color=cloud.get_meta("m03_smoke_rest_color")
        var angle:float=TAU*phase+float(cloud.get_meta("m03_smoke_index"))*0.87
        cloud.position=p if rest else p+Vector3(0.031*sin(angle),0.022*sin(angle+0.5),0.035*cos(angle))
        cloud.scale=s if rest else s*(1.0+0.09*sin(angle+0.6))
        var mat:=cloud.material_override as StandardMaterial3D
        if not rest:
            c.a*=0.83+0.17*cos(angle)
        mat.albedo_color=c

# Procedural soft flame; the only transparent surfaces are explicit FX.
# Shared texture and quad, independent per-instance colour and motion.
static func _flame_grain()->ImageTexture:
    if _flame_texture!=null:
        return _flame_texture
    var image:=Image.create(96,128,false,Image.FORMAT_RGBA8)
    for y in range(128):
        var h:float=1.0-(float(y)+0.5)/128.0
        for x in range(96):
            var u:float=(float(x)+0.5)/48.0-1.0
            var center:float=0.12*sin(h*8.0)+0.09*sin(h*17.0)
            var width:float=maxf(0.025,0.56*pow(maxf(0.0,1.0-h),0.62)*(0.76+0.24*sin(h*13.0+0.7)))
            var edge:float=absf(u-center)/width
            var alpha:float=(1.0-smoothstep(0.54,1.0,edge))*smoothstep(0.0,0.10,h)*(1.0-smoothstep(0.77,1.0,h))
            var heat:float=clampf((1.0-edge)*1.25-h*0.6,0.0,1.0)
            var color:Color=Color("#da4b17").lerp(Color("#ffdb63"),heat)
            color=color.lerp(Color("#fff4c8"),smoothstep(0.72,1.0,heat))
            color.a=alpha
            image.set_pixel(x,y,color)
    image.generate_mipmaps()
    _flame_texture=ImageTexture.create_from_image(image)
    return _flame_texture

static func _soft_flames(parent:Node3D)->void:
    var quad:QuadMesh=_geometry.get("flame_soft_quad") as QuadMesh
    if quad==null:
        quad=QuadMesh.new()
        quad.size=Vector2(0.28,0.46)
        _geometry["flame_soft_quad"]=quad
    for i in range(5):
        var mat:=_mat(Color(1.0,1.0,1.0,0.92),1.0,0.0)
        mat.albedo_texture=_flame_grain()
        mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
        mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
        mat.billboard_mode=BaseMaterial3D.BILLBOARD_ENABLED
        mat.billboard_keep_scale=true
        mat.depth_draw_mode=BaseMaterial3D.DEPTH_DRAW_DISABLED
        mat.cull_mode=BaseMaterial3D.CULL_DISABLED
        var p:=Vector3(float(i-2)*0.066,0.14+0.015*float(i%3),0.032*float(i%2))
        var flame:=_put(parent,"LlamaSuave_%d"%i,quad,mat,p)
        flame.scale=Vector3(0.88+0.08*float(i%3),0.78+0.13*float(i%3),1.0)
        flame.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        flame.custom_aabb=AABB(Vector3(-0.28,-0.28,-0.28),Vector3(0.56,0.56,0.56))
        flame.set_meta("m03_flame_billboard",true)
        flame.set_meta("m03_flame_index",i)
        flame.set_meta("m03_flame_rest_pos",p)
        flame.set_meta("m03_flame_rest_scale",flame.scale)

static func _soft_flame_pose(group:Node3D,phase:float,rest:bool=false)->void:
    for item in group.get_children():
        var flame:=item as MeshInstance3D
        if flame==null or not flame.get_meta("m03_flame_billboard",false):
            continue
        var p:Vector3=flame.get_meta("m03_flame_rest_pos")
        var s:Vector3=flame.get_meta("m03_flame_rest_scale")
        var angle:float=TAU*phase+float(flame.get_meta("m03_flame_index"))*1.13
        flame.position=p if rest else p+Vector3(0.016*sin(angle),0.018*cos(angle),0.012*sin(angle+0.3))
        flame.scale=s if rest else Vector3(s.x*(1.0+0.10*cos(angle)),s.y*(1.0+0.18*sin(angle+0.4)),s.z)
        var mat:=flame.material_override as StandardMaterial3D
        mat.albedo_color=Color(1.0,1.0,1.0,0.92 if rest else 0.81+0.11*cos(angle))

# Deterministic transient FX, independent of the combat authority.
# The radial texture and the wave are separate so a bullet never renders
# the explosive shockwave; the physical model remains entirely opaque.
static func _impact_grain(wave:bool)->ImageTexture:
    if wave and _shock_texture!=null:
        return _shock_texture
    if not wave and _flash_texture!=null:
        return _flash_texture
    var image:=Image.create(96,96,false,Image.FORMAT_RGBA8)
    for y in range(96):
        for x in range(96):
            var p:=Vector2((float(x)+0.5)/48.0-1.0,(float(y)+0.5)/48.0-1.0)
            var radius:float=p.length()
            var angle:float=atan2(p.y,p.x)
            var alpha:float=0.0
            var color:Color=Color("#ffb05b")
            if wave:
                var band:float=1.0-smoothstep(0.035,0.19,absf(radius-0.68))
                alpha=band*(0.68+0.23*cos(7.0*angle)+0.09*sin(11.0*angle))
                color=Color("#e4c7a1").lerp(Color("#f7ebd6"),band)
            else:
                var rays:float=pow(absf(cos(angle*3.0)),12.0)
                var core:float=1.0-smoothstep(0.10,0.57,radius)
                var flare:float=rays*(1.0-smoothstep(0.25,0.90,radius))
                alpha=maxf(core,0.82*flare)
                color=Color("#eb6a20").lerp(Color("#fff6c9"),1.0-smoothstep(0.05,0.55,radius))
            color.a=clampf(alpha,0.0,0.98) if radius<0.99 else 0.0
            image.set_pixel(x,y,color)
    image.generate_mipmaps()
    var tex:=ImageTexture.create_from_image(image)
    if wave:
        _shock_texture=tex
    else:
        _flash_texture=tex
    return tex

# Warm irregular fireball, distinct from a narrow bullet flash.
# Generated once before any animation; no texture creation in playback.
static func _blast_grain()->ImageTexture:
    if _blast_texture!=null:
        return _blast_texture
    var image:=Image.create(128,128,false,Image.FORMAT_RGBA8)
    for y in range(128):
        for x in range(128):
            var p:=Vector2((float(x)+0.5)/64.0-1.0,(float(y)+0.5)/64.0-1.0)
            var radius:float=p.length()
            var angle:float=atan2(p.y,p.x)
            var lobes:float=0.09*sin(angle*5.0)+0.05*cos(angle*9.0)+0.03*sin(19.0*p.x+11.0*p.y)
            var body:float=radius+lobes*smoothstep(0.12,0.48,radius)
            var alpha:float=1.0-smoothstep(0.48,0.93,body)
            var grain:float=0.045*sin(24.0*p.x+18.0*p.y)+0.055*cos(23.0*p.y-8.0*p.x)
            var hot:float=1.0-smoothstep(0.10,0.64,body+grain)
            var c:Color=Color("#973a20").lerp(Color("#ffb144"),smoothstep(0.0,0.62,hot))
            c=c.lerp(Color("#fff4c4"),smoothstep(0.58,0.98,hot))
            c.a=clampf(alpha*0.98,0.0,0.98) if radius<0.99 else 0.0
            image.set_pixel(x,y,c)
    image.generate_mipmaps()
    _blast_texture=ImageTexture.create_from_image(image)
    return _blast_texture

static func _impact_sprite(parent:Node3D,label:String,texture:Texture2D,size:float,position:Vector3,tint:Color)->MeshInstance3D:
    var key:String="impact_quad:"+str(size)
    var quad:QuadMesh=_geometry.get(key) as QuadMesh
    if quad==null:
        quad=QuadMesh.new()
        quad.size=Vector2.ONE*size
        _geometry[key]=quad
    var mat:=_mat(tint,1.0,0.0)
    mat.albedo_texture=texture
    mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
    mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
    mat.billboard_mode=BaseMaterial3D.BILLBOARD_ENABLED
    mat.billboard_keep_scale=true
    mat.depth_draw_mode=BaseMaterial3D.DEPTH_DRAW_DISABLED
    mat.cull_mode=BaseMaterial3D.CULL_DISABLED
    var sprite:=_put(parent,label,quad,mat,position)
    sprite.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    var radius:float=size*0.72
    sprite.custom_aabb=AABB(Vector3.ONE*(-radius),Vector3.ONE*(radius*2.0))
    sprite.set_meta("m03_impact_billboard",true)
    sprite.set_meta("m03_impact_rest_color",tint)
    return sprite

static func _impact_fade(part:MeshInstance3D,opacity:float)->void:
    if part==null or not part.get_meta("m03_impact_billboard",false):
        return
    var c:Color=part.get_meta("m03_impact_rest_color")
    c.a*=clampf(opacity,0.04,1.0)
    (part.material_override as StandardMaterial3D).albedo_color=c

static func _impact_rest(hit:Node3D)->void:
    if not hit.has_node("FragmentosV115"):
        return
    hit.scale=Vector3.ONE
    for label in ["Destello","Onda","NubeImpacto"]:
        var sprite:MeshInstance3D=hit.get_node(label)
        sprite.scale=Vector3.ONE
        sprite.position=Vector3.ZERO if label!="NubeImpacto" else Vector3(0.06,0.08,0.0)
        _impact_fade(sprite,1.0)
        sprite.hide()
    var flash:MeshInstance3D=hit.get_node("Destello")
    (flash.material_override as StandardMaterial3D).albedo_texture=_impact_grain(false)
    var lobes:Node3D=hit.get_node("NubesExplosionV117")
    lobes.hide()
    for item in lobes.get_children():
        var lobe:=item as MeshInstance3D
        lobe.position=Vector3.ZERO
        lobe.scale=Vector3.ONE
        _impact_fade(lobe,1.0)
    var sparks:Node3D=hit.get_node("FragmentosV115")
    sparks.hide()
    for child in sparks.get_children():
        var spark:=child as MeshInstance3D
        spark.position=Vector3.ZERO
        spark.scale=Vector3.ONE
        spark.rotation=Vector3.ZERO

static func _impact_motion(hit:Node3D,kind:String,t:float)->void:
    if not hit.has_node("FragmentosV115"):
        return
    var explosive:bool=kind=="explosive"
    var flash:MeshInstance3D=hit.get_node("Destello")
    var wave:MeshInstance3D=hit.get_node("Onda")
    var cloud:MeshInstance3D=hit.get_node("NubeImpacto")
    var sparks:Node3D=hit.get_node("FragmentosV115")
    flash.visible=hit.visible and t<0.45
    wave.visible=hit.visible and explosive and t>0.05
    cloud.visible=hit.visible and explosive and t>0.10
    sparks.visible=hit.visible and t<0.70
    (flash.material_override as StandardMaterial3D).albedo_texture=_blast_texture if explosive else _flash_texture
    flash.scale=Vector3.ONE*((0.72+1.5*t) if explosive else 0.57)
    _impact_fade(flash,1.0-t*1.65)
    wave.scale=Vector3.ONE*(0.45+t*0.80)
    _impact_fade(wave,1.0-t)
    cloud.position=Vector3(0.06+0.08*t,0.08+0.18*t,0.0)
    cloud.scale=Vector3.ONE*(0.65+t*0.70)
    _impact_fade(cloud,1.0-t)
    var lobes:Node3D=hit.get_node("NubesExplosionV117")
    lobes.visible=hit.visible and explosive and t>0.08
    for i in range(lobes.get_child_count()):
        var lobe:=lobes.get_child(i) as MeshInstance3D
        var spread:float=clampf((t-0.08)*1.12,0.0,1.0)
        var direction:Vector3=Vector3(0.10+0.14*i,0.08+0.13*i,float(i-1)*0.25)
        lobe.position=direction*spread
        lobe.scale=Vector3.ONE*(0.55+spread*(0.78+0.12*i))
        _impact_fade(lobe,smoothstep(0.08,0.24,t)*(1.0-smoothstep(0.42,1.0,t)))
    for i in range(sparks.get_child_count()):
        var spark:=sparks.get_child(i) as MeshInstance3D
        var angle:float=TAU*float(i)/float(sparks.get_child_count())
        var direction:=Vector3(0.5+0.22*cos(angle),0.32+0.55*sin(angle),0.45*cos(angle))
        var travel:float=(0.38 if explosive else 0.16)*t
        spark.position=direction*travel
        spark.rotation.z=angle+t*2.1
        spark.scale=Vector3.ONE*maxf(0.22,1.0-t)

static func _wake_mesh(side:int)->ArrayMesh:
    var key:String="wake:"+str(side)
    if _geometry.has(key):
        return _geometry[key] as ArrayMesh
    var lengths:Array[float]=[1.54,1.70,1.91,2.13,2.34]
    var centers:Array[float]=[0.28,0.31,0.39,0.48,0.60]
    var widths:Array[float]=[0.025,0.076,0.085,0.055,0.012]
    var colors:Array[Color]=[Color("#dae8e8"),Color("#c4dfe1"),Color("#9cbec6"),Color("#789ba5"),Color("#4f7685")]
    var t:=SurfaceTool.new()
    t.begin(Mesh.PRIMITIVE_TRIANGLES)
    for i in range(lengths.size()-1):
        var a:=Vector3(float(side)*centers[i]-widths[i],0.037,lengths[i])
        var b:=Vector3(float(side)*centers[i]+widths[i],0.037,lengths[i])
        var c:=Vector3(float(side)*centers[i+1]+widths[i+1],0.037,lengths[i+1])
        var d:=Vector3(float(side)*centers[i+1]-widths[i+1],0.037,lengths[i+1])
        for item in [[a,colors[i]],[b,colors[i]],[c,colors[i+1]],[a,colors[i]],[c,colors[i+1]],[d,colors[i+1]]]:
            t.set_color(item[1])
            t.add_vertex(item[0])
    t.generate_normals()
    var result:ArrayMesh=t.commit()
    _geometry[key]=result
    return result

# Compact only explicitly authored static, opaque, untextured fittings.
# Local-space triplanar materials, damaged pieces, FX and moving pivots
# are never flattened across their transform or visibility boundary.
static func _batch_material(part:MeshInstance3D)->StandardMaterial3D:
    var mat:=part.material_override as StandardMaterial3D
    if mat==null or part.mesh==null or part.mesh.get_surface_count()!=1:
        return null
    if mat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or not is_equal_approx(mat.albedo_color.a,1.0) or mat.vertex_color_use_as_albedo or mat.uv1_triplanar or mat.normal_enabled or mat.emission_enabled:
        return null
    if (mat.albedo_texture!=null and not mat.get_meta("m03_batch_uv_glazing",false)) or mat.roughness_texture!=null or mat.metallic_texture!=null or mat.normal_texture!=null:
        return null
    return mat

static func _compact_group(group:Node3D,excluded:Array[String],allowed_prefixes:Array[String]=[])->Vector2i:
    var buckets:Dictionary={}
    for item in group.get_children():
        var part:=item as MeshInstance3D
        if part==null or not part.visible or str(part.name) in excluded:
            continue
        if not allowed_prefixes.is_empty():
            var allowed:bool=false
            for prefix in allowed_prefixes:
                if str(part.name).begins_with(prefix):
                    allowed=true
                    break
            if not allowed:
                continue
        var mat:=_batch_material(part)
        if mat==null or part.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
            continue
        var id:int=mat.get_instance_id()
        if not buckets.has(id):
            buckets[id]=[]
        buckets[id].append(part)
    var result:=Vector2i.ZERO
    for id in buckets:
        var parts:Array=buckets[id]
        if parts.size()<2:
            continue
        var preserve_uv:bool=(parts[0] as MeshInstance3D).material_override.get_meta("m03_batch_uv_glazing",false)
        var labels:Array[String]=[]
        # Store strong references to the actual immutable mesh resources,
        # not reusable object IDs or rounded transform strings.
        var signature:Array=[preserve_uv]
        for item in parts:
            var part:=item as MeshInstance3D
            labels.append(str(part.name))
            signature.append([part.mesh,part.transform])
        var key:String=str(group.name)+":"+str(labels)
        var entry:Dictionary=_batch_cache.get(key,{})
        var mesh:ArrayMesh
        if not entry.is_empty() and entry["signature"]==signature:
            mesh=entry["mesh"] as ArrayMesh
            _batch_cache_hits+=1
        else:
            var vertices:=PackedVector3Array()
            var normals:=PackedVector3Array()
            var uvs:=PackedVector2Array()
            var valid:bool=true
            for item in parts:
                var part:=item as MeshInstance3D
                var arrays:Array=part.mesh.surface_get_arrays(0)
                var v:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
                var n:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
                var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
                var uv:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV] if arrays[Mesh.ARRAY_TEX_UV]!=null else PackedVector2Array()
                if v.is_empty() or n.size()!=v.size() or (preserve_uv and uv.size()!=v.size()):
                    valid=false
                    break
                var normal_basis:Basis=part.transform.basis.inverse().transposed()
                var count:int=v.size() if indices.is_empty() else indices.size()
                if count%3!=0:
                    valid=false
                    break
                for i in range(count):
                    var index:int=i if indices.is_empty() else indices[i]
                    if index<0 or index>=v.size():
                        valid=false
                        break
                    vertices.append(part.transform*v[index])
                    normals.append((normal_basis*n[index]).normalized())
                    if preserve_uv:
                        uvs.append(uv[index])
                if not valid:
                    break
            if not valid:
                continue
            var arrays:Array=[]
            arrays.resize(Mesh.ARRAY_MAX)
            arrays[Mesh.ARRAY_VERTEX]=vertices
            arrays[Mesh.ARRAY_NORMAL]=normals
            if preserve_uv:
                arrays[Mesh.ARRAY_TEX_UV]=uvs
            mesh=ArrayMesh.new()
            mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
            # Bound the cache to one layout per authored group/label set.
            # Existing live models keep their own references to old meshes.
            _batch_cache[key]={"signature":signature,"mesh":mesh}
            _batch_cache_misses+=1
        var material:Material=(parts[0] as MeshInstance3D).material_override
        var merged:=_put(group,"LoteEstatico_%d"%result.y,mesh,material,Vector3.ZERO)
        merged.set_meta("m03_static_batch_sources",labels)
        result.x+=parts.size()
        result.y+=1
        for item in parts:
            group.remove_child(item)
            item.free()
    return result

static func _compact_inspection(root:Node3D)->void:
    var total:=Vector2i.ZERO
    for path in ["Buque/AcabadoNavalV16","Buque/AcabadoCubiertaV113","Buque/AcabadoSuperestructuraV110","Buque/TorreProa/AcabadoTorreV16","Buque/Radar/AcabadoRadarV16"]:
        var group:Node3D=root.get_node_or_null(path) as Node3D
        if group==null:
            continue
        var excluded:Array[String]=[]
        if path.ends_with("AcabadoNavalV16"):
            excluded.assign(["PasamanosPopa_-1","TravesanoPopa_-1","PostePopa_-1_1"])
        total+=_compact_group(group,excluded)
    # Direct hull children require an explicit allowlist: the damage
    # authority replaces PanelCasco, JuntaCasco and Fijacion_ nodes.
    # None of those prefixes, or the hull itself, may enter this batch.
    var static_prefixes:Array[String]=["Ventana_","CristalLateral_","MarcoFrenteH_","MarcoFrenteV_","MarcoLateralH_","MarcoLateralV_","Respiradero_","Luz_","MarcaPopa","MarcaLateral_","Junta_","RegistroLateral_","Tirador_","AletaServicio_","PanelSensor_","FijacionMastil_","AsaRegistro_","EscaleraPopaRiel_","EscaleraPopaPeldano_","GuiaPopa_"]
    var no_exclusions:Array[String]=[]
    total+=_compact_group(root.get_node("Buque") as Node3D,no_exclusions,static_prefixes)
    root.set_meta("m03_static_batch_replaced",total.x)
    root.set_meta("m03_static_batch_created",total.y)

# Compact is opt-in until render parity and actual draw-call evidence
# are validated. Tactical LODs ignore the flag entirely.
static func build(faction:int=-1,detail:int=8,compact:bool=false)->Node3D:
    var lod:int=13 if detail>=13 else (8 if detail>=8 else 6)
    var root:=Node3D.new()
    root.name="Modelo3D_M03"
    root.set_meta("m03_art_revision","1.39")
    root.set_meta("m03_lod",lod)
    root.set_meta("m03_faction",faction if faction>=0 and faction<Style.FACTIONS.size() else -1)
    var paint:Color=Style.faction_color(faction) if faction>=0 and faction<Style.FACTIONS.size() else STEEL
    var steel:=_mat(STEEL)
    var dark:=_mat(DARK)
    var deck:=_mat(DECK,0.88)
    if lod>=8:
        deck.albedo_texture=_deck_grain()
        deck.uv1_triplanar=true
        deck.uv1_scale=Vector3(3.0,3.0,3.0)
        deck.uv1_triplanar_sharpness=6.0
    var painted:=_mat(paint,0.64)
    # Preserve the faction swatch on the hull; use a subdued structural
    # finish on the bridge so the glazing remains legible at tactical zoom.
    var bridge_paint:=_mat(STEEL.lerp(paint,0.38),0.70,0.20)
    var glass:=_mat(GLASS,0.28,0.34)
    var safety:=_mat(SAFETY,0.82)
    var hullmat:=_mat(Color.WHITE)
    hullmat.vertex_color_use_as_albedo=true
    if lod>=13:
        _apply_hull_finish(hullmat,false)
        _inspection_steel(steel)
        # Marine coating is dielectric paint, not polished bare metal.
        hullmat.roughness=0.94
        hullmat.metallic=0.12
        hullmat.metallic_specular=0.30
        hullmat.normal_scale=0.42
        steel.roughness=0.57
        steel.metallic=0.26
        # Match the Bastion reference's readable faction-coated surfaces
        # without losing the neutral marine steel and dark non-slip deck.
        bridge_paint.albedo_color=STEEL.lerp(paint,0.60)
        hullmat.albedo_color=STEEL.lightened(0.25).lerp(paint,0.55)
        _cabin_shell_finish(bridge_paint,true)
        _inspection_steel(painted)
        _inspection_steel(dark)
        deck.albedo_texture=_deck_inspection_grain()
        deck.normal_enabled=true
        deck.normal_texture=_finish_normal(true)
        deck.normal_scale=0.90
        deck.roughness_texture=_roughness_grain()
        deck.roughness_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_RED
        glass.metallic=0.45
        glass.roughness=0.20
        glass.albedo_texture=_glazing_finish()
        glass.albedo_color=Color.WHITE
        glass.set_meta("m03_batch_uv_glazing",true)
    var ship:=_node(root,"Buque")
    # Long, low escort hull, not the broad rectangular M07 landing hull.
    var rings:Array[PackedVector3Array]=[
        _ring(-1.76,0.085,0.14,0.48),_ring(-1.40,0.39,-0.035,0.46),
        _ring(-0.77,0.62,-0.13,0.44),_ring(0.58,0.67,-0.13,0.44),
        _ring(1.42,0.55,-0.07,0.44),_ring(1.70,0.43,0.02,0.44)]
    if lod>=13:
        # Additional longitudinal stations refine bow and stern while the
        # exact planar midship span remains unchanged for mounted fittings.
        rings[0]=_ring(-1.76,0.021,0.16,0.48)
        rings[1]=_ring(-1.40,0.32,-0.035,0.46)
        rings[5]=_ring(1.70,0.38,0.02,0.44)
        rings.insert(1,_ring(-1.60,0.15,0.06,0.473))
        rings.insert(3,_ring(-1.10,0.49,-0.095,0.449))
        rings.insert(6,_ring(1.00,0.635,-0.11,0.44))
        rings.insert(8,_ring(1.59,0.455,-0.015,0.44))
        # Raked bow and transom: change only end planes. All middle
        # attachment coordinates and deck fitting stations stay exact.
        for index in [0,rings.size()-1]:
            var ring:PackedVector3Array=rings[index]
            var lo:float=ring[0].y
            var hi:float=ring[4].y
            for i in range(ring.size()):
                var p:Vector3=ring[i]
                var h:float=(p.y-lo)/(hi-lo)
                p.z=lerpf(-1.66,-1.84,h) if index==0 else lerpf(1.64,1.72,h)
                ring[i]=p
            rings[index]=ring
    var hull_mesh:ArrayMesh=_finish_hull(rings) if lod>=13 else _loft("hull",rings,true)
    var hull:=_put(ship,"Casco",hull_mesh,hullmat,Vector3.ZERO)
    if lod>=13:
        hull.material_override=null
        hull.set_surface_override_material(0,hullmat)
        hull.set_surface_override_material(1,deck)
        var lower_finish:=_mat(Color("#47555e"),0.81,0.16)
        lower_finish.vertex_color_use_as_albedo=true
        _apply_hull_finish(lower_finish,true)
        hull.set_surface_override_material(2,lower_finish)
        hull.set_meta("m03_hull_surface_finish",true)
    _box(ship,"CubiertaPopa",Vector3(0,0.455,1.08),Vector3(0.83,0.026,0.91),deck)
    _block(ship,"PlataformaProa",Vector3(0,0.461,-1.04),Vector3(0.60,0.034,0.48),deck,lod>=13)
    if lod>=13:
        var cabin_finish:=_mat(STEEL.lerp(paint,0.42),0.59,0.27)
        _cabin_shell_finish(cabin_finish)
        _put(ship,"Superestructura",_cabin_profile(),cabin_finish,Vector3(0,0.63,-0.12))
    else:
        _block(ship,"Superestructura",Vector3(0,0.63,-0.12),Vector3(0.91,0.41,1.25),steel)
    var bridge:=_block(ship,"Puente",Vector3(0,0.94,-0.41),Vector3(0.72,0.25,0.55),bridge_paint,lod>=13)
    if lod>=13:
        bridge.mesh=_cabin_uv_shell(bridge.mesh as ArrayMesh,"bridge_uv_shell_v129")
        var roof_finish:=_mat(STEEL.darkened(0.04),0.72,0.16)
        _cabin_shell_finish(roof_finish,true)
        roof_finish.uv1_triplanar=false
        roof_finish.uv1_scale=Vector3.ONE
        var roof_maps:Array[ImageTexture]=_roof_maps()
        roof_finish.albedo_texture=roof_maps[0]
        roof_finish.roughness_texture=roof_maps[1]
        roof_finish.normal_texture=roof_maps[2]
        roof_finish.normal_scale=0.23
        roof_finish.roughness=0.90
        roof_finish.metallic=0.12
        roof_finish.metallic_specular=0.30
        _put(ship,"Techo",_cabin_uv_shell(_roof_profile(),"roof_uv_shell_v137"),roof_finish,Vector3(0,1.095,-0.41))
    else:
        _block(ship,"Techo",Vector3(0,1.095,-0.41),Vector3(0.78,0.075,0.60),steel)
    for i in [-1,0,1]:
        _box(ship,"Ventana_%d"%i,Vector3(float(i)*0.16,0.95,-0.689),Vector3(0.135,0.105,0.018),glass)
    var exhaust_finish:StandardMaterial3D=_exhaust_finish() if lod>=13 else dark
    # V1.39 experiment: two housing shells share the same model-local
    # coating and cached UV mesh; do not mutate the common dark material.
    var housing_finish:StandardMaterial3D=dark
    if lod>=13:
        housing_finish=dark.duplicate() as StandardMaterial3D
        _cabin_shell_finish(housing_finish,true)
        housing_finish.uv1_triplanar=false
        housing_finish.uv1_scale=Vector3.ONE
    for side in [-1,1]:
        var s:float=float(side)
        _box(ship,"PanelFaccion_%d"%side,Vector3(s*0.654,0.27,0.05),Vector3(0.020,0.10,0.87),painted).rotation.y=s*0.037
        _box(ship,"CristalLateral_%d"%side,Vector3(s*0.356,0.95,-0.42),Vector3(0.019,0.105,0.26),glass)
        _box(ship,"Pasillo_%d"%side,Vector3(s*0.50,0.457,0.00),Vector3(0.09,0.025,1.18),deck)
        var housing:=_block(ship,"CajonServicio_%d"%side,Vector3(s*0.31,0.57,0.66),Vector3(0.23,0.24,0.31),housing_finish,lod>=13)
        if lod>=13:
            housing.mesh=_cabin_uv_shell(housing.mesh as ArrayMesh,"service_housing_uv_shell_v139")
        var stack:=_round(ship,"Escape_%d"%side,Vector3(s*0.16,0.93,0.33),0.087,0.24,8,exhaust_finish,0.85)
        if lod>=13:
            stack.mesh=_exhaust_uv_shell(stack.mesh)
    var turret:=_node(ship,"TorreProa",Vector3(0,0.472,-1.02))
    _round(turret,"Base",Vector3(0,0.035,0),0.185,0.07,10,dark)
    if lod>=13:
        var turret_paint:=_mat(STEEL.lerp(paint,0.54),0.56,0.32)
        # V1.36: padded equipment atlas replaces coarse triplanar grain.
        # Keep the original silhouette, faction tint and 92 triangles.
        _inspection_steel(turret_paint)
        _cabin_shell_finish(turret_paint,true)
        turret_paint.uv1_triplanar=false
        turret_paint.uv1_scale=Vector3.ONE
        _put(turret,"Carcasa",_cabin_uv_shell(_turret_profile(),"turret_uv_shell_v136"),turret_paint,Vector3(0,0.145,0))
    else:
        _block(turret,"Carcasa",Vector3(0,0.145,0),Vector3(0.34,0.19,0.31),steel)
    # V1.33 inspection: keep the rear mount fixed while clearing the recessed muzzle.
    _round(turret,"Silueta",Vector3(0,0.15,-0.185 if lod>=13 else -0.19),0.044,0.27 if lod>=13 else 0.28,8,steel,0.78).rotation.x=PI*0.5
    if lod>=13:
        var mast_finish:=_mat(STEEL.darkened(0.06),0.94,0.10)
        _cabin_shell_finish(mast_finish,true)
        _put(ship,"SoporteMastil",_cabin_uv_shell(_mast_profile(),"mast_uv_shell_v129"),mast_finish,Vector3(0,1.075,0.10))
    else:
        _block(ship,"SoporteMastil",Vector3(0,1.075,0.10),Vector3(0.27,0.65,0.27),steel)
    var radar:=_node(ship,"Radar",Vector3(0,1.38,0.10))
    _round(radar,"Eje",Vector3(0,0.065,0),0.044,0.13,8,dark)
    var radar_body:=_block(radar,"Panel",Vector3(0,0.15,0),Vector3(0.48,0.14,0.09),steel)
    if lod>=13:
        # V1.38 candidate: same 64 triangles and neutral tint, with the
        # shared padded equipment atlas instead of coarse triplanar grain.
        # The radar face, divisions, rotating pivot and tactical LODs stay intact.
        var radar_coating:=_mat(steel.albedo_color)
        _cabin_shell_finish(radar_coating,true)
        radar_coating.uv1_triplanar=false
        radar_coating.uv1_scale=Vector3.ONE
        radar_body.mesh=_cabin_uv_shell(radar_body.mesh as ArrayMesh,"radar_uv_shell_v138")
        radar_body.material_override=radar_coating
        var radar_face:=_mat(Color("#465963"),0.58,0.25)
        _box(radar,"Frente",Vector3(0,0.15,-0.045),Vector3(0.36,0.083,0.014),radar_face)
        for i in [-1,0,1]:
            _box(radar,"Division_%d"%i,Vector3(float(i)*0.09,0.15,-0.053),Vector3(0.012,0.075,0.009),steel)
    _box(ship,"MarcaPopa",Vector3(0,0.474,1.17),Vector3(0.36,0.009,0.035),safety)
    for side in [-1,1]:
        _box(ship,"MarcaLateral_%d"%side,Vector3(float(side)*0.28,0.474,1.17),Vector3(0.018,0.009,0.35),safety)
    if lod>=8:
        var vent_finish:StandardMaterial3D=_service_finish(true) if lod>=13 else dark
        for side in [-1,1]:
            var s:float=float(side)
            for i in range(3):
                _box(ship,"Respiradero_%d_%d"%[side,i],Vector3(s*0.46,0.69,0.05+0.11*i),Vector3(0.025,0.105,0.052),vent_finish)
            _round(ship,"Amarra_%d"%side,Vector3(s*0.28,0.49,1.52),0.043,0.075,8,steel)
            _box(ship,"Luz_%d"%side,Vector3(s*0.354,1.015,-0.37),Vector3(0.045,0.055,0.08),safety)
        _box(ship,"BarraPopa",Vector3(0,0.53,1.57),Vector3(0.68,0.035,0.035),steel)
    if lod>=13:
        var panel:=_mat(Color("#5e6b72"),0.82)
        var hull_panel:=_mat(Color("#687780"),0.75,0.21)
        var hull_trim:=_mat(Color("#46545e"),0.85,0.12)
        var fastener:=_mat(Color("#89969a"),0.52,0.38)
        var window_trim:=_mat(Color("#273740"),0.67,0.14)
        _inspection_steel(hull_panel)
        _block(ship,"RegistroProa",Vector3(0,0.477,-1.39),Vector3(0.14,0.045,0.13),panel)
        _round(ship,"CabrestanteProa",Vector3(0,0.51,-1.28),0.055,0.09,8,dark)
        _block(ship,"RegistroPopa",Vector3(0,0.485,0.79),Vector3(0.27,0.045,0.16),panel)
        # V1.34: rails retain the original exterior envelope; vertical
        # jambs terminate at the inner horizontal edges, removing 20
        # coplanar corner overlaps without new triangles or materials.
        # Jamb depth is recessed 0.0002 on each face so the static batch
        # retains independently closed solids without duplicate edges.
        for i in [-1,0,1]:
            var x:float=float(i)*0.16
            for edge in [-1,1]:
                _box(ship,"MarcoFrenteH_%d_%d"%[i,edge],Vector3(x,0.95+float(edge)*0.052,-0.701),Vector3(0.148,0.012,0.013),window_trim)
                _box(ship,"MarcoFrenteV_%d_%d"%[i,edge],Vector3(x+float(edge)*0.067,0.95,-0.701),Vector3(0.012,0.092,0.0126),window_trim)
        _box(ship,"TapaRegistroPopa",Vector3(0,0.511,0.79),Vector3(0.20,0.014,0.105),steel)
        for edge in [-1,1]:
            _box(ship,"AsaRegistro_%d"%edge,Vector3(float(edge)*0.065,0.525,0.79),Vector3(0.037,0.017,0.018),fastener)
        for side in [-1,1]:
            _box(ship,"EscaleraPopaRiel_%d"%side,Vector3(float(side)*0.071,0.62,0.513),Vector3(0.018,0.26,0.025),fastener)
        for i in range(4):
            _box(ship,"EscaleraPopaPeldano_%d"%i,Vector3(0,0.525+0.06*i,0.529),Vector3(0.15,0.015,0.024),fastener)
        _box(ship,"MarcoTecho",Vector3(0,1.137,-0.41),Vector3(0.49,0.016,0.34),panel)
        var hatch_rings:Array[PackedVector3Array]=[
            _ring(-0.13,0.20,-0.009,0.011),
            _ring(0.13,0.20,-0.009,0.011)]
        var hatch_finish:=_mat(STEEL.lerp(paint,0.22),0.82,0.16)
        _superstructure_finish(hatch_finish,true)
        _put(ship,"TapaTecho",_loft("roof_hatch_v125",hatch_rings,false,true),hatch_finish,Vector3(0,1.150,-0.41))
        for side in [-1,1]:
            _box(ship,"BisagraTecho_%d"%side,Vector3(float(side)*0.125,1.153,-0.28),Vector3(0.036,0.023,0.044),dark)
        for side in [-1,1]:
            var s:float=float(side)
            for i in range(3):
                var z:float=-0.47+0.38*i
                _hull_plate(ship,side,"PanelCasco_%d_%d"%[side,i],z,0.15,0.30,0.10,hull_panel)
                # Joint lies in the gap, never on the coplanar panel face.
                _hull_plate(ship,side,"JuntaCasco_%d_%d"%[side,i],z-0.158,0.15,0.012,0.10,hull_trim)
                for end in [-1,1]:
                    for edge in [-1,1]:
                        var bolt_z:float=z+float(end)*0.117
                        var bolt_x:float=0.62+(bolt_z+0.77)*(0.67-0.62)/(0.58+0.77)
                        var bolt:=_fastener(ship,"Fijacion_%d_%d_%d_%d"%[side,i,end,edge],Vector3(s*(bolt_x+0.011),0.15+float(edge)*0.032,bolt_z),0.014,0.012,fastener)
                        bolt.rotation.z=s*PI*0.5
            _hull_plate(ship,side,"ListonCasco_%d"%side,0.03,0.2105,0.91,0.013,hull_trim)
            for edge in [-1,1]:
                _box(ship,"MarcoLateralH_%d_%d"%[side,edge],Vector3(s*0.368,0.95+float(edge)*0.052,-0.42),Vector3(0.012,0.012,0.272),window_trim)
                _box(ship,"MarcoLateralV_%d_%d"%[side,edge],Vector3(s*0.368,0.95,-0.42+float(edge)*0.13),Vector3(0.0116,0.092,0.012),window_trim)
            for i in range(3):
                _box(ship,"AletaServicio_%d_%d"%[side,i],Vector3(s*0.429,0.58,0.59+0.045*i),Vector3(0.018,0.10,0.016),fastener)
            _box(turret,"PanelTorre_%d"%side,Vector3(s*0.167,0.145,0.025),Vector3(0.019,0.095,0.19),panel)
            for i in [-1,1]:
                _box(turret,"FijacionTorre_%d_%d"%[side,i],Vector3(s*0.179,0.145,0.025+float(i)*0.068),Vector3(0.012,0.021,0.021),fastener)
            for i in range(5):
                _round(ship,"Poste_%d_%d"%[side,i],Vector3(s*0.48,0.52,-0.62+0.24*i),0.013,0.14,6,steel)
            _box(ship,"Baranda_%d"%side,Vector3(s*0.48,0.59,-0.14),Vector3(0.025,0.025,0.99),steel)
            for i in range(3):
                _box(ship,"Junta_%d_%d"%[side,i],Vector3(s*0.456,0.56,-0.44+0.23*i),Vector3(0.02,0.12,0.025),dark)
            _block(ship,"RegistroLateral_%d"%side,Vector3(s*0.452,0.63,-0.34),Vector3(0.045,0.18,0.20),panel)
            _box(ship,"Tirador_%d"%side,Vector3(s*0.478,0.65,-0.31),Vector3(0.022,0.018,0.058),dark)
            _round(ship,"BitaProa_%d"%side,Vector3(s*0.19,0.51,-1.25),0.025,0.075,6,steel)
            _box(ship,"GuiaPopa_%d"%side,Vector3(s*0.34,0.477,1.32),Vector3(0.022,0.018,0.36),safety)
        _block(ship,"BaseAntena",Vector3(0.085,1.285,0.205),Vector3(0.12,0.12,0.15),panel)
        _box(ship,"PlacaMastil",Vector3(0,0.842,0.10),Vector3(0.34,0.018,0.32),panel)
        for side in [-1,1]:
            for end in [-1,1]:
                _fastener(ship,"FijacionMastil_%d_%d"%[side,end],Vector3(float(side)*0.145,0.859,0.10+float(end)*0.127),0.018,0.017,fastener)
        _round(ship,"Antena",Vector3(0.085,1.49,0.205),0.018,0.31,6,steel,0.45)
        _block(ship,"ModuloOptico",Vector3(0,1.30,-0.010),Vector3(0.15,0.13,0.13),panel)
        _box(ship,"FrenteOptico",Vector3(0,1.30,-0.077),Vector3(0.09,0.07,0.018),glass)
        for side in [-1,1]:
            var s:float=float(side)
            _block(ship,"SoporteSensor_%d"%side,Vector3(s*0.115,1.25,0.10),Vector3(0.08,0.13,0.13),panel)
            _box(ship,"PanelSensor_%d"%side,Vector3(s*0.162,1.25,0.10),Vector3(0.018,0.078,0.085),glass)
        # V1.6 commercial finish pass: layered maritime hardware, not
        # decorative floating blocks. All close meshes are closed solids.
        var fittings:=_node(ship,"AcabadoNavalV16")
        var edge_metal:=_mat(Color("#839195"),0.90,0.76)
        var rubber:=_mat(Color("#262e34"),0.92,0.02)
        var enamel:=_mat(Color("#d0d9d6"),0.66,0.15)
        var nav_red:=_mat(Color("#a43c39"),0.38,0.10)
        var nav_green:=_mat(Color("#38906d"),0.38,0.10)
        _inspection_steel(edge_metal)
        # V1.32: marine satin steel, not chrome-like hardware. Keep the
        # shared grain maps and exact geometry; only tame reflected light
        # on the close-inspection fittings. Tactical LODs never enter here.
        edge_metal.metallic_specular=0.30
        edge_metal.normal_scale=0.24
        _inspection_steel(rubber)
        _inspection_steel(enamel)
        # Raised bridge brow and side mullions read as real glazing frames.
        _block(fittings,"ViseraPuente",Vector3(0,1.077,-0.674),Vector3(0.73,0.035,0.095),dark)
        _box(fittings,"GoteronPuente",Vector3(0,1.083,-0.721),Vector3(0.66,0.018,0.018),edge_metal)
        for side in [-1,1]:
            var s:float=float(side)
            _box(fittings,"MontanteCristal_%d"%side,Vector3(s*0.368,0.95,-0.42),Vector3(0.016,0.106,0.022),window_trim)
            _box(fittings,"AleroLateral_%d"%side,Vector3(s*0.388,1.075,-0.41),Vector3(0.028,0.024,0.49),dark)
            # Navigation light on a solid mount, not painted onto glazing.
            _box(fittings,"SoporteLuz_%d"%side,Vector3(s*0.379,1.015,-0.37),Vector3(0.040,0.071,0.095),dark)
            _box(fittings,"LenteLuz_%d"%side,Vector3(s*0.405,1.015,-0.37),Vector3(0.020,0.043,0.064),nav_red if side<0 else nav_green)
            # Aft deck edge: stanchions enter the actual deck surface.
            for i in range(3):
                var z:float=0.85+0.27*i
                _box(fittings,"PostePopa_%d_%d"%[side,i],Vector3(s*0.397,0.535,z),Vector3(0.020,0.145,0.022),edge_metal)
            _box(fittings,"PasamanosPopa_%d"%side,Vector3(s*0.397,0.604,1.12),Vector3(0.026,0.026,0.58),steel)
            _box(fittings,"TravesanoPopa_%d"%side,Vector3(s*0.397,0.548,1.12),Vector3(0.014,0.014,0.55),steel)
            # Midship hardware seated on the planar hull side.
            # The old end at z=.60 crossed the midship plane ending .58.
            _hull_plate(fittings,side,"Cintura_%d"%side,0.015,0.312,1.00,0.025,hull_trim)
            # The former bumper shared the panel face and overlapped its
            # lower edge by 30mm in model units, causing raster z-fighting.
            _hull_plate(fittings,side,"Defensa_%d"%side,0.04,0.078,0.74,0.036,rubber)
            _hull_plate(fittings,side,"Identificador_%d"%side,-0.56,0.249,0.078,0.074,enamel)
            # Sculpted deck access and a capped ventilator housing.
            _box(fittings,"PedestalServicio_%d"%side,Vector3(s*0.31,0.452,0.66),Vector3(0.25,0.022,0.34),edge_metal)
            _block(fittings,"TapaServicio_%d"%side,Vector3(s*0.31,0.699,0.66),Vector3(0.24,0.028,0.32),panel,true)
            for i in range(4):
                _box(fittings,"RejillaServicio_%d_%d"%[side,i],Vector3(s*0.31,0.716,0.56+0.063*i),Vector3(0.17,0.011,0.018),dark)
            # Anchor fairlead inset into the foredeck, closed flared cap.
            _put(fittings,"GuiaAmarreProa_%d"%side,_annular(Vector2(0.065,0.060),Vector2(0.039,0.028),0.060,8),steel,Vector3(s*0.14,0.473,-1.48))
            # Dark floor stays below the actual rim, not above the opening.
            _box(fittings,"RanuraAmarre_%d"%side,Vector3(s*0.14,0.472,-1.48),Vector3(0.078,0.008,0.060),rubber)
            # Upper edge of the side passage, continuous low rail.
            _box(fittings,"TravesanoPasillo_%d"%side,Vector3(s*0.48,0.53,-0.14),Vector3(0.014,0.014,0.96),edge_metal)
            # Raised deck seam and small integrated cable conduit.
            _box(fittings,"JuntaCubierta_%d"%side,Vector3(s*0.29,0.475,1.09),Vector3(0.012,0.010,0.64),hull_trim)
            _box(fittings,"Conducto_%d"%side,Vector3(s*0.453,0.493,-0.10),Vector3(0.024,0.024,0.62),panel)
            for i in range(3):
                _box(fittings,"Abrazadera_%d_%d"%[side,i],Vector3(s*0.453,0.509,-0.34+0.24*i),Vector3(0.034,0.016,0.025),edge_metal)
        _block(fittings,"EscotillaCubierta",Vector3(0,0.481,1.37),Vector3(0.22,0.026,0.15),panel)
        _box(fittings,"BisagraEscotilla",Vector3(0,0.502,1.435),Vector3(0.16,0.017,0.023),edge_metal)
        _box(fittings,"AsaEscotilla",Vector3(0,0.509,1.315),Vector3(0.075,0.017,0.018),edge_metal)
        # Deck-mounted collars around the visible exhausts.
        for side in [-1,1]:
            var s:float=float(side)
            _round(fittings,"CollarEscape_%d"%side,Vector3(s*0.16,0.824,0.33),0.10,0.032,8,edge_metal)
            # Open-looking exhaust mouth is an actual closed annulus
            # with a dark recessed floor. The stack remains sealed below.
            _put(fittings,"BordeEscape_%d"%side,_annular(Vector2(0.075,0.075),Vector2(0.047,0.047),0.034,8),edge_metal,Vector3(s*0.16,1.056,0.33))
            _round(fittings,"BocaEscape_%d"%side,Vector3(s*0.16,1.046,0.33),0.049,0.006,8,rubber)
        # All turret additions are children of the original moving pivot.
        var turret_finish:=_node(turret,"AcabadoTorreV16")
        _put(turret_finish,"Collar",_compact_muzzle_collar(),edge_metal,Vector3(0,0.15,-0.301)).rotation.x=PI*0.5
        # Actual closed annular rim, with the old front envelope preserved.
        # Integrated opaque dark floor, without an extra mesh or draw call.
        # Cosmetic geometry only; the existing turret and FX pivots are unchanged.
        _put(turret_finish,"Boca",_recessed_muzzle(),rubber,Vector3(0,0.15,-0.330)).rotation.x=PI*0.5
        _block(turret_finish,"Escotilla",Vector3(0,0.249,0.025),Vector3(0.13,0.025,0.13),panel)
        _box(turret_finish,"Visor",Vector3(0.094,0.221,-0.12),Vector3(0.074,0.032,0.036),glass)
        # Coaxial shoulder collar fits the existing barrel and stays on
        # the original aiming pivot. No change to its muzzle position.
        _round(turret_finish,"Manguito",Vector3(0,0.15,-0.139),0.060,0.054,8,edge_metal).rotation.x=PI*0.5
        for side in [-1,1]:
            var s:float=float(side)
            _box(turret_finish,"CosturaTorre_%d"%side,Vector3(s*0.176,0.159,0.005),Vector3(0.014,0.015,0.14),dark)
            _box(turret_finish,"TapaTorre_%d"%side,Vector3(s*0.174,0.119,0.067),Vector3(0.014,0.039,0.066),panel)
            _box(turret_finish,"AnclajeTorre_%d"%side,Vector3(s*0.124,0.226,0.074),Vector3(0.035,0.023,0.034),edge_metal)
        # Sensor detail rotates with the existing radar, not with the hull.
        var radar_finish:=_node(radar,"AcabadoRadarV16")
        for i in range(4):
            _box(radar_finish,"Celda_%d"%i,Vector3(-0.135+i*0.09,0.15,-0.057),Vector3(0.053,0.052,0.010),glass)
        _box(radar_finish,"VigaPosterior",Vector3(0,0.15,0.05),Vector3(0.34,0.04,0.018),dark)
        _round(fittings,"BalizaMastil",Vector3(0,1.409,0.10),0.032,0.026,6,enamel)
        var deck_detail:=_node(ship,"AcabadoCubiertaV113")
        var drain_finish:=_mat(Color("#a2adb0"),0.79,0.32)
        drain_finish.albedo_texture=_drain_grain()
        # Foredeck rails sit on the existing platform, not on air.
        for side in [-1,1]:
            var s:float=float(side)
            for i in range(2):
                _box(deck_detail,"PieProa_%d_%d"%[side,i],Vector3(s*0.235,0.507,-1.16+0.20*i),Vector3(0.0236,0.065,0.024),edge_metal)
            _box(deck_detail,"PasamanosProa_%d"%side,Vector3(s*0.235,0.535,-1.06),Vector3(0.024,0.022,0.225),steel)
            _box(deck_detail,"FranjaAntideslizante_%d"%side,Vector3(s*0.245,0.471,1.03),Vector3(0.062,0.008,0.34),rubber)
            _box(deck_detail,"DrenajePopa_%d"%side,Vector3(s*0.33,0.471,1.18),Vector3(0.080,0.009,0.105),drain_finish)
            _box(deck_detail,"MarcoEscotilla_%d"%side,Vector3(s*0.115,0.472,1.37),Vector3(0.020,0.014,0.175),edge_metal)
            _box(deck_detail,"MarcoEscotillaExtremo_%d"%side,Vector3(0,0.472,1.37+s*0.087),Vector3(0.235,0.0136,0.018),edge_metal)
        var cabin_detail:=_node(ship,"AcabadoSuperestructuraV110")
        var service_door:=_service_finish(false)
        var mast_panel:=_mat(Color("#35454e"),0.67,0.32)
        _inspection_steel(mast_panel)
        # Access grille mounted onto the actual inclined forward bulkhead.
        # Four closed solids (48 triangles), without changing the silhouette
        # of the tactical variant or adding arbitrary floating hardware.
        var rake:float=0.07/0.377
        var rake_angle:float=atan(rake)
        var access_y:float=0.655
        var access_z:float=-0.12-0.65+(access_y-0.425)*rake
        var access:=_box(cabin_detail,"RejillaFrenteCabina",Vector3(0,access_y,access_z-0.005),Vector3(0.32,0.115,0.017),mast_panel)
        access.rotation.x=rake_angle
        for i in range(3):
            var y:float=access_y+float(i-1)*0.031
            var z:float=access_z+(y-access_y)*rake-0.017
            var slat:=_box(cabin_detail,"LamaFrenteCabina_%d"%i,Vector3(0,y,z),Vector3(0.26,0.012,0.012),edge_metal)
            slat.rotation.x=rake_angle
        # Angular glazing follows the actual original bridge chamfer.
        var slope:float=(0.36-0.3024)/0.06325
        var corner_z:float=-0.654
        var corner_x:float=0.3024+(corner_z+0.685)*slope
        for side in [-1,1]:
            var s:float=float(side)
            var frame_corner:=_box(cabin_detail,"MarcoCristalEsquina_%d"%side,Vector3(s*(corner_x+0.002),0.95,corner_z),Vector3(0.014,0.103,0.063),window_trim)
            frame_corner.rotation.y=s*atan(slope)
            var glass_corner:=_box(cabin_detail,"CristalEsquina_%d"%side,Vector3(s*(corner_x+0.012),0.95,corner_z),Vector3(0.010,0.079,0.052),glass)
            glass_corner.rotation.y=frame_corner.rotation.y
            # Rear access doors flank the original ladder; depth intersects
            # the real transom of the new six-station cabin.
            _box(cabin_detail,"MarcoServicioPopa_%d"%side,Vector3(s*0.225,0.61,0.511),Vector3(0.19,0.205,0.022),mast_panel)
            _box(cabin_detail,"PuertaServicioPopa_%d"%side,Vector3(s*0.225,0.61,0.524),Vector3(0.158,0.173,0.018),service_door)
            _box(cabin_detail,"TiradorServicioPopa_%d"%side,Vector3(s*0.18,0.61,0.538),Vector3(0.019,0.047,0.016),edge_metal)
            for i in [-1,1]:
                _box(cabin_detail,"BisagraServicio_%d_%d"%[side,i],Vector3(s*0.302,0.61+float(i)*0.058,0.531),Vector3(0.021,0.029,0.019),edge_metal)
            # Fine structural seam follows the original planar side.
            _box(cabin_detail,"CosturaSuperior_%d"%side,Vector3(s*0.455,0.737,-0.12),Vector3(0.014,0.013,0.70),edge_metal)
            for i in range(3):
                _box(cabin_detail,"RemateCostura_%d_%d"%[side,i],Vector3(s*0.463,0.737,-0.38+0.25*i),Vector3(0.009,0.025,0.018),mast_panel)
        # The tapered mast has a physically mounted dark intake and
        # five inset vanes rather than an uninterrupted flat tower.
        _box(cabin_detail,"PanelMastilFrontal",Vector3(0,1.105,-0.031),Vector3(0.142,0.152,0.024),mast_panel)
        for i in range(5):
            _box(cabin_detail,"VanoMastil_%d"%i,Vector3(0,1.053+0.024*i,-0.047),Vector3(0.105,0.011,0.010),dark)
        _box(cabin_detail,"TravesanoMastil",Vector3(0,1.195,0.10),Vector3(0.33,0.025,0.052),steel)
        for side in [-1,1]:
            _box(cabin_detail,"ExtremoTravesano_%d"%side,Vector3(float(side)*0.157,1.213,0.10),Vector3(0.025,0.035,0.055),mast_panel)
    var wake:=_node(root,"Estela")
    var foam:=_mat(Color.WHITE,0.96,0.0)
    foam.vertex_color_use_as_albedo=true
    for side in [-1,1]:
        _put(wake,"Espuma_%d"%side,_wake_mesh(side),foam,Vector3.ZERO)
    var fx:=_node(ship,"Dano")
    var soot:=_mat(Color("#262c30"),0.97,0.0)
    var fire:=_mat(Color("#f6a34b"),0.8,0.0)
    fire.emission_enabled=true
    fire.emission=Color("#dc611c")
    var smoke:=_mat(Color("#5e656b"),0.98,0.0)
    var scars:=_node(fx,"Marcas")
    for side in [-1,1]:
        _box(scars,"Marca_%d"%side,Vector3(float(side)*0.646,0.29,-0.22),Vector3(0.025,0.055,0.18),soot).rotation.y=float(side)*0.037
    var flames:=_node(fx,"Fuego",Vector3(0.20,0.79,0.40))
    if lod>=13:
        _soft_flames(flames)
    else:
        for i in range(3):
            _round(flames,"Llama_%d"%i,Vector3(float(i-1)*0.065,0.13+0.025*i,0),0.055,0.25+0.05*i,6,fire,0.08)
    var plume:=_node(fx,"Humo",Vector3(0.20,0.96,0.40))
    var plume_mat:=_mat(Color.WHITE,0.98,0.0)
    plume_mat.vertex_color_use_as_albedo=true
    if lod>=13:
        _soft_smoke(plume)
    else:
        _put(plume,"PlumaContinua",_smoke_mesh(8 if lod>=8 else 6),plume_mat,Vector3.ZERO)
    var debris:=_node(fx,"Restos")
    for i in range(3):
        _box(debris,"Placa_%d"%i,Vector3(-0.18+i*0.15,0.49,0.91),Vector3(0.10,0.04,0.13),soot).rotation.y=0.45*i
    if lod>=13:
        # Damage follows the hull structure and is fully reversible. The
        # nested groups inherit existing stage timing without new allocations.
        var exposed:=_mat(Color("#655149"),0.90,0.40)
        var charred:=_mat(Color("#252729"),0.98,0.01)
        _inspection_steel(exposed)
        _inspection_steel(charred)
        for side in [-1,1]:
            _hull_plate(scars,side,"PinturaDescascada_%d"%side,-0.30,0.30,0.20,0.045,exposed,0.009,0.024)
            _hull_plate(scars,side,"Cicatriz_%d"%side,-0.27,0.278,0.12,0.014,charred,0.012,0.030)
        _block(debris,"ChapaDoblada",Vector3(-0.24,0.52,0.99),Vector3(0.16,0.045,0.17),exposed).rotation.z=0.24
        _box(debris,"HollinCubierta",Vector3(0.20,0.471,0.95),Vector3(0.25,0.012,0.27),charred)

        # Replace damaged physical fittings rather than overlaying a
        # pristine panel with smoke. The underlying hull stays closed.
        var moderate:=_node(fx,"DanoModeradoV111")
        _hull_plate(moderate,-1,"AsientoCarbonizado",-0.09,0.15,0.294,0.097,charred)
        for i in range(2):
            var z:float=-0.17+0.16*i
            var x:float=0.62+(z+0.77)*(0.67-0.62)/(0.58+0.77)
            var fragment:=_block(moderate,"FragmentoPanel_%d"%i,Vector3(-(x+0.010),0.15+0.018*i,z),Vector3(0.035,0.074,0.128),exposed)
            fragment.rotation.y=-atan((0.67-0.62)/(0.58+0.77))+(0.14 if i==0 else -0.12)
            fragment.rotation.x=0.10 if i==0 else -0.16
        for i in range(3):
            _hull_plate(moderate,-1,"Desgarro_%d"%i,-0.19+0.075*i,0.205+0.012*i,0.054,0.014,exposed,0.009,0.024)
        var critical:=_node(fx,"DanoCriticoV111")
        # Port aft rail is physically bent between the surviving end posts
        # and the replacement middle post, all with closed beam geometry.
        var p0:=Vector3(-0.397,0.604,0.85)
        var p1:=Vector3(-0.350,0.538,1.10)
        var p2:=Vector3(-0.397,0.604,1.39)
        _beam(critical,"BarandaDobladaA",p0,p1,0.024,exposed)
        _beam(critical,"BarandaDobladaB",p1,p2,0.024,exposed)
        _beam(critical,"PosteDoblado",Vector3(-0.397,0.465,1.12),p1,0.021,exposed)
        _beam(critical,"TravesanoRoto",Vector3(-0.397,0.548,0.85),Vector3(-0.368,0.505,1.04),0.014,charred)
        _block(critical,"ChapaCubiertaLevantada",Vector3(-0.14,0.495,1.31),Vector3(0.20,0.035,0.15),exposed).rotation.x=-0.25
        _box(critical,"QuemaduraCubierta",Vector3(-0.17,0.471,1.16),Vector3(0.20,0.011,0.20),charred)
    var shot:=_node(turret,"DestelloProa",Vector3(0,0.15,-0.38))
    var hit:=_node(ship,"Impacto",Vector3(0.67,0.48,0.08))
    if lod>=13:
        _impact_sprite(shot,"Luz",_impact_grain(false),0.29,Vector3.ZERO,Color(1,1,1,0.94))
        _blast_grain()
        _impact_sprite(hit,"Destello",_impact_grain(false),0.62,Vector3.ZERO,Color(1,1,1,0.96))
        _impact_sprite(hit,"Onda",_impact_grain(true),0.64,Vector3.ZERO,Color(1,1,1,0.72))
        _impact_sprite(hit,"NubeImpacto",_soft_smoke_texture(),0.39,Vector3(0.06,0.08,0),Color(0.58,0.55,0.52,0.76))
        var lobes:=_node(hit,"NubesExplosionV117")
        for i in range(3):
            var shade:float=0.63-0.065*i
            _impact_sprite(lobes,"Lobulo_%d"%i,_soft_smoke_texture(),0.36+0.08*i,Vector3.ZERO,Color(shade,shade*0.97,shade*0.92,0.78))
        var sparks:=_node(hit,"FragmentosV115")
        for i in range(5):
            _box(sparks,"Chispa_%d"%i,Vector3.ZERO,Vector3(0.025,0.008,0.008),fire)
    else:
        _round(shot,"Luz",Vector3.ZERO,0.073,0.14,8,fire,0.05).rotation.x=PI*0.5
        _round(hit,"Destello",Vector3.ZERO,0.105,0.17,8,fire,0.05)
        _round(hit,"Onda",Vector3(0,0.03,0),0.20,0.08,10,smoke,0.9)
    set_damage(root,0)
    if compact and lod>=13:
        _compact_inspection(root)
    return root

# Tactical-only opt-in. Keep the authored inspection factory and all
# damage/effect nodes unchanged. Only five immutable opaque glass parts
# sharing one model-local material are eligible.
static func compact_tactical_glazing(root:Node3D)->bool:
    if not is_instance_valid(root) or not root.has_meta("m03_art_revision") or int(root.get_meta("m03_lod",0)) not in [6,8]:
        return false
    if root.get_meta("m03_tactical_glazing_batched",false)==true:
        return root.has_node("Buque/LoteEstatico_0")
    var ship:=root.get_node_or_null("Buque") as Node3D
    if ship==null or ship.has_node("LoteEstatico_0"):
        return false
    var labels:Array[String]=["Ventana_-1","Ventana_0","Ventana_1","CristalLateral_-1","CristalLateral_1"]
    var material:StandardMaterial3D=null
    # Reject any unexpected prefix match; preflight before freeing nodes.
    var matches:int=0
    for child in ship.get_children():
        if str(child.name).begins_with("Ventana_") or str(child.name).begins_with("CristalLateral_"):
            if str(child.name) not in labels:
                return false
            matches+=1
    if matches!=labels.size():
        return false
    for label in labels:
        var part:=ship.get_node_or_null(label) as MeshInstance3D
        if part==null or not part.visible or part.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
            return false
        var eligible:=_batch_material(part)
        if eligible==null or (material!=null and eligible!=material):
            return false
        material=eligible
    var excluded:Array[String]=[]
    var prefixes:Array[String]=["Ventana_","CristalLateral_"]
    var result:Vector2i=_compact_group(ship,excluded,prefixes)
    if result!=Vector2i(5,1):
        return false
    root.set_meta("m03_tactical_glazing_batched",true)
    return true

static func build_tactical(faction:int=-1,detail:int=8)->Node3D:
    var root:Node3D=build(faction,detail,false)
    compact_tactical_glazing(root)
    return root

static func pose(root:Node3D,action:String,phase:float)->bool:
    if not is_instance_valid(root) or not root.has_meta("m03_art_revision") or not is_finite(phase) or action not in ["idle","move","attack"] or int(root.get_meta("m03_damage",0))==4:
        return false
    var t:float=clampf(phase,0.0,1.0)
    var radar:Node3D=root.get_node("Buque/Radar") as Node3D
    radar.rotation.y=TAU*t
    var wake:Node3D=root.get_node("Estela") as Node3D
    wake.visible=action=="move"
    wake.scale=Vector3(1.0+0.08*sin(TAU*t),1.0,1.0+0.13*sin(TAU*t)) if wake.visible else Vector3.ONE
    var turret:Node3D=root.get_node("Buque/TorreProa") as Node3D
    turret.rotation.y=0.38*sin(PI*t) if action=="attack" else 0.0
    var shot:Node3D=turret.get_node("DestelloProa") as Node3D
    shot.visible=action=="attack" and t>0.12 and t<0.42
    shot.scale=Vector3.ONE*(0.7+0.5*sin(PI*t)) if shot.visible else Vector3.ONE
    _impact_fade(shot.get_node("Luz") as MeshInstance3D,1.0 if not shot.visible else 1.0-absf(t-0.25)*2.0)
    return animate_damage(root,t)

static func set_damage(root:Node3D,stage:int,sink_phase:float=0.0)->bool:
    if not is_instance_valid(root) or not root.has_meta("m03_art_revision") or stage<0 or stage>4 or not is_finite(sink_phase):
        return false
    var ship:Node3D=root.get_node("Buque") as Node3D
    var fx:Node3D=ship.get_node("Dano") as Node3D
    root.set_meta("m03_damage",stage)
    ship.position=Vector3.ZERO
    ship.rotation=Vector3.ZERO
    ship.visible=true
    (fx.get_node("Marcas") as Node3D).visible=stage>=1
    (fx.get_node("Fuego") as Node3D).visible=stage in [2,3]
    (fx.get_node("Humo") as Node3D).visible=stage in [2,3]
    (fx.get_node("Restos") as Node3D).visible=stage>=3
    var moderate:Node3D=fx.get_node_or_null("DanoModeradoV111") as Node3D
    var critical:Node3D=fx.get_node_or_null("DanoCriticoV111") as Node3D
    if moderate!=null and critical!=null:
        moderate.visible=stage>=2
        critical.visible=stage>=3
        for label in ["PanelCasco_-1_1","JuntaCasco_-1_1"]:
            (ship.get_node(label) as Node3D).visible=stage<2
        for end in [-1,1]:
            for edge in [-1,1]:
                (ship.get_node("Fijacion_-1_1_%d_%d"%[end,edge]) as Node3D).visible=stage<2
        for label in ["PasamanosPopa_-1","TravesanoPopa_-1","PostePopa_-1_1"]:
            (ship.get_node("AcabadoNavalV16/"+label) as Node3D).visible=stage<3
    (fx.get_node("Fuego") as Node3D).scale=Vector3.ONE*(1.23 if stage==3 else 1.0)
    (fx.get_node("Humo") as Node3D).scale=Vector3.ONE*(1.23 if stage==3 else 1.0)
    var hit:Node3D=ship.get_node("Impacto") as Node3D
    hit.hide()
    _impact_rest(hit)
    (ship.get_node("Radar") as Node3D).rotation=Vector3.ZERO
    (ship.get_node("TorreProa") as Node3D).rotation=Vector3.ZERO
    (ship.get_node("TorreProa/DestelloProa") as Node3D).hide()
    _impact_fade(ship.get_node("TorreProa/DestelloProa/Luz") as MeshInstance3D,1.0)
    var smoke_group:Node3D=fx.get_node("Humo") as Node3D
    smoke_group.rotation=Vector3.ZERO
    _soft_smoke_pose(smoke_group,0.0,true)
    _soft_flame_pose(fx.get_node("Fuego") as Node3D,0.0,true)
    var wake:Node3D=root.get_node("Estela") as Node3D
    wake.hide()
    wake.scale=Vector3.ONE
    if stage==4:
        var t:float=clampf(sink_phase,0.0,1.0)
        ship.position.y=-2.1*smoothstep(0.0,1.0,t)
        ship.rotation.z=0.32*t
        ship.rotation.x=0.18*t
        ship.visible=t<1.0
    return true

static func animate_damage(root:Node3D,phase:float)->bool:
    if not is_instance_valid(root) or not root.has_meta("m03_art_revision") or not is_finite(phase) or int(root.get_meta("m03_damage",0))==4:
        return false
    var stage:int=int(root.get_meta("m03_damage",0))
    var fx:Node3D=root.get_node("Buque/Dano") as Node3D
    var t:float=clampf(phase,0.0,1.0)
    var severity:float=1.23 if stage==3 else 1.0
    (fx.get_node("Fuego") as Node3D).scale=Vector3(severity,severity*(1.0+0.15*sin(TAU*t)),severity)
    var smoke_group:Node3D=fx.get_node("Humo") as Node3D
    smoke_group.rotation.z=0.08*sin(TAU*t)
    _soft_smoke_pose(smoke_group,t)
    _soft_flame_pose(fx.get_node("Fuego") as Node3D,t)
    return true

static func pose_impact(root:Node3D,kind:String,phase:float)->bool:
    if not is_instance_valid(root) or not root.has_meta("m03_art_revision") or not is_finite(phase) or kind not in ["bullet","explosive"] or int(root.get_meta("m03_damage",0))==4:
        return false
    var t:float=clampf(phase,0.0,1.0)
    var hit:Node3D=root.get_node("Buque/Impacto") as Node3D
    hit.visible=t<1.0 and (kind=="explosive" or t<0.35)
    hit.scale=Vector3.ONE*(0.6+1.4*t)
    (hit.get_node("Destello") as Node3D).visible=t<0.45
    (hit.get_node("Onda") as Node3D).visible=kind=="explosive" and t>0.05
    _impact_motion(hit,kind,t)
    return true
