extends RefCounted
## Original fictional A04 reusable combat drone. Art-space geometry only:
## no tactical statistics, real engineering dimensions or gameplay authority.
const REVISION: String = "1.4.0"
const FLAG: String = "a04_art_revision"
const Style=preload("res://scripts/ui/VisualStyle.gd")
static var _meshes: Dictionary={}
static var _shell_atlas: ImageTexture
static var _roughness_atlas: ImageTexture
static var _identity_atlas: ImageTexture
static var _panel_atlas: ImageTexture
static var _puff_meshes: Dictionary={}

# Shared closed, irregular smoke volumes; same sphere tessellation budget.
# Radial deformation is continuous across seams and poles. Analytic normals
# follow the deformed surface instead of retaining spherical highlights.
static func _puff(lod:int)->ArrayMesh:
    var level:int=13 if lod==13 else 6
    if not _puff_meshes.has(level):
        var source:=SphereMesh.new()
        source.radius=0.5
        source.height=1.0
        source.radial_segments=12 if level==13 else 8
        source.rings=5 if level==13 else 3
        var arrays:Array=source.surface_get_arrays(0)
        var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
        var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
        var colors:=PackedColorArray()
        var axis_a:=Vector3(4.2,3.1,-2.7)
        var axis_b:=Vector3(-2.3,5.0,3.7)
        var axis_c:=Vector3(3.4,-2.6,4.1)
        for i in range(vertices.size()):
            var n:Vector3=vertices[i].normalized()
            var a:float=axis_a.dot(n)
            var b:float=axis_b.dot(n)
            var c:float=axis_c.dot(n)
            var radius:float=1.0+0.085*sin(a)*cos(b)+0.055*sin(c)
            var gradient:Vector3=0.085*(axis_a*cos(a)*cos(b)-axis_b*sin(a)*sin(b))+0.055*axis_c*cos(c)
            var tangent_gradient:Vector3=gradient-n*gradient.dot(n)
            vertices[i]=n*(0.5*radius)
            normals[i]=(n-tangent_gradient/radius).normalized()
            var tone:float=clampf(0.83+0.10*sin(a+b)+0.07*cos(c),0.66,1.0)
            colors.append(Color(tone,tone,tone,1.0))
        arrays[Mesh.ARRAY_VERTEX]=vertices
        arrays[Mesh.ARRAY_NORMAL]=normals
        arrays[Mesh.ARRAY_COLOR]=colors
        arrays[Mesh.ARRAY_TANGENT]=null
        var mesh:=ArrayMesh.new()
        mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
        mesh.set_meta("a04_fx_profile","irregular_smoke")
        _puff_meshes[level]=mesh
    return _puff_meshes[level]

static func _fx(parent:Node3D,label:String,mesh:Mesh,paint:StandardMaterial3D)->void:
    var instance:=MeshInstance3D.new()
    instance.name=label
    instance.mesh=mesh
    instance.material_override=paint
    instance.visible=false
    parent.add_child(instance)


# Inspection-only, one small shared opaque surface atlas. No per-actor
# images and no tactical texture allocation.
static func _atlas()->ImageTexture:
    if _shell_atlas!=null:
        return _shell_atlas
    var image:=Image.create(256,256,false,Image.FORMAT_RGB8)
    var roughness:=Image.create(256,256,false,Image.FORMAT_RGB8)
    for y in range(256):
        for x in range(256):
            var grain:float=float((x*73+y*31+x*y*7)%17)/255.0
            var u:float=float(x)/256.0
            var v:float=float(y)/256.0
            var tone:float=0.87-grain+0.075*sin(TAU*u)
            if (y%64)==0 or (y%64)==63:
                tone-=0.23
            if (x%64)==0 and y%64>7 and y%64<57:
                tone-=0.14
            if x%64 in [4,5] and y%64 in [4,5,58,59]:
                tone-=0.23
            if v>0.53 and v<0.72 and u>0.10 and u<0.22:
                tone-=0.08
            image.set_pixel(x,y,Color(tone,tone,tone,1.0))
            var r:float=clampf(0.58+grain*0.65+0.08*cos(TAU*u)*sin(TAU*v)-0.20*(tone-0.7),0.38,0.85)
            roughness.set_pixel(x,y,Color(r,r,r,1.0))
    image.generate_mipmaps()
    roughness.generate_mipmaps()
    _shell_atlas=ImageTexture.create_from_image(image)
    _roughness_atlas=ImageTexture.create_from_image(roughness)
    return _shell_atlas

