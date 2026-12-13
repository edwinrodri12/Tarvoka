extends RefCounted
class_name TarvokaM07InspectionFinishV16

# Isolated native inspection candidate. Production V1.5 and tactical LOD6/8
# remain unchanged until this art has passed native and shared Studio QA.
const Art=preload("res://scripts/ui/M07LandingShipV1.gd")
const DamageFinish=preload("res://scripts/ui/M07InspectionDamageV16.gd")
const MechanismFinish=preload("res://scripts/ui/M07InspectionMechanismsV16.gd")
const SurfaceFinish=preload("res://scripts/ui/M07InspectionSurfaceV16.gd")
static var _mesh_cache:Dictionary={}
static var _finish_cache:Dictionary={}

static func _texture(kind:String)->ImageTexture:
    if _finish_cache.has(kind):
        return _finish_cache[kind] as ImageTexture
    var image:=Image.create(128,128,false,Image.FORMAT_RGB8)
    for y in range(128):
        for x in range(128):
            # Deterministic integer grain: original generated artwork, no imports.
            var n:float=float(posmod(x*73+y*151+x*y*17,251))/250.0
            var grain:float=(n-0.5)*0.055
            var shade:float=0.94+grain
            if kind=="steel_rough":
                shade=0.79+grain*2.0
            elif kind=="deck":
                var tx:int=posmod(x+8*floori(float(y)/16.0),16)
                var ty:int=posmod(y,16)
                var tread:bool=(tx in [3,4,5,6]) and ty>=4 and ty<=11
                shade=(0.90 if tread else 0.78)+grain
            elif kind=="deck_rough":
                shade=0.91+grain
            else:
                # Restrained panel seams and wash, not black cartoon lines.
                var seam:bool=posmod(x,64)==0 or posmod(y,64)==0
                shade=(0.87 if seam else 0.96)+grain
            image.set_pixel(x,y,Color(shade,shade,shade))
    image.generate_mipmaps()
    var texture:=ImageTexture.create_from_image(image)
    _finish_cache[kind]=texture
    return texture

static func _coated(source:StandardMaterial3D,kind:String,scale:Vector3)->StandardMaterial3D:
    var mat:=source.duplicate() as StandardMaterial3D
    mat.albedo_texture=_texture(kind)
    mat.roughness_texture=_texture("deck_rough" if kind=="deck" else "steel_rough")
    mat.uv1_triplanar=true
    mat.uv1_scale=scale
    mat.uv1_triplanar_sharpness=8.0
    return mat

# Preserve the exact closed 92-triangle authored hull, but replace the
# flat per-station shading with longitudinally continuous strip normals.
# Chines remain hard boundaries; bow/stern cap normals remain planar.
static func _hull_normal(rings:Array[PackedVector3Array],station:int,band:int,vertex:int)->Vector3:
    var across:Vector3=rings[station][(band+1)%8]-rings[station][band]
    var along:Vector3=rings[mini(station+1,rings.size()-1)][vertex]-rings[maxi(station-1,0)][vertex]
    return across.cross(along).normalized()

static func _skin_vertex(tool:SurfaceTool,v:Vector3,n:Vector3)->void:
    tool.set_normal(n)
    tool.set_color(Art.HULL_LOWER.lerp(Art.STEEL,smoothstep(0.015,0.28,v.y)))
    tool.add_vertex(v)

static func _skin_face(tool:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,outward:Vector3,na:Vector3,nb:Vector3,nc:Vector3)->void:
    _skin_vertex(tool,a,na)
    if (b-a).cross(c-a).dot(outward)>0.0:
        _skin_vertex(tool,c,nc)
        _skin_vertex(tool,b,nb)
    else:
        _skin_vertex(tool,b,nb)
        _skin_vertex(tool,c,nc)

