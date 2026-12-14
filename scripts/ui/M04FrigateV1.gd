extends RefCounted
class_name TarvokaM04FrigateV1

# Fictional escort hull. Bow -Z, stern +Z. Presentation only.
const Style=preload("res://scripts/ui/VisualStyle.gd")
const REVISION:="1.2"
const STEEL:=Color("#77858d")
const DECK:=Color("#485a62")
const DARK:=Color("#283842")
const GLASS:=Color("#244857")
static var _meshes:Dictionary={}
static var _finish_maps:Dictionary={}

static func _mat(color:Color, roughness:float=0.72,metallic:float=0.18)->StandardMaterial3D:
    var m:=StandardMaterial3D.new()
    m.albedo_color=color
    m.roughness=roughness
    m.metallic=metallic
    return m

# Procedural, tileable and shared. No external textures or per-frame allocation.
static func _finish(kind:String)->Array[ImageTexture]:
    if _finish_maps.has(kind):
        return _finish_maps[kind]
    const SIZE:int=128
    var albedo:=Image.create(SIZE,SIZE,false,Image.FORMAT_RGB8)
    var rough:=Image.create(SIZE,SIZE,false,Image.FORMAT_RGB8)
    var normal:=Image.create(SIZE,SIZE,false,Image.FORMAT_RGB8)
    for y in range(SIZE):
        for x in range(SIZE):
            var u:float=TAU*float(x)/SIZE
            var v:float=TAU*float(y)/SIZE
            var grain:float=0.5+0.23*sin(u*19.0+cos(v*7.0))+0.12*cos(v*23.0-u*3.0)
            var seam:float=pow(0.5+0.5*cos(u*(4.0 if kind=="deck" else 2.0)),40.0)
            var tint:float=clampf(0.88+grain*0.11-seam*0.08,0.0,1.0)
            var nx:float=0.045*cos(u*19.0+cos(v*7.0))
            var ny:float=0.035*sin(v*23.0-u*3.0)
            var n:=Vector3(nx,ny,1.0).normalized()
            albedo.set_pixel(x,y,Color(tint,tint,tint))
            var rv:float=clampf((0.76 if kind=="deck" else 0.62)+grain*0.13+seam*0.07,0.0,1.0)
            rough.set_pixel(x,y,Color(rv,rv,rv))
            normal.set_pixel(x,y,Color(n.x*0.5+0.5,n.y*0.5+0.5,n.z*0.5+0.5))
    var result:Array[ImageTexture]=[]
    for img in [albedo,rough,normal]:
        img.generate_mipmaps()
        result.append(ImageTexture.create_from_image(img))
    _finish_maps[kind]=result
    return result

static func _apply_finish(mat:StandardMaterial3D,kind:String)->void:
    var maps:=_finish(kind)
    mat.albedo_texture=maps[0]
    mat.roughness_texture=maps[1]
    mat.normal_enabled=true
    mat.normal_texture=maps[2]
    mat.normal_scale=0.45
    mat.uv1_scale=Vector3(2.0,2.0,2.0)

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
    var order:=PackedVector3Array([a,b,c])
    if (c-a).cross(b-a).dot(out)<=0.0:
        order[1]=c
        order[2]=b
    var axis:Vector3=out.abs()
    for p in order:
        var uv:Vector2
        if axis.y>=axis.x and axis.y>=axis.z:
            uv=Vector2(p.x,p.z)
        elif axis.x>=axis.z:
            uv=Vector2(p.z,p.y)
        else:
            uv=Vector2(p.x,p.y)
        t.set_uv(uv)
        t.add_vertex(p)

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
    t.generate_tangents()
    var mesh:=t.commit()
    _meshes[key]=mesh
    return mesh