static func lod_for(detail:int)->int:
    return 13 if detail>=13 else (8 if detail>=8 else 6)

# Fictional catalog designation. Opaque image, no external font or insignia.
static func _identity_texture()->ImageTexture:
    if _identity_atlas!=null:
        return _identity_atlas
    var image:=Image.create(128,64,false,Image.FORMAT_RGB8)
    image.fill(Color("#b5b5b5"))
    for y in range(64):
        for x in range(128):
            var tone:float=0.76+0.055*cos(TAU*float(y)/64.0)
            if x<4 or x>=124 or y<4 or y>=60:
                tone=0.23
            elif x<7 or x>=121 or y<7 or y>=57:
                tone=0.92
            elif x<18 and y>10 and y<53:
                tone=0.37 if (x+y)%12<6 else 0.84
            image.set_pixel(x,y,Color(tone,tone,tone))
    var glyphs:Array=[
        ["01110","10001","10001","11111","10001","10001","10001"],
        ["01110","10001","10011","10101","11001","10001","01110"],
        ["00110","01010","10010","11111","00010","00010","00010"]]
    for letter in range(3):
        for row in range(7):
            for column in range(5):
                if str(glyphs[letter][row]).substr(column,1)=="1":
                    for dy in range(5):
                        for dx in range(5):
                            image.set_pixel(25+letter*31+column*5+dx,14+row*5+dy,Color("#202020"))
    image.generate_mipmaps()
    _identity_atlas=ImageTexture.create_from_image(image)
    return _identity_atlas

# Shared inspection surface accents; no textures added to tactical LODs.
static func _panel_texture()->ImageTexture:
    if _panel_atlas!=null:
        return _panel_atlas
    var image:=Image.create(128,128,false,Image.FORMAT_RGB8)
    for y in range(128):
        for x in range(128):
            var edge:int=mini(mini(x,127-x),mini(y,127-y))
            var tone:float=0.80+0.035*cos(TAU*float(y)/128.0)-float((x*19+y*11)%7)/255.0
            if edge<3:
                tone=0.28
            elif edge<6:
                tone=0.93
            elif y in [38,39,89,90] and x>12 and x<115:
                tone=0.39
            elif x in [11,12,115,116] and y in [11,12,115,116]:
                tone=0.22
            image.set_pixel(x,y,Color(tone,tone,tone))
    image.generate_mipmaps()
    _panel_atlas=ImageTexture.create_from_image(image)
    return _panel_atlas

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
        var out:SurfaceTool=trim if tip and j>=rings.size()-3 else shell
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
    elif kind=="flame":
        # Bent, tapering flame, same four stations and triangle count as
        # the old generic effect. Warm vertex gradient is shared by actors.
        var shape:=_loft([
            [Vector3(0,0,-0.50),Vector2(0.04,0.035)],
            [Vector3(-0.035,0,-0.23),Vector2(0.28,0.23)],
            [Vector3(0.045,0.025,0.13),Vector2(0.19,0.14)],
            [Vector3(-0.07,0.045,0.50),Vector2(0.018,0.022)]
        ],12 if lod==13 else 8,2)
        var arrays:Array=shape.surface_get_arrays(0)
        var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
        var colors:=PackedColorArray()
        for point in vertices:
            var t:float=clampf(point.z+0.5,0.0,1.0)
            var color:Color=Color("#fff0ab").lerp(Color("#ff9d35"),smoothstep(0.0,0.48,t)).lerp(Color("#a92b15"),smoothstep(0.48,1.0,t))
            colors.append(color)
        arrays[Mesh.ARRAY_COLOR]=colors
        result=ArrayMesh.new()
        result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
        result.set_meta("a04_fx_profile","tapered_flame")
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

# Fit details to the *actual* authored support triangles. The panel's
# local coordinates are in its support mesh's space and follow its pose.
static func _surface(mesh:Mesh,x:float,z:float,side:int)->Vector3:
    var origin:=Vector3(x,3.0 if side==1 else -2.0,z)
    var direction:=Vector3.DOWN if side==1 else Vector3.UP
    var best:float=INF
    var result:=Vector3(INF,INF,INF)
    var faces:PackedVector3Array=mesh.get_faces()
    for i in range(0,faces.size(),3):
        var hit:Variant=Geometry3D.ray_intersects_triangle(origin,direction,faces[i],faces[i+1],faces[i+2])
        if hit is Vector3:
            var point:Vector3=hit
            var distance:float=origin.distance_squared_to(point)
            if distance<best:
                best=distance
                result=point
    return result

