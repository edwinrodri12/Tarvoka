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

static func build(faction:int=-1,detail:int=8)->Node3D:
    var lod:int=6 if detail<8 else (8 if detail<13 else 13)
    var root:=Node3D.new()
    root.name="Modelo3D_M08"
    root.set_meta("m08_art_revision","1.0")
    root.set_meta("m08_lod",lod)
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
    _box(ship,"VisorFrontal",Vector3(0,.535,-.161),Vector3(.21,.065,.035),optic)
    _box(ship,"EscotillaPopa",Vector3(0,.43,.57),Vector3(.29,.07,.23),steel)
    var sensor:Node3D=_group(ship,"SensorGiratorio",Vector3(0,.64,.12))
    _cyl(sensor,"Base",Vector3(0,.025,0),.09,.05,10,dark)
    _box(sensor,"Cabezal",Vector3(0,.095,0),Vector3(.19,.09,.12),steel)
    _box(sensor,"Optica",Vector3(0,.095,-.063),Vector3(.115,.05,.025),optic)
    for side in [-1,1]:
        var s:float=float(side)
        var band:MeshInstance3D=_box(ship,"Pigmento_%d"%side,Vector3(s*.49,.235,.11),Vector3(.018,.075,.62),paint)
        band.set_meta("m08_faction_panel",true)
        _box(ship,"Luz_%d"%side,Vector3(s*.22,.48,.31),Vector3(.07,.045,.075),amber)
        _box(ship,"Protector_%d"%side,Vector3(s*.475,.13,.17),Vector3(.045,.08,.68),dark)
        var prop:Node3D=_group(ship,"Propulsor_%d"%side,Vector3(s*.23,.055,1.00))
        var housing:MeshInstance3D=_cyl(prop,"Carenado",Vector3.ZERO,.11,.19,10,steel)
        housing.rotation.x=PI*.5
        var rotor:Node3D=_group(prop,"Rotor",Vector3(0,0,.105))
        var hub:MeshInstance3D=_cyl(rotor,"Eje",Vector3.ZERO,.035,.045,8,dark)
        hub.rotation.x=PI*.5
        for j in range(3):
            var blade:MeshInstance3D=_box(rotor,"Pala%d"%j,Vector3.ZERO,Vector3(.045,.135,.025),steel)
            var angle:float=TAU*float(j)/3.0
            blade.rotation.z=angle
            blade.position=Vector3(-sin(angle)*.047,cos(angle)*.047,0)
        if lod>=8:
            for i in range(3):
                _box(ship,"Registro_%d_%d"%[side,i],Vector3(s*.285,.446,-.33+.19*i),Vector3(.07,.025,.12),steel)
            _cyl(ship,"Amarre_%d"%side,Vector3(s*.23,.385,.73),.036,.09,8,dark)
        if lod==13:
            for i in range(4):
                _box(ship,"Ventila_%d_%d"%[side,i],Vector3(s*.236,.519,.035+.065*i),Vector3(.026,.026,.044),dark)
            for i in range(2):
                _cyl(ship,"Fijacion_%d_%d"%[side,i],Vector3(s*.105,.473,.51+.13*i),.016,.018,8,dark)
    _cyl(ship,"Antena",Vector3(.13,.755,.32),.012,.25,8,dark)
    _cyl(ship,"AntenaCorta",Vector3(-.14,.68,.30),.013,.12,8,dark)
    var wake:Node3D=_group(root,"Estela")
    for side in [-1,1]:
        var strip:MeshInstance3D=_box(wake,"Espuma_%d"%side,Vector3(float(side)*.23,-.06,1.47),Vector3(.09,.018,.7),_mat(Color("#b0d2d3"),.94,0))
        strip.rotation.y=float(side)*.08
    var damage:Node3D=_group(ship,"Dano")
    _box(damage,"Marca",Vector3(0,.493,-.35),Vector3(.19,.012,.18),_mat(Color("#392f2c"),.97,0))
    var smoke:=_cyl(damage,"Humo",Vector3(.11,.70,.43),.14,.45,8,_mat(Color("#464c50"),.98,0))
    smoke.rotation.z=-.16
    _cyl(damage,"Fuego",Vector3(.10,.54,.42),.075,.18,8,_mat(Color("#e67b36"),.8,0))
    var impact:Node3D=_group(ship,"Impacto",Vector3(0,.55,-.42))
    _cyl(impact,"Destello",Vector3.ZERO,.15,.08,8,_mat(Color("#ffd58a"),.7,0))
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
    wake.scale=Vector3(1,1,.88+.12*cos(TAU*t)) if active else Vector3.ONE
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
    damage.get_node("Humo").scale=Vector3.ONE
    damage.get_node("Fuego").scale=Vector3.ONE
    ship.get_node("Impacto").visible=false
    ship.get_node("Impacto").scale=Vector3.ONE
    var wake:Node3D=root.get_node("Estela")
    wake.visible=false
    wake.scale=Vector3.ONE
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
