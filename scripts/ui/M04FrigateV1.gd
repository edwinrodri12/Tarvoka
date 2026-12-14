extends RefCounted
class_name TarvokaM04FrigateV1

# Fictional escort hull. Bow -Z, stern +Z. Presentation only.
const Style=preload("res://scripts/ui/VisualStyle.gd")
const REVISION:="1.0"
const STEEL:=Color("#77858d")
const DECK:=Color("#485a62")
const DARK:=Color("#283842")
const GLASS:=Color("#244857")
static var _meshes:Dictionary={}

static func _mat(color:Color, roughness:float=0.72,metallic:float=0.18)->StandardMaterial3D:
    var m:=StandardMaterial3D.new()
    m.albedo_color=color
    m.roughness=roughness
    m.metallic=metallic
    return m

static func _part(parent:Node3D,label:String,mesh:Mesh,material:Material,pos:Vector3)->MeshInstance3D:
    var n:=MeshInstance3D.new()
    n.name=label
    n.mesh=mesh
    n.material_override=material
    n.position=pos
    parent.add_child(n)
    return n

static func _box(parent:Node3D,label:String,pos:Vector3,size:Vector3,mat:Material)->MeshInstance3D:
    var key:="box:"+str(size)
    var mesh:BoxMesh=_meshes.get(key) as BoxMesh
    if mesh==null:
        mesh=BoxMesh.new()
        mesh.size=size
        _meshes[key]=mesh
    return _part(parent,label,mesh,mat,pos)

static func _round(parent:Node3D,label:String,pos:Vector3,r:float,h:float,sides:int,mat:Material,top:float=1.0)->MeshInstance3D:
    var key:="round:"+str([r,h,sides,top])
    var mesh:CylinderMesh=_meshes.get(key) as CylinderMesh
    if mesh==null:
        mesh=CylinderMesh.new()
        mesh.radial_segments=sides
        mesh.rings=0
        mesh.bottom_radius=r
        mesh.top_radius=r*top
        mesh.height=h
        _meshes[key]=mesh
    return _part(parent,label,mesh,mat,pos)

static func _face(t:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,out:Vector3)->void:
    # Godot triangle front faces wind clockwise.
    t.add_vertex(a)
    if (c-a).cross(b-a).dot(out)>0.0:
        t.add_vertex(b)
        t.add_vertex(c)
    else:
        t.add_vertex(c)
        t.add_vertex(b)

static func _loft(key:String,sections:Array)->ArrayMesh:
    if _meshes.has(key):
        return _meshes[key] as ArrayMesh
    # Sections: z, full-width half beam, top, bottom, lower beam factor.
    var rings:Array[PackedVector3Array]=[]
    for s in sections:
        var z:float=s[0]
        var w:float=s[1]
        var hi:float=s[2]
        var lo:float=s[3]
        var k:float=s[4]
        var chine:float=lerpf(lo,hi,0.42)
        rings.append(PackedVector3Array([
            Vector3(-w,hi,z),Vector3(w,hi,z),
            Vector3(w,chine,z),Vector3(w*k,lo,z),
            Vector3(-w*k,lo,z),Vector3(-w,chine,z)]))
    var t:=SurfaceTool.new()
    t.begin(Mesh.PRIMITIVE_TRIANGLES)
    t.set_smooth_group(-1)
    for i in range(rings.size()-1):
        var a:=rings[i]
        var b:=rings[i+1]
        var center:=Vector3(0,(float(sections[i][2])+float(sections[i][3])+float(sections[i+1][2])+float(sections[i+1][3]))*0.25,(a[0].z+b[0].z)*0.5)
        for j in range(6):
            var n:=(j+1)%6
            var outward:=(a[j]+a[n]+b[j]+b[n])*0.25-center
            _face(t,a[j],a[n],b[n],outward)
            _face(t,a[j],b[n],b[j],outward)
    for end in [0,rings.size()-1]:
        var r:=rings[end]
        var outward:=Vector3.FORWARD if end==0 else Vector3.BACK
        for j in range(1,5):
            _face(t,r[0],r[j],r[j+1],outward)
    t.generate_normals()
    var mesh:=t.commit()
    _meshes[key]=mesh
    return mesh

