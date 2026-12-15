extends RefCounted
## A06 original medium utility transport, visual only. No weapon or tactical
## capacity logic. Closed meshes, opaque optics, 3 LODs, actor-owned paint.
const Style=preload("res://scripts/ui/VisualStyle.gd")
const FLAG:String="tarvoka_a06_transport_v1"
const PAINT:String="a06_faction_material"
const LIVERY:String="a06_livery_material"
const RAMP_ANGLE:float=2.1866913763561473
const RAMP_FIRST_TRAVEL:float=0.34
const RAMP_SECOND_TRAVEL:float=0.67
const ACTIONS:Array[String]=["idle","move","hover","land","load","unload","impact","destroy"]
const HULL:Array[Vector4]=[
    Vector4(-1.61,0.93,0.20,0.20),Vector4(-1.30,1.01,0.48,0.42),
    Vector4(-0.79,1.02,0.64,0.52),Vector4(0.32,1.02,0.67,0.53),
    Vector4(0.91,1.01,0.57,0.46),Vector4(1.07,1.01,0.48,0.42),
    Vector4(1.07,1.00,0.37,0.31),Vector4(0.43,1.00,0.37,0.31),
    Vector4(-0.32,1.00,0.37,0.31),Vector4(-0.53,1.00,0.35,0.29)]
const CANOPY:Array[Vector4]=[
    Vector4(-1.57,1.10,0.20,0.12),Vector4(-1.32,1.24,0.46,0.22),
    Vector4(-1.00,1.32,0.55,0.23),Vector4(-0.70,1.39,0.49,0.17)]
# Closed narrow mullion, following the actual crest of the windshield.
const CANOPY_DIVIDER:Array[Vector4]=[
    Vector4(-1.55,1.2432,0.026,0.017),Vector4(-1.32,1.464,0.026,0.017),
    Vector4(-1.00,1.554,0.026,0.017),Vector4(-0.72,1.5633333333,0.026,0.017)]
static var _meshes:Dictionary={}
static var _skin_texture:ImageTexture
static var _skin_roughness_texture:ImageTexture
static var _service_texture:ImageTexture
static var _tire_albedo:ImageTexture
static var _tire_roughness:ImageTexture
const HERO_SKIN_COLOR:Color=Color("#627079")
static var _livery_textures:Dictionary={}

static func _material(color:Color,metal:float,rough:float)->StandardMaterial3D:
    var m:=StandardMaterial3D.new()
    m.albedo_color=color
    m.metallic=metal
    m.roughness=rough
    return m

## Hero-only, shared immutable opaque finish. Periodic 64px sheet panels
## with staggered joins, low-contrast fasteners and independent roughness.
static func _prepare_skin()->void:
    if _skin_texture!=null and _skin_roughness_texture!=null:return
    var albedo:=Image.create(256,256,false,Image.FORMAT_RGB8)
    var roughness:=Image.create(256,256,false,Image.FORMAT_RGB8)
    for y in range(256):
        for x in range(256):
            var row:int=y/64
            var px:int=posmod(x+32*(row%2),64)
            var py:int=y%64
            var panel:int=posmod(x+32*(row%2),256)/64
            var dx:int=mini(px,64-px)
            var dy:int=mini(py,64-py)
            var seam:int=mini(dx,dy)
            var grain:float=sin(float(x)*1.83+float(y)*0.69)*0.010+cos(float(y)*1.29)*0.006
            var tone:float=0.92+float(posmod(panel+row*3,4)-1)*0.035+grain
            var rough:float=0.59+float(posmod(panel*3+row,4))*0.026+grain
            if seam==0:
                tone-=0.22
                rough+=0.10
            elif seam==1:
                tone+=0.035
            var rivet:bool=(dx==4 and py%16==8) or (dy==4 and px%16==8)
            if rivet:
                tone-=0.21
                rough-=0.13
            elif (dx==5 and py%16==8) or (dy==5 and px%16==8):
                tone+=0.025
            tone=clampf(tone,0.0,1.0)
            rough=clampf(rough,0.0,1.0)
            albedo.set_pixel(x,y,Color(tone,tone,tone,1.0))
            roughness.set_pixel(x,y,Color(rough,rough,rough,1.0))
    albedo.generate_mipmaps()
    roughness.generate_mipmaps()
    _skin_texture=ImageTexture.create_from_image(albedo)
    _skin_roughness_texture=ImageTexture.create_from_image(roughness)

static func _skin()->ImageTexture:
    _prepare_skin()
    return _skin_texture

static func _skin_roughness()->ImageTexture:
    _prepare_skin()
    return _skin_roughness_texture

## A shared opaque service-hatch finish: recessed-looking border, latch,
## wear on the lower edge, and four fasteners. The mesh carries real depth.
static func _service_finish()->ImageTexture:
    if _service_texture!=null:return _service_texture
    var image:=Image.create(128,64,false,Image.FORMAT_RGB8)
    image.fill(Color("#46545d"))
    image.fill_rect(Rect2i(3,3,122,58),Color("#26343c"))
    image.fill_rect(Rect2i(7,7,114,50),Color("#65747d"))
    image.fill_rect(Rect2i(8,8,112,2),Color("#89959a"))
    image.fill_rect(Rect2i(8,53,112,3),Color("#394952"))
    image.fill_rect(Rect2i(88,27,20,10),Color("#2a383e"))
    image.fill_rect(Rect2i(91,29,14,4),Color("#a1adb2"))
    for x in [13,114]:
        for y in [13,50]:
            image.fill_rect(Rect2i(x-2,y-2,5,5),Color("#334148"))
            image.fill_rect(Rect2i(x-1,y-1,2,2),Color("#b6bfc1"))
    image.generate_mipmaps()
    _service_texture=ImageTexture.create_from_image(image)
    return _service_texture