# Closed, asymmetric vertical volumes. Used only for cosmetic FX; no hitboxes.
static func _plume(key:String,rings:Array,sides:int)->ArrayMesh:
    if _meshes.has(key):
        return _meshes[key] as ArrayMesh
    var rows:Array[PackedVector3Array]=[]
    for i in range(rings.size()):
        var row:=PackedVector3Array()
        var spec:Array=rings[i]
        for j in range(sides):
            var angle:float=TAU*float(j)/float(sides)
            var radius:float=float(spec[1])*(1.0+0.12*sin(angle*3.0+float(i)*0.9))
            row.append(Vector3(float(spec[2])+radius*cos(angle),float(spec[0]),float(spec[3])+radius*sin(angle)))
        rows.append(row)
    var t:=SurfaceTool.new()
    t.begin(Mesh.PRIMITIVE_TRIANGLES)
    t.set_smooth_group(-1)
    for i in range(rows.size()-1):
        var a:=rows[i]
        var b:=rows[i+1]
        var center:=Vector3((float(rings[i][2])+float(rings[i+1][2]))*0.5,0,(float(rings[i][3])+float(rings[i+1][3]))*0.5)
        for j in range(sides):
            var n:=(j+1)%sides
            var out:Vector3=(a[j]+a[n]+b[j]+b[n])*0.25-center
            out.y=0.0
            _face(t,a[j],a[n],b[n],out)
            _face(t,a[j],b[n],b[j],out)
    for end in [0,rows.size()-1]:
        var spec:Array=rings[end]
        var center:=Vector3(float(spec[2]),float(spec[0]),float(spec[3]))
        var normal:=Vector3.DOWN if end==0 else Vector3.UP
        for j in range(sides):
            _face(t,center,rows[end][j],rows[end][(j+1)%sides],normal)
    t.generate_normals()
    var mesh:=t.commit()
    _meshes[key]=mesh
    return mesh

static func _group(parent:Node3D,label:String,pos:Vector3=Vector3.ZERO)->Node3D:
    var n:=Node3D.new()
    n.name=label
    n.position=pos
    parent.add_child(n)
    return n

static func _deck_height(sections:Array,z:float)->float:
    for i in range(sections.size()-1):
        var a:Array=sections[i]
        var b:Array=sections[i+1]
        if z>=float(a[0]) and z<=float(b[0]):
            return lerpf(float(a[2]),float(b[2]),inverse_lerp(float(a[0]),float(b[0]),z))+0.025
    return float(sections[0][2] if z<float(sections[0][0]) else sections[-1][2])+0.025

