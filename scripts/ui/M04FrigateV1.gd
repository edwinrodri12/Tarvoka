extends RefCounted
class_name TarvokaM04FrigateV1

# Fictional escort hull. Bow -Z, stern +Z. Presentation only.
const Style=preload("res://scripts/ui/VisualStyle.gd")
const REVISION:="1.2"
const INSPECTION_REVISION:="1.3"
const STEEL:=Color("#77858d")
const DECK:=Color("#485a62")
const DARK:=Color("#283842")
const GLASS:=Color("#244857")
static var _meshes:Dictionary={}
static var _finish_maps:Dictionary={}
static var _smoke_texture:ImageTexture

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
    var hero:bool=kind.begins_with("hero_")
    var is_deck:bool=kind.ends_with("deck")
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
            if hero:
                var weather:float=0.5+0.16*sin(u*3.0+cos(v*4.0))+0.13*cos(v*7.0-u*5.0)+0.07*sin(u*17.0+v*13.0)
                tint=clampf(0.87+weather*0.12,0.0,1.0)
                rv=clampf((0.78 if is_deck else 0.56)+weather*0.16,0.0,1.0)
                albedo.set_pixel(x,y,Color(tint,tint,tint))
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
    mat.normal_scale=0.22 if kind.begins_with("hero_") else 0.45
    mat.uv1_scale=Vector3(1.25,1.25,1.25) if kind.begins_with("hero_") else Vector3(2.0,2.0,2.0)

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

# Local upper-flank sample. The upper hull from deck to chine is vertical.
static func _upper_sample(sections:Array,z:float)->Vector2:
    for i in range(sections.size()-1):
        var a:Array=sections[i]
        var b:Array=sections[i+1]
        if z>=float(a[0]) and z<=float(b[0]):
            var f:float=inverse_lerp(float(a[0]),float(b[0]),z)
            return Vector2(lerpf(float(a[1]),float(b[1]),f),lerpf(float(a[2]),float(b[2]),f))
    return Vector2.ZERO

# Individual closed inset/raised side plates follow the actual authored
# flank. No plane is coplanar with the hull; attachment is intentional.
static func _skin(parent:Node3D,label:String,sections:Array,side:int,z0:float,z1:float,top:float,bottom:float,mat:Material)->void:
    var key:String="skin:"+str([side,z0,z1,top,bottom])
    var mesh:ArrayMesh=_meshes.get(key) as ArrayMesh
    if mesh==null:
        var a:Vector2=_upper_sample(sections,z0)
        var b:Vector2=_upper_sample(sections,z1)
        var p:=PackedVector3Array()
        for depth in [-0.004,0.009]:
            p.append(Vector3(side*(a.x+depth),a.y-top,z0))
            p.append(Vector3(side*(b.x+depth),b.y-top,z1))
            p.append(Vector3(side*(b.x+depth),b.y-bottom,z1))
            p.append(Vector3(side*(a.x+depth),a.y-bottom,z0))
        var t:=SurfaceTool.new()
        t.begin(Mesh.PRIMITIVE_TRIANGLES)
        t.set_smooth_group(-1)
        var center:=Vector3.ZERO
        for v in p:
            center+=v*0.125
        for face in [[0,1,2,3],[4,7,6,5],[0,4,5,1],[1,5,6,2],[2,6,7,3],[3,7,4,0]]:
            var q:Vector3=(p[face[0]]+p[face[1]]+p[face[2]]+p[face[3]])*0.25-center
            _face(t,p[face[0]],p[face[1]],p[face[2]],q)
            _face(t,p[face[0]],p[face[2]],p[face[3]],q)
        t.generate_normals()
        t.generate_tangents()
        mesh=t.commit()
        _meshes[key]=mesh
    _part(parent,label,mesh,mat,Vector3.ZERO)

static func _beam(parent:Node3D,label:String,a:Vector3,b:Vector3,width:float,mat:Material)->void:
    var d:Vector3=b-a
    var part:=_box(parent,label,(a+b)*0.5,Vector3(width,d.length(),width),mat)
    part.quaternion=Quaternion(Vector3.UP,d.normalized())

