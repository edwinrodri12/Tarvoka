extends RefCounted
## Original fictional A04 reusable combat drone. Art-space geometry only:
## no tactical statistics, real engineering dimensions or gameplay authority.
const REVISION: String = "1.1.0"
const FLAG: String = "a04_art_revision"
const Style=preload("res://scripts/ui/VisualStyle.gd")
static var _meshes: Dictionary={}
static var _shell_atlas: ImageTexture

# Inspection-only, one small shared opaque surface atlas. No per-actor
# images and no tactical texture allocation.
static func _atlas()->ImageTexture:
    if _shell_atlas!=null:
        return _shell_atlas
    var image:=Image.create(256,256,false,Image.FORMAT_RGB8)
    for y in range(256):
        for x in range(256):
            var grain:float=float((x*73+y*31+x*y*7)%17)/255.0
            var u:float=float(x)/256.0
            var v:float=float(y)/256.0
            var tone:float=0.87-grain+0.075*sin(TAU*u)
            if (y%64)==0 or (y%64)==63:
                tone-=0.15
            if (x%64)==0 and y%64>7 and y%64<57:
                tone-=0.09
            if x%64 in [4,5] and y%64 in [4,5,58,59]:
                tone-=0.23
            if v>0.53 and v<0.72 and u>0.10 and u<0.22:
                tone-=0.08
            image.set_pixel(x,y,Color(tone,tone,tone,1.0))
    image.generate_mipmaps()
    _shell_atlas=ImageTexture.create_from_image(image)
    return _shell_atlas

static func lod_for(detail:int)->int:
    return 13 if detail>=13 else (8 if detail>=8 else 6)

static func _mat(color:Color,metal:float,rough:float)->StandardMaterial3D:
    var m:=StandardMaterial3D.new()
    m.albedo_color=color
    m.metallic=metal
    m.roughness=rough
    m.transparency=BaseMaterial3D.TRANSPARENCY_DISABLED
    m.cull_mode=BaseMaterial3D.CULL_BACK
    m.set_meta("a04_base_color",color)
    return m

# Use Godot's clockwise front winding with an explicitly outward normal.
static func _tri(t:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,outward:Vector3,
        normals:Array=[],uvs:Array=[])->void:
    var normal:Vector3=(b-a).cross(c-a).normalized()
    var reverse:bool=normal.dot(outward)>0.0
    if not reverse:
        normal=-normal
    var points:Array[Vector3]=[a,b,c]
    var order:Array[int]=[0,1,2]
    if reverse:
        order[1]=2
        order[2]=1
    for index in order:
        t.set_normal(normals[index] if normals.size()==3 else normal)
        t.set_uv(uvs[index] if uvs.size()==3 else Vector2(0.5,0.5))
        t.add_vertex(points[index])

# Smooth across loft stations, including the trim seam, but preserve the
# closed endcap crease. Derive normals from actual geometric tangents.
static func _side_normal(rings:Array,centers:Array[Vector3],j:int,i:int,axis:int)->Vector3:
    var ring:PackedVector3Array=rings[j]
    var count:int=ring.size()
    var previous:PackedVector3Array=rings[maxi(0,j-1)]
    var following:PackedVector3Array=rings[mini(rings.size()-1,j+1)]
    var around:Vector3=ring[(i+1)%count]-ring[(i+count-1)%count]
    var along:Vector3=following[i]-previous[i]
    var radial:Vector3=ring[i]-centers[j]
    var normal:Vector3=along.cross(around).normalized()
    if normal.dot(radial)<0.0:
        normal=-normal
    return normal if normal.length_squared()>0.5 else radial.normalized()

