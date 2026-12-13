extends RefCounted
class_name TarvokaM07InspectionDamageV16

# Candidate-only inspection effects. Existing damage timing and all tactical
# LODs stay in M07LandingShipV1. No changes to game rules or receipt playback.
const Art=preload("res://scripts/ui/M07LandingShipV1.gd")
static var _smoke_texture:ImageTexture
static var _flame_mesh:ArrayMesh

# Deterministic aperiodic value noise; replace the visible intersecting
# sine-wave lattice identified in the native D3 render. No random state.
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
            var c:float=0.66+0.13*grain+0.11*(1.0-density)
            image.set_pixel(x,y,Color(c,c*0.98,c*0.96,alpha))
    image.generate_mipmaps()
    _smoke_texture=ImageTexture.create_from_image(image)
    return _smoke_texture

static func _flame_vertex(tool:SurfaceTool,v:Vector3)->void:
    var t:float=clampf((v.y+0.125)/0.25,0.0,1.0)
    var color:Color=Color("#f4a53b").lerp(Color("#fff0a3"),smoothstep(0.0,0.30,t))
    color=color.lerp(Color("#d94c22"),smoothstep(0.45,1.0,t))
    tool.set_color(color)
    tool.add_vertex(v)

static func _flame_face(tool:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,out:Vector3)->void:
    _flame_vertex(tool,a)
    if (b-a).cross(c-a).dot(out)>0.0:
        _flame_vertex(tool,c)
        _flame_vertex(tool,b)
    else:
        _flame_vertex(tool,b)
        _flame_vertex(tool,c)

static func _flame()->ArrayMesh:
    if _flame_mesh!=null:
        return _flame_mesh
    var rings:Array[PackedVector3Array]=[]
    var centers:Array[Vector3]=[]
    var heights:Array[float]=[-0.125,-0.080,-0.018,0.047,0.125]
    var radii:Array[float]=[0.052,0.074,0.049,0.028,0.004]
    for i in range(heights.size()):
        var center:=Vector3(0.014*sin(float(i)*0.9),heights[i],0.009*float(i))
        centers.append(center)
        var ring:=PackedVector3Array()
        for j in range(8):
            var a:float=TAU*float(j)/8.0
            var radius:float=radii[i]*(1.0+0.18*cos(3.0*a+float(i)))
            ring.append(center+Vector3(radius*cos(a),0.0,radius*sin(a)))
        rings.append(ring)
    var tool:=SurfaceTool.new()
    tool.begin(Mesh.PRIMITIVE_TRIANGLES)
    tool.set_smooth_group(0)
    for i in range(rings.size()-1):
        for j in range(8):
            var k:int=(j+1)%8
            var a:Vector3=rings[i][j]
            var b:Vector3=rings[i][k]
            var c:Vector3=rings[i+1][k]
            var d:Vector3=rings[i+1][j]
            var out:Vector3=(a+b+c+d-centers[i]*2.0-centers[i+1]*2.0)*0.25
            _flame_face(tool,a,b,c,out)
            _flame_face(tool,a,c,d,out)
    for i in [0,rings.size()-1]:
        for j in range(8):
            _flame_face(tool,centers[i],rings[i][j],rings[i][(j+1)%8],Vector3.DOWN if i==0 else Vector3.UP)
    tool.generate_normals()
    _flame_mesh=tool.commit()
    return _flame_mesh

# The debris boxes are mounted from their actual rotated local bounds.
# Keep every fragment on the cargo floor, away from the raised side guides.
static func _seat_debris(part:MeshInstance3D,deck:MeshInstance3D)->void:
    var lower:float=INF
    var bounds:AABB=part.get_aabb()
    for i in range(8):
        lower=minf(lower,(part.basis*bounds.get_endpoint(i)).y)
    part.position.y=deck.position.y+deck.get_aabb().end.y-lower-0.001

# Replace the conspicuous rectangular D1+ marks with a shallow,
# closed irregular paint-loss patch. Seat the inner plane inside the
# real sidewall, and the outer plane just outside the faction band.
static var _scar_meshes:Dictionary={}

static func _scar_vertex(tool:SurfaceTool,p:Vector3)->void:
    var center:bool=absf(p.y)+absf(p.z)<0.00001
    tool.set_color(Color("#23292b") if center else Color("#70665b"))
    tool.add_vertex(p)

static func _scar_face(tool:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,outward:Vector3)->void:
    _scar_vertex(tool,a)
    if (b-a).cross(c-a).dot(outward)>0.0:
        _scar_vertex(tool,c)
        _scar_vertex(tool,b)
    else:
        _scar_vertex(tool,b)
        _scar_vertex(tool,c)