static func _panel_tri(t:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,outward:Vector3,bounds:Rect2)->void:
    var uv:Array[Vector2]=[]
    for p in [a,b,c]:
        uv.append((Vector2(p.x,p.z)-bounds.position)/bounds.size)
    _tri(t,a,b,c,outward,[],uv)

static func _panel(support:MeshInstance3D,label:String,bounds:Rect2,side:int,columns:int,rows:int,paint:Material,identity:bool=false)->bool:
    var key:String="panel:"+label
    const RAISED:float=0.012
    const BURIED:float=0.018
    if not _meshes.has(key):
        var outward:=Vector3.UP*float(side)
        var front:Array[Vector3]=[]
        var back:Array[Vector3]=[]
        for y in range(rows+1):
            for x in range(columns+1):
                var uv:=bounds.position+bounds.size*Vector2(float(x)/float(columns),float(y)/float(rows))
                var point:Vector3=_surface(support.mesh,uv.x,uv.y,side)
                if not point.is_finite():
                    push_error("A04 surface projection failed: "+label)
                    return false
                front.append(point+outward*RAISED)
                back.append(point-outward*BURIED)
        var t:=SurfaceTool.new()
        t.begin(Mesh.PRIMITIVE_TRIANGLES)
        for y in range(rows):
            for x in range(columns):
                var a:int=y*(columns+1)+x
                var b:int=a+1
                var d:int=a+columns+1
                var c:int=d+1
                _panel_tri(t,front[a],front[b],front[c],outward,bounds)
                _panel_tri(t,front[a],front[c],front[d],outward,bounds)
                _panel_tri(t,back[a],back[c],back[b],-outward,bounds)
                _panel_tri(t,back[a],back[d],back[c],-outward,bounds)
        var border:Array[int]=[]
        for x in range(columns+1):
            border.append(x)
        for y in range(1,rows+1):
            border.append(y*(columns+1)+columns)
        for x in range(columns-1,-1,-1):
            border.append(rows*(columns+1)+x)
        for y in range(rows-1,0,-1):
            border.append(y*(columns+1))
        var center:Vector2=bounds.get_center()
        for i in range(border.size()):
            var a:int=border[i]
            var b:int=border[(i+1)%border.size()]
            var mid:Vector3=(front[a]+front[b])*0.5
            var edge_normal:=Vector3(mid.x-center.x,0.0,mid.z-center.y).normalized()
            _panel_tri(t,front[a],back[a],back[b],edge_normal,bounds)
            _panel_tri(t,front[a],back[b],front[b],edge_normal,bounds)
        t.index()
        _meshes[key]=t.commit()
    var panel:=MeshInstance3D.new()
    panel.name=label
    panel.mesh=_meshes[key]
    panel.set_surface_override_material(0,paint)
    panel.set_meta("a04_panel",true)
    panel.set_meta("a04_panel_side",side)
    panel.set_meta("a04_panel_bounds",bounds)
    panel.set_meta("a04_identity",identity)
    panel.set_meta("a04_panel_depth",Vector2(RAISED,BURIED))
    support.add_child(panel)
    return true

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
    var shell:=_mat(Color("#657681"),0.15,0.67)
    if lod==13:
        shell.albedo_texture=_atlas()
        shell.roughness=1.0
        shell.roughness_texture=_roughness_atlas
        shell.roughness_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_RED
    var accent:=_mat(Style.faction_color(faction) if faction>=0 else Color("#89a8b5"),0.16,0.62)
    var graphite:=_mat(Color("#28353d"),0.15,0.77)
    var optical:=_mat(Color("#355d69"),0.28,0.28)
    _part(body,"body",lod,shell)
    _part(body,"left",lod,shell,accent)
    _part(body,"right",lod,shell,accent)
    _part(body,"spine",lod,accent)
    _part(body,"sensor",lod,optical)
    _part(body,"aft",lod,graphite)
    if lod==13:
        var plates:=_mat(Color("#788993"),0.20,0.70)
        plates.albedo_texture=_panel_texture()
        var insets:=_mat(Color("#495962"),0.13,0.76)
        insets.albedo_texture=_panel_texture()
        var identity:=_mat(Style.faction_color(faction) if faction>=0 else Color("#89a8b5"),0.18,0.64)
        identity.albedo_texture=_identity_texture()
        var hull:=body.get_node("body") as MeshInstance3D
        var left:=body.get_node("left") as MeshInstance3D
        var right:=body.get_node("right") as MeshInstance3D
        _panel(left,"IdentityLeft",Rect2(-1.90,0.12,0.62,0.34),1,6,4,identity,true)
        _panel(right,"IdentityRight",Rect2(1.28,0.12,0.62,0.34),1,6,4,identity,true)
        _panel(hull,"ShoulderLeft",Rect2(-0.50,-0.66,0.20,0.46),1,4,6,plates)
        _panel(hull,"ShoulderRight",Rect2(0.30,-0.66,0.20,0.46),1,4,6,plates)
        _panel(hull,"RearHatch",Rect2(-0.17,0.98,0.34,0.19),1,4,4,plates)
        _panel(left,"BellyLeft",Rect2(-1.88,0.12,0.50,0.28),-1,6,4,graphite)
        _panel(right,"BellyRight",Rect2(1.38,0.12,0.50,0.28),-1,6,4,graphite)
        _panel(right,"InnerRight",Rect2(0.98,-0.24,0.26,0.30),1,4,4,insets)
        _panel(left,"InnerLeft",Rect2(-1.24,-0.24,0.26,0.30),1,4,4,insets)
        _panel(right,"RearRight",Rect2(1.48,0.55,0.34,0.18),1,4,4,insets)
        _panel(left,"RearLeft",Rect2(-1.82,0.55,0.34,0.18),1,4,4,insets)
        _panel(hull,"BellyHatch",Rect2(-0.17,0.48,0.34,0.30),-1,4,4,insets)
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
        effect.mesh=_mesh("flame" if label=="Flame" else "effect",13 if lod==13 else 6)
        if label=="Flame":
            paint.albedo_color=Color("#ffffff")
            paint.vertex_color_use_as_albedo=true
            paint.emission=Color("#b94d16")
            paint.emission_energy_multiplier=0.55
        effect.material_override=paint
        effect.visible=false
        effects.add_child(effect)
    var puff_count:int=5 if lod==13 else 2
    for i in range(puff_count):
        var shade:Color=Color("#292f34").lerp(Color("#575e64"),float(i)/float(puff_count))
        var smoke_paint:=_mat(shade,0.0,1.0)
        smoke_paint.vertex_color_use_as_albedo=true
        _fx(effects,"Puff%d"%i,_puff(lod),smoke_paint)
    var core:=_mat(Color("#ffdc83"),0.0,0.65)
    core.emission_enabled=true
    core.emission=Color("#ffb74f")
    core.emission_energy_multiplier=1.1
    core.vertex_color_use_as_albedo=true
    core.emission_energy_multiplier=0.80
    _fx(effects,"FlameCore",_mesh("flame",6),core)
    var glint:=_mat(Color("#ffd595"),0.0,0.5)
    glint.emission_enabled=true
    glint.emission=Color("#ffaf55")
    glint.emission_energy_multiplier=1.0
    for i in range(4 if lod==13 else 2):
        _fx(effects,"Glint%d"%i,_mesh("effect",6),glint)
    var debris:=_mat(Color("#424648"),0.15,0.9)
    for i in range(3 if lod==13 else 1):
        _fx(effects,"WreckDetail%d"%i,_mesh("effect",6),debris)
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
    for node in body.find_children("*","MeshInstance3D",true,false):
        var part:=node as MeshInstance3D
        if bool(part.get_meta("a04_identity",false)):
            var mat:=part.get_surface_override_material(0) as StandardMaterial3D
            mat.set_meta("a04_base_color",color)
            mat.albedo_color=color.lerp(Color("#38302c"),float(stage)*0.16)
    root.set_meta("a04_faction",faction)
    return true