static func build(faction:int,lod:int=8)->Node3D:
    if faction< -1 or faction>=Style.FACTIONS.size() or lod not in [6,8,13]:
        return null
    var root:=Node3D.new()
    root.name="M04_Fragata"
    root.set_meta("m04_art_revision",REVISION)
    root.set_meta("m04_lod",lod)
    root.set_meta("m04_faction",faction)
    root.set_meta("m04_damage",0)
    var body:=_group(root,"Buque")
    var team:=Style.faction_color(faction) if faction>=0 else Color("#9da7ad")
    var steel:=_mat(STEEL)
    var dark:=_mat(DARK)
    var deck:=_mat(DECK,0.85,0.08)
    var team_mat:=_mat(team)
    var glass:=_mat(GLASS,0.3,0.25)
    var light:=_mat(Color("#d2e3de"))
    var red:=_mat(Color("#c45e40"))
    if lod>=8:
        _apply_finish(steel,"steel")
        _apply_finish(deck,"deck")
        _apply_finish(dark,"steel")
        _apply_finish(team_mat,"steel")
    var hull_sections:Array=[
        [-1.84,0.035,0.38,0.02,0.42],[-1.48,0.22,0.34,-0.10,0.65],
        [-0.92,0.43,0.29,-0.17,0.72],[-0.30,0.48,0.28,-0.18,0.76],
        [0.82,0.46,0.28,-0.17,0.76],[1.46,0.38,0.29,-0.12,0.76],
        [1.68,0.29,0.30,-0.08,0.80]]
    var deck_sections:Array=[]
    for s in hull_sections:
        deck_sections.append([s[0],float(s[1])*0.94,float(s[2])+0.025,float(s[2])-0.012,0.98])
    _part(body,"ClosedHull",_loft("m04_hull",hull_sections),steel,Vector3.ZERO)
    _part(body,"ContinuousDeck",_loft("m04_deck",deck_sections),deck,Vector3.ZERO)
    # Original stepped, raked bridge and aft service block.
    _part(body,"Bridge",_loft("m04_bridge",[[-0.80,0.20,0.64,0.29,0.98],[-0.48,0.31,0.83,0.29,0.97],[0.12,0.31,0.83,0.29,0.97],[0.36,0.25,0.70,0.29,0.98]]),steel,Vector3.ZERO)
    _part(body,"AftServiceBlock",_loft("m04_aft",[[0.35,0.24,0.62,0.29,0.98],[0.58,0.31,0.68,0.29,0.98],[0.98,0.30,0.67,0.29,0.98],[1.08,0.25,0.60,0.29,0.98]]),steel,Vector3.ZERO)
    var front_window:=_box(body,"BridgeBand",Vector3(0,0.751,-0.624),Vector3(0.41,0.11,0.028),glass)
    front_window.rotation.x=atan2(1.0,0.19/0.32)
    for side in [-1,1]:
        _box(body,"SideWindow",Vector3(side*0.313,0.746,-0.16),Vector3(0.025,0.093,0.51),glass)
        _box(body,"FactionBridge",Vector3(side*0.314,0.59,-0.14),Vector3(0.026,0.075,0.47),team_mat)
        _box(body,"FactionService",Vector3(side*0.302,0.49,0.79),Vector3(0.025,0.085,0.32),team_mat)
    _box(body,"MastBase",Vector3(0,0.91,-0.08),Vector3(0.21,0.22,0.24),dark)
    _round(body,"Mast",Vector3(0,1.12,-0.08),0.053,0.35,8,dark,0.65)
    var sensor:=Node3D.new()
    sensor.name="Sensor"
    sensor.position=Vector3(0,1.31,-0.08)
    body.add_child(sensor)
    _box(sensor,"Array",Vector3.ZERO,Vector3(0.43,0.085,0.075),steel)
    _box(sensor,"ArrayFace",Vector3(0,0,-0.042),Vector3(0.37,0.06,0.018),dark)
    _round(body,"ForwardFixture",Vector3(0,0.39,-1.13),0.13,0.13,8,dark,0.85)
    _box(body,"ForwardHousing",Vector3(0,0.48,-1.15),Vector3(0.20,0.10,0.23),steel)
    _box(body,"AftDeckMark",Vector3(0,0.308,1.33),Vector3(0.44,0.020,0.36),light)
    _box(body,"AftDeckInset",Vector3(0,0.319,1.33),Vector3(0.39,0.008,0.31),deck)
    _box(body,"AftDeckStripe",Vector3(0,0.325,1.33),Vector3(0.035,0.008,0.28),team_mat)
    if lod>=8:
        for side in [-1,1]:
            for i in range(4):
                _box(body,"BridgeWindowMullion",Vector3(side*0.329,0.747,-0.37+i*0.135),Vector3(0.018,0.10,0.018),steel)
            _box(body,"ServicePod",Vector3(side*0.36,0.38,0.57),Vector3(0.12,0.15,0.35),dark)
            _round(body,"Vent",Vector3(side*0.13,0.72,0.73),0.075,0.12,8,dark)
            _box(body,"DeckLight",Vector3(side*0.24,0.34,1.48),Vector3(0.055,0.05,0.065),light if side==1 else red)
    if lod==13:
        for side in [-1,1]:
            for i in range(7):
                var z:float=-0.72+i*0.22
                var y:float=_deck_height(hull_sections,z)
                _box(body,"DeckFastener",Vector3(side*0.34,y+0.006,z),Vector3(0.045,0.025,0.045),steel)
            for i in range(3):
                _box(body,"ServiceVent",Vector3(side*0.316,0.56,0.63+i*0.10),Vector3(0.023,0.08,0.045),dark)
            _round(body,"AuxAntenna",Vector3(side*0.16,0.97,0.04),0.015,0.30,6,steel,0.65)
        # Keep access panels in the exposed side walkways, not under the bridge.
        for side in [-1,1]:
            for z in [-0.52,0.04]:
                _box(body,"DeckAccessPanel",Vector3(side*0.375,_deck_height(hull_sections,z)+0.008,z),Vector3(0.07,0.032,0.10),dark)
        # Distinct low-profile service details; attached to deck, not floating.
        for side in [-1,1]:
            var z:float=1.13
            _box(body,"AftCleatBase",Vector3(side*0.29,_deck_height(hull_sections,z)+0.01,z),Vector3(0.09,0.03,0.11),steel)
            _box(body,"AftCleat",Vector3(side*0.29,_deck_height(hull_sections,z)+0.035,z),Vector3(0.11,0.03,0.045),dark)
            _box(body,"RoofServiceCover",Vector3(side*0.17,0.832,-0.22),Vector3(0.105,0.026,0.16),dark)
    var damage:=_group(body,"Damage")
    var soot:=_mat(Color("#24282a"),0.99,0.0)
    _box(damage,"Scorch",Vector3(0,0.834,-0.08),Vector3(0.30,0.019,0.27),soot)
    var fragments:=_group(damage,"Fragments")
    var fragment:=_box(fragments,"BentCover",Vector3(-0.16,0.841,-0.22),Vector3(0.12,0.035,0.17),soot)
    fragment.rotation.z=-0.20
    _box(fragments,"SideChar",Vector3(0.319,0.62,-0.10),Vector3(0.024,0.13,0.18),soot)
    var flame:=_group(damage,"Flame",Vector3(0.12,0.823,0.10))
    var smoke:=_group(damage,"Smoke",Vector3(0.12,0.97,0.10))
    var sides:int=8 if lod==13 else 6
    var flame_mesh:=_plume("m04_flame_"+str(sides),[[0.0,0.045,0.0,0.0],[0.065,0.082,0.008,0.0],[0.15,0.047,-0.012,0.008],[0.23,0.008,0.022,-0.006]],sides)
    var smoke_mesh:=_plume("m04_smoke_"+str(sides),[[0.0,0.05,0.0,0.0],[0.10,0.115,0.014,0.012],[0.22,0.14,-0.015,0.02],[0.32,0.05,0.02,0.03]],sides)
    _part(flame,"Outer",flame_mesh,_mat(Color("#e6782c"),0.82,0.0),Vector3.ZERO)
    var core:=_part(flame,"Core",flame_mesh,_mat(Color("#f9cd65"),0.82,0.0),Vector3(0.015,0,-0.02))
    core.scale=Vector3(0.58,0.69,0.58)
    _part(smoke,"Lower",smoke_mesh,_mat(Color("#444b50"),1.0,0.0),Vector3.ZERO)
    if lod==13:
        var top:=_part(smoke,"Upper",smoke_mesh,_mat(Color("#62696d"),1.0,0.0),Vector3(-0.035,0.21,0.04))
        top.scale=Vector3(1.12,1.05,1.12)
        var side_flame:=_part(flame,"Side",flame_mesh,_mat(Color("#f3a548"),0.82,0.0),Vector3(-0.09,0,0.02))
        side_flame.scale=Vector3(0.65,0.74,0.65)
    var wake:=_group(root,"Wake",Vector3(0,0.01,1.49))
    var foam:=_mat(Color("#a6c9ce"),0.91,0.0)
    var ribbon:=_loft("m04_wake",[[0.0,0.035,0.018,0.0,0.9],[0.24,0.065,0.016,0.0,0.9],[0.95,0.025,0.010,0.0,0.9]])
    for side in [-1,1]:
        var trail:=_part(wake,"Trail",ribbon,foam,Vector3(side*0.20,0,0))
        trail.rotation.y=side*0.15
    var impact:=_group(body,"Impact",Vector3(0.0,0.81,-0.10))
    _part(impact,"Flash",flame_mesh,_mat(Color("#ffdf92"),0.8,0.0),Vector3.ZERO)
    _part(impact,"Puff",smoke_mesh,_mat(Color("#70777b"),1.0,0.0),Vector3.ZERO)
    wake.visible=false
    impact.visible=false
    set_damage(root,0)
    return root