static func build(faction:int,lod:int=8)->Node3D:
    if faction< -1 or faction>=Style.FACTIONS.size() or lod not in [6,8,13]:
        return null
    var root:=Node3D.new()
    root.name="M04_Fragata"
    root.set_meta("m04_art_revision",REVISION)
    root.set_meta("m04_lod",lod)
    root.set_meta("m04_faction",faction)
    root.set_meta("m04_damage",0)
    var team:=Style.faction_color(faction) if faction>=0 else Color("#9da7ad")
    var steel:=_mat(STEEL)
    var dark:=_mat(DARK)
    var deck:=_mat(DECK,0.85,0.08)
    var team_mat:=_mat(team)
    var glass:=_mat(GLASS,0.3,0.25)
    var light:=_mat(Color("#d2e3de"))
    var red:=_mat(Color("#c45e40"))
    var hull_sections:Array=[
        [-1.84,0.035,0.38,0.02,0.42],[-1.48,0.22,0.34,-0.10,0.65],
        [-0.92,0.43,0.29,-0.17,0.72],[-0.30,0.48,0.28,-0.18,0.76],
        [0.82,0.46,0.28,-0.17,0.76],[1.46,0.38,0.29,-0.12,0.76],
        [1.68,0.29,0.30,-0.08,0.80]]
    var deck_sections:Array=[]
    for s in hull_sections:
        deck_sections.append([s[0],float(s[1])*0.94,float(s[2])+0.025,float(s[2])-0.012,0.98])
    _part(root,"ClosedHull",_loft("m04_hull",hull_sections),steel,Vector3.ZERO)
    _part(root,"ContinuousDeck",_loft("m04_deck",deck_sections),deck,Vector3.ZERO)
    # Original stepped, raked bridge and aft service block.
    _part(root,"Bridge",_loft("m04_bridge",[[-0.80,0.20,0.64,0.29,0.98],[-0.48,0.31,0.83,0.29,0.97],[0.12,0.31,0.83,0.29,0.97],[0.36,0.25,0.70,0.29,0.98]]),steel,Vector3.ZERO)
    _part(root,"AftServiceBlock",_loft("m04_aft",[[0.35,0.24,0.62,0.29,0.98],[0.58,0.31,0.68,0.29,0.98],[0.98,0.30,0.67,0.29,0.98],[1.08,0.25,0.60,0.29,0.98]]),steel,Vector3.ZERO)
    _box(root,"BridgeBand",Vector3(0,0.746,-0.49),Vector3(0.53,0.095,0.06),glass)
    for side in [-1,1]:
        _box(root,"SideWindow",Vector3(side*0.313,0.746,-0.16),Vector3(0.025,0.093,0.51),glass)
        _box(root,"FactionBridge",Vector3(side*0.314,0.59,-0.14),Vector3(0.026,0.075,0.47),team_mat)
        _box(root,"FactionService",Vector3(side*0.302,0.49,0.79),Vector3(0.025,0.085,0.32),team_mat)
    _box(root,"MastBase",Vector3(0,0.91,-0.08),Vector3(0.21,0.22,0.24),dark)
    _round(root,"Mast",Vector3(0,1.12,-0.08),0.053,0.35,8,dark,0.65)
    var sensor:=Node3D.new()
    sensor.name="Sensor"
    sensor.position=Vector3(0,1.31,-0.08)
    root.add_child(sensor)
    _box(sensor,"Array",Vector3.ZERO,Vector3(0.43,0.085,0.075),steel)
    _box(sensor,"ArrayFace",Vector3(0,0,-0.042),Vector3(0.37,0.06,0.018),dark)
    _round(root,"ForwardFixture",Vector3(0,0.39,-1.13),0.13,0.13,8,dark,0.85)
    _box(root,"ForwardHousing",Vector3(0,0.48,-1.15),Vector3(0.20,0.10,0.23),steel)
    _box(root,"AftDeckMark",Vector3(0,0.315,1.33),Vector3(0.44,0.008,0.36),light)
    _box(root,"AftDeckInset",Vector3(0,0.322,1.33),Vector3(0.39,0.009,0.31),deck)
    _box(root,"AftDeckStripe",Vector3(0,0.329,1.33),Vector3(0.035,0.008,0.28),team_mat)
    if lod>=8:
        for side in [-1,1]:
            for i in range(4):
                _box(root,"BridgeWindowMullion",Vector3(side*0.329,0.747,-0.37+i*0.135),Vector3(0.018,0.10,0.018),steel)
            _box(root,"ServicePod",Vector3(side*0.36,0.38,0.57),Vector3(0.12,0.15,0.35),dark)
            _round(root,"Vent",Vector3(side*0.13,0.72,0.73),0.075,0.12,8,dark)
            _box(root,"DeckLight",Vector3(side*0.24,0.34,1.48),Vector3(0.055,0.05,0.065),light if side==1 else red)
    if lod==13:
        for side in [-1,1]:
            for i in range(7):
                _box(root,"DeckFastener",Vector3(side*0.34,0.325,-0.72+i*0.22),Vector3(0.045,0.025,0.045),steel)
            for i in range(3):
                _box(root,"ServiceVent",Vector3(side*0.316,0.56,0.63+i*0.10),Vector3(0.023,0.08,0.045),dark)
            _round(root,"AuxAntenna",Vector3(side*0.16,1.05,0.04),0.015,0.30,6,steel,0.65)
        for i in range(3):
            _box(root,"DeckAccessPanel",Vector3(0,0.317,-0.84+i*0.15),Vector3(0.13,0.032,0.10),dark)
    var damage:=Node3D.new()
    damage.name="Damage"
    root.add_child(damage)
    _box(damage,"Scorch",Vector3(0,0.846,-0.08),Vector3(0.30,0.019,0.27),_mat(Color("#24282a"),0.99,0.0))
    _round(damage,"Flame",Vector3(0.12,0.89,0.12),0.09,0.17,7,_mat(Color("#f5a13a"),0.8,0.0),0.18)
    _round(damage,"Smoke",Vector3(0.10,1.10,0.15),0.11,0.28,8,_mat(Color("#53585a"),1.0,0.0),1.55)
    damage.visible=false
    return root

static func set_damage(root:Node3D,stage:int)->bool:
    if not is_instance_valid(root) or root.get_meta("m04_art_revision","")!=REVISION or stage<0 or stage>4:
        return false
    root.set_meta("m04_damage",stage)
    var fx:=root.get_node("Damage") as Node3D
    fx.visible=stage>=2
    (fx.get_node("Flame") as Node3D).visible=stage>=3
    (fx.get_node("Smoke") as Node3D).visible=stage>=3
    root.rotation.z=0.18 if stage==4 else 0.0
    root.position.y=-0.28 if stage==4 else 0.0
    return true

static func animate(root:Node3D,time:float)->bool:
    if not is_instance_valid(root) or root.get_meta("m04_art_revision","")!=REVISION or not is_finite(time):
        return false
    var sensor:=root.get_node("Sensor") as Node3D
    sensor.rotation.y=fposmod(time*0.8,TAU) if int(root.get_meta("m04_damage",0))<4 else 0.0
    return true