## Opaque angular tread atlas. U wraps once around the wheel; V traverses
## the left wall, shoulder, tread, shoulder and right wall. The maps are
## immutable across actors. Geometry is not displaced.
static func _prepare_tire_finish()->void:
    if _tire_albedo!=null and _tire_roughness!=null:return
    var albedo:=Image.create(128,64,false,Image.FORMAT_RGB8)
    var roughness:=Image.create(128,64,false,Image.FORMAT_RGB8)
    for y in range(64):
        for x in range(128):
            var distance:int=mini(absi(y-31),absi(y-32))
            var phase:int=posmod(x+floori(float(distance)*0.5),16)
            var tone:float=0.18
            var rough:float=0.88
            if distance<=19:
                tone=0.22
                rough=0.91
                if phase<=2 or distance==6 or distance==13:
                    tone=0.105
                    rough=0.98
                elif phase==3:
                    tone=0.25
            elif distance==21 or distance==25:
                tone=0.145
                rough=0.80
            elif distance==22 or distance==26:
                tone=0.205
                rough=0.86
            albedo.set_pixel(x,y,Color(tone*0.94,tone,tone*1.03,1.0))
            roughness.set_pixel(x,y,Color(rough,rough,rough,1.0))
    albedo.generate_mipmaps()
    roughness.generate_mipmaps()
    _tire_albedo=ImageTexture.create_from_image(albedo)
    _tire_roughness=ImageTexture.create_from_image(roughness)

## Preserve the original loft's positions, winding and normals. Only UVs
## change. SurfaceTool's unindexed loft is intentional; unwrapping one
## triangle at a time avoids a smear across the angular seam.
static func _hero_tire_mesh(source:ArrayMesh,radius:float,width:float)->ArrayMesh:
    var key:String="tire_uv:"+str([radius,width])
    var cached:=_meshes.get(key) as ArrayMesh
    if cached!=null:return cached
    # Use the same unencoded SurfaceTool vertices/normals as the plain
    # wheel. Repacking decoded ArrayMesh normals can alter packed values.
    var arrays:Array=_loft_surface(_wheel_stations(radius,width),12,1.0,0).commit_to_arrays()
    var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
    var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
    if not indices.is_empty() or vertices.is_empty() or vertices.size()%3!=0:
        push_error("A06 tire UV requires original triangle stream")
        return source
    var uv:=PackedVector2Array()
    uv.resize(vertices.size())
    var half:float=width*0.5
    for i in range(0,vertices.size(),3):
        var angle:=PackedFloat32Array()
        var radial:=PackedFloat32Array()
        var lo:float=INF
        var hi:float=-INF
        for j in range(3):
            var p:Vector3=vertices[i+j]
            var length:float=Vector2(p.x,p.y).length()
            radial.append(length)
            var u:float=fposmod(atan2(p.y,p.x)/TAU,1.0) if length>0.000001 else 0.0
            angle.append(u)
            if length>0.000001:
                lo=minf(lo,u)
                hi=maxf(hi,u)
        var total:float=0.0
        var count:int=0
        for j in range(3):
            if radial[j]<=0.000001:continue
            if hi-lo>0.5 and angle[j]<0.5:angle[j]+=1.0
            total+=angle[j]
            count+=1
        var cap:bool=is_equal_approx(vertices[i].z,vertices[i+1].z) and is_equal_approx(vertices[i].z,vertices[i+2].z)
        for j in range(3):
            var p:Vector3=vertices[i+j]
            var u:float=angle[j] if radial[j]>0.000001 else total/float(maxi(1,count))
            var v:float=0.5+0.31*p.z/half
            if cap:
                v=0.5+signf(p.z)*(0.31+0.17*(1.0-clampf(radial[j]/(radius*0.83),0.0,1.0)))
            uv[i+j]=Vector2(u,v)
    arrays[Mesh.ARRAY_TEX_UV]=uv
    var result:=ArrayMesh.new()
    result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    _meshes[key]=result
    return result

static func _enamel(faction:int)->Color:
    return Color("#75848c") if faction<0 else Color("#364955").lerp(Style.faction_color(faction),0.86)

## Approved atlas crop composited on solid enamel: no alpha-blended surface,
## no floating emblem quad, and no duplication of the source atlas in VRAM.
static func _livery(faction:int)->ImageTexture:
    if faction<0 or faction>=8:return null
    var cached:=_livery_textures.get(faction) as ImageTexture
    if cached!=null:return cached
    var emblem:Texture2D=Style.emblem_texture(faction)
    if emblem==null:return null
    var crop:Image
    if emblem is AtlasTexture:
        var atlas:=emblem as AtlasTexture
        var atlas_image:Image=atlas.atlas.get_image()
        if atlas_image==null or atlas_image.is_empty():return null
        if atlas_image.is_compressed() and atlas_image.decompress()!=OK:return null
        crop=atlas_image.get_region(Rect2i(atlas.region))
    else:
        crop=emblem.get_image()
    if crop==null or crop.is_empty():return null
    if crop.is_compressed() and crop.decompress()!=OK:return null
    crop.convert(Image.FORMAT_RGBA8)
    crop.resize(40,40,Image.INTERPOLATE_LANCZOS)
    var image:=Image.create(128,48,false,Image.FORMAT_RGBA8)
    image.fill(_enamel(faction))
    var stripe:Color=_enamel(faction).darkened(0.25)
    image.fill_rect(Rect2i(0,0,128,3),stripe)
    image.fill_rect(Rect2i(0,45,128,3),stripe)
    image.blend_rect(crop,Rect2i(0,0,40,40),Vector2i(44,4))
    # Guarantee opacity even if source alpha or blending changes.
    image.convert(Image.FORMAT_RGB8)
    image.generate_mipmaps()
    var texture:=ImageTexture.create_from_image(image)
    _livery_textures[faction]=texture
    return texture

