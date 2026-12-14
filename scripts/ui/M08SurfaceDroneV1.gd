extends RefCounted
class_name TarvokaM08SurfaceDroneV1

# Original fictional USV art. -Z bow, +Z stern. Game-space proportions only.
# No tactical rules, payload behavior or combat authority lives here.
const Style=preload("res://scripts/ui/VisualStyle.gd")
const STEEL:=Color("#687983")
const LOWER:=Color("#283944")
const DECK:=Color("#394b53")
const DARK:=Color("#1c2a32")
const SENSOR:=Color("#41758a")
const AMBER:=Color("#e3b354")
static var _meshes:Dictionary={}
static var _deck_texture:ImageTexture
static var _mounts:Dictionary={}
static var _inspection_maps:Dictionary={}
static var _smoke_texture:ImageTexture
static var _foam_texture:ImageTexture

static func _mat(color:Color,rough:float,metal:float=0.15)->StandardMaterial3D:
    var m:=StandardMaterial3D.new()
    m.albedo_color=color
    m.roughness=rough
    m.metallic=metal
    return m

static func _group(parent:Node3D,label:String,p:Vector3=Vector3.ZERO)->Node3D:
    var n:=Node3D.new()
    n.name=label
    n.position=p
    parent.add_child(n)
    return n

static func _part(parent:Node3D,label:String,mesh:Mesh,mat:Material,p:Vector3=Vector3.ZERO)->MeshInstance3D:
    var n:=MeshInstance3D.new()
    n.name=label
    n.mesh=mesh
    n.material_override=mat
    n.position=p
    parent.add_child(n)
    return n

static func _box(parent:Node3D,label:String,p:Vector3,size:Vector3,mat:Material)->MeshInstance3D:
    var key:Vector3=size
    if not _meshes.has(key):
        var mesh:=BoxMesh.new()
        mesh.size=size
        _meshes[key]=mesh
    return _part(parent,label,_meshes[key],mat,p)

static func _cyl(parent:Node3D,label:String,p:Vector3,r:float,h:float,sides:int,mat:Material)->MeshInstance3D:
    var key:String="c:%s:%s:%s"%[r,h,sides]
    if not _meshes.has(key):
        var mesh:=CylinderMesh.new()
        mesh.top_radius=r
        mesh.bottom_radius=r
        mesh.height=h
        mesh.radial_segments=sides
        mesh.rings=0
        _meshes[key]=mesh
    return _part(parent,label,_meshes[key],mat,p)

static func _vertex(t:SurfaceTool,v:Vector3,gradient:bool)->void:
    t.set_color(LOWER.lerp(STEEL,smoothstep(-0.12,0.26,v.y)) if gradient else Color.WHITE)
    t.add_vertex(v)

static func _face(t:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,out:Vector3,gradient:bool)->void:
    _vertex(t,a,gradient)
    if (b-a).cross(c-a).dot(out)>0.0:
        _vertex(t,c,gradient)
        _vertex(t,b,gradient)
    else:
        _vertex(t,b,gradient)
        _vertex(t,c,gradient)

static func _ring(z:float,w:float,lo:float,hi:float)->PackedVector3Array:
    var d:float=hi-lo
    return PackedVector3Array([Vector3(-w*.62,lo,z),Vector3(w*.62,lo,z),
        Vector3(w,lo+d*.38,z),Vector3(w,hi-d*.18,z),Vector3(w*.78,hi,z),
        Vector3(-w*.78,hi,z),Vector3(-w,hi-d*.18,z),Vector3(-w,lo+d*.38,z)])

static func _loft(key:String,rings:Array[PackedVector3Array],gradient:bool=false)->ArrayMesh:
    if _meshes.has(key):
        return _meshes[key] as ArrayMesh
    var t:=SurfaceTool.new()
    t.begin(Mesh.PRIMITIVE_TRIANGLES)
    t.set_smooth_group(-1)
    for i in range(rings.size()-1):
        for j in range(8):
            var k:int=(j+1)%8
            var a:Vector3=rings[i][j]
            var b:Vector3=rings[i][k]
            var c:Vector3=rings[i+1][k]
            var d:Vector3=rings[i+1][j]
            # Both triangles follow the same oriented cross-section edge.
            var out:=Vector3((b-a).y,-(b-a).x,0)
            _face(t,a,b,c,out,gradient)
            _face(t,a,c,d,out,gradient)
    for i in [0,rings.size()-1]:
        var ring:PackedVector3Array=rings[i]
        for j in range(1,7):
            _face(t,ring[0],ring[j],ring[j+1],Vector3(0,0,-1 if i==0 else 1),gradient)
    t.generate_normals()
    var mesh:ArrayMesh=t.commit()
    _meshes[key]=mesh
    return mesh

# Surface queries use the actual closed loft triangles, not a guessed AABB.
# These fixtures are static across factions, so fits are cached by fixed label.
static func surface_height(ship:Node3D,x:float,z:float)->float:
    var height:float=-INF
    for label in ["Casco","CubiertaCarenada","ModuloSensores"]:
        var part:=ship.get_node(label) as MeshInstance3D
        var faces:PackedVector3Array=part.mesh.get_faces()
        for i in range(0,faces.size(),3):
            var a:Vector3=faces[i]
            var u:Vector3=faces[i+1]-a
            var v:Vector3=faces[i+2]-a
            var det:float=u.x*v.z-u.z*v.x
            if absf(det)<0.00000001:
                continue
            var dx:float=x-a.x
            var dz:float=z-a.z
            var p:float=(dx*v.z-dz*v.x)/det
            var q:float=(u.x*dz-u.z*dx)/det
            if p>=-0.000001 and q>=-0.000001 and p+q<=1.000001:
                height=maxf(height,a.y+p*u.y+q*v.y)
    return height

static func _mount_box(ship:Node3D,label:String,x:float,z:float,w:float,l:float,relief:float,mat:Material)->MeshInstance3D:
    if not _mounts.has(label):
        var lo:float=INF
        var hi:float=-INF
        for dx in [-w*.5,0.0,w*.5]:
            for dz in [-l*.5,0.0,l*.5]:
                var y:float=surface_height(ship,x+float(dx),z+float(dz))
                if not is_finite(y):
                    push_error("M08 unsupported mount: "+label)
                    return _box(ship,label,Vector3(x,0,z),Vector3(w,relief,l),mat)
                lo=minf(lo,y)
                hi=maxf(hi,y)
        lo-=.004
        hi+=relief
        _mounts[label]=Vector2(lo,hi)
    var fit:Vector2=_mounts[label]
    var part:MeshInstance3D=_box(ship,label,Vector3(x,(fit.x+fit.y)*.5,z),Vector3(w,fit.y-fit.x,l),mat)
    part.set_meta("m08_surface_mounted",true)
    return part