# Reversible visual-only poses. No gameplay authority or real weapon simulation.
# All transforms/materials are reset from immutable base state each call.
# Same damage transforms as full pose. Ambient updates must not traverse
# the airframe materials or reset inactive effects every frame.
static func _damage_fx(root:Node3D,effects:Node3D,phase:float,stage:int,pulse:float)->void:
    if stage>=2:
        var smoke:=effects.get_node("Smoke") as MeshInstance3D
        smoke.visible=true
        smoke.position=Vector3(0.18,1.31,0.85)
        smoke.scale=Vector3(0.25,0.30,0.40)
        smoke.rotation.x=0.8
        var count:int=5 if int(root.get_meta("a04_lod"))==13 else 2
        for i in range(count):
            var puff:=effects.get_node("Puff%d"%i) as MeshInstance3D
            var t:float=(float(i)+0.45*phase)/float(count)
            puff.visible=true
            # Stagger and overlap the same cached opaque puffs; break the
            # spherical stack without adding meshes, particles or materials.
            var swirl:float=TAU*t+phase
            var rise:float=0.82 if count==5 else 0.59
            puff.position=Vector3(0.18+0.14*sin(swirl)+0.08*t,1.40+rise*t,0.85+0.46*t)
            var size:float=(0.25+0.38*t)*(0.82+0.09*float(stage))
            # Compensate the maximum radial deformation (1.14), keeping
            # the old ellipsoid envelope; vary size without growing bounds.
            size*=(0.97+0.03*cos(swirl*2.0))/1.14
            puff.scale=Vector3(size*(1.08+0.10*cos(swirl)),size*(0.78+0.08*sin(swirl)),size*(0.91+0.08*cos(swirl+1.2)))
            puff.rotation=Vector3(0.28*sin(swirl),0.35*t,0.7*t+0.4*phase)
    if stage>=3:
        var flame:=effects.get_node("Flame") as MeshInstance3D
        flame.visible=true
        flame.position=Vector3(0.12,1.21,0.88)
        var flicker:float=0.5+0.5*sin(TAU*phase*3.0)
        flame.scale=Vector3(0.42*(0.87+0.13*flicker),0.42*(0.95+0.05*pulse),0.61*(0.80+0.20*flicker))
        # Positive local Z is the tapered tip: negative pitch lifts it.
        flame.rotation=Vector3(-0.9,0.0,0.12*sin(TAU*phase*2.0))
        var core:=effects.get_node("FlameCore") as MeshInstance3D
        core.visible=true
        core.position=flame.position+Vector3(0.0,0.055,0.06)
        core.scale=flame.scale*Vector3(0.55,0.58,0.64+0.08*pulse)
        core.rotation=flame.rotation