static func _cloud_texture()->ImageTexture:
    if _smoke_texture!=null:
        return _smoke_texture
    const SIZE:int=128
    var image:=Image.create(SIZE,SIZE,false,Image.FORMAT_RGBA8)
    for y in range(SIZE):
        for x in range(SIZE):
            var p:=Vector2(float(x)/float(SIZE-1),float(y)/float(SIZE-1))*2.0-Vector2.ONE
            var r:float=p.length()
            var cloud:float=0.56+0.15*sin(p.x*12.0+cos(p.y*8.0))+0.11*cos(p.y*15.0-p.x*4.0)+0.07*sin((p.x+p.y)*23.0)
            var edge:float=1.0-smoothstep(0.38,0.99,r)
            var alpha:float=clampf(edge*cloud*0.88,0.0,0.8)
            var shade:float=clampf(0.31+cloud*0.19,0.0,1.0)
            image.set_pixel(x,y,Color(shade,shade*1.015,shade*1.03,alpha))
    image.generate_mipmaps()
    _smoke_texture=ImageTexture.create_from_image(image)
    return _smoke_texture

static func _cloud(parent:Node3D,label:String,pos:Vector3,size:float)->void:
    var node:=Sprite3D.new()
    node.name=label
    node.texture=_cloud_texture()
    node.pixel_size=size/128.0
    node.billboard=BaseMaterial3D.BILLBOARD_ENABLED
    node.shaded=false
    node.position=pos
    parent.add_child(node)

static func _inspection_details(body:Node3D,sections:Array,steel:StandardMaterial3D,dark:StandardMaterial3D,deck:StandardMaterial3D,team:Color)->void:
    var trim:=_mat(team.darkened(0.17),0.58,0.24)
    var edge:=_mat(Color("#8d9ca3"),0.58,0.35)
    var lower:=_mat(Color("#344751"),0.77,0.22)
    _apply_finish(trim,"hero_steel")
    _apply_finish(edge,"hero_steel")
    _apply_finish(lower,"hero_steel")
    for side in [-1,1]:
        var spans:Array=[[-1.46,-0.94],[-0.90,-0.32],[-0.28,0.80],[0.84,1.44],[1.47,1.63]]
        for i in range(spans.size()):
            var pair:Array=spans[i]
            var suffix:String="_%d_%d"%[side,i]
            _skin(body,"UpperRim"+suffix,sections,side,pair[0],pair[1],0.026,0.046,edge)
            _skin(body,"FactionHullPanel"+suffix,sections,side,pair[0],pair[1],0.066,0.135,trim)
            _skin(body,"LowerHullPanel"+suffix,sections,side,pair[0],pair[1],0.17,0.205,lower)
        # Roof and deck fittings are attached to the existing surfaces.
        _beam(body,"MastBrace",Vector3(side*0.18,0.815,0.04),Vector3(side*0.034,1.23,-0.08),0.036,steel)
        _beam(body,"MastRearBrace",Vector3(side*0.15,0.82,-0.27),Vector3(side*0.032,1.19,-0.08),0.028,dark)
        _box(body,"BridgeSideDoor",Vector3(side*0.313,0.46,0.03),Vector3(0.028,0.16,0.13),dark)
        _box(body,"BridgeDoorInset",Vector3(side*0.329,0.46,0.03),Vector3(0.012,0.13,0.10),steel)
        for i in range(4):
            _box(body,"VentLouvre",Vector3(side*0.323,0.56,0.63+i*0.075),Vector3(0.026,0.025,0.057),edge)
        for z in [1.12,1.42]:
            var y:float=_deck_height(sections,z)
            _box(body,"AftWalkwayBase",Vector3(side*0.305,y+0.008,z),Vector3(0.065,0.035,0.11),dark)
        _beam(body,"AftWalkwayRail",Vector3(side*0.305,_deck_height(sections,1.12)+0.035,1.12),Vector3(side*0.305,_deck_height(sections,1.42)+0.035,1.42),0.025,edge)
        _box(body,"ExhaustCollar",Vector3(side*0.13,0.679,0.73),Vector3(0.18,0.035,0.17),edge)
        _round(body,"ExhaustLip",Vector3(side*0.13,0.788,0.73),0.084,0.025,10,steel,0.95)
        _round(body,"ExhaustRecess",Vector3(side*0.13,0.802,0.73),0.058,0.009,10,dark)
    _box(body,"AftServiceDoor",Vector3(0,0.46,1.087),Vector3(0.42,0.20,0.025),dark)
    for i in range(5):
        _box(body,"ServiceDoorRib",Vector3(0,0.383+i*0.036,1.103),Vector3(0.37,0.015,0.018),edge)
    _box(body,"BridgeRoofHatch",Vector3(0.17,0.842,-0.36),Vector3(0.17,0.035,0.10),steel)
    _box(body,"BridgeRoofHatchInset",Vector3(0.17,0.859,-0.36),Vector3(0.13,0.009,0.076),dark)
    var sensor:=body.get_node("Sensor") as Node3D
    for i in range(4):
        _box(sensor,"ArrayDivision",Vector3(-0.132+i*0.088,0,-0.054),Vector3(0.012,0.055,0.012),edge)
    _box(sensor,"ArrayBackPlate",Vector3(0,0,0.044),Vector3(0.35,0.06,0.025),dark)
    # Original stylized forward game-space fixture, not a functional design.
    var mount:=_group(body,"ForwardDetail",Vector3(0,0.47,-1.15))
    var housing:=_loft("m04_hero_forward", [[-0.17,0.074,0.105,-0.025,0.84],[-0.09,0.13,0.15,-0.025,0.90],[0.14,0.12,0.12,-0.025,0.90]])
    _part(mount,"FacetedHousing",housing,steel,Vector3.ZERO)
    var barrel:=_round(mount,"VisualExtension",Vector3(0,0.065,-0.235),0.027,0.17,8,dark,0.85)
    barrel.rotation.x=-PI*0.5
    var cap:=_round(mount,"EndCollar",Vector3(0,0.065,-0.323),0.034,0.026,8,steel)
    cap.rotation.x=-PI*0.5