static func _mount_cyl(ship:Node3D,label:String,x:float,z:float,r:float,h:float,sides:int,mat:Material)->MeshInstance3D:
    if not _mounts.has(label):
        var lo:float=surface_height(ship,x,z)
        var hi:float=lo
        for i in range(sides):
            var a:float=TAU*float(i)/float(sides)
            var y:float=surface_height(ship,x+cos(a)*r,z+sin(a)*r)
            lo=minf(lo,y)
            hi=maxf(hi,y)
        if not is_finite(lo) or not is_finite(hi):
            push_error("M08 unsupported cylinder: "+label)
            return _cyl(ship,label,Vector3(x,0,z),r,h,sides,mat)
        _mounts[label]=Vector2(lo-.004,hi+h)
    var fit:Vector2=_mounts[label]
    var part:MeshInstance3D=_cyl(ship,label,Vector3(x,(fit.x+fit.y)*.5,z),r,fit.y-fit.x,sides,mat)
    part.set_meta("m08_surface_mounted",true)
    return part

# Closed, hollow cosmetic stern ducts. The rotor lives inside the visible
# aperture, with independent transforms and no per-frame mesh allocation.
static func _duct(sides:int)->ArrayMesh:
    var key:String="duct:%d"%sides
    if _meshes.has(key):
        return _meshes[key] as ArrayMesh
    var t:=SurfaceTool.new()
    t.begin(Mesh.PRIMITIVE_TRIANGLES)
    t.set_smooth_group(-1)
    var inspection:bool=sides==24
    var section:PackedVector2Array=PackedVector2Array([
        Vector2(.125,-.10),Vector2(.149,-.10),Vector2(.155,-.094),
        Vector2(.155,.094),Vector2(.149,.10),Vector2(.125,.10)])
    if inspection:
        # Two narrow machining bands on the existing casing profile.
        # No change to the inner aperture or exterior maximum radius.
        section=PackedVector2Array([
            Vector2(.125,-.10),Vector2(.149,-.10),Vector2(.155,-.094),
            Vector2(.155,.018),Vector2(.151,.024),Vector2(.151,.036),
            Vector2(.155,.042),Vector2(.155,.094),Vector2(.149,.10),Vector2(.125,.10)])
    for i in range(sides):
        var a:float=TAU*float(i)/float(sides)
        var next:float=TAU*float(i+1)/float(sides)
        var b:float=0.0 if i==sides-1 else next
        var mid:float=(a+next)*.5
        for j in range(section.size()):
            var k:int=(j+1)%section.size()
            var p:Vector2=section[j]
            var q:Vector2=section[k]
            var v0:=Vector3(cos(a)*p.x,sin(a)*p.x,p.y)
            var v1:=Vector3(cos(b)*p.x,sin(b)*p.x,p.y)
            var v2:=Vector3(cos(b)*q.x,sin(b)*q.x,q.y)
            var v3:=Vector3(cos(a)*q.x,sin(a)*q.x,q.y)
            var delta:Vector2=q-p
            var out:=Vector3(cos(mid)*delta.y,sin(mid)*delta.y,-delta.x)
            if inspection:
                # Smooth circumference, retain the edges of each ring band.
                t.set_smooth_group(j)
            if inspection:
                # Dark inner wall, machined lip and distinct outer bands.
                var tint:Color=[Color("#b8c5cc"),Color("#e1e6e8"),Color("#a5b3ba"),Color("#b2c1c8"),Color("#475860"),Color("#9caeb8"),Color("#becbd1"),Color("#d1dbe0"),Color("#eef2f3"),Color("#596a73")][j]
                _colored_face(t,v0,v1,v2,out,tint)
                _colored_face(t,v0,v2,v3,out,tint)
            else:
                _face(t,v0,v1,v2,out,false)
                _face(t,v0,v2,v3,out,false)
    t.generate_normals()
    var mesh:ArrayMesh=t.commit()
    _meshes[key]=mesh
    return mesh

static func _colored_face(t:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,out:Vector3,tint:Color)->void:
    t.set_color(tint)
    t.add_vertex(a)
    if (b-a).cross(c-a).dot(out)>0.0:
        t.add_vertex(c)
        t.add_vertex(b)
    else:
        t.add_vertex(b)
        t.add_vertex(c)

# One closed swept impeller blade, shared by every inspection rotor.
# Root and tip sections are parallel; tip radius remains inside the duct.
static func _inspection_blade()->ArrayMesh:
    var key:String="inspection-swept-blade"
    if _meshes.has(key):
        return _meshes[key] as ArrayMesh
    var p:=PackedVector3Array([
        Vector3(-.019,.025,-.013),Vector3(.015,.025,-.013),Vector3(.015,.025,.013),Vector3(-.019,.025,.013),
        Vector3(.006,.112,-.008),Vector3(.029,.115,-.008),Vector3(.029,.115,.008),Vector3(.006,.112,.008)])
    var t:=SurfaceTool.new()
    t.begin(Mesh.PRIMITIVE_TRIANGLES)
    t.set_smooth_group(-1)
    var center:=Vector3(.008,.07,0)
    var faces:Array[Vector4i]=[Vector4i(0,1,2,3),Vector4i(4,5,6,7),Vector4i(0,4,5,1),Vector4i(1,5,6,2),Vector4i(2,6,7,3),Vector4i(3,7,4,0)]
    for q in faces:
        var a:Vector3=p[q.x]
        var b:Vector3=p[q.y]
        var c:Vector3=p[q.z]
        var d:Vector3=p[q.w]
        var out:Vector3=(a+b+c+d)*.25-center
        var tint:Color=Color("#d7e2e7") if out.z>0 else Color("#9eafb8")
        _colored_face(t,a,b,c,out,tint)
        _colored_face(t,a,c,d,out,tint)
    t.generate_normals()
    var mesh:ArrayMesh=t.commit()
    _meshes[key]=mesh
    return mesh

# The rounded spinner is a closed 3-ring lathe, not a floating ornament.
static func _inspection_spinner()->ArrayMesh:
    var key:String="inspection-spinner"
    if _meshes.has(key):
        return _meshes[key] as ArrayMesh
    var t:=SurfaceTool.new()
    t.begin(Mesh.PRIMITIVE_TRIANGLES)
    t.set_smooth_group(-1)
    var rings:Array[PackedVector3Array]=[]
    for q in [Vector2(.035,-.023),Vector2(.035,.013),Vector2(.010,.042)]:
        var ring:=PackedVector3Array()
        for i in range(8):
            var angle:float=TAU*float(i)/8.0
            ring.append(Vector3(q.x*cos(angle),q.x*sin(angle),q.y))
        rings.append(ring)
    for j in range(2):
        for i in range(8):
            var k:int=(i+1)%8
            var a:Vector3=rings[j][i]
            var b:Vector3=rings[j][k]
            var c:Vector3=rings[j+1][k]
            var d:Vector3=rings[j+1][i]
            var out:=Vector3(a.x+b.x,a.y+b.y,0)
            _face(t,a,b,c,out,false)
            _face(t,a,c,d,out,false)
    for j in [0,2]:
        for i in range(1,7):
            _face(t,rings[j][0],rings[j][i],rings[j][i+1],Vector3(0,0,-1 if j==0 else 1),false)
    t.generate_normals()
    var mesh:ArrayMesh=t.commit()
    _meshes[key]=mesh
    return mesh