static func _group(parent:Node3D,label:String,pos:Vector3=Vector3.ZERO)->Node3D:
    var n:=Node3D.new()
    n.name=label
    n.position=pos
    parent.add_child(n)
    return n

static func _part(parent:Node3D,label:String,mesh:Mesh,mat:StandardMaterial3D,pos:Vector3=Vector3.ZERO,rot:Vector3=Vector3.ZERO)->MeshInstance3D:
    var n:=MeshInstance3D.new()
    n.name=label
    n.mesh=mesh
    n.material_override=mat
    n.position=pos
    n.rotation_degrees=rot
    parent.add_child(n)
    return n

static func _box(parent:Node3D,label:String,size:Vector3,pos:Vector3,mat:StandardMaterial3D,rot:Vector3=Vector3.ZERO)->MeshInstance3D:
    var key:String="box:"+str(size)
    var shape:=_meshes.get(key) as BoxMesh
    if shape==null:
        shape=BoxMesh.new()
        shape.size=size
        _meshes[key]=shape
    return _part(parent,label,shape,mat,pos,rot)

static func _cyl(parent:Node3D,label:String,radius:float,length:float,pos:Vector3,mat:StandardMaterial3D,sides:int,rot:Vector3=Vector3.ZERO)->MeshInstance3D:
    var key:String="cyl:"+str([radius,length,sides])
    var shape:=_meshes.get(key) as CylinderMesh
    if shape==null:
        shape=CylinderMesh.new()
        shape.top_radius=radius
        shape.bottom_radius=radius
        shape.height=length
        shape.radial_segments=sides
        shape.rings=0
        _meshes[key]=shape
    return _part(parent,label,shape,mat,pos,rot)

static func _ring(z:float,y:float,w:float,h:float,sides:int,power:float)->PackedVector3Array:
    var points:=PackedVector3Array()
    for i in range(sides):
        var a:float=TAU*float(i)/float(sides)
        var c:float=cos(a)
        var s:float=sin(a)
        points.append(Vector3(signf(c)*pow(absf(c),power)*w,y+signf(s)*pow(absf(s),power)*h,z))
    return points

static func _center(r:PackedVector3Array)->Vector3:
    var p:=Vector3.ZERO
    for v in r:p+=v
    return p/float(r.size())

static func _vertex(st:SurfaceTool,p:Vector3)->void:
    # Continuous planar projection; solid geometry remains independent of paint.
    st.set_uv(Vector2(p.x*0.65+p.y*0.21,p.z*0.44))
    st.add_vertex(p)

static func _face(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,outward:Vector3)->void:
    _vertex(st,a)
    if (b-a).cross(c-a).dot(outward)>0.0:
        _vertex(st,c)
        _vertex(st,b)
    else:
        _vertex(st,b)
        _vertex(st,c)

static func _loft_surface(stations:Array[Vector4],sides:int,power:float,cavity:int)->SurfaceTool:
    # Cavity=number of aft inner rings: outer wall, end lip and interior wall
    # are one closed solid; its rear cargo opening is not a missing face.
    var rings:Array[PackedVector3Array]=[]
    for s in stations:rings.append(_ring(s.x,s.y,s.z,s.w,sides,power))
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    st.set_smooth_group(0)
    for i in range(rings.size()-1):
        var mid:Vector3=(_center(rings[i])+_center(rings[i+1]))*0.5
        for j in range(sides):
            var k:int=(j+1)%sides
            var a:Vector3=rings[i][j]
            var b:Vector3=rings[i][k]
            var c:Vector3=rings[i+1][k]
            var d:Vector3=rings[i+1][j]
            var outward:Vector3=(a+b+c+d)*0.25-mid
            if cavity>0 and i==rings.size()-cavity-1:outward=Vector3.BACK
            elif cavity>0 and i>=rings.size()-cavity:outward=-outward
            _face(st,a,b,c,outward)
            _face(st,a,c,d,outward)
    st.set_smooth_group(-1)
    for end in [0,rings.size()-1]:
        var r:PackedVector3Array=rings[end]
        var center:Vector3=_center(r)
        var neighbor:int=1 if end==0 else rings.size()-2
        var outward:Vector3=center-_center(rings[neighbor])
        if cavity>0 and end>0:outward=Vector3.BACK
        for j in range(sides):_face(st,center,r[j],r[(j+1)%sides],outward)
    st.generate_normals()
    return st

static func _loft(stations:Array[Vector4],sides:int,power:float=0.75,cavity:int=0)->ArrayMesh:
    var key:String="loft:"+str(stations)+":"+str([sides,power,cavity])
    var cached:=_meshes.get(key) as ArrayMesh
    if cached!=null:return cached
    var mesh:ArrayMesh=_loft_surface(stations,sides,power,cavity).commit()
    _meshes[key]=mesh
    return mesh