# Only an already committed idle damage pose may use the fast path.
# Active action/wreck poses and invalid phases leave the actor untouched.
static func animate_ambient(root:Node3D,phase:float)->bool:
    if not has_model(root) or root.is_queued_for_deletion() or root.get_meta("a04_pose_kind","")!="idle" or not is_finite(phase) or phase<0.0 or phase>1.0:
        return false
    var stage:int=int(root.get_meta("a04_damage",0))
    if stage not in [2,3]:
        return false
    var effects:=root.get_node("Airframe/Effects") as Node3D
    _damage_fx(root,effects,phase,stage,sin(PI*phase))
    return true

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
    for child in body.find_children("*","MeshInstance3D",true,false):
        var part:=child as MeshInstance3D
        if part.material_override!=null:
            continue # FX materials are deliberately independent.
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
    _damage_fx(root,effects,phase,stage,pulse)
    if kind in ["attack","impact"] and pulse>0.05 and stage<4:
        var flash:=effects.get_node("Flash") as MeshInstance3D
        flash.visible=true
        flash.position=Vector3(0.65 if kind=="impact" else 0.0,0.94,-0.78)
        flash.scale=Vector3(0.35,0.32,0.54)*pulse
        var count:int=4 if int(root.get_meta("a04_lod"))==13 else 2
        for i in range(count):
            var glint:=effects.get_node("Glint%d"%i) as MeshInstance3D
            var angle:float=TAU*float(i)/float(count)+0.4
            var radial:=Vector3(cos(angle),sin(angle),0.22)
            glint.visible=true
            glint.position=flash.position+radial*(0.19+0.47*phase)
            glint.rotation.z=angle
            glint.scale=Vector3(0.045,0.045,0.18)*pulse
    if stage==4:
        body.position.y=-0.52-0.12*pulse
        body.rotation.z=0.38
        body.rotation.x=0.18
        wing.position=Vector3(-0.38,-0.26,0.13)
        wing.rotation.z=-0.18
        var count:int=3 if int(root.get_meta("a04_lod"))==13 else 1
        for i in range(count):
            var fragment:=effects.get_node("WreckDetail%d"%i) as MeshInstance3D
            fragment.visible=true
            fragment.position=Vector3(-0.75-0.25*float(i),0.38-0.08*phase,0.23+0.18*float(i))
            fragment.rotation=Vector3(0.4,0.7*float(i),0.4+0.3*phase)
            fragment.scale=Vector3(0.18,0.07,0.28)
    root.set_meta("a04_damage",stage)
    root.set_meta("a04_pose_kind",kind)
    return true