# Stylized closed FX meshes. All coordinates are visual only. Keep the
# animated scale pivot at the point of contact with the hull.
static func _effect_mesh(kind:String,sides:int)->ArrayMesh:
    var key:String="effect:%s:%d"%[kind,sides]
    if _meshes.has(key):
        return _meshes[key] as ArrayMesh
    var smoke:bool=kind=="smoke"
    var inspection_fire:bool=kind=="inspection_fire"
    var heights:Array[float]=[0.0,.10,.24,.40,.54]
    var radii:Array[float]=[.035,.105,.14,.105,.045]
    if not smoke:
        heights.assign([0.0,.045,.12,.22])
        radii.assign([.055,.082,.048,.006])
    if inspection_fire:
        heights.assign([0.0,.048,.115,.215,.31])
        radii.assign([.046,.084,.068,.038,.004])
    var rings:Array[PackedVector3Array]=[]
    for j in range(heights.size()):
        var ring:PackedVector3Array=PackedVector3Array()
        for i in range(sides):
            var a:float=TAU*float(i)/float(sides)
            var radius:float=radii[j]*(1.0+.12*cos(3.0*a+float(j)*.8))
            var drift:float=.075*heights[j]/heights.back() if smoke else .025*heights[j]/heights.back()
            if inspection_fire:
                drift=.043*pow(heights[j]/heights.back(),1.35)
                radius*=1.0+.10*sin(2*a+float(j)*1.1)
            ring.append(Vector3(cos(a)*radius+drift,heights[j],sin(a)*radius))
        rings.append(ring)
    var t:=SurfaceTool.new()
    t.begin(Mesh.PRIMITIVE_TRIANGLES)
    t.set_smooth_group(0 if smoke or inspection_fire else -1)
    for j in range(rings.size()-1):
        for i in range(sides):
            var k:int=(i+1)%sides
            var a:Vector3=rings[j][i]
            var b:Vector3=rings[j][k]
            var c:Vector3=rings[j+1][k]
            var d:Vector3=rings[j+1][i]
            var mid:float=TAU*(float(i)+.5)/float(sides)
            var normal:=Vector3(cos(mid),0,sin(mid))
            _effect_face(t,a,b,c,normal,smoke)
            _effect_face(t,a,c,d,normal,smoke)
    for j in [0,rings.size()-1]:
        var ring:PackedVector3Array=rings[j]
        for i in range(1,sides-1):
            _effect_face(t,ring[0],ring[i],ring[i+1],Vector3.DOWN if j==0 else Vector3.UP,smoke)
    t.generate_normals()
    var mesh:ArrayMesh=t.commit()
    _meshes[key]=mesh
    return mesh

static func _effect_vertex(t:SurfaceTool,p:Vector3,smoke:bool)->void:
    var c:Color=Color("#30383e").lerp(Color("#777d80"),smoothstep(0.0,.54,p.y)) if smoke else Color("#fff1a3").lerp(Color("#e35c20"),smoothstep(0.0,.31,p.y))
    t.set_color(c)
    t.add_vertex(p)

static func _effect_face(t:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,out:Vector3,smoke:bool)->void:
    _effect_vertex(t,a,smoke)
    if (b-a).cross(c-a).dot(out)>0:
        _effect_vertex(t,c,smoke)
        _effect_vertex(t,b,smoke)
    else:
        _effect_vertex(t,b,smoke)
        _effect_vertex(t,c,smoke)

# Closed tapered foam ribbons: the visible outline narrows and curves
# towards the far end instead of rendering a rectangular bar.
static func _wake_mesh(side:int,detail:int=8)->ArrayMesh:
    var segments:int=8 if detail==13 else 4
    var key:String="wake-polish:%d:%d"%[side,segments]
    if _meshes.has(key):
        return _meshes[key] as ArrayMesh
    var t:=SurfaceTool.new()
    t.begin(Mesh.PRIMITIVE_TRIANGLES)
    t.set_smooth_group(-1)
    var rings:Array[PackedVector3Array]=[]
    for i in range(segments+1):
        var u:float=float(i)/float(segments)
        var edges:Vector2=_wake_edges(side,u)
        var z:float=1.18+.78*u
        var left:float=edges.x
        var right:float=edges.y
        var top:float=-.057+.009*sin(PI*u)*(.5+.5*cos(TAU*2*u+side))
        rings.append(PackedVector3Array([Vector3(left,-.068,z),Vector3(right,-.068,z),Vector3(right,top,z),Vector3(left,top,z)]))
    for i in range(segments):
        for j in range(4):
            var k:int=(j+1)%4
            var a:Vector3=rings[i][j]
            var b:Vector3=rings[i][k]
            var c:Vector3=rings[i+1][k]
            var d:Vector3=rings[i+1][j]
            var n:=Vector3((b-a).y,-(b-a).x,0)
            _foam_face(t,a,b,c,n,side)
            _foam_face(t,a,c,d,n,side)
    for i in [0,segments]:
        var n:=Vector3(0,0,-1 if i==0 else 1)
        _foam_face(t,rings[i][0],rings[i][1],rings[i][2],n,side)
        _foam_face(t,rings[i][0],rings[i][2],rings[i][3],n,side)
    t.generate_normals()
    var mesh:ArrayMesh=t.commit()
    _meshes[key]=mesh
    return mesh

# Shared width profile for actual mesh and UV mapping.
static func _wake_edges(side:int,u:float)->Vector2:
    var center:float=float(side)*(.23+.13*u*u+.031*sin(TAU*u)*sin(PI*u))
    var w:float=lerpf(.040,.008,u)+.105*sin(PI*pow(u,.65))*(1.0+.13*sin(TAU*2*u+side))
    var skew:float=.12*sin(TAU*u+side)
    return Vector2(center-w*(1.0+skew),center+w*(1.0-skew))

# Cutout is exclusive to the two water-effect meshes, never the hull.
static func _foam_vertex(t:SurfaceTool,p:Vector3,side:int)->void:
    var u:float=clampf((p.z-1.18)/.78,0,1)
    var edges:Vector2=_wake_edges(side,u)
    t.set_uv(Vector2(clampf(inverse_lerp(edges.x,edges.y,p.x),0,1),u))
    t.set_color(Color.WHITE.lerp(Color("#83b6c4"),smoothstep(.55,1.0,u)*.65))
    t.add_vertex(p)