## Sample the actual triangular outer hull, not an idealized ellipse.
## Ray at fixed (y,z), returning the outermost positive X intersection.
static func hull_x(y:float,z:float,sides:int)->float:
    var faces:PackedVector3Array=_loft(HULL,sides,0.60,4).get_faces()
    var best:float=0.0
    var query:=Vector2(y,z)
    for i in range(0,faces.size(),3):
        var a:Vector3=faces[i]
        var b:Vector3=faces[i+1]
        var c:Vector3=faces[i+2]
        var v0:=Vector2(b.y-a.y,b.z-a.z)
        var v1:=Vector2(c.y-a.y,c.z-a.z)
        var v2:Vector2=query-Vector2(a.y,a.z)
        var det:float=v0.cross(v1)
        if absf(det)<0.00000001:continue
        var u:float=v2.cross(v1)/det
        var v:float=v0.cross(v2)/det
        if u>=-0.00001 and v>=-0.00001 and u+v<=1.00001:
            best=maxf(best,a.x+u*(b.x-a.x)+v*(c.x-a.x))
    return best

static func _panel_face(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,outward:Vector3,rect:Vector4,side:int)->void:
    var verts:Array[Vector3]=[a,b,c]
    if (b-a).cross(c-a).dot(outward)>0.0:verts=[a,c,b]
    for p in verts:
        # Correct handedness from each side, V down as in an image.
        st.set_uv(Vector2(0.5-float(side)*(p.z-rect.y)/rect.w,0.5-(p.y-rect.x)/rect.z))
        st.add_vertex(p)

static func _panel(side:int,y:float,z:float,h:float,w:float,sides:int)->ArrayMesh:
    # Sixteen surface samples on each side; inward wall anchors the closed
    # panel even across the low-LOD polygon facets.
    var key:String="panel:"+str([side,y,z,h,w,sides])
    var cached:=_meshes.get(key) as ArrayMesh
    if cached!=null:return cached
    var outer:=PackedVector3Array()
    var inner:=PackedVector3Array()
    var n:int=4
    for row in range(n):
        for col in range(n):
            var py:float=y+h*(float(row)/float(n-1)-0.5)
            var pz:float=z+w*(float(col)/float(n-1)-0.5)
            var x:float=hull_x(py,pz,sides)
            outer.append(Vector3(float(side)*(x+0.022),py,pz))
            inner.append(Vector3(float(side)*(x-0.050),py,pz))
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    st.set_smooth_group(0)
    var normal:=Vector3(float(side),0,0)
    var rect:=Vector4(y,z,h,w)
    for row in range(n-1):
        for col in range(n-1):
            var i:int=row*n+col
            var j:int=i+1
            var k:int=i+n+1
            var l:int=i+n
            _panel_face(st,outer[i],outer[j],outer[k],normal,rect,side)
            _panel_face(st,outer[i],outer[k],outer[l],normal,rect,side)
            _panel_face(st,inner[i],inner[j],inner[k],-normal,rect,side)
            _panel_face(st,inner[i],inner[k],inner[l],-normal,rect,side)
    st.set_smooth_group(-1)
    var border:=PackedInt32Array([0,1,2,3,7,11,15,14,13,12,8,4])
    for index in range(border.size()):
        var a:int=border[index]
        var b:int=border[(index+1)%border.size()]
        var mid:Vector3=(outer[a]+outer[b])*0.5
        var outward:=Vector3(0,mid.y-y,mid.z-z)
        _panel_face(st,outer[a],outer[b],inner[b],outward,rect,side)
        _panel_face(st,outer[a],inner[b],inner[a],outward,rect,side)
    st.generate_normals()
    var mesh:ArrayMesh=st.commit()
    _meshes[key]=mesh
    return mesh

## Physical recessed engine mouth. The internal cap is forward of the
## original engine shell, so the intended cavity cannot be plugged by it.
static func _engine_port(body:Node3D,label:String,pos:Vector3,front:bool,steel:StandardMaterial3D,trim:StandardMaterial3D,lod:int,sides:int)->void:
    if lod==6:
        _cyl(body,label,0.115,0.075,pos,trim,sides,Vector3(90,0,0))
        return
    var port:=_group(body,label,pos)
    port.rotation_degrees.y=180.0 if front else 0.0
    var ring_sides:int=8 if lod==8 else 12
    _part(port,"Lip",_loft([
        Vector4(-0.055,0.0,0.109,0.109),Vector4(0.030,0.0,0.132,0.132),
        Vector4(0.065,0.0,0.128,0.128),Vector4(0.065,0.0,0.085,0.085),
        Vector4(0.010,0.0,0.081,0.081)
    ],ring_sides,1.0,2),steel)
    _cyl(port,"Recess",0.078,0.006,Vector3(0,0,0.012),trim,ring_sides,Vector3(90,0,0))

static func _wheel_stations(radius:float,width:float)->Array[Vector4]:
    var half:float=width*0.5
    return [
        Vector4(-half,0.0,radius*0.83,radius*0.83),
        Vector4(-half*0.70,0.0,radius,radius),
        Vector4(half*0.70,0.0,radius,radius),
        Vector4(half,0.0,radius*0.83,radius*0.83)
    ]

static func _wheel(body:Node3D,label:String,radius:float,width:float,pos:Vector3,rubber:StandardMaterial3D,lod:int,sides:int)->void:
    if lod==6:
        _cyl(body,label,radius,width,pos,rubber,sides,Vector3(0,0,90))
        return
    var ring_sides:int=8 if lod==8 else 12
    var profile:=_loft(_wheel_stations(radius,width),ring_sides,1.0)
    if lod==13:profile=_hero_tire_mesh(profile,radius,width)
    _part(body,label,profile,rubber,pos,Vector3(0,90,0))