static func build(faction:int,lod:int=8)->Node3D:
    if faction< -1 or faction>=Style.FACTIONS.size() or lod not in [6,8,13]:
        return null
    var root:=Node3D.new()
    root.name="M04_Fragata"
    root.set_meta("m04_art_revision",INSPECTION_REVISION if lod==13 else REVISION)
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
        var prefix:String="hero_" if lod==13 else ""
        _apply_finish(steel,prefix+"steel")
        _apply_finish(deck,prefix+"deck")
        _apply_finish(dark,prefix+"steel")
        _apply_finish(team_mat,prefix+"steel")
        if lod==13:
            steel.albedo_color=STEEL.darkened(0.09)
            deck.albedo_color=DECK.darkened(0.10)
            glass.roughness=0.22
            light.albedo_color=Color("#b5c1bd")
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
    if lod!=13:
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
    if lod==13:
        _inspection_details(body,hull_sections,steel,dark,deck,team)
    var damage:=_group(body,"Damage")
    var soot:=_mat(Color("#24282a"),0.99,0.0)
    _box(damage,"Scorch",Vector3(0,0.834,-0.08),Vector3(0.30,0.019,0.27),soot)
    var fragments:=_group(damage,"Fragments")
    var fragment:=_box(fragments,"BentCover",Vector3(-0.16,0.841,-0.22),Vector3(0.12,0.035,0.17),soot)
    fragment.rotation.z=-0.20
    _box(fragments,"SideChar",Vector3(0.319,0.62,-0.10),Vector3(0.024,0.13,0.18),soot)
    var flame:=_group(damage,"Flame",Vector3(0.12,0.823,0.10))
    var smoke:=_group(damage,"Smoke",Vector3(0.12,0.97,0.10))
    var sides:int=12 if lod==13 else 6
    var flame_mesh:=_plume("m04_flame_"+str(sides),[[0.0,0.045,0.0,0.0],[0.065,0.082,0.008,0.0],[0.15,0.047,-0.012,0.008],[0.23,0.008,0.022,-0.006]],sides)
    var smoke_mesh:=_plume("m04_smoke_"+str(sides),[[0.0,0.05,0.0,0.0],[0.10,0.115,0.014,0.012],[0.22,0.14,-0.015,0.02],[0.32,0.05,0.02,0.03]],sides)
    _part(flame,"Outer",flame_mesh,_mat(Color("#e6782c"),0.82,0.0),Vector3.ZERO)
    var core:=_part(flame,"Core",flame_mesh,_mat(Color("#f9cd65"),0.82,0.0),Vector3(0.015,0,-0.02))
    core.scale=Vector3(0.58,0.69,0.58)
    _part(smoke,"Lower",smoke_mesh,_mat(Color("#444b50"),1.0,0.0),Vector3.ZERO)
    if lod==13:
        var lower_smoke:=smoke.get_node("Lower") as MeshInstance3D
        lower_smoke.scale=Vector3.ONE*0.42
        _cloud(smoke,"PuffA",Vector3(0.0,0.15,0.0),0.39)
        _cloud(smoke,"PuffB",Vector3(-0.045,0.31,0.025),0.47)
        _cloud(smoke,"PuffC",Vector3(0.035,0.47,0.055),0.49)
        _cloud(smoke,"PuffD",Vector3(-0.05,0.57,0.07),0.38)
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
    return is_instance_valid(root) and root.get_meta("m04_art_revision","") in [REVISION,INSPECTION_REVISION] and root.has_node("Buque/Damage")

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
