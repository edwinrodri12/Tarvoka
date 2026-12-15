extends RefCounted
## Original fictional A03 game-art candidate. Coordinates are stylized art
## units; no real engineering, combat authority, catalog or stat changes.
const REVISION:String="1.1.0"
const FLAG:String="a03_art_revision"
const Style=preload("res://scripts/ui/VisualStyle.gd")

# Closed sculpted silhouette: longitudinal shell, swept wing surfaces, and
# inset visual trim. All widths remain positive, including rounded tips.
const SHELL:Array[Vector4]=[
    Vector4(-1.15,0.40,0.035,0.035),
    Vector4(-1.02,0.40,0.15,0.095),
    Vector4(-0.72,0.42,0.25,0.16),
    Vector4(-0.20,0.43,0.29,0.19),
    Vector4(0.36,0.43,0.25,0.17),
    Vector4(0.82,0.42,0.14,0.105),
    Vector4(1.03,0.42,0.045,0.045)
]
const WING:Array[Vector4]=[
    Vector4(0.12,0.10,0.49,0.075),
    Vector4(0.38,0.09,0.54,0.085),
    Vector4(0.88,0.29,0.41,0.064),
    Vector4(1.26,0.49,0.24,0.047),
    Vector4(1.43,0.56,0.09,0.030),
    Vector4(1.48,0.58,0.025,0.018)
]
const TRIM:Array[Vector4]=[
    Vector4(-0.83,0.55,0.065,0.045),
    Vector4(-0.62,0.58,0.145,0.065),
    Vector4(-0.27,0.60,0.168,0.070),
    Vector4(0.05,0.60,0.125,0.045),
    Vector4(0.23,0.59,0.025,0.025)
]
const TAIL:Array[Vector4]=[
    Vector4(0.06,0.65,0.19,0.045),
    Vector4(0.24,0.71,0.23,0.047),
    Vector4(0.47,0.84,0.13,0.034),
    Vector4(0.54,0.90,0.025,0.018)
]
const TIP:Array[Vector4]=[
    Vector4(1.15,0.46,0.19,0.035),
    Vector4(1.27,0.50,0.17,0.035),
    Vector4(1.40,0.55,0.075,0.025),
    Vector4(1.455,0.57,0.018,0.014)
]
static var _cache:Dictionary={}
static var _atlas:ImageTexture
static var _effect_meshes:Dictionary={}

static func lod_for(detail:int)->int:
    return 13 if detail>=13 else (8 if detail>=8 else 6)

static func _segments(lod:int)->int:
    return 16 if lod==13 else (10 if lod==8 else 8)

# Body/trim use axis Z, wings use signed axis X. Every triangle is
# clockwise from outside, with explicit outward normal (Godot convention).
static func _ring(q:Vector4,segments:int,axis:int,side:int,base_y:float)->PackedVector3Array:
    var out:=PackedVector3Array()
    for j in range(segments):
        var a:float=TAU*float(j)/float(segments)
        if axis==2:
            out.append(Vector3(cos(a)*q.z,q.y+sin(a)*q.w,q.x))
        else:
            out.append(Vector3(float(side)*q.x,base_y+sin(a)*q.w,q.y+cos(a)*q.z))
    return out

static func _center(q:Vector4,axis:int,side:int,base_y:float)->Vector3:
    return Vector3(0,q.y,q.x) if axis==2 else Vector3(float(side)*q.x,base_y,q.y)

static func _tri(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,outward:Vector3,na:Vector3=Vector3.ZERO,nb:Vector3=Vector3.ZERO,nc:Vector3=Vector3.ZERO)->void:
    var n:Vector3=(b-a).cross(c-a)
    var points:Array[Vector3]=[a,b,c]
    var shading:Array[Vector3]=[na,nb,nc]
    if n.dot(outward)>0.0:
        points[1]=c
        points[2]=b
        shading[1]=nc
        shading[2]=nb
        n=-n
    var normal:Vector3=-n.normalized()
    for i in range(3):
        var p:Vector3=points[i]
        var chosen:Vector3=shading[i] if shading[i].length_squared()>0.5 else normal
        st.set_normal(chosen)
        st.set_uv(Vector2(0.5+p.x*0.29,0.5+p.z*0.35))
        st.add_vertex(p)