static func _valid(root:Node3D)->bool:
    return is_instance_valid(root) and root.get_meta("m04_art_revision","")==REVISION and root.has_node("Buque/Damage")

static func set_damage(root:Node3D,stage:int)->bool:
    if not _valid(root) or stage<0 or stage>4:
        return false
    root.set_meta("m04_damage",stage)
    var body:=root.get_node("Buque") as Node3D
    var fx:=body.get_node("Damage") as Node3D
    fx.visible=stage>=1
    (fx.get_node("Fragments") as Node3D).visible=stage>=2
    var flame:=fx.get_node("Flame") as Node3D
    var smoke:=fx.get_node("Smoke") as Node3D
    flame.visible=stage>=3
    smoke.visible=stage>=3
    flame.scale=Vector3.ONE
    smoke.scale=Vector3.ONE
    flame.rotation=Vector3.ZERO
    smoke.rotation=Vector3.ZERO
    # The public root transform belongs to the battle map, never to FX.
    body.rotation.z=0.25 if stage==4 else 0.0
    body.position.y=-0.36 if stage==4 else 0.0
    (body.get_node("Sensor") as Node3D).rotation.y=0.0
    (body.get_node("Impact") as Node3D).visible=false
    var wake:=root.get_node("Wake") as Node3D
    wake.visible=false
    wake.scale=Vector3.ONE
    return true