static func _hull_skin()->ArrayMesh:
    var key:String="hull_strip_normals_v16"
    if _mesh_cache.has(key):
        return _mesh_cache[key] as ArrayMesh
    var rings:Array[PackedVector3Array]=[Art._hull_ring(-1.56,0.61,0.12,0.46),
        Art._hull_ring(-1.26,0.83,-0.03,0.46),Art._hull_ring(-0.65,0.92,-0.12,0.46),
        Art._hull_ring(0.66,0.92,-0.12,0.46),Art._hull_ring(1.35,0.78,-0.06,0.46),
        Art._hull_ring(1.56,0.64,0.04,0.46)]
    var tool:=SurfaceTool.new()
    tool.begin(Mesh.PRIMITIVE_TRIANGLES)
    for i in range(rings.size()-1):
        for j in range(8):
            var k:int=(j+1)%8
            var a:Vector3=rings[i][j]
            var b:Vector3=rings[i][k]
            var c:Vector3=rings[i+1][k]
            var d:Vector3=rings[i+1][j]
            var mid:Vector3=(a+b+c+d)*0.25
            var outward:=Vector3(mid.x,mid.y-0.22,0)
            var na:Vector3=_hull_normal(rings,i,j,j)
            var nb:Vector3=_hull_normal(rings,i,j,k)
            var nc:Vector3=_hull_normal(rings,i+1,j,k)
            var nd:Vector3=_hull_normal(rings,i+1,j,j)
            _skin_face(tool,a,b,c,outward,na,nb,nc)
            _skin_face(tool,a,c,d,outward,na,nc,nd)
    for i in [0,rings.size()-1]:
        var ring:PackedVector3Array=rings[i]
        var n:=Vector3(0,0,-1 if i==0 else 1)
        for j in range(1,7):
            _skin_face(tool,ring[0],ring[j],ring[j+1],n,n,n,n)
    var result:ArrayMesh=tool.commit()
    _mesh_cache[key]=result
    return result

static func _ring(x:float,z:float,y:float,c:float)->PackedVector3Array:
    return PackedVector3Array([Vector3(-x+c,y,-z),Vector3(x-c,y,-z),
        Vector3(x,y,-z+c),Vector3(x,y,z-c),Vector3(x-c,y,z),
        Vector3(-x+c,y,z),Vector3(-x,y,z-c),Vector3(-x,y,-z+c)])

static func _beveled(size:Vector3,cut:float,edge:float)->ArrayMesh:
    # Closed four-ring machined housing, preserving the original planar
    # attachment surfaces for the middle band of the bridge and its windows.
    var key:String=str(size)+":"+str(cut)+":"+str(edge)
    if _mesh_cache.has(key):
        return _mesh_cache[key] as ArrayMesh
    var x:float=size.x*0.5
    var z:float=size.z*0.5
    var y:float=size.y*0.5
    var rings:Array[PackedVector3Array]=[_ring(x-edge,z-edge,-y,cut),
        _ring(x,z,-y+edge,cut),_ring(x,z,y-edge,cut),_ring(x-edge,z-edge,y,cut)]
    var tool:=SurfaceTool.new()
    tool.begin(Mesh.PRIMITIVE_TRIANGLES)
    tool.set_smooth_group(-1)
    for i in range(3):
        for j in range(8):
            var k:int=(j+1)%8
            var a:Vector3=rings[i][j]
            var b:Vector3=rings[i][k]
            var c:Vector3=rings[i+1][k]
            var d:Vector3=rings[i+1][j]
            var outward:Vector3=(a+b+c+d)*0.25
            if i==1:
                outward.y=0.0
            elif i==0:
                outward.y=-0.3
            else:
                outward.y=0.3
            Art._face(tool,a,b,c,outward)
            Art._face(tool,a,c,d,outward)
    for i in range(1,7):
        Art._face(tool,rings[0][0],rings[0][i],rings[0][i+1],Vector3.DOWN)
        Art._face(tool,rings[3][0],rings[3][i],rings[3][i+1],Vector3.UP)
    tool.generate_normals()
    var result:ArrayMesh=tool.commit()
    _mesh_cache[key]=result
    return result

static func _beam(parent:Node3D,label:String,a:Vector3,b:Vector3,width:float,mat:Material)->MeshInstance3D:
    var direction:Vector3=b-a
    var part:=Art._box(parent,label,(a+b)*0.5,Vector3(width,width,direction.length()),mat)
    # Align local Z to beam direction, including sloped rail segments.
    var axis:Vector3=direction.normalized()
    var right:Vector3=Vector3.UP.cross(axis).normalized()
    var up:Vector3=axis.cross(right).normalized()
    part.basis=Basis(right,up,axis)
    return part