static func _scar(side:int)->ArrayMesh:
    if _scar_meshes.has(side):
        return _scar_meshes[side] as ArrayMesh
    var outline:Array[Vector2]=[Vector2(-0.11,-0.09),Vector2(-0.08,-0.18),
        Vector2(0.015,-0.20),Vector2(0.085,-0.13),Vector2(0.11,0.035),
        Vector2(0.065,0.17),Vector2(-0.02,0.19),Vector2(-0.095,0.08)]
    var inner:=PackedVector3Array()
    var outer:=PackedVector3Array()
    var s:float=float(side)
    for p in outline:
        inner.append(Vector3(-0.014*s,p.x,p.y))
        outer.append(Vector3(0.006*s,p.x,p.y))
    var tool:=SurfaceTool.new()
    tool.begin(Mesh.PRIMITIVE_TRIANGLES)
    tool.set_smooth_group(-1)
    for i in range(outline.size()):
        var j:int=(i+1)%outline.size()
        _scar_face(tool,Vector3(-0.014*s,0,0),inner[i],inner[j],Vector3(-s,0,0))
        _scar_face(tool,Vector3(0.006*s,0,0),outer[i],outer[j],Vector3(s,0,0))
        var normal:Vector3=(inner[i]+inner[j]+outer[i]+outer[j])*0.25
        normal.x=0.0
        _scar_face(tool,inner[i],outer[i],outer[j],normal)
        _scar_face(tool,inner[i],outer[j],inner[j],normal)
    tool.generate_normals()
    var mesh:ArrayMesh=tool.commit()
    _scar_meshes[side]=mesh
    return mesh

static func apply(root:Node3D)->void:
    if root.get_meta("m07_finish_candidate","")!="1.6-inspection" or root.has_meta("m07_damage_finish_candidate"):
        return
    var damage:Node3D=root.get_node("Buque/Dano")
    var scar:=Art._mat(Color.WHITE,0.97,0.0)
    scar.vertex_color_use_as_albedo=true
    for side in [-1,1]:
        var mark:MeshInstance3D=damage.get_node("Marca_%d"%side)
        mark.mesh=_scar(side)
        mark.material_override=scar
    var smoke:Node3D=damage.get_node("Humo")
    # Explicit translucent FX only. Remove the rigid opaque plume from the
    # inspection candidate. Four preallocated soft lobes follow existing
    # group visibility, severity, rocking, sinking and repair.
    smoke.get_node("NubeContinua").free()
    var sizes:Array[float]=[0.34,0.42,0.51,0.56]
    for i in range(4):
        var puff:=Sprite3D.new()
        puff.name="VolutaV16_%d"%i
        puff.texture=_smoke()
        puff.billboard=BaseMaterial3D.BILLBOARD_ENABLED
        puff.shaded=false
        puff.pixel_size=sizes[i]/128.0
        puff.position=Vector3(0.045*float(i),0.15+0.19*float(i),0.06*float(i*i))
        puff.modulate=Color("#454b4e").lerp(Color("#8f9699"),float(i)/3.0)
        puff.no_depth_test=false
        puff.render_priority=i
        smoke.add_child(puff)
    var fire:Node3D=damage.get_node("Fuego")
    var ember:=Art._mat(Color.WHITE,0.86,0.0)
    ember.vertex_color_use_as_albedo=true
    ember.emission_enabled=true
    ember.emission=Color("#f5a33a")
    ember.emission_energy_multiplier=0.45
    for child in fire.get_children():
        var flame:=child as MeshInstance3D
        flame.mesh=_flame()
        flame.material_override=ember
    # Real structural fragments and exposed surfaces in the existing D3/D4
    # group. None blocks the primary cargo lane when repaired.
    var wreck:Node3D=damage.get_node("Restos")
    var soot:=Art._mat(Color("#33373a"),0.97,0.0)
    var exposed:=Art._mat(Color("#77716a"),0.91,0.34)
    var char:=Art._mat(Color("#4c423b"),0.95,0.05)
    var deck:MeshInstance3D=root.get_node("Buque/CubiertaCarga")
    var old:MeshInstance3D=wreck.get_node("PanelCaido")
    old.position=Vector3(0.235,0.575,0.24)
    old.rotation=Vector3(0.08,0.35,0.18)
    old.material_override=exposed
    _seat_debris(old,deck)
    var offsets:Array[float]=[0.315,0.365,0.295]
    for i in range(3):
        var z:float=-0.14-0.11*i
        var plate:=Art._box(wreck,"FragmentoV16_%d"%i,Vector3(offsets[i],0.555,z),
            Vector3(0.08,0.025,0.06),exposed)
        plate.rotation=Vector3(0.12*float(i),0.45*float(i-1),-0.18*float(i))
        _seat_debris(plate,deck)
    # Scorch and buckled material on the same port service face that
    # carries the visible fire. Avoid coplanar paint-on-paint surfaces.
    Art._box(wreck,"QuemaduraMotorV16",Vector3(-0.678,0.86,0.965),Vector3(0.012,0.055,0.19),char)
    var bent:=Art._box(wreck,"ChapaMotorV16",Vector3(-0.703,0.78,0.95),Vector3(0.025,0.13,0.12),exposed)
    bent.rotation.z=-0.28
    Art._box(wreck,"ResiduosMotorV16",Vector3(-0.48,0.925,1.105),Vector3(0.16,0.012,0.065),soot)
    root.set_meta("m07_damage_finish_candidate","1.6")
