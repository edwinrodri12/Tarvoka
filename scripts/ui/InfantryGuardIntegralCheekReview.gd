extends RefCounted
class_name TarvokaInfantryGuardIntegralCheekReview

# Candidate only for the reversible integral inspection. Six vertically
# shaped rings smooth the armor shoulders, with exact original extrema.
# Separate mirrored cheek atlas, shared material across both plates.
const Rounded=preload("res://scripts/ui/InfantryGuardRoundedMaskReview.gd")
const Mask=preload("res://scripts/ui/InfantryGuardLowerMaskReview.gd")
const Relief=preload("res://scripts/ui/InfantryGuardMaskReliefReview.gd")
const TRIANGLES:int=192
const PROFILE:Array[Vector4]=[
    Vector4(-1.0,.42,-.17,-.18),Vector4(-.65,.78,-.12,-.10),
    Vector4(.10,1.0,0.0,0.0),Vector4(.42,.94,.045,.025),
    Vector4(.72,.81,.08,.06),Vector4(1.0,.50,.08,.12)
]

static func _point(bounds:AABB,side:int,row:int,index:int)->Vector3:
    var p:Vector4=PROFILE[row]
    var o:Vector2=Rounded._outline(index)
    return bounds.get_center()+bounds.size*.5*Vector3((o.x*p.y+p.z)*float(side),p.x,o.y*p.y+p.w)

static func _cap(bounds:AABB,side:int,row:int)->Vector3:
    var p:Vector4=PROFILE[row]
    return bounds.get_center()+bounds.size*.5*Vector3(p.z*float(side),p.x,p.w)

static func plate(bounds:AABB,side:int)->ArrayMesh:
    # Every intermediate ring must remain inside the source envelope.
    for p in PROFILE:
        if p.y+absf(p.z)>1.0 or p.y+absf(p.w)>1.0:return null
    var source:ArrayMesh=Mask.plate(bounds,side)
    if source==null:return null
    var faces:=PackedVector3Array()
    var center:Vector3=bounds.get_center()
    for row in range(PROFILE.size()-1):
        for index in range(Rounded.SEGMENTS):
            var a:Vector3=_point(bounds,side,row,index)
            var b:Vector3=_point(bounds,side,row,index+1)
            var c:Vector3=_point(bounds,side,row+1,index+1)
            var d:Vector3=_point(bounds,side,row+1,index)
            Rounded._emit(faces,a,b,c,center)
            Rounded._emit(faces,a,c,d,center)
    var wall:int=faces.size()
    for row in [0,PROFILE.size()-1]:
        for index in range(Rounded.SEGMENTS):
            Rounded._emit(faces,_cap(bounds,side,row),_point(bounds,side,row,index),_point(bounds,side,row,index+1),center)
    var solid:ArrayMesh=Rounded.shaded_profile(source,faces,wall,bounds,TRIANGLES)
    if solid==null:return null
    # The same validated tangent-space UV construction applies to this
    # 192-triangle sealed profile. Side/cap island stays relief-free.
    return Relief.mesh_with_uv(solid)

static func _height(uv:Vector2)->float:
    var p:=Vector2((uv.x-.08)/.60,(uv.y-.08)/.84)
    if p.x<0.0 or p.x>1.0 or p.y<0.0 or p.y>1.0:return 0.0
    # Restrained recessed gasket and two circular fasteners; not holes.
    var rim:float=absf(Relief._distance(p,Vector2(.5,.52),Vector2(.34,.34),.125))
    var seam:float=1.0-smoothstep(.008,.035,rim)
    var bolts:float=1.0-smoothstep(.035,.065,minf(p.distance_to(Vector2(.5,.28)),p.distance_to(Vector2(.5,.76))))
    return -maxf(.005*seam,.008*bolts)

static func coat(source:StandardMaterial3D)->StandardMaterial3D:
    if source==null or source.normal_enabled or source.albedo_texture!=null or source.roughness_texture!=null:return null
    var size:Vector2i=Relief.TEX_SIZE
    var albedo:=Image.create(size.x,size.y,false,Image.FORMAT_RGB8)
    var rough:=Image.create(size.x,size.y,false,Image.FORMAT_RGB8)
    var normal:=Image.create(size.x,size.y,false,Image.FORMAT_RGB8)
    var step:=Vector2(1.0/float(size.x),1.0/float(size.y))
    var stride:int=size.x+2
    var heights:=PackedFloat64Array()
    heights.resize(stride*(size.y+2))
    for y in range(-1,size.y+1):
        for x in range(-1,size.x+1):
            heights[(y+1)*stride+x+1]=_height(Vector2((float(x)+.5)*step.x,(float(y)+.5)*step.y))
    for y in range(size.y):
        for x in range(size.x):
            var k:int=(y+1)*stride+x+1
            var depth:float=clampf(-heights[k]/.008,0.0,1.0)
            var tone:float=lerpf(1.0,.60,depth)
            var gloss:float=lerpf(source.roughness,minf(1.0,source.roughness+.10),depth)
            var dx:float=(heights[k+1]-heights[k-1])/(2.0*step.x)
            var dy:float=(heights[k+stride]-heights[k-stride])/(2.0*step.y)
            var n:=Vector3(-dx*.45,-dy*.45,1.0).normalized()
            albedo.set_pixel(x,y,Color(tone,tone,tone,1))
            rough.set_pixel(x,y,Color(gloss,gloss,gloss,1))
            normal.set_pixel(x,y,Color(n.x*.5+.5,n.y*.5+.5,n.z*.5+.5,1))
    if albedo.generate_mipmaps()!=OK or rough.generate_mipmaps()!=OK or normal.generate_mipmaps(true)!=OK:return null
    var m:StandardMaterial3D=source.duplicate() as StandardMaterial3D
    if m==null:return null
    m.albedo_texture=ImageTexture.create_from_image(albedo)
    m.roughness=1.0
    m.roughness_texture=ImageTexture.create_from_image(rough)
    m.roughness_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_RED
    m.normal_enabled=true
    m.normal_scale=1.0
    m.normal_texture=ImageTexture.create_from_image(normal)
    return m