# Closed elliptical lofts with identical outline stations at every LOD.
# The colored tip is a material region of the same surface, not a floating decal.
static func _loft(stations:Array,segments:int,axis:int,tip:bool=false)->ArrayMesh:
    var rings:Array=[]
    var centers:Array[Vector3]=[]
    for station in stations:
        var center:Vector3=station[0]
        var span:Vector2=station[1]
        var ring:=PackedVector3Array()
        for i in range(segments):
            var angle:float=TAU*float(i)/float(segments)
            var p:=Vector3(cos(angle)*span.x,sin(angle)*span.y,0.0)
            if axis==0:
                p=Vector3(0.0,sin(angle)*span.y,cos(angle)*span.x)
            ring.append(center+p)
        centers.append(center)
        rings.append(ring)
    var shell:=SurfaceTool.new()
    shell.begin(Mesh.PRIMITIVE_TRIANGLES)
    var trim:=SurfaceTool.new()
    trim.begin(Mesh.PRIMITIVE_TRIANGLES)
    for j in range(rings.size()-1):
        var a:PackedVector3Array=rings[j]
        var b:PackedVector3Array=rings[j+1]
        var out:SurfaceTool=trim if tip and j==rings.size()-2 else shell
        var middle:Vector3=(centers[j]+centers[j+1])*0.5
        for i in range(segments):
            var k:int=(i+1)%segments
            var radial:Vector3=(a[i]+a[k]+b[i]+b[k])*0.25-middle
            if axis==0:
                radial.x=0.0
            else:
                radial.z=0.0
            var na:Vector3=_side_normal(rings,centers,j,i,axis)
            var nb:Vector3=_side_normal(rings,centers,j+1,i,axis)
            var nc:Vector3=_side_normal(rings,centers,j+1,k,axis)
            var nd:Vector3=_side_normal(rings,centers,j,k,axis)
            var u0:float=float(i)/float(segments)
            var u1:float=float(i+1)/float(segments)
            var v0:float=float(j)/float(rings.size()-1)
            var v1:float=float(j+1)/float(rings.size()-1)
            _tri(out,a[i],b[i],b[k],radial,[na,nb,nc],[Vector2(u0,v0),Vector2(u0,v1),Vector2(u1,v1)])
            _tri(out,a[i],b[k],a[k],radial,[na,nc,nd],[Vector2(u0,v0),Vector2(u1,v1),Vector2(u1,v0)])
    var first:PackedVector3Array=rings[0]
    var last:PackedVector3Array=rings[-1]
    var direction:Vector3=(centers[-1]-centers[0]).normalized()
    # Cap normals follow the loft axis, not the sweep of the centerline.
    if axis==0:
        direction=Vector3.RIGHT*signf(direction.x)
    else:
        direction=Vector3.BACK*signf(direction.z)
    for i in range(segments):
        var k:int=(i+1)%segments
        _tri(shell,centers[0],first[i],first[k],-direction)
        _tri(trim if tip else shell,centers[-1],last[i],last[k],direction)
    shell.index()
    var mesh:ArrayMesh=shell.commit()
    if tip:
        trim.index()
        trim.commit(mesh)
    return mesh