static func _foam_face(t:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,out:Vector3,side:int)->void:
    _foam_vertex(t,a,side)
    if (b-a).cross(c-a).dot(out)>0.0:
        _foam_vertex(t,c,side)
        _foam_vertex(t,b,side)
    else:
        _foam_vertex(t,b,side)
        _foam_vertex(t,c,side)

static func _foam_map()->ImageTexture:
    if _foam_texture!=null:
        return _foam_texture
    var image:=Image.create(128,128,false,Image.FORMAT_RGBA8)
    for y in range(128):
        for x in range(128):
            var p:=Vector2(float(x)/127.0,float(y)/127.0)
            var n:float=_turbulence(p*2.8,137)
            var fine:float=_noise(p*Vector2(26,42),169)
            var coarse:float=_noise(p*Vector2(9,16),191)
            var density:float=smoothstep(.24,.72,n*.45+fine*.22+coarse*.33)
            var edge:float=smoothstep(.0,.22,p.x)*(1.0-smoothstep(.78,1.0,p.x))
            var tail:float=1.0-smoothstep(.67,1.0,p.y)
            var break_up:float=smoothstep(.24,.58,n*.6+fine*.4)
            var alpha:float=edge*tail*clampf(.35+.80*break_up,0,1)
            var c:=Color("#83b3c1").lerp(Color("#f5fffa"),density)
            c.a=alpha
            image.set_pixel(x,y,c)
    image.generate_mipmaps()
    _foam_texture=ImageTexture.create_from_image(image)
    return _foam_texture

static func _deck_mat(detail:int)->StandardMaterial3D:
    var m:=_mat(DECK,.9,.12)
    if detail<8:
        return m
    if _deck_texture==null:
        var image:=Image.create(64,64,false,Image.FORMAT_RGB8)
        for y in range(64):
            for x in range(64):
                var grain:float=float((x*31+y*17+x*y*3)%19)/19.0
                var ridge:float=1.0 if (x+2*y)%8==0 else 0.0
                var v:float=.76+grain*.12+ridge*.09
                image.set_pixel(x,y,Color(v,v,v))
        image.generate_mipmaps()
        _deck_texture=ImageTexture.create_from_image(image)
    m.albedo_texture=_deck_texture
    m.uv1_triplanar=true
    m.uv1_scale=Vector3(3,3,3)
    return m

# Inspection-only coating maps. All faction colors remain instance-local;
# shared grayscale maps do not bake a faction into the geometry cache.
# Periodic, deterministic surface finish maps for the inspection model.
# Grayscale pigment, normal and roughness channels share the same height
# field. No faction color is baked into the cached texture set.
# Periodic noise with independently wrapped X/Y lattices; avoids visible
# sinusoidal striping while preserving mipmapped, seamless maps.
static func _tile_noise(p:Vector2,period:int,seed:int,period_y:int=0)->float:
    var py:int=period if period_y==0 else period_y
    var x:int=floori(p.x)
    var y:int=floori(p.y)
    var f:Vector2=p-Vector2(x,y)
    f=f*f*(Vector2(3,3)-2.0*f)
    return lerpf(lerpf(_hash_noise(posmod(x,period),posmod(y,py),seed),_hash_noise(posmod(x+1,period),posmod(y,py),seed),f.x),
        lerpf(_hash_noise(posmod(x,period),posmod(y+1,py),seed),_hash_noise(posmod(x+1,period),posmod(y+1,py),seed),f.x),f.y)

static func _finish_height(kind:String,u:float,v:float)->float:
    u=fposmod(u,1.0)
    v=fposmod(v,1.0)
    var grain:float=_tile_noise(Vector2(u,v)*32.0,32,19)
    var wear:float=_tile_noise(Vector2(u,v)*8.0,8,61)
    # Fine periodic scratches; all channels share the same relief function.
    var scratch:float=pow(maxf(0.0,sin(TAU*(23*u+3*v))),18.0)*smoothstep(.65,.90,wear)
    var joint:float=0.0
    if kind=="deck":
        var a:float=absf(sin(TAU*2*u))
        var b:float=absf(sin(TAU*2*v))
        joint=maxf(1.0-smoothstep(.025,.16,a),1.0-smoothstep(.025,.16,b))
        var tread:float=pow(maxf(0.0,cos(TAU*12*u)*cos(TAU*9*v)),8.0)
        return .48+.18*tread-.24*joint+.050*grain-.032*scratch+.023*wear
    if kind=="hull":
        joint=1.0-smoothstep(.025,.15,absf(sin(TAU*2*u)))
        var strake:float=1.0-smoothstep(.03,.16,absf(sin(TAU*v)))
        return .54-.24*joint-.10*strake+.055*grain-.042*scratch+.028*wear
    if kind=="metal":
        var brush:float=_tile_noise(Vector2(u*32.0,v*4.0),32,97,4)
        return .5+.036*brush+.032*grain-.025*scratch
    joint=1.0-smoothstep(.02,.14,absf(sin(TAU*v)))
    return .54-.18*joint+.043*grain-.024*scratch+.018*wear

static func _inspection_map(kind:String,channel:String="albedo")->ImageTexture:
    var key:String=kind+":"+channel
    if _inspection_maps.has(key):
        return _inspection_maps[key] as ImageTexture
    # Build all three channels from one height field, not repeated noise
    # evaluations for every derivative/channel. Cache textures, not fields.
    var n:int=256
    var height:=PackedFloat32Array()
    height.resize(n*n)
    var step:float=1.0/float(n)
    for y in range(n):
        for x in range(n):
            height[y*n+x]=_finish_height(kind,(float(x)+.5)*step,(float(y)+.5)*step)
    var albedo:=Image.create(n,n,false,Image.FORMAT_RGB8)
    var normal:=Image.create(n,n,false,Image.FORMAT_RGB8)
    var roughness:=Image.create(n,n,false,Image.FORMAT_RGB8)
    for y in range(n):
        for x in range(n):
            var u:float=(float(x)+.5)*step
            var v:float=(float(y)+.5)*step
            var h:float=height[y*n+x]
            var dx:float=height[y*n+posmod(x+1,n)]-height[y*n+posmod(x-1,n)]
            var dy:float=height[posmod(y+1,n)*n+x]-height[posmod(y-1,n)*n+x]
            var tangent:Vector3=Vector3(-dx*1.8,-dy*1.8,1.0).normalized()
            normal.set_pixel(x,y,Color(.5+.5*tangent.x,.5+.5*tangent.y,.5+.5*tangent.z))
            var rough:float=clampf(.83-.39*h+.045*cos(TAU*(5*u+3*v)),.43,.95)
            if kind=="metal":
                rough=clampf(rough-.13,.32,.82)
            roughness.set_pixel(x,y,Color(rough,rough,rough))
            var value:float=clampf(.66+.65*h+.020*cos(TAU*(7*u-5*v)),.40,.99)
            albedo.set_pixel(x,y,Color(value,value,value))
    var maps:Dictionary={"albedo":albedo,"normal":normal,"roughness":roughness}
    for name in maps:
        var image:Image=maps[name]
        image.generate_mipmaps()
        _inspection_maps[kind+":"+name]=ImageTexture.create_from_image(image)
    return _inspection_maps[key] as ImageTexture