# These stations match the authored closed lower hull, not the narrower
# cargo sidewalls. Use its actual tapered side planes to seat the external
# rubbing strakes and reinforcement plates without floating geometry.
const LOWER_Z:Array[float]=[-1.56,-1.26,-0.65,0.66,1.35,1.56]
const LOWER_X:Array[float]=[0.61,0.83,0.92,0.92,0.78,0.64]

static func lower_width(z:float)->float:
    for i in range(1,LOWER_Z.size()):
        if z<=LOWER_Z[i]:
            return lerpf(LOWER_X[i-1],LOWER_X[i],clampf(inverse_lerp(LOWER_Z[i-1],LOWER_Z[i],z),0.0,1.0))
    return LOWER_X[-1]

static func _lower_strip(side:int,z0:float,z1:float,y:float,height:float,projection:float,taper:bool)->ArrayMesh:
    var key:String="lower_strip:%d:%.5f:%.5f:%.5f:%.5f:%.5f:%s"%[side,z0,z1,y,height,projection,str(taper)]
    if _mesh_cache.has(key):
        return _mesh_cache[key] as ArrayMesh
    var stations:Array[float]=[z0]
    for station in LOWER_Z:
        if station>z0 and station<z1:
            stations.append(station)
    stations.append(z1)
    var rings:Array[PackedVector3Array]=[]
    for i in range(stations.size()):
        var z:float=stations[i]
        var width:float=lower_width(z)
        var edge:bool=taper and (i==0 or i==stations.size()-1)
        var half:float=height*0.5*(0.56 if edge else 1.0)
        var inner:float=float(side)*(width-0.004)
        var outer:float=float(side)*(width+(0.010 if edge else projection))
        rings.append(PackedVector3Array([Vector3(inner,y-half,z),Vector3(outer,y-half,z),
            Vector3(outer,y+half,z),Vector3(inner,y+half,z)]))
    var tool:=SurfaceTool.new()
    tool.begin(Mesh.PRIMITIVE_TRIANGLES)
    tool.set_smooth_group(-1)
    var normals:Array[Vector3]=[Vector3.DOWN,Vector3(float(side),0,0),Vector3.UP,Vector3(-float(side),0,0)]
    for i in range(rings.size()-1):
        for j in range(4):
            var k:int=(j+1)%4
            Art._face(tool,rings[i][j],rings[i][k],rings[i+1][k],normals[j])
            Art._face(tool,rings[i][j],rings[i+1][k],rings[i+1][j],normals[j])
    for i in [0,rings.size()-1]:
        var outward:=Vector3(0,0,-1 if i==0 else 1)
        Art._face(tool,rings[i][0],rings[i][1],rings[i][2],outward)
        Art._face(tool,rings[i][0],rings[i][2],rings[i][3],outward)
    tool.generate_normals()
    var result:ArrayMesh=tool.commit()
    _mesh_cache[key]=result
    return result

static func _finish_material(part:MeshInstance3D,kind:String,scale:Vector3)->void:
    part.material_override=_coated(part.material_override as StandardMaterial3D,kind,scale)

