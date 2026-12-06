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

static func _loft(key:String,rings:Array[PackedVector3Array],paint_hull:bool=false)->ArrayMesh:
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
        var center:=Vector3.ZERO
        for p in ring:
            center+=p/8.0
        for k in range(8):
            _face(t,center,ring[k],ring[(k+1)%8],Vector3.BACK if i>0 else Vector3.FORWARD,paint_hull)
    t.generate_normals()
    var mesh:ArrayMesh=t.commit()
    _geometry[key]=mesh
    return mesh

static func _block(parent:Node3D,label:String,where:Vector3,size:Vector3,mat:Material)->MeshInstance3D:
    var w:float=size.x*0.5
    var h:float=size.y*0.5
    var z:float=size.z*0.5
    var key:String="block:"+str(size)
    var rings:Array[PackedVector3Array]=[
        _ring(-z,w*0.84,-h,h*0.82),_ring(-z*0.77,w,-h,h),
        _ring(z*0.77,w,-h,h),_ring(z,w*0.84,-h,h*0.82)]
    return _put(parent,label,_loft(key,rings),mat,where)

static func build(faction:int=-1,detail:int=8)->Node3D:
    var lod:int=13 if detail>=13 else (8 if detail>=8 else 6)
    var root:=Node3D.new()
    root.name="Modelo3D_M03"
    root.set_meta("m03_art_revision","1.0")
    root.set_meta("m03_lod",lod)
    root.set_meta("m03_faction",faction if faction>=0 and faction<Style.FACTIONS.size() else -1)
    var paint:Color=Style.faction_color(faction) if faction>=0 and faction<Style.FACTIONS.size() else STEEL
    var steel:=_mat(STEEL)
    var dark:=_mat(DARK)
    var deck:=_mat(DECK,0.88)
    var painted:=_mat(paint,0.64)
    var glass:=_mat(GLASS,0.28,0.34)
    var safety:=_mat(SAFETY,0.82)
    var hullmat:=_mat(Color.WHITE)
    hullmat.vertex_color_use_as_albedo=true
    var ship:=_node(root,"Buque")
    # Long, low escort hull, not the broad rectangular M07 landing hull.
    var rings:Array[PackedVector3Array]=[
        _ring(-1.76,0.085,0.14,0.48),_ring(-1.40,0.39,-0.035,0.46),
        _ring(-0.77,0.62,-0.13,0.44),_ring(0.58,0.67,-0.13,0.44),
        _ring(1.42,0.55,-0.07,0.44),_ring(1.70,0.43,0.02,0.44)]
    _put(ship,"Casco",_loft("hull",rings,true),hullmat,Vector3.ZERO)
    _box(ship,"CubiertaPopa",Vector3(0,0.455,1.08),Vector3(0.83,0.026,0.91),deck)
    _block(ship,"Superestructura",Vector3(0,0.63,-0.12),Vector3(0.91,0.41,1.25),steel)
    _block(ship,"Puente",Vector3(0,0.94,-0.41),Vector3(0.72,0.25,0.55),painted)
    _block(ship,"Techo",Vector3(0,1.095,-0.41),Vector3(0.78,0.075,0.60),steel)
    for i in [-1,0,1]:
        _box(ship,"Ventana_%d"%i,Vector3(float(i)*0.16,0.95,-0.689),Vector3(0.135,0.105,0.018),glass)
    for side in [-1,1]:
        var s:float=float(side)
        _box(ship,"PanelFaccion_%d"%side,Vector3(s*0.654,0.27,0.05),Vector3(0.020,0.10,0.87),painted).rotation.y=s*0.037
        _box(ship,"CristalLateral_%d"%side,Vector3(s*0.356,0.95,-0.42),Vector3(0.019,0.105,0.26),glass)
        _box(ship,"Pasillo_%d"%side,Vector3(s*0.50,0.457,0.00),Vector3(0.09,0.025,1.18),deck)
        _block(ship,"CajonServicio_%d"%side,Vector3(s*0.31,0.57,0.66),Vector3(0.23,0.24,0.31),dark)
        _round(ship,"Escape_%d"%side,Vector3(s*0.16,1.01,0.33),0.087,0.24,8,dark,0.85)
    var turret:=_node(ship,"TorreProa",Vector3(0,0.49,-1.02))
    _round(turret,"Base",Vector3(0,0.035,0),0.185,0.07,10,dark)
    _block(turret,"Carcasa",Vector3(0,0.145,0),Vector3(0.34,0.19,0.31),steel)
    _round(turret,"Silueta",Vector3(0,0.15,-0.19),0.044,0.28,8,steel,0.78).rotation.x=PI*0.5
    _block(ship,"SoporteMastil",Vector3(0,1.16,0.10),Vector3(0.27,0.48,0.27),steel)
    var radar:=_node(ship,"Radar",Vector3(0,1.43,0.10))
    _round(radar,"Eje",Vector3(0,0.065,0),0.044,0.13,8,dark)
    _block(radar,"Panel",Vector3(0,0.15,0),Vector3(0.48,0.14,0.09),steel)
    _box(ship,"MarcaPopa",Vector3(0,0.474,1.17),Vector3(0.36,0.009,0.035),safety)
    for side in [-1,1]:
        _box(ship,"MarcaLateral_%d"%side,Vector3(float(side)*0.28,0.474,1.17),Vector3(0.018,0.009,0.35),safety)
    if lod>=8:
        for side in [-1,1]:
            var s:float=float(side)
            for i in range(3):
                _box(ship,"Respiradero_%d_%d"%[side,i],Vector3(s*0.46,0.69,0.05+0.11*i),Vector3(0.025,0.105,0.052),dark)
            _round(ship,"Amarra_%d"%side,Vector3(s*0.28,0.49,1.52),0.043,0.075,8,steel)
            _box(ship,"Luz_%d"%side,Vector3(s*0.39,1.045,-0.37),Vector3(0.055,0.06,0.08),safety)
        _box(ship,"BarraPopa",Vector3(0,0.53,1.57),Vector3(0.68,0.035,0.035),steel)
    if lod>=13:
        for side in [-1,1]:
            var s:float=float(side)
            for i in range(5):
                _round(ship,"Poste_%d_%d"%[side,i],Vector3(s*0.48,0.52,-0.62+0.24*i),0.013,0.14,6,steel)
            _box(ship,"Baranda_%d"%side,Vector3(s*0.48,0.59,-0.14),Vector3(0.025,0.025,0.99),steel)
            for i in range(3):
                _box(ship,"Junta_%d_%d"%[side,i],Vector3(s*0.456,0.56,-0.44+0.23*i),Vector3(0.02,0.12,0.025),dark)
        _round(ship,"Antena",Vector3(0.16,1.49,0.28),0.018,0.31,6,steel,0.45)
    var wake:=_node(root,"Estela")
    var foam:=_mat(Color("#b4d9df"),0.96,0.0)
    for side in [-1,1]:
        _box(wake,"Espuma_%d"%side,Vector3(float(side)*0.31,0.04,1.88),Vector3(0.09,0.015,0.55),foam).rotation.y=float(side)*0.19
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
    for i in range(3):
        _round(flames,"Llama_%d"%i,Vector3(float(i-1)*0.065,0.13+0.025*i,0),0.055,0.25+0.05*i,6,fire,0.08)
    var plume:=_node(fx,"Humo",Vector3(0.20,0.96,0.40))
    for i in range(4):
        _round(plume,"Nube_%d"%i,Vector3(0.04*i,0.16+i*0.18,0.035*i*i),0.10+0.025*i,0.25,8,smoke,0.83)
    var debris:=_node(fx,"Restos")
    for i in range(3):
        _box(debris,"Placa_%d"%i,Vector3(-0.18+i*0.15,0.49,0.91),Vector3(0.10,0.04,0.13),soot).rotation.y=0.45*i
    var shot:=_node(turret,"DestelloProa",Vector3(0,0.15,-0.38))
    _round(shot,"Luz",Vector3.ZERO,0.073,0.14,8,fire,0.05).rotation.x=PI*0.5
    var hit:=_node(ship,"Impacto",Vector3(0.67,0.48,0.08))
    _round(hit,"Destello",Vector3.ZERO,0.105,0.17,8,fire,0.05)
    _round(hit,"Onda",Vector3(0,0.03,0),0.20,0.08,10,smoke,0.9)
    set_damage(root,0)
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
    (fx.get_node("Fuego") as Node3D).scale=Vector3.ONE*(1.23 if stage==3 else 1.0)
    (fx.get_node("Humo") as Node3D).scale=Vector3.ONE*(1.23 if stage==3 else 1.0)
    (ship.get_node("Impacto") as Node3D).hide()
    (ship.get_node("Radar") as Node3D).rotation=Vector3.ZERO
    (ship.get_node("TorreProa") as Node3D).rotation=Vector3.ZERO
    (ship.get_node("TorreProa/DestelloProa") as Node3D).hide()
    (fx.get_node("Humo") as Node3D).rotation=Vector3.ZERO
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
    (fx.get_node("Humo") as Node3D).rotation.z=0.08*sin(TAU*t)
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
    return true