static func _mesh(kind:String,lod:int)->ArrayMesh:
    var key:String="%s:%d"%[kind,lod]
    if _meshes.has(key):
        return _meshes[key]
    var n:int=24 if lod==13 else (16 if lod==8 else 12)
    var result:ArrayMesh
    if kind=="body":
        result=_loft([
            [Vector3(0,0.97,-1.86),Vector2(0.035,0.035)],
            [Vector3(0,0.99,-1.50),Vector2(0.25,0.15)],
            [Vector3(0,1.04,-0.88),Vector2(0.56,0.25)],
            [Vector3(0,1.08,-0.12),Vector2(0.67,0.30)],
            [Vector3(0,1.03,0.70),Vector2(0.56,0.23)],
            [Vector3(0,1.02,1.24),Vector2(0.36,0.15)],
            [Vector3(0,1.02,1.48),Vector2(0.21,0.10)]
        ],n,2)
    elif kind=="left" or kind=="right":
        var side:float=-1.0 if kind=="left" else 1.0
        result=_loft([
            [Vector3(side*0.36,1.00,-0.02),Vector2(1.07,0.145)],
            [Vector3(side*0.83,1.02,0.12),Vector2(0.90,0.125)],
            [Vector3(side*1.48,1.08,0.30),Vector2(0.66,0.090)],
            [Vector3(side*2.07,1.17,0.55),Vector2(0.42,0.060)],
            [Vector3(side*2.48,1.23,0.78),Vector2(0.23,0.036)],
            [Vector3(side*2.64,1.24,0.88),Vector2(0.08,0.022)]
        ],12 if lod==13 else (10 if lod==8 else 8),0,true)
    elif kind=="spine":
        result=_loft([
            [Vector3(0,1.27,-0.78),Vector2(0.065,0.025)],
            [Vector3(0,1.32,-0.22),Vector2(0.21,0.065)],
            [Vector3(0,1.29,0.42),Vector2(0.19,0.045)],
            [Vector3(0,1.17,0.92),Vector2(0.10,0.03)]
        ],8 if lod<13 else 12,2)
    elif kind=="sensor":
        result=_loft([
            [Vector3(0,0.79,-1.23),Vector2(0.10,0.075)],
            [Vector3(0,0.75,-1.05),Vector2(0.15,0.10)],
            [Vector3(0,0.78,-0.80),Vector2(0.12,0.075)]
        ],8 if lod<13 else 12,2)
    elif kind=="effect":
        result=_loft([
            [Vector3(0,0,-0.5),Vector2(0.03,0.03)],
            [Vector3(0,0,-0.23),Vector2(0.31,0.29)],
            [Vector3(0,0,0.16),Vector2(0.26,0.23)],
            [Vector3(0,0,0.5),Vector2(0.035,0.035)]
        ],12 if lod==13 else 8,2)
    else:
        # Solid dark aft panel intentionally has no open/cut geometry.
        result=_loft([
            [Vector3(0,1.02,1.28),Vector2(0.24,0.115)],
            [Vector3(0,1.02,1.52),Vector2(0.20,0.095)]
        ],n,2)
    _meshes[key]=result
    return result

static func _part(parent:Node3D,kind:String,lod:int,material:Material,trim:Material=null)->MeshInstance3D:
    var p:=MeshInstance3D.new()
    p.name=kind
    p.mesh=_mesh(kind,lod)
    p.set_surface_override_material(0,material)
    if p.mesh.get_surface_count()>1:
        p.set_surface_override_material(1,trim)
    parent.add_child(p)
    return p

static func has_model(root:Node3D)->bool:
    return is_instance_valid(root) and root.get_meta(FLAG,"")==REVISION and root.has_node("Airframe/body") and root.has_node("Airframe/left") and root.has_node("Airframe/right")

static func build(faction:int,detail:int)->Node3D:
    if faction< -1 or faction>=Style.FACTIONS.size():
        return null
    var actor:=Node3D.new()
    actor.name="A04_UCAV"
    var lod:int=lod_for(detail)
    actor.set_meta(FLAG,REVISION)
    actor.set_meta("a04_lod",lod)
    actor.set_meta("a04_faction",faction)
    actor.set_meta("a04_role","ucav")
    var body:=Node3D.new()
    body.name="Airframe"
    actor.add_child(body)
    var shell:=_mat(Color("#78868f"),0.28,0.60)
    if lod==13:
        shell.albedo_texture=_atlas()
    var accent:=_mat(Style.faction_color(faction) if faction>=0 else Color("#89a8b5"),0.25,0.44)
    var graphite:=_mat(Color("#28353d"),0.15,0.77)
    var optical:=_mat(Color("#355d69"),0.28,0.28)
    _part(body,"body",lod,shell)
    _part(body,"left",lod,shell,accent)
    _part(body,"right",lod,shell,accent)
    _part(body,"spine",lod,accent)
    _part(body,"sensor",lod,optical)
    _part(body,"aft",lod,graphite)
    var effects:=Node3D.new()
    effects.name="Effects"
    body.add_child(effects)
    for label in ["Smoke","Flame","Flash"]:
        var color:Color=Color("#41474b") if label=="Smoke" else (Color("#f68a25") if label=="Flame" else Color("#ffe1a0"))
        var paint:=_mat(color,0.0,0.85)
        if label!="Smoke":
            paint.emission_enabled=true
            paint.emission=color
            paint.emission_energy_multiplier=1.4
        var effect:=MeshInstance3D.new()
        effect.name=label
        effect.mesh=_mesh("effect",13 if lod==13 else 6)
        effect.material_override=paint
        effect.visible=false
        effects.add_child(effect)
    actor.set_meta("a04_damage",0)
    return actor