static func _inspection_coating(mat:StandardMaterial3D,kind:String,scale:Vector3)->void:
    mat.albedo_texture=_inspection_map(kind)
    mat.normal_enabled=true
    mat.normal_texture=_inspection_map(kind,"normal")
    mat.normal_scale=.65 if kind=="deck" else .40
    mat.roughness_texture=_inspection_map(kind,"roughness")
    mat.uv1_triplanar=true
    mat.uv1_scale=scale

# Adapt the approved M07 procedural smoke technique without changing its
# source or coupling the USV factory to another unit. Only intentional FX
# sprites use alpha. All physical hull panels remain closed opaque meshes.
static func _hash_noise(x:int,y:int,seed:int)->float:
    var n:int=(x*374761393)^(y*668265263)^(seed*69069)
    n=(n^(n>>13))&0x7fffffff
    n=(n*1274126177)&0x7fffffff
    n=(n^(n>>16))&0x7fffffff
    return float(n)/2147483647.0

static func _noise(p:Vector2,seed:int)->float:
    var x:int=floori(p.x)
    var y:int=floori(p.y)
    var f:Vector2=p-Vector2(x,y)
    f=f*f*(Vector2(3.0,3.0)-2.0*f)
    return lerpf(lerpf(_hash_noise(x,y,seed),_hash_noise(x+1,y,seed),f.x),
        lerpf(_hash_noise(x,y+1,seed),_hash_noise(x+1,y+1,seed),f.x),f.y)

static func _turbulence(p:Vector2,seed:int)->float:
    return 0.59*_noise(p*2.7+Vector2(9.4,12.7),seed)+0.28*_noise(p*5.8+Vector2(21.2,6.3),seed+17)+0.13*_noise(p*13.1+Vector2(17.9,33.4),seed+43)

static func _smoke()->ImageTexture:
    if _smoke_texture!=null:
        return _smoke_texture
    var image:=Image.create(128,128,false,Image.FORMAT_RGBA8)
    var lobes:Array[Vector3]=[Vector3(-0.26,-0.16,0.55),Vector3(0.25,-0.14,0.51),
        Vector3(-0.19,0.26,0.52),Vector3(0.24,0.27,0.48),Vector3(0.0,0.03,0.64)]
    for y in range(128):
        for x in range(128):
            var p:=Vector2((float(x)+0.5)/64.0-1.0,(float(y)+0.5)/64.0-1.0)
            var grain:float=_turbulence(p,37)
            var warp:=Vector2(_noise(p*3.1+Vector2(8,13),91)-0.5,
                _noise(p*3.1+Vector2(19,7),113)-0.5)*0.27
            var density:float=0.0
            for lobe in lobes:
                var d:float=(p+warp).distance_to(Vector2(lobe.x,lobe.y))/lobe.z
                var local:float=1.0-smoothstep(0.24,1.03,d)
                # Smooth optical union, without hard maximum boundaries.
                density=1.0-(1.0-density)*(1.0-local*0.82)
            var edge:float=1.0-smoothstep(0.73,0.99,maxf(absf(p.x),absf(p.y)))
            var alpha:float=clampf(density*(0.73+grain*0.22)*edge,0.0,0.88)
            var c:float=0.45+0.27*grain+0.16*(1.0-density)
            image.set_pixel(x,y,Color(c,c*0.98,c*0.96,alpha))
    image.generate_mipmaps()
    _smoke_texture=ImageTexture.create_from_image(image)
    return _smoke_texture


static func flank_x(ship:Node3D,y:float,z:float)->float:
    var hull:=ship.get_node("Casco") as MeshInstance3D
    var faces:PackedVector3Array=hull.mesh.get_faces()
    var edge:float=-INF
    for i in range(0,faces.size(),3):
        var a:Vector3=faces[i]
        var u:Vector3=faces[i+1]-a
        var v:Vector3=faces[i+2]-a
        var det:float=u.y*v.z-u.z*v.y
        if absf(det)<.00000001:
            continue
        var p:float=((y-a.y)*v.z-(z-a.z)*v.y)/det
        var q:float=(u.y*(z-a.z)-u.z*(y-a.y))/det
        if p>=-.000001 and q>=-.000001 and p+q<=1.000001:
            edge=maxf(edge,a.x+p*u.x+q*v.x)
    return edge

static func _flank_plate(ship:Node3D,label:String,side:int,z0:float,z1:float,y0:float,y1:float,relief:float,mat:Material)->MeshInstance3D:
    var key:String="flank:%s"%label
    if not _meshes.has(key):
        var outline:=PackedVector2Array([Vector2(z0,y0+.012),Vector2(z0+.025,y0),Vector2(z1-.025,y0),Vector2(z1,y0+.012),
            Vector2(z1,y1-.012),Vector2(z1-.025,y1),Vector2(z0+.025,y1),Vector2(z0,y1-.012)])
        var inner:=PackedVector3Array()
        var outer:=PackedVector3Array()
        for p in outline:
            var x:float=flank_x(ship,p.y,p.x)
            if not is_finite(x):
                push_error("M08 invalid flank plate "+label)
                return null
            inner.append(Vector3(float(side)*(x-.003),p.y,p.x))
            outer.append(Vector3(float(side)*(x+relief),p.y,p.x))
        var tool:=SurfaceTool.new()
        tool.begin(Mesh.PRIMITIVE_TRIANGLES)
        tool.set_smooth_group(-1)
        var normal:=Vector3(float(side),0,0)
        for i in range(1,7):
            _face(tool,outer[0],outer[i],outer[i+1],normal,false)
            _face(tool,inner[0],inner[i],inner[i+1],-normal,false)
        for i in range(8):
            var j:int=(i+1)%8
            var d:Vector2=outline[j]-outline[i]
            var out:=Vector3(0,-d.x,d.y)
            _face(tool,inner[i],inner[j],outer[j],out,false)
            _face(tool,inner[i],outer[j],outer[i],out,false)
        tool.generate_normals()
        _meshes[key]=tool.commit()
    return _part(ship,label,_meshes[key],mat)