static func build(faction:int=-1,detail:int=13)->Node3D:
    var root:Node3D=Art.build(faction,detail)
    if detail!=13:
        return root
    var ship:Node3D=root.get_node("Buque")
    var steel:=Art._mat(Color("#78868d"),0.73,0.30)
    var dark:=Art._mat(Color("#303e46"),0.83,0.22)
    var hardware:=Art._mat(Color("#68747a"),0.68,0.40)
    var rubber:=Art._mat(Color("#222c31"),0.94,0.02)
    var safety:=Art._mat(Color("#b99a52"),0.80,0.15)
    var bridge_material:=((ship.get_node("Puente") as MeshInstance3D).material_override as StandardMaterial3D)
    var paint:Color=bridge_material.albedo_color
    var tinted:=Art._mat(paint.darkened(0.16),0.75,0.24)
    var group:Node3D=Art._group(ship,"AcabadoInspeccionV16")
    var hull:MeshInstance3D=ship.get_node("CascoBiselado")
    hull.mesh=_hull_skin()
    _finish_material(hull,"steel",Vector3(1.5,1.5,1.5))
    for label in ["Borda_-1","Borda_1","BandaFaccion_-1","BandaFaccion_1","HombroProa_-1","HombroProa_1"]:
        _finish_material(ship.get_node(label) as MeshInstance3D,"steel",Vector3(2.0,2.0,2.0))
    for config in [["BloquePopa",Vector3(1.35,0.47,0.92),0.075,0.025],
        ["Puente",Vector3(0.88,0.37,0.63),0.045,0.018],
        ["TechoPuente",Vector3(0.95,0.09,0.70),0.055,0.015]]:
        var part:MeshInstance3D=ship.get_node(config[0])
        part.mesh=_beveled(config[1],config[2],config[3])
        _finish_material(part,"steel",Vector3(3.0,3.0,3.0))
    _finish_material(ship.get_node("CubiertaCarga") as MeshInstance3D,"deck",Vector3(4.0,4.0,4.0))
    _finish_material(ship.get_node("Rampa/Plataforma") as MeshInstance3D,"deck",Vector3(4.0,4.0,4.0))
    # Window seals sit behind glass; the glazing remains the original mesh
    # and all primary bridge proportions and the rotating radar are retained.
    for i in range(3):
        var x:float=-0.13+0.26*i
        Art._box(group,"JuntaFrontal_%d"%i,Vector3(x,1.12,0.690),Vector3(0.239,0.179,0.015),rubber)
        Art._box(group,"ViseraFrontal_%d"%i,Vector3(x,1.218,0.680),Vector3(0.242,0.025,0.042),steel)
    for side in [-1,1]:
        var s:float=float(side)
        Art._box(group,"JuntaLateral_%d"%side,Vector3(0.13+s*0.445,1.12,1.0),Vector3(0.015,0.179,0.441),rubber)
        Art._box(group,"JuntaPopa_%d"%side,Vector3(0.13+s*0.14,1.12,1.330),Vector3(0.239,0.179,0.015),rubber)
        # Rail stations follow the existing top cap. No rail crosses the
        # loading lane, bow ramp or hinge. Posts contact the top at y=.7945.
        var points:Array[Vector3]=[]
        for z in [-1.25,-0.85,-0.45,0.05,0.64]:
            var x:float=s*(Art.side_outer(z)-0.10)
            points.append(Vector3(x,0.9445,z))
            Art._box(group,"Poste_%d_%d"%[side,points.size()],Vector3(x,0.8695,z),Vector3(0.033,0.15,0.033),hardware)
        for i in range(points.size()-1):
            _beam(group,"Pasamanos_%d_%d"%[side,i],points[i],points[i+1],0.030,hardware)
        # Recessed-looking service panels and vent fins, attached to the
        # flat aft superstructure face rather than floating on the hull.
        var outer:float=s*0.675
        for i in range(3):
            var z:float=0.78+0.17*i
            Art._box(group,"PanelMotor_%d_%d"%[side,i],Vector3(outer,0.735,z),Vector3(0.025,0.19,0.135),dark)
            for fin in range(3):
                Art._box(group,"AletaMotor_%d_%d_%d"%[side,i,fin],Vector3(outer+s*0.014,0.679+0.05*fin,z),Vector3(0.014,0.018,0.110),hardware)
        # Tie-down sockets stay on the outermost cargo-deck margins,
        # leaving the middle 0.90 units and the full ramp path open.
        for i in range(5):
            var z:float=-1.23+0.38*i
            Art._box(group,"AnclajeBase_%d_%d"%[side,i],Vector3(s*0.51,0.512,z),Vector3(0.060,0.015,0.095),dark)
            Art._box(group,"AnclajePuente_%d_%d"%[side,i],Vector3(s*0.51,0.528,z),Vector3(0.038,0.018,0.065),hardware)
        # Aft transom inspection panels, stable clear of rotating propellers.
        Art._box(group,"PanelEspejo_%d"%side,Vector3(s*0.36,0.68,1.475),Vector3(0.29,0.23,0.022),tinted)
        for i in range(3):
            Art._box(group,"NervioEspejo_%d_%d"%[side,i],Vector3(s*0.36,0.613+0.065*i,1.490),Vector3(0.25,0.025,0.018),hardware)
        # Navigation lamps kept opaque; no transparent geometry or effect.
        Art._box(group,"LuzNavegacion_%d"%side,Vector3(0.13+s*0.435,1.372,1.0),Vector3(0.047,0.05,0.07),
            Art._mat(Color("#b9594d") if side==-1 else Color("#468b73"),0.44,0.12))
    # Stern service ladder occupies the unpanelled central strip of the
    # aft housing. Rails are seated inside the planar face at z=1.47;
    # four projecting rungs intersect both rails, clear of the propellers.
    var ladder_rail:=_coated(Art._mat(Color("#45545d"),0.78,0.27),"steel",Vector3(4.0,4.0,4.0))
    var ladder_tread:=_coated(Art._mat(Color("#839096"),0.74,0.34),"steel",Vector3(5.0,5.0,5.0))
    for side in [-1,1]:
        Art._box(group,"GuiaEscaleraPopaV16_%d"%side,Vector3(float(side)*0.10,0.685,1.476),Vector3(0.026,0.410,0.025),ladder_rail)
    for i in range(4):
        Art._box(group,"PeldañoPopaV16_%d"%i,Vector3(0,0.535+0.10*i,1.497),Vector3(0.226,0.020,0.027),ladder_tread)
    # A long sacrificial rubbing strake and ten mounted reinforcement
    # plates break the broad bare lower-hull surface seen in the matched
    # Bastion comparison. All attachments are outboard of the cargo hold.
    var strake_mat:=_coated(Art._mat(Color("#475b66"),0.76,0.37),"steel",Vector3(2.0,2.0,2.0))
    var pad_mat:=_coated(Art._mat(Color("#60737e"),0.72,0.31),"steel",Vector3(3.0,3.0,3.0))
    for side in [-1,1]:
        Art._mesh(group,"CinturonCascoV16_%d"%side,_lower_strip(side,-1.48,1.48,0.33,0.050,0.027,true),strake_mat,Vector3.ZERO)
        for i in range(Art.HATCH_CENTERS.size()):
            var z:float=Art.HATCH_CENTERS[i]
            Art._mesh(group,"PlacaCascoV16_%d_%d"%[side,i],_lower_strip(side,z-0.065,z+0.065,0.22,0.090,0.016,false),pad_mat,Vector3.ZERO)
            for j in [-1,1]:
                var bolt_z:float=z+float(j)*0.035
                var bolt:=Art._cylinder(group,"PernoCascoV16_%d_%d_%d"%[side,i,j],
                    Vector3(float(side)*(lower_width(bolt_z)+0.017),0.22,bolt_z),0.010,0.012,6,hardware)
                bolt.rotation.z=PI*0.5
    # Existing V1.5 hatch and second engine vent overlap. Refit the port
    # service walkway: each housing rests on the original aft deck and
    # has its own footprint, clear of bridge glazing and the deck bevel.
    var hatch:MeshInstance3D=ship.get_node("EscotillaServicio")
    hatch.position=Vector3(-0.49,0.94,1.27)
    hatch.mesh=_beveled(Vector3(0.23,0.06,0.22),0.018,0.008)
    Art._box(group,"TapaEscotillaV16",Vector3(-0.49,0.971,1.27),Vector3(0.175,0.016,0.170),steel)
    Art._box(group,"AsaEscotillaV16",Vector3(-0.49,0.990,1.27),Vector3(0.074,0.024,0.020),hardware)
    for n in range(2):
        var vent:MeshInstance3D=ship.get_node("Ventilacion_%d"%n)
        var z:float=0.73+0.23*n
        vent.position.z=z
        vent.mesh=_beveled(Vector3(0.19,0.10,0.20),0.018,0.008)
        Art._box(group,"MarcoVentilacionV16_%d"%n,Vector3(-0.48,1.017,z),Vector3(0.145,0.012,0.155),dark)
        for i in range(4):
            Art._box(group,"AletaSuperiorV16_%d_%d"%[n,i],Vector3(-0.48,1.025,z-0.0525+0.035*i),Vector3(0.13,0.012,0.018),hardware)
    # Guide strips and raised anchors must not occupy the same space.
    # The guide remains the lane boundary; the tie-downs sit outboard.
    for side in [-1,1]:
        var guide:MeshInstance3D=ship.get_node("GuiaCarga_%d"%side)
        guide.position.x=float(side)*0.465
    # Native macro review exposed an unarticulated-looking rectangular
    # radar. Retain its original rotational joint and footprint while
    # modeling a sealed scan housing, mounting collar and fasteners.
    var radar:Node3D=ship.get_node("Radar")
    var mast:MeshInstance3D=ship.get_node("Mastil")
    Art._cylinder(ship,"CollarRadarV16",Vector3(0.13,1.374,1.06),0.073,0.040,12,hardware)
    var mast_mesh:=CylinderMesh.new()
    mast_mesh.top_radius=0.036
    mast_mesh.bottom_radius=0.045
    mast_mesh.height=0.29
    mast_mesh.radial_segments=12
    mast_mesh.rings=0
    mast.mesh=mast_mesh
    var antenna:MeshInstance3D=radar.get_node("Antena")
    antenna.mesh=_beveled(Vector3(0.37,0.07,0.10),0.018,0.009)
    antenna.material_override=_coated(steel,"steel",Vector3(3.0,3.0,3.0))
    var panel:MeshInstance3D=radar.get_node("Panel")
    panel.position.z=-0.054
    panel.mesh=_beveled(Vector3(0.32,0.046,0.016),0.0035,0.003)
    var sensor:=Art._mat(Color("#3b505c"),0.46,0.25)
    panel.material_override=sensor
    Art._box(radar,"DorsoRadarV16",Vector3(0,0,0.051),Vector3(0.27,0.042,0.012),dark)
    Art._cylinder(radar,"MotorRadarV16",Vector3(0,-0.047,0),0.055,0.042,12,hardware)
    for side in [-1,1]:
        var s:float=float(side)
        for i in range(2):
            Art._box(radar,"FijacionRadarV16_%d_%d"%[side,i],Vector3(s*0.123,-0.012+0.024*i,0.058),Vector3(0.011,0.009,0.009),hardware)
        # Refine the existing radio aerial without changing its location.
        var base:MeshInstance3D=ship.get_node("AntenaBase_%d"%side)
        var radio:MeshInstance3D=ship.get_node("AntenaRadio_%d"%side)
        Art._cylinder(ship,"CollarRadioV16_%d"%side,base.position+Vector3(0,0.016,0),0.024,0.025,10,hardware)
        Art._cylinder(ship,"PuntaRadioV16_%d"%side,radio.position+Vector3(0,0.104,0),0.014,0.018,8,dark)
    var ramp:Node3D=ship.get_node("Rampa")
    # The actuated panel carries its own physical stiffeners; all remain
    # within the existing width and travel with the original hinge pivot.
    # Embed .0025 into the structural plate and project .013 past the
    # faction panel. Longitudinal and transverse ribs remain disjoint.
    for side in [-1,1]:
        var s:float=float(side)
        Art._box(ramp,"RefuerzoExteriorV16_%d"%side,Vector3(s*0.405,-0.054,-0.34),Vector3(0.035,0.028,0.54),hardware)
    for i in range(3):
        Art._box(ramp,"NervioExteriorV16_%d"%i,Vector3(0,-0.054,-0.14-0.20*i),Vector3(0.770,0.028,0.032),hardware)
    Art._box(group,"EscalonServicio",Vector3(-0.36,0.525,0.515),Vector3(0.29,0.04,0.09),hardware)
    Art._box(group,"MarcadorTecho",Vector3(0.13,1.359,0.86),Vector3(0.18,0.012,0.04),safety)
    root.set_meta("m07_finish_candidate","1.6-inspection")
    DamageFinish.apply(root)
    MechanismFinish.apply(root)
    SurfaceFinish.apply(root)
    return root