# Continuous vertex shading on the rounded inspection shell and dorsal trim.
# The art mesh, UVs, topology and tactical LODs are unchanged by shading.
static func _smooth_normal(rings:Array[PackedVector3Array],centers:Array[Vector3],i:int,j:int)->Vector3:
    var ring:PackedVector3Array=rings[i]
    var n:int=ring.size()
    var tangent:Vector3=ring[(j+1)%n]-ring[(j+n-1)%n]
    var ahead:PackedVector3Array=rings[mini(i+1,rings.size()-1)]
    var behind:PackedVector3Array=rings[maxi(0,i-1)]
    var longitudinal:Vector3=ahead[j]-behind[j]
    var normal:Vector3=tangent.cross(longitudinal).normalized()
    if normal.dot(ring[j]-centers[i])<0:
        normal=-normal
    return normal

static func _loft(stations:Array[Vector4],segments:int,axis:int,side:int,base_y:float,smooth:bool=false)->ArrayMesh:
    var rings:Array[PackedVector3Array]=[]
    var centers:Array[Vector3]=[]
    for q in stations:
        rings.append(_ring(q,segments,axis,side,base_y))
        centers.append(_center(q,axis,side,base_y))
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    for i in range(rings.size()-1):
        var left:PackedVector3Array=rings[i]
        var right:PackedVector3Array=rings[i+1]
        for j in range(segments):
            var k:int=(j+1)%segments
            var a:Vector3=left[j]
            var b:Vector3=left[k]
            var c:Vector3=right[k]
            var d:Vector3=right[j]
            var outward:Vector3=(a+b+c+d)*0.25-(centers[i]+centers[i+1])*0.5
            if smooth:
                var na:Vector3=_smooth_normal(rings,centers,i,j)
                var nb:Vector3=_smooth_normal(rings,centers,i,k)
                var nc:Vector3=_smooth_normal(rings,centers,i+1,k)
                var nd:Vector3=_smooth_normal(rings,centers,i+1,j)
                _tri(st,a,b,c,outward,na,nb,nc)
                _tri(st,a,c,d,outward,na,nc,nd)
            else:
                _tri(st,a,b,c,outward)
                _tri(st,a,c,d,outward)
    for end in [0,rings.size()-1]:
        var ring:PackedVector3Array=rings[end]
        var center:Vector3=centers[end]
        var neighbor:int=1 if end==0 else end-1
        var outward:Vector3=center-centers[neighbor]
        for j in range(segments):
            _tri(st,center,ring[j],ring[(j+1)%segments],outward)
    return st.commit()

static func _mesh(kind:String,lod:int,side:int=1)->ArrayMesh:
    var key:String="%s:%d:%d"%[kind,lod,side]
    if not _cache.has(key):
        var n:int=_segments(lod)
        match kind:
            "shell": _cache[key]=_loft(SHELL,n,2,1,0.0,lod==13)
            "wing": _cache[key]=_loft(WING,n,0,side,0.43)
            "trim": _cache[key]=_loft(TRIM,n,2,1,0.0,lod==13)
            "tail": _cache[key]=_loft(TAIL,n,0,side,0.51)
            "tip": _cache[key]=_loft(TIP,n,0,side,0.455)
    return _cache.get(key) as ArrayMesh

static func _finish_atlas()->ImageTexture:
    if _atlas==null:
        var image:=Image.create(64,64,false,Image.FORMAT_RGB8)
        for y in range(64):
            for x in range(64):
                var v:float=0.87-float((x*11+y*17+x*y*3)%13)/255.0
                # Small inspection-only panel lines and paired recessed fastener
                # markings. These are texture details, not extra floating meshes.
                if y in [16,32,48] or (x in [16,48] and y%16>2 and y%16<14):
                    v-=0.17
                if x in [18,46] and y in [3,13,19,29,35,45,51,61]:
                    v-=0.30
                if x in [19,47] and y in [3,13,19,29,35,45,51,61]:
                    v+=0.055
                image.set_pixel(x,y,Color(v,v,v,1.0))
        image.generate_mipmaps()
        _atlas=ImageTexture.create_from_image(image)
    return _atlas

static func _material(color:Color,metal:float,rough:float)->StandardMaterial3D:
    var m:=StandardMaterial3D.new()
    m.albedo_color=color
    m.metallic=metal
    m.roughness=rough
    return m

static func _faction_color(faction:int)->Color:
    return Style.faction_color(faction) if faction>=0 else Color("#8199a8")

static func _part(parent:Node3D,label:String,mesh:Mesh,material:StandardMaterial3D)->MeshInstance3D:
    var part:=MeshInstance3D.new()
    part.name=label
    part.mesh=mesh
    part.material_override=material
    parent.add_child(part)
    return part