static func _inspection_finish(ship:Node3D,faction:int)->void:
    var hull:=ship.get_node("Casco") as MeshInstance3D
    var deck:=ship.get_node("CubiertaCarenada") as MeshInstance3D
    var hood:=ship.get_node("ModuloSensores") as MeshInstance3D
    var hull_material:=hull.material_override as StandardMaterial3D
    hull_material.metallic=.25
    hull_material.roughness=.52
    hull_material.metallic_specular=.60
    _inspection_coating(hull_material,"hull",Vector3(1.0,1.0,1.0))
    _inspection_coating(deck.material_override as StandardMaterial3D,"deck",Vector3(2.0,2.0,2.0))
    var coated:=_mat(Style.faction_color(faction).lerp(STEEL,.43),.58,.18)
    _inspection_coating(coated,"hood",Vector3(2,2,2))
    hood.material_override=coated
    var steel:=_mat(Color("#9ba9b0"),.43,.31)
    var graphite:=_mat(Color("#26363d"),.80,.16)
    _inspection_coating(steel,"metal",Vector3(2,2,2))
    _inspection_coating(graphite,"hood",Vector3(3,3,3))
    var optical:=_mat(Color("#427f9d"),.24,.25)
    optical.metallic_specular=.65
    var insignia_material:=_mat(Style.faction_color(faction),.65,.2)
    # Each fitted panel is sampled against the existing loft, and has
    # intentional, finite positive relief even on its sloped front face.
    _mount_box(ship,"PlacaProa",0,-.54,.19,.16,.014,steel)
    _mount_box(ship,"InsertoProa",0,-.72,.10,.065,.012,graphite)
    for side in [-1,1]:
        var s:float=float(side)
        _mount_box(ship,"RaizPanel_%d"%side,s*.075,-.37,.055,.09,.012,graphite)
        _mount_box(ship,"Insignia_%d"%side,s*.10,.23,.055,.10,.012,insignia_material)
        _mount_box(ship,"RegistroPopa_%d"%side,s*.15,.80,.055,.06,.018,steel)
    # Small inspection-only service covers. Sample the actual support
    # rather than allowing decorative hardware to float above the deck.
    _mount_box(ship,"TapaServicioProa",0,-.93,.075,.075,.012,steel)
    _mount_box(ship,"TapaServicioCentral",0,-.02,.13,.095,.011,graphite)
    for side in [-1,1]:
        var sign_side:float=float(side)
        _mount_box(ship,"GuiaCubierta_%d"%side,sign_side*.16,-.49,.045,.125,.012,steel)
        _mount_box(ship,"TapaServicioPopa_%d"%side,sign_side*.115,.91,.065,.07,.014,graphite)
        _mount_box(ship,"ReflectorPopa_%d"%side,sign_side*.22,.86,.042,.055,.017,optical)
    var sensor:=ship.get_node("SensorGiratorio") as Node3D
    var head:=sensor.get_node("Cabezal") as MeshInstance3D
    head.material_override=graphite
    var rings:Array[PackedVector3Array]=[
        _ring(-.060,.071,.052,.132),_ring(-.041,.098,.042,.140),
        _ring(.041,.098,.042,.140),_ring(.060,.071,.052,.132)]
    head.mesh=_loft("inspection-sensor",rings)
    head.position=Vector3.ZERO
    var lens:=sensor.get_node("Optica") as MeshInstance3D
    lens.material_override=optical
    _box(sensor,"LenteAuxiliar",Vector3(.064,.091,-.065),Vector3(.038,.039,.018),optical)
    _box(sensor,"Visera",Vector3(0,.138,-.04),Vector3(.17,.018,.075),steel)
    # Inspection-only trim and fasteners are seated on existing surfaces.
    # Keep the same approved overall dimensions and moving pivots.
    for side in [-1,1]:
        var sign_side:float=float(side)
        var prop:=ship.get_node("Propulsor_%d"%side) as Node3D
        var casing:=prop.get_node("Carenado") as MeshInstance3D
        var machined:=steel.duplicate() as StandardMaterial3D
        machined.vertex_color_use_as_albedo=true
        casing.material_override=machined
        # Thin contrasting lip is a material accent on the existing ring,
        # not a change to the aperture or rotor.
        var rotor:=prop.get_node("Rotor") as Node3D
        # The existing rotor remains inside the same clearance envelope.
        # Move it 0.018 units inward to make the duct depth readable.
        rotor.position.z=.032
        var spinner:=rotor.get_node("Eje") as MeshInstance3D
        spinner.mesh=_inspection_spinner()
        spinner.rotation=Vector3.ZERO
        spinner.material_override=steel
        var blade_mat:=steel.duplicate() as StandardMaterial3D
        blade_mat.vertex_color_use_as_albedo=true
        for i in range(5):
            var blade:=rotor.get_node_or_null("Pala%d"%i) as MeshInstance3D
            if blade==null:
                blade=_part(rotor,"Pala%d"%i,_inspection_blade(),blade_mat)
            else:
                blade.mesh=_inspection_blade()
                blade.material_override=blade_mat
            blade.position=Vector3.ZERO
            blade.rotation=Vector3(0,0,TAU*float(i)/5.0)
        _mount_box(ship,"TiraCubierta_%d"%side,sign_side*.315,-.16,.022,.23,.009,graphite)
        _mount_box(ship,"TapaLateral_%d"%side,sign_side*.215,.57,.065,.075,.011,steel)
        # Small contrasting mounts at the existing sensor head.
        _box(sensor,"MarcoOptico_%d"%side,Vector3(sign_side*.061,.09,-.066),Vector3(.014,.045,.018),steel)
    # Caps are chamfered without changing their support footprint.
    for label in ["TapaServicioProa","TapaServicioCentral","TapaServicioPopa_-1","TapaServicioPopa_1"]:
        var cover:=ship.get_node(label) as MeshInstance3D
        var size:Vector3=(cover.mesh as BoxMesh).size
        var h:float=size.y*.5
        var w:float=size.x*.5
        var z:float=size.z*.5
        var bevel:float=minf(.006,h*.4)
        var cap_rings:Array[PackedVector3Array]=[
            _ring(-z,w*.85,-h+bevel,h-bevel),
            _ring(-z+bevel,w,-h,h),
            _ring(z-bevel,w,-h,h),
            _ring(z,w*.85,-h+bevel,h-bevel)]
        cover.mesh=_loft("inspection-cover:"+label,cap_rings)
    var damage:=ship.get_node("Dano") as Node3D
    var smoke:=damage.get_node("Humo") as Node3D
    var flame:=damage.get_node("Fuego") as Node3D
    # Separate visible flames from the smoke core, on the other side of
    # the aft service region. Each effect remains anchored to its own hull.
    flame.position=Vector3(-.26,surface_height(ship,-.26,.51)-.006,.51)
    smoke.position=Vector3(.13,surface_height(ship,.13,.48)-.006,.48)
    var second:Node3D=_group(smoke,"PenachoSecundario",Vector3(.06,.095,.035))
    second.scale=Vector3(.65,.78,.65)
    var material:Material=(smoke.get_node("Penacho") as MeshInstance3D).material_override
    _part(second,"Volumen",_effect_mesh("smoke",12),material)
    # Relief follows the sloped side hull exactly; no decorative floating
    # boxes or gaps. The neutral coating leaves the faction band legible.
    var panel:=_mat(Color("#52646e"),.76,.34)
    var seam:=_mat(Color("#35454e"),.88,.12)
    _inspection_coating(panel,"hull",Vector3(3,3,3))
    for side in [-1,1]:
        _flank_plate(ship,"PanelProa_%d"%side,side,-.72,-.43,.14,.22,.014,panel)
        _flank_plate(ship,"PanelPopa_%d"%side,side,.58,.87,.14,.22,.014,panel)
        _flank_plate(ship,"BordeProa_%d"%side,side,-.70,-.45,.16,.20,.023,seam)
        _flank_plate(ship,"BordePopa_%d"%side,side,.60,.85,.16,.20,.023,seam)
    # Replace the solid plume with four intentionally translucent soft
    # lobes. They follow the existing severity, scale animation and repair.
    smoke.get_node("Penacho").free()
    second.free()
    var sizes:Array[float]=[.21,.27,.32,.35]
    for i in range(4):
        var puff:=Sprite3D.new()
        puff.name="Voluta_%d"%i
        puff.texture=_smoke()
        puff.billboard=BaseMaterial3D.BILLBOARD_ENABLED
        puff.shaded=false
        puff.pixel_size=sizes[i]/128.0
        puff.position=Vector3(.039*float(i),.105+.12*float(i),.020*float(i*i))
        puff.modulate=Color("#52595d").lerp(Color("#949da1"),float(i)/3.0)
        puff.no_depth_test=false
        puff.render_priority=i
        smoke.add_child(puff)
    var ember:StandardMaterial3D=(flame.get_node("Lengua") as MeshInstance3D).material_override
    ember.emission_enabled=true
    ember.emission=Color("#f5a33a")
    ember.emission_energy_multiplier=.58
    (flame.get_node("Lengua") as MeshInstance3D).mesh=_effect_mesh("inspection_fire",12)
    for i in range(2):
        var tongue:=_part(flame,"Llama_%d"%i,_effect_mesh("inspection_fire",8),ember,Vector3(.055*float(i*2-1),0,.035))
        tongue.scale=Vector3(.62,.70 if i==0 else .52,.62)
        tongue.rotation.y=.8*float(i+1)
    var wreck:Node3D=_group(damage,"Restos")
    var charred:=_mat(Color("#302924"),.96,.04)
    _inspection_coating(charred,"hood",Vector3(5,5,5))
    var exposed:=_mat(Color("#817d73"),.89,.34)
    var scar:=_flank_plate(ship,"Quemadura",1,.60,.84,.145,.215,.028,charred)
    ship.remove_child(scar)
    wreck.add_child(scar)
    var scar_other:=_flank_plate(ship,"QuemaduraOpuesta",-1,.55,.83,.145,.218,.027,charred)
    ship.remove_child(scar_other)
    wreck.add_child(scar_other)
    # These small fractured covers are seated on the existing aft hatch.
    var hatch:=ship.get_node("EscotillaPopa") as MeshInstance3D
    var hatch_y:float=hatch.position.y+(hatch.mesh as BoxMesh).size.y*.5
    for i in range(2):
        var piece:=_box(wreck,"Fragmento_%d"%i,Vector3(-.04+.07*i,hatch_y+.016,.56+.045*i),Vector3(.047,.035,.058),exposed)
        piece.rotation.y=.35*float(i*2-1)
    ship.set_meta("m08_inspection_finish","1.5")