static func build(faction:int=-1,detail:int=8)->Node3D:
    if faction< -1 or faction>=8:return null
    var lod:int=6 if detail<=6 else (13 if detail>=13 else 8)
    var sides:int=8 if lod==6 else (16 if lod==13 else 12)
    var root:=Node3D.new()
    root.name="Modelo3D_A06"
    root.set_meta(FLAG,true)
    root.set_meta("a06_lod",lod)
    var skin:=_material(HERO_SKIN_COLOR,0.34,0.59)
    if lod==13:
        skin.albedo_texture=_skin()
        skin.roughness=1.0
        skin.roughness_texture=_skin_roughness()
        skin.roughness_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_RED
    var trim:=_material(Color("#303d45"),0.35,0.69)
    var glass:=_material(Color("#254b60"),0.21,0.19)
    var steel:=_material(Color("#a4b0b7"),0.63,0.40)
    var rubber:=_material(Color("#20272c"),0.05,0.91)
    var tire:=rubber
    if lod==13:
        _prepare_tire_finish()
        tire=_material(Color.WHITE,0.03,1.0)
        tire.albedo_texture=_tire_albedo
        tire.roughness_texture=_tire_roughness
        tire.roughness_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_RED
        tire.texture_repeat=true
    var paint:=_material(_enamel(faction),0.23,0.56)
    var livery:=_material(_enamel(faction),0.23,0.56) if lod>=8 else paint
    var smoke:=_material(Color("#41474a"),0.0,1.0)
    var heat:=_material(Color("#f48328"),0.0,0.71)
    heat.emission_enabled=true
    heat.emission=Color("#ff6c23")
    heat.emission_energy_multiplier=1.3
    root.set_meta(PAINT,paint)
    root.set_meta(LIVERY,livery)
    var body:=_group(root,"Airframe")
    _part(body,"CargoMonocoque",_loft(HULL,sides,0.60,4),skin)
    _part(body,"CockpitVisor",_loft(CANOPY,sides,0.78),glass)
    _part(body,"CockpitDivider",_loft(CANOPY_DIVIDER,4,0.60),trim)
    if lod==13:
        # Rounded lower radome transitions into the monocoque, never into
        # the rotor or cargo aperture. The aft station is inside the hull.
        _part(body,"NoseRadome",_loft([
            Vector4(-1.69,0.87,0.12,0.11),Vector4(-1.61,0.89,0.23,0.17),
            Vector4(-1.46,0.93,0.33,0.22),Vector4(-1.38,0.94,0.34,0.22)
        ],12,0.78),trim)
        var service:=_material(Color.WHITE,0.28,0.65)
        service.albedo_texture=_service_finish()
        for side in [-1,1]:
            _part(body,"AftServiceHatch_%d"%side,_panel(side,1.02,0.66,0.23,0.24,sides),service)
            _part(body,"ForwardServiceHatch_%d"%side,_panel(side,0.91,-0.86,0.18,0.23,sides),service)
    _part(body,"TailBoom",_loft([
        Vector4(0.65,1.52,0.26,0.20),Vector4(1.14,1.52,0.23,0.17),
        Vector4(2.05,1.55,0.14,0.12),Vector4(2.70,1.64,0.12,0.11)
    ],sides),skin)
    # Swept closed airfoils, not slabs. The fin root joins the tail boom
    # and retains the tail rotor support.
    _part(body,"TailFin",_loft([
        Vector4(0.00,0.02,0.09,0.20),Vector4(0.14,0.0,0.09,0.23),
        Vector4(0.48,-0.08,0.065,0.18),Vector4(0.64,-0.12,0.04,0.11)
    ],sides,0.72),paint,Vector3(0,1.52,2.45),Vector3(-90,0,0))
    _part(body,"Stabilizer",_loft([
        Vector4(-0.61,0.0,0.07,0.025),Vector4(-0.43,0.0,0.14,0.038),
        Vector4(0.0,0.0,0.18,0.042),Vector4(0.43,0.0,0.14,0.038),
        Vector4(0.61,0.0,0.07,0.025)
    ],sides,0.78),skin,Vector3(0,1.48,2.01),Vector3(0,90,0))
    var ramp:=_group(body,"CargoRamp",Vector3(0,0.69,1.10))
    _box(ramp,"RampShell",Vector3(0.76,0.62,0.08),Vector3(0,0.31,0),skin if lod==13 else paint)
    _box(ramp,"RampTread",Vector3(0.66,0.52,0.025),Vector3(0,0.31,-0.047),trim)
    # Nested rigid stages extend after the door swings clear. Their
    # different widths/depths provide a visible guide and continuous path.
    _box(ramp,"ExtensionFirst",Vector3(0.64,0.52,0.030),Vector3(0,0.36,-0.067),steel)
    _box(ramp,"ExtensionSecond",Vector3(0.56,0.52,0.030),Vector3(0,0.36,-0.090),trim)
    for side in [-1,1]:
        _box(ramp,"Guide_%d"%side,Vector3(0.045,0.60,0.065),Vector3(float(side)*0.35,0.31,-0.045),steel)
        _cyl(body,"RampHinge_%d"%side,0.052,0.13,Vector3(float(side)*0.32,0.69,1.075),steel,sides,Vector3(0,0,90))
    if lod==13:
        # Exterior ribs remain attached to the moving door, and do not
        # project into the telescoping tread on the opposite side.
        for side in [-1,1]:
            var s:float=float(side)
            _box(ramp,"OuterRib_%d"%side,Vector3(0.045,0.51,0.035),Vector3(s*0.29,0.31,0.045),trim)
            _box(ramp,"LiveryStrip_%d"%side,Vector3(0.062,0.44,0.016),Vector3(s*0.20,0.31,0.044),paint)
        _box(ramp,"LatchHousing",Vector3(0.19,0.07,0.045),Vector3(0,0.53,0.047),trim)
        _box(ramp,"LatchHandle",Vector3(0.10,0.025,0.022),Vector3(0,0.53,0.073),steel)
        for i in range(3):
            _box(ramp,"GuideStop_%d"%i,Vector3(0.027,0.032,0.025),Vector3(0.35,0.16+float(i)*0.14,-0.087),trim)
    # One continuous cargo floor from the rear lip to a closed forward
    # bulkhead. Seats are real sealed geometry within the cavity, not decals.
    var interior:=_group(body,"CargoInterior")
    _box(interior,"CargoFloor",Vector3(0.66,0.035,1.52),Vector3(0,0.70,0.28),trim)
    for side in [-1,1]:
        var s:float=float(side)
        var bench:=_group(interior,"Bench_%d"%side)
        _box(bench,"Seat",Vector3(0.15,0.06,1.12),Vector3(s*0.25,0.80,0.20),rubber)
        _box(bench,"Backrest",Vector3(0.035,0.24,1.10),Vector3(s*0.32,0.94,0.20),rubber)
        for z in [-0.26,0.62]:
            var key:int=roundi(z*100)
            _box(bench,"FloorPost_%d"%key,Vector3(0.045,0.07,0.055),Vector3(s*0.23,0.745,z),steel)
            _box(bench,"WallMount_%d"%key,Vector3(0.09,0.17,0.04),Vector3(s*0.35,0.93,z),steel)
    if lod==13:
        for z in [-0.33,0.02,0.37,0.72]:
            _box(interior,"FloorTrack_%d"%roundi(z*100),Vector3(0.18,0.009,0.025),Vector3(0,0.722,z),steel)
    for side in [-1,1]:
        var s:float=float(side)
        _part(body,"EnginePod_%d"%side,_loft([
            Vector4(-0.42,1.55,0.12,0.12),Vector4(-0.18,1.62,0.22,0.20),
            Vector4(0.64,1.62,0.21,0.18),Vector4(0.89,1.60,0.13,0.12)
        ],sides),skin,Vector3(s*0.35,0,0))
        _engine_port(body,"Intake_%d"%side,Vector3(s*0.35,1.55,-0.45),true,steel,trim,lod,sides)
        _engine_port(body,"Exhaust_%d"%side,Vector3(s*0.35,1.60,0.90),false,steel,trim,lod,sides)
        _part(body,"FactionPanel_%d"%side,_panel(side,1.00,-0.08,0.26,0.69,sides),livery)
        for j in range(2):
            _part(body,"CabinWindow_%d_%d"%[side,j],_panel(side,1.30,-0.34+float(j)*0.39,0.19,0.26,sides),glass)
        _part(body,"WheelSponson_%d"%side,_loft([
            Vector4(-0.14,0.64,0.08,0.08),Vector4(0.07,0.62,0.22,0.15),
            Vector4(0.65,0.62,0.21,0.14),Vector4(0.83,0.65,0.07,0.07)
        ],sides),skin,Vector3(s*0.58,0,0))
        if lod==13:
            # Two overlapping shock stages: retain the original wheel and
            # mounting axes, with distinct sleeve and polished piston.
            _cyl(body,"MainGearStrut_%d"%side,0.045,0.27,Vector3(s*0.76,0.30,0.43),steel,8)
            _cyl(body,"MainGearSleeve_%d"%side,0.075,0.204,Vector3(s*0.76,0.443,0.43),trim,8)
        else:
            _cyl(body,"MainGearStrut_%d"%side,0.055,0.39,Vector3(s*0.76,0.35,0.43),steel,sides)
        _wheel(body,"MainWheel_%d"%side,0.19,0.16,Vector3(s*0.80,0.19,0.43),tire,lod,sides)
        _cyl(body,"MainHub_%d"%side,0.085,0.025,Vector3(s*0.89,0.19,0.43),steel,sides,Vector3(0,0,90))
        if lod>=8:
            _box(body,"ServiceStep_%d"%side,Vector3(0.23,0.045,0.52),Vector3(s*0.76,0.51,-0.55),trim)
            for step_z in [-0.73,-0.37]:
                _box(body,"StepBrace_%d_%d"%[side,roundi(step_z*100)],Vector3(0.46,0.055,0.065),Vector3(s*0.54,0.58,step_z),steel,Vector3(0,0,-s*17.0))
            _part(body,"SideRail_%d"%side,_panel(side,0.79,-0.06,0.038,0.59,sides),steel)
        if lod==13:
            for bolt in range(5):
                var angle:float=TAU*float(bolt)/5.0
                _box(body,"HubBolt_%d_%d"%[side,bolt],Vector3(0.018,0.026,0.026),Vector3(s*0.908,0.19+0.055*cos(angle),0.43+0.055*sin(angle)),trim)
            for j in range(4):
                _box(body,"CoolingLouver_%d_%d"%[side,j],Vector3(0.035,0.085,0.024),Vector3(s*0.55,1.65,0.10+float(j)*0.10),trim)
            var light_color:Color=Color("#c83c3c") if side<0 else Color("#32a86a")
            var light_mat:=_material(light_color,0.05,0.36)
            light_mat.emission_enabled=true
            light_mat.emission=light_color
            light_mat.emission_energy_multiplier=0.55
            _box(body,"PositionLight_%d"%side,Vector3(0.055,0.06,0.10),Vector3(s*0.79,0.69,0.52),light_mat)
    if lod==13:
        _cyl(body,"NoseStrut",0.044,0.295,Vector3(0,0.2825,-1.13),steel,8)
        _cyl(body,"NoseGearSleeve",0.078,0.235,Vector3(0,0.4675,-1.13),trim,8)
        _cyl(body,"NoseAxle",0.046,0.264,Vector3(0,0.15,-1.13),steel,8,Vector3(0,0,90))
    else:
        _cyl(body,"NoseStrut",0.06,0.45,Vector3(0,0.36,-1.13),steel,sides)
    for side in [-1,1]:
        _wheel(body,"NoseWheel_%d"%side,0.15,0.105,Vector3(float(side)*0.075,0.15,-1.13),tire,lod,sides)
        if lod==13:
            _cyl(body,"NoseHub_%d"%side,0.070,0.022,Vector3(float(side)*0.133,0.15,-1.13),steel,8,Vector3(0,0,90))
    _part(body,"TransmissionFairing",_loft([
        Vector4(-0.32,1.62,0.12,0.11),Vector4(-0.16,1.68,0.29,0.17),
        Vector4(0.20,1.68,0.28,0.18),Vector4(0.40,1.61,0.16,0.10)
    ],sides),skin)
    _cyl(body,"RotorMast",0.13,0.26,Vector3(0,1.92,-0.03),steel,sides)
    var rotor:=_group(body,"MainRotor",Vector3(0,2.08,-0.03))
    if lod==13:
        # Bevelled central housing inside the original swept envelope.
        # The inset steel retaining cap is seated in its top face.
        _part(rotor,"Hub",_loft([
            Vector4(-0.06,0.0,0.17,0.17),Vector4(-0.025,0.0,0.25,0.25),
            Vector4(0.025,0.0,0.25,0.25),Vector4(0.049,0.0,0.17,0.17)
        ],8,1.0),trim,Vector3.ZERO,Vector3(-90,0,0))
        _cyl(rotor,"HubRetainer",0.135,0.022,Vector3(0,0.049,0),steel,8)
    else:
        _cyl(rotor,"Hub",0.25,0.12,Vector3.ZERO,trim,sides)
    for blade in range(4):
        var arm:=_group(rotor,"Blade_%d"%blade)
        arm.rotation_degrees.y=float(blade)*90.0
        _box(arm,"Grip",Vector3(0.19,0.085,0.47),Vector3(0,0,-0.28),steel)
        if lod==13:
            # Each root cap follows its own blade through spin and damage.
            _box(arm,"GripRetainer",Vector3(0.136,0.026,0.24),Vector3(0,0.040,-0.30),trim)
        _part(arm,"Airfoil",_loft([
            Vector4(-2.12,0.0,0.095,0.018),Vector4(-1.96,0.0,0.15,0.025),
            Vector4(-0.51,0.0,0.15,0.028),Vector4(-0.43,0.0,0.09,0.025)
        ],8,0.60),trim)
        _box(arm,"TipMark",Vector3(0.19,0.018,0.12),Vector3(0,0.024,-1.98),paint)
    _cyl(body,"TailMast",0.10,0.20,Vector3(0.12,1.83,2.60),steel,sides,Vector3(0,0,90))
    var tail:=_group(body,"TailRotor",Vector3(0.25,1.83,2.60))
    _cyl(tail,"Hub",0.12,0.075,Vector3.ZERO,steel,sides,Vector3(0,0,90))
    for blade in range(3):
        var arm:=_group(tail,"Blade_%d"%blade)
        arm.rotation_degrees.x=float(blade)*120.0
        _box(arm,"Airfoil",Vector3(0.04,0.11,0.48),Vector3(0,0,-0.25),trim)
    var fx:=_group(body,"Effects")
    _part(fx,"Smoke",_loft([Vector4(-0.20,0,0.10,0.10),Vector4(0,0.12,0.20,0.17),Vector4(0.26,0.27,0.07,0.08)],8),smoke,Vector3(0.45,1.83,0.54))
    _part(fx,"Fire",_loft([Vector4(-0.14,0,0.10,0.09),Vector4(0,0.12,0.17,0.13),Vector4(0.25,0.26,0.035,0.04)],8),heat,Vector3(0.38,1.72,0.52))
    _part(fx,"Scorch",_panel(1,0.77,0.44,0.16,0.22,sides),rubber)
    _part(fx,"Impact",_loft([Vector4(-0.1,0,0.07,0.07),Vector4(0,0,0.16,0.14),Vector4(0.1,0,0.06,0.06)],8),heat,Vector3(-0.70,1.02,0.23))
    if lod==13:
        # Closed, overlapping plume lobes, attached to the existing damage
        # channel: visibility, scale and repair are inherited, not duplicated.
        var plume:=fx.get_node("Smoke") as Node3D
        _part(plume,"PlumeLobeA",_loft([
            Vector4(-0.09,0,0.055,0.055),Vector4(0,0.06,0.12,0.11),Vector4(0.12,0.12,0.055,0.055)
        ],8),smoke,Vector3(-0.10,0.11,0.08))
        _part(plume,"PlumeLobeB",_loft([
            Vector4(-0.08,0,0.05,0.05),Vector4(0,0.05,0.11,0.09),Vector4(0.10,0.10,0.05,0.05)
        ],8),smoke,Vector3(0.09,0.15,0.13))
    repaint(root,faction)
    pose(root,"idle",0.0,0)
    return root