# Instance-local paint; preserve damage and any active pose.
static func repaint(root:Node3D,faction:int)->bool:
    if not has_model(root) or faction< -1 or faction>=Style.FACTIONS.size():
        return false
    var body:=root.get_node("Airframe") as Node3D
    var color:Color=Style.faction_color(faction) if faction>=0 else Color("#89a8b5")
    var stage:int=int(root.get_meta("a04_damage",0))
    for name in ["left","right","spine"]:
        var part:=body.get_node(name) as MeshInstance3D
        var mat:=part.get_surface_override_material(0 if name=="spine" else 1) as StandardMaterial3D
        mat.set_meta("a04_base_color",color)
        mat.albedo_color=color.lerp(Color("#38302c"),float(stage)*0.16)
    root.set_meta("a04_faction",faction)
    return true

# Reversible visual-only poses. No gameplay authority or real weapon simulation.
# All transforms/materials are reset from immutable base state each call.
static func pose(root:Node3D,kind:String,phase:float,stage:int=0)->bool:
    if not has_model(root) or kind not in ["idle","move","impact","attack","wreck"] or not is_finite(phase) or phase<0.0 or phase>1.0 or stage<0 or stage>4:
        return false
    if (stage==4 and kind in ["move","attack"]) or (kind=="wreck" and stage!=4):
        return false
    var body:=root.get_node("Airframe") as Node3D
    var effects:=body.get_node("Effects") as Node3D
    body.position=Vector3.ZERO
    body.rotation=Vector3.ZERO
    var wing:=body.get_node("left") as MeshInstance3D
    wing.position=Vector3.ZERO
    wing.rotation=Vector3.ZERO
    for child in body.get_children():
        if child is MeshInstance3D:
            var part:=child as MeshInstance3D
            for index in range(part.mesh.get_surface_count()):
                var mat:=part.get_surface_override_material(index) as StandardMaterial3D
                var original:Color=mat.get_meta("a04_base_color")
                mat.albedo_color=original.lerp(Color("#38302c"),float(stage)*0.16)
    for child in effects.get_children():
        var effect:=child as MeshInstance3D
        effect.visible=false
        effect.position=Vector3.ZERO
        effect.rotation=Vector3.ZERO
        effect.scale=Vector3.ONE
    var pulse:float=sin(PI*phase)
    if kind=="move":
        body.position.y=0.12*pulse
        body.rotation.z=0.16*sin(TAU*phase)
    elif kind=="impact":
        body.rotation.z=0.22*pulse
        body.position.x=0.09*pulse
    elif kind=="attack":
        body.rotation.x=-0.08*pulse
    if stage>=2:
        var smoke:=effects.get_node("Smoke") as MeshInstance3D
        smoke.visible=true
        smoke.position=Vector3(0.18,1.42+0.15*phase,0.79+0.35*phase)
        smoke.scale=Vector3(0.62,0.68,0.96)*(0.7+0.16*float(stage))
        smoke.rotation.x=0.8
    if stage>=3:
        var flame:=effects.get_node("Flame") as MeshInstance3D
        flame.visible=true
        flame.position=Vector3(0.12,1.21,0.88)
        flame.scale=Vector3(0.42,0.42,0.61)*(0.82+0.18*pulse)
        flame.rotation.x=0.9
    if kind in ["attack","impact"] and pulse>0.05 and stage<4:
        var flash:=effects.get_node("Flash") as MeshInstance3D
        flash.visible=true
        flash.position=Vector3(0.65 if kind=="impact" else 0.0,0.94,-0.78)
        flash.scale=Vector3(0.35,0.32,0.54)*pulse
    if stage==4:
        body.position.y=-0.52-0.12*pulse
        body.rotation.z=0.38
        body.rotation.x=0.18
        wing.position=Vector3(-0.38,-0.26,0.13)
        wing.rotation.z=-0.18
    root.set_meta("a04_damage",stage)
    return true