static func build(faction:int=-1,detail:int=8)->Node3D:
    var lod:int=6 if detail<8 else (8 if detail<13 else 13)
    var root:=Node3D.new()
    root.name="Modelo3D_M08"
    root.set_meta("m08_art_revision","1.5" if lod==13 else "1.2")
    root.set_meta("m08_lod",lod)
    root.set_meta("m08_polish_candidate","1.7")
    var ship:Node3D=_group(root,"Buque")
    var hull_mat:=_mat(Color.WHITE,.79,.28)
    hull_mat.vertex_color_use_as_albedo=true
    var paint:=_mat(Style.faction_color(faction),.73,.23)
    var steel:=_mat(STEEL,.73,.3)
    var dark:=_mat(DARK,.85)
    var deck:=_deck_mat(lod)
    var optic:=_mat(SENSOR,.28,.35)
    var amber:=_mat(AMBER,.52)
    var hull_rings:Array[PackedVector3Array]=[
        _ring(-1.12,.065,.09,.25),_ring(-.83,.29,-.045,.31),
        _ring(-.30,.49,-.12,.33),_ring(.52,.49,-.12,.33),
        _ring(1.02,.39,-.015,.29)]
    _part(ship,"Casco",_loft("hull",hull_rings,true),hull_mat)
    var cap_rings:Array[PackedVector3Array]=[
        _ring(-.78,.19,.285,.37),_ring(-.42,.34,.30,.48),
        _ring(.35,.35,.30,.48),_ring(.83,.27,.27,.37)]
    _part(ship,"CubiertaCarenada",_loft("deck",cap_rings),deck)
    var hood_rings:Array[PackedVector3Array]=[
        _ring(-.22,.15,.45,.54),_ring(-.06,.23,.45,.65),
        _ring(.29,.23,.45,.65),_ring(.44,.16,.45,.54)]
    _part(ship,"ModuloSensores",_loft("hood",hood_rings),paint)
    _mount_box(ship,"VisorFrontal",0,-.161,.21,.035,.015,optic)
    var hatch:MeshInstance3D=_mount_box(ship,"EscotillaPopa",0,.57,.29,.23,.025,steel)
    var sensor:Node3D=_group(ship,"SensorGiratorio",Vector3(0,.64,.12))
    _cyl(sensor,"Base",Vector3(0,.025,0),.09,.05,10,dark)
    _box(sensor,"Cabezal",Vector3(0,.09,0),Vector3(.19,.09,.12),steel)
    _box(sensor,"Optica",Vector3(0,.09,-.063),Vector3(.115,.05,.025),optic)
    for side in [-1,1]:
        var s:float=float(side)
        var band:MeshInstance3D=_box(ship,"Pigmento_%d"%side,Vector3(s*.49,.205,.11),Vector3(.018,.075,.62),paint)
        band.set_meta("m08_faction_panel",true)
        _mount_box(ship,"Luz_%d"%side,s*.27,.31,.05,.06,.025,amber)
        _box(ship,"Protector_%d"%side,Vector3(s*.475,.13,.17),Vector3(.045,.08,.68),dark)
        var prop:Node3D=_group(ship,"Propulsor_%d"%side,Vector3(s*.23,.055,1.09))
        _part(prop,"Carenado",_duct(24 if lod==13 else 12),steel)
        var rotor:Node3D=_group(prop,"Rotor",Vector3(0,0,.045))
        var hub:MeshInstance3D=_cyl(rotor,"Eje",Vector3.ZERO,.035,.045,8,dark)
        hub.rotation.x=PI*.5
        for j in range(3):
            var blade:MeshInstance3D=_box(rotor,"Pala%d"%j,Vector3.ZERO,Vector3(.045,.135,.025),steel)
            var angle:float=TAU*float(j)/3.0
            blade.rotation.z=angle
            blade.position=Vector3(-sin(angle)*.047,cos(angle)*.047,0)
        if lod>=8:
            for i in range(3):
                _mount_box(ship,"Registro_%d_%d"%[side,i],s*.285,-.33+.19*i,.05,.105,.015,steel)
            _mount_cyl(ship,"Amarre_%d"%side,s*.20,.73,.026,.05,8,dark)
        if lod==13:
            for i in range(4):
                _mount_box(ship,"Ventila_%d_%d"%[side,i],s*.26,.035+.065*i,.026,.044,.012,dark)
            var hatch_top:float=hatch.position.y+(hatch.mesh as BoxMesh).size.y*.5
            for i in range(2):
                _cyl(ship,"Fijacion_%d_%d"%[side,i],Vector3(s*.105,hatch_top+.004,.51+.13*i),.016,.018,8,dark)
    _mount_cyl(ship,"Antena",.13,.32,.012,.25,8,dark)
    _mount_cyl(ship,"AntenaCorta",-.14,.30,.013,.12,8,dark)
    var wake:Node3D=_group(root,"Estela")
    var foam:=_mat(Color.WHITE,.90,0)
    foam.albedo_texture=_foam_map()
    foam.vertex_color_use_as_albedo=true
    foam.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
    foam.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
    foam.alpha_scissor_threshold=.32
    for side in [-1,1]:
        var ribbon:=_part(wake,"Espuma_%d"%side,_wake_mesh(side,lod),foam)
        ribbon.set_meta("m08_water_fx_cutout",true)
    var damage:Node3D=_group(ship,"Dano")
    var mark:MeshInstance3D=_mount_box(ship,"Marca",0,-.35,.19,.18,.006,_mat(Color("#392f2c"),.97,0))
    ship.remove_child(mark)
    damage.add_child(mark)
    var smoke_mat:=_mat(Color.WHITE,.98,0)
    smoke_mat.vertex_color_use_as_albedo=true
    var flame_mat:=_mat(Color.WHITE,.78,0)
    flame_mat.vertex_color_use_as_albedo=true
    var origin:=Vector3(.10,surface_height(ship,.10,.42)-.006,.42)
    var smoke:Node3D=_group(damage,"Humo",origin)
    var flame:Node3D=_group(damage,"Fuego",origin)
    _part(smoke,"Penacho",_effect_mesh("smoke",12 if lod==13 else 8),smoke_mat)
    _part(flame,"Lengua",_effect_mesh("flame",12 if lod==13 else 8),flame_mat)
    var impact:Node3D=_group(ship,"Impacto",Vector3(0,.55,-.42))
    _cyl(impact,"Destello",Vector3.ZERO,.15,.08,8,_mat(Color("#ffd58a"),.7,0))
    if lod==13:
        _inspection_finish(ship,faction)
    set_damage(root,0)
    pose(root,"idle",0.0)
    return root