static func repaint(root:Node3D,faction:int)->bool:
    if not is_instance_valid(root) or not root.has_meta(FLAG) or faction< -1 or faction>=8:return false
    var paint:=root.get_meta(PAINT,null) as StandardMaterial3D
    if paint==null:return false
    var livery:=root.get_meta(LIVERY,null) as StandardMaterial3D
    if livery==null:return false
    paint.albedo_color=_enamel(faction)
    if livery!=paint:
        livery.albedo_texture=_livery(faction)
        livery.albedo_color=Color.WHITE if livery.albedo_texture!=null else _enamel(faction)
    root.set_meta("a06_faction",faction)
    return true

static func pose(root:Node3D,action:String,progress:float,damage:int=0)->bool:
    if not is_instance_valid(root) or not root.has_meta(FLAG) or not ACTIONS.has(action) or not is_finite(progress) or damage<0 or damage>4:return false
    var t:float=clampf(progress,0.0,1.0)
    var wave:float=sin(PI*t)
    var wreck:bool=damage==4 or action=="destroy"
    var flying:bool=action in ["move","hover","land"] and not wreck
    var body:=root.get_node("Airframe") as Node3D
    body.position=Vector3(0,0.20*wave if flying else 0.0,0)
    body.rotation=Vector3(-0.12*wave if action=="move" and not wreck else 0.0,0,0.05*wave if action=="impact" and not wreck else 0.0)
    if action=="land" and not wreck:
        body.position.y=0.22*(1.0-t)
    if wreck:
        var fall:float=t if action=="destroy" else 1.0
        body.position.y=lerpf(0.24,0.10,fall)
        body.rotation.z=0.22*fall
    var hero:bool=int(root.get_meta("a06_lod",0))==13
    if hero:
        var skin:StandardMaterial3D=(body.get_node("CargoMonocoque") as MeshInstance3D).material_override as StandardMaterial3D
        var darkening:float=0.0 if damage==0 and not wreck else (0.46 if wreck else float(damage)*0.075)
        skin.albedo_color=HERO_SKIN_COLOR.darkened(darkening)
        if wreck:
            var fall:float=t if action=="destroy" else 1.0
            body.rotation.z=0.34*fall
            body.position.y=maxf(0.24*(1.0-fall),_hero_wheel_ground_offset(body))
    var main:=body.get_node("MainRotor") as Node3D
    var tail:=body.get_node("TailRotor") as Node3D
    if hero:
        (main.get_node("Blade_1") as Node3D).rotation.x=0.18 if wreck else 0.0
    main.rotation.y=TAU*5.0*t if flying else 0.0
    tail.rotation.x=TAU*9.0*t if flying else 0.0
    (main.get_node("Blade_2") as Node3D).visible=not wreck
    (tail.get_node("Blade_1") as Node3D).visible=not wreck
    var ramp:=body.get_node("CargoRamp") as Node3D
    _ramp_pose(ramp,wave if action in ["load","unload"] and not wreck else 0.0)
    var fx:=body.get_node("Effects") as Node3D
    (fx.get_node("Scorch") as Node3D).visible=damage>=1 or wreck
    (fx.get_node("Smoke") as Node3D).visible=damage>=2 or wreck
    (fx.get_node("Fire") as Node3D).visible=damage>=3 or wreck
    (fx.get_node("Impact") as Node3D).visible=action=="impact" and t>0.10 and t<0.75 and not wreck
    root.set_meta("a06_damage",4 if wreck else damage)
    animate_damage(root,t)
    return true