static func animate(root:Node3D,time:float)->bool:
    if not _valid(root) or not is_finite(time):
        return false
    var stage:int=root.get_meta("m04_damage",0)
    var sensor:=root.get_node("Buque/Sensor") as Node3D
    var phase:float=fposmod(time,TAU)
    sensor.rotation.y=phase if stage<4 else 0.0
    if stage>=3:
        var flame:=root.get_node("Buque/Damage/Flame") as Node3D
        var smoke:=root.get_node("Buque/Damage/Smoke") as Node3D
        flame.scale=Vector3(1.0+0.09*sin(phase*4.0),1.0+0.14*cos(phase*3.0),1.0+0.07*cos(phase*4.0))
        smoke.scale=Vector3(1.0+0.09*cos(phase*2.0),1.0+0.10*sin(phase*2.0),1.0+0.08*sin(phase*3.0))
        smoke.rotation.y=0.15*sin(phase)
    return true

static func animate_motion(root:Node3D,time:float,active:bool)->bool:
    if not _valid(root) or not is_finite(time):
        return false
    var wake:=root.get_node("Wake") as Node3D
    wake.visible=active and int(root.get_meta("m04_damage",0))<4
    wake.scale=Vector3(1.0,1.0,0.85+0.15*cos(fposmod(time,TAU))) if wake.visible else Vector3.ONE
    return true

# Normalized presentation time supplied by the host. No gameplay effects.
static func animate_impact(root:Node3D,progress:float,heavy:bool)->bool:
    if not _valid(root) or not is_finite(progress) or progress<0.0 or progress>1.0:
        return false
    var fx:=root.get_node("Buque/Impact") as Node3D
    fx.visible=progress<1.0 and int(root.get_meta("m04_damage",0))<4
    var flash:=fx.get_node("Flash") as Node3D
    var puff:=fx.get_node("Puff") as Node3D
    flash.visible=fx.visible and progress<0.4
    puff.visible=fx.visible and progress>=0.15
    var amplitude:float=1.0 if heavy else 0.43
    flash.scale=Vector3.ONE*amplitude*(0.35+sin(PI*progress))
    puff.scale=Vector3.ONE*amplitude*(0.45+progress*0.75)
    if not fx.visible:
        flash.scale=Vector3.ONE
        puff.scale=Vector3.ONE
    return true