static func pose(root:Node3D,action:String,phase:float)->bool:
    if root==null or not root.has_meta("m08_art_revision") or not is_finite(phase) or action not in ["idle","move","scan"]:
        return false
    if int(root.get_meta("m08_damage",0))==4:
        return false
    var t:float=clampf(phase,0,1)
    var active:bool=action=="move"
    var ship:Node3D=root.get_node("Buque")
    ship.get_node("SensorGiratorio").rotation.y=TAU*t if action=="scan" else 0.0
    for side in [-1,1]:
        ship.get_node("Propulsor_%d/Rotor"%side).rotation.z=TAU*t*3.0 if active else 0.0
    var wake:Node3D=root.get_node("Estela")
    wake.visible=active
    # Scale around the stern attachment instead of pulling the leading edge
    # through the hull. Only the foam node's transform changes.
    var stretch:float=.88+.12*cos(TAU*t) if active else 1.0
    wake.scale=Vector3(1,1,stretch)
    wake.position.z=1.18*(1.0-stretch)
    return true

static func set_damage(root:Node3D,stage:int,phase:float=0.0)->bool:
    if root==null or not root.has_meta("m08_art_revision") or stage<0 or stage>4 or not is_finite(phase):
        return false
    var ship:Node3D=root.get_node("Buque")
    var damage:Node3D=ship.get_node("Dano")
    root.set_meta("m08_damage",stage)
    var t:float=clampf(phase,0,1) if stage==4 else 0.0
    ship.position=Vector3(0,-1.0*t,0)
    ship.rotation=Vector3(.25*t,0,-.32*t)
    ship.visible=stage!=4 or t<1.0
    damage.get_node("Marca").visible=stage>=1
    damage.get_node("Humo").visible=stage>=2
    damage.get_node("Fuego").visible=stage>=3
    if damage.has_node("Restos"):
        damage.get_node("Restos").visible=stage>=3
    damage.get_node("Humo").scale=Vector3.ONE
    damage.get_node("Fuego").scale=Vector3.ONE
    ship.get_node("Impacto").visible=false
    ship.get_node("Impacto").scale=Vector3.ONE
    var wake:Node3D=root.get_node("Estela")
    wake.visible=false
    wake.scale=Vector3.ONE
    wake.position=Vector3.ZERO
    ship.get_node("SensorGiratorio").rotation.y=0.0
    for side in [-1,1]:
        ship.get_node("Propulsor_%d/Rotor"%side).rotation.z=0.0
    return true

static func animate_damage(root:Node3D,phase:float)->bool:
    if root==null or not root.has_meta("m08_art_revision") or not is_finite(phase):
        return false
    var stage:int=int(root.get_meta("m08_damage",0))
    if stage<2 or stage==4:
        return false
    var t:float=TAU*clampf(phase,0,1)
    var damage:Node3D=root.get_node("Buque/Dano")
    damage.get_node("Humo").scale=Vector3(1+.08*sin(t),1+.10*cos(t),1+.08*sin(t))
    damage.get_node("Fuego").scale=Vector3(1,1+.18*sin(t),1)
    return true

static func pose_impact(root:Node3D,phase:float)->bool:
    if root==null or not root.has_meta("m08_art_revision") or not is_finite(phase) or int(root.get_meta("m08_damage",0))==4:
        return false
    var n:Node3D=root.get_node("Buque/Impacto")
    var t:float=clampf(phase,0,1)
    n.visible=t>0 and t<1
    n.scale=Vector3.ONE*(.3+.7*sin(PI*t)) if n.visible else Vector3.ONE
    return true