## Use actual wheel mesh vertices, not an arbitrary floating wreck height.
## The body is relative to the unscaled model root; no scene-tree transform
## is required, so the same path is valid in factory and Studio tests.
static func _hero_wheel_ground_offset(body:Node3D)->float:
    var lowest:float=INF
    for label in ["MainWheel_-1","MainWheel_1","NoseWheel_-1","NoseWheel_1"]:
        var wheel:=body.get_node(label) as MeshInstance3D
        for vertex in wheel.mesh.get_faces():
            lowest=minf(lowest,(body.basis*(wheel.transform*vertex)).y)
    return maxf(0.0,-lowest)

static func _ramp_pose(ramp:Node3D,fraction:float)->void:
    var f:float=clampf(fraction,0.0,1.0)
    var travel:float=smoothstep(0.55,1.0,f)
    ramp.rotation.x=RAMP_ANGLE*f
    var first:=ramp.get_node("ExtensionFirst") as Node3D
    var second:=ramp.get_node("ExtensionSecond") as Node3D
    first.position.y=0.36+RAMP_FIRST_TRAVEL*travel
    second.position.y=0.36+RAMP_SECOND_TRAVEL*travel

static func animate_damage(root:Node3D,t:float)->void:
    if not is_instance_valid(root) or not root.has_meta(FLAG) or not is_finite(t):return
    var fx:=root.get_node("Airframe/Effects") as Node3D
    var plume:=fx.get_node("Smoke") as Node3D
    var flame:=fx.get_node("Fire") as Node3D
    var hero:bool=int(root.get_meta("a06_lod",0))==13
    var stage:int=int(root.get_meta("a06_damage",0))
    var smoke_size:float=(1.0+0.30*float(maxi(0,stage-2))) if hero else 1.0
    var fire_size:float=(1.0+0.35*float(maxi(0,stage-3))) if hero else 1.0
    plume.scale=Vector3.ONE*smoke_size*(1.0+0.14*sin(TAU*t)) if plume.visible else Vector3.ONE
    flame.scale=Vector3.ONE*fire_size*(1.0+0.09*sin(TAU*2.0*t)) if flame.visible else Vector3.ONE
    if hero:
        plume.rotation.x=-0.42 if plume.visible else 0.0
        flame.rotation.x=-0.24 if flame.visible else 0.0