static func _effects(root:Node3D,lod:int)->void:
    var effects:=Node3D.new()
    effects.name="Effects"
    root.add_child(effects)
    if not _effect_meshes.has(lod):
        var created:=SphereMesh.new()
        created.radius=0.5
        created.height=1.0
        created.radial_segments=8 if lod==13 else 6
        created.rings=4 if lod==13 else 3
        _effect_meshes[lod]=created
    var sphere:=_effect_meshes[lod] as SphereMesh
    var smoke:=_material(Color("#53535b"),0.0,1.0)
    var glow:=_material(Color("#ffc16b"),0.0,0.8)
    glow.emission_enabled=true
    glow.emission=Color("#e08337")
    for i in range(3):
        var puff:=_part(effects,"Puff_%d"%i,sphere,smoke)
        puff.visible=false
    var flash:=_part(effects,"Flash",sphere,glow)
    flash.visible=false

static func has_model(root:Node3D)->bool:
    return is_instance_valid(root) and root.get_meta(FLAG,"")==REVISION

static func build(faction:int,detail:int)->Node3D:
    if faction < -1 or faction > 7:
        return null
    var lod:int=lod_for(detail)
    var root:=Node3D.new()
    root.name="A03Native"
    root.set_meta(FLAG,REVISION)
    root.set_meta("a03_lod",lod)
    root.set_meta("a03_faction",faction)
    var body:=Node3D.new()
    body.name="Airframe"
    root.add_child(body)
    var shell:=_material(Color("#56616a"),0.20,0.76)
    var faction_paint:=_material(_faction_color(faction),0.12,0.69)
    var trim:=_material(Color("#202a33"),0.14,0.58)
    if lod==13:
        shell.albedo_texture=_finish_atlas()
        faction_paint.albedo_texture=_finish_atlas()
    _part(body,"Shell",_mesh("shell",lod),shell)
    _part(body,"DorsalTrim",_mesh("trim",lod),trim)
    for side in [-1,1]:
        var suffix:String="L" if side<0 else "R"
        _part(body,"Wing"+suffix,_mesh("wing",lod,side),faction_paint)
        _part(body,"Tail"+suffix,_mesh("tail",lod,side),shell)
        if lod==13:
            _part(body,"Tip"+suffix,_mesh("tip",lod,side),trim)
    _effects(root,lod)
    pose(root,"idle",0.0,0)
    return root

static func repaint(root:Node3D,faction:int)->bool:
    if not has_model(root) or faction < -1 or faction > 7:
        return false
    var wing:=root.get_node("Airframe/WingL") as MeshInstance3D
    var paint:=wing.material_override as StandardMaterial3D
    paint.albedo_color=_faction_color(faction)
    root.set_meta("a03_faction",faction)
    return true

# Pure presentation; caller owns movement, damage, consumption and combat.
# No gameplay events are emitted. Identical pose inputs produce same state.
static func pose(root:Node3D,kind:String,phase:float,stage:int=0)->bool:
    if not has_model(root) or kind not in ["idle","move","impact","destroy"] or not is_finite(phase) or phase<0.0 or phase>1.0 or stage<0 or stage>4:
        return false
    var body:=root.get_node("Airframe") as Node3D
    var effects:=root.get_node("Effects") as Node3D
    body.transform=Transform3D.IDENTITY
    body.visible=stage<4 and kind!="destroy"
    if body.visible and kind=="move":
        body.position.y=0.12*sin(PI*phase)
        body.rotation.z=0.13*sin(TAU*phase)
    if body.visible and kind=="impact":
        body.rotation.x=0.16*sin(PI*phase)
    var active:bool=stage>=2 or kind=="destroy" or kind=="impact"
    var envelope:float=sin(PI*phase)
    for i in range(3):
        var puff:=effects.get_node("Puff_%d"%i) as MeshInstance3D
        puff.transform=Transform3D.IDENTITY
        puff.visible=active and (stage>=3 or i<2) and (kind!="destroy" or envelope>0.001)
        puff.position=Vector3(float(i-1)*0.17,0.50+float(i)*0.21+phase*0.18,0.40+float(i)*0.09)
        puff.scale=Vector3.ONE*(0.16+0.085*float(i)+0.17*envelope)
    var flash:=effects.get_node("Flash") as MeshInstance3D
    flash.transform=Transform3D.IDENTITY
    flash.visible=kind in ["impact","destroy"] and envelope>0.001
    flash.position=Vector3(0,0.48,0.0)
    flash.scale=Vector3.ONE*(0.10+0.50*envelope)
    root.set_meta("a03_pose",kind)
    root.set_meta("a03_stage",stage)
    return true
