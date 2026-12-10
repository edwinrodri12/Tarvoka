extends RefCounted
class_name TarvokaInfantryGuardMaskReliefReview

# Optional PBR inspection candidate. Etched panel channels use a generated
# tangent-space normal map, albedo and roughness. Actual mesh geometry,
# rig, silhouette and contact remain exactly the certified continuous mask.
const Continuous=preload("res://scripts/ui/InfantryGuardContinuousMaskReview.gd")
const Rounded=preload("res://scripts/ui/InfantryGuardRoundedMaskReview.gd")
const Surface=preload("res://scripts/ui/InfantryGuardMaskSurfaceReview.gd")
const Jaw=preload("res://scripts/ui/InfantryGuardJawReview.gd")
const Head=preload("res://scripts/ui/InfantryGuardHeadComparison.gd")
const FLAG:String="tarvoka_guard_mask_relief_review"
const BANK:String=FLAG+"_bank"
const TEX_SIZE:Vector2i=Vector2i(128,64)

static func _distance(p:Vector2,center:Vector2,half:Vector2,r:float)->float:
    var q:Vector2=(p-center).abs()-half+Vector2.ONE*r
    return q.max(Vector2.ZERO).length()+minf(maxf(q.x,q.y),0.0)-r

static func _slot(p:Vector2)->float:
    # Two restrained, rounded machined channels, not cut-through holes.
    var d:float=minf(_distance(p,Vector2(.5,.37),Vector2(.22,.045),.026),
        _distance(p,Vector2(.5,.55),Vector2(.18,.042),.024))
    return 1.0-smoothstep(-.015,.018,d)

# Restrained manufactured detail within the front atlas island only.
# Shallow gasket line and two recessed circular mounting seats, never holes.
static func _seam(p:Vector2)->float:
    var edge:float=absf(_distance(p,Vector2(.5,.5),Vector2(.39,.37),.105))
    return 1.0-smoothstep(.007,.024,edge)

static func _mount(p:Vector2)->float:
    var radius:float=minf(p.distance_to(Vector2(.19,.64)),p.distance_to(Vector2(.81,.64)))
    return 1.0-smoothstep(.025,.052,radius)

static func _height(uv:Vector2)->float:
    var p:=Vector2((uv.x-.08)/.60,(uv.y-.08)/.84)
    if p.x<0.0 or p.x>1.0 or p.y<0.0 or p.y>1.0:
        return 0.0
    return -maxf(.018*_slot(p),maxf(.0045*_seam(p),.009*_mount(p)))

# One padded height grid supplies the exact five samples for each texel.
# 128x64 power-of-two dimensions make every centre and neighbour UV
# binary-exact; Float64 storage preserves the scalar height calculation.
static func _height_grid(step:Vector2)->PackedFloat64Array:
    var stride:int=TEX_SIZE.x+2
    var heights:=PackedFloat64Array()
    heights.resize(stride*(TEX_SIZE.y+2))
    for y in range(-1,TEX_SIZE.y+1):
        for x in range(-1,TEX_SIZE.x+1):
            var uv:=Vector2((float(x)+.5)*step.x,(float(y)+.5)*step.y)
            heights[(y+1)*stride+x+1]=_height(uv)
    return heights

static func _coat(source:StandardMaterial3D)->StandardMaterial3D:
    if source==null or source.normal_enabled or source.albedo_texture!=null or source.roughness_texture!=null or source.vertex_color_use_as_albedo:
        return null
    var albedo:=Image.create(TEX_SIZE.x,TEX_SIZE.y,false,Image.FORMAT_RGB8)
    var rough:=Image.create(TEX_SIZE.x,TEX_SIZE.y,false,Image.FORMAT_RGB8)
    var normal:=Image.create(TEX_SIZE.x,TEX_SIZE.y,false,Image.FORMAT_RGB8)
    var step:=Vector2(1.0/float(TEX_SIZE.x),1.0/float(TEX_SIZE.y))
    var stride:int=TEX_SIZE.x+2
    var heights:PackedFloat64Array=_height_grid(step)
    for y in range(TEX_SIZE.y):
        for x in range(TEX_SIZE.x):
            var index:int=(y+1)*stride+x+1
            var depth:float=clampf(-heights[index]/.018,0.0,1.0)
            var tone:float=lerpf(1.0,.42,depth)
            var gloss:float=lerpf(source.roughness,minf(1.0,source.roughness+.12),depth)
            var dx:float=(heights[index+1]-heights[index-1])/(2.0*step.x)
            var dy:float=(heights[index+stride]-heights[index-stride])/(2.0*step.y)
            var n:=Vector3(-dx*.45,-dy*.45,1.0).normalized()
            albedo.set_pixel(x,y,Color(tone,tone,tone,1))
            rough.set_pixel(x,y,Color(gloss,gloss,gloss,1))
            normal.set_pixel(x,y,Color(n.x*.5+.5,n.y*.5+.5,n.z*.5+.5,1))
    if albedo.generate_mipmaps()!=OK or rough.generate_mipmaps()!=OK or normal.generate_mipmaps(true)!=OK:
        return null
    var material:StandardMaterial3D=source.duplicate() as StandardMaterial3D
    if material==null:return null
    material.albedo_texture=ImageTexture.create_from_image(albedo)
    material.roughness=1.0
    material.roughness_texture=ImageTexture.create_from_image(rough)
    material.roughness_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_RED
    material.normal_enabled=true
    material.normal_scale=1.0
    material.normal_texture=ImageTexture.create_from_image(normal)
    return material

static func _front_uv(p:Vector3,bounds:AABB)->Vector2:
    var relative:Vector3=(p-bounds.position)/bounds.size
    return Vector2(.08+.60*relative.x,.08+.84*(1.0-relative.y))

static func mesh_with_uv(source:ArrayMesh)->ArrayMesh:
    if source==null or source.get_surface_count()!=1 or source.get_blend_shape_count()!=0 or source.get_faces().size()!=Continuous.TRIANGLES*3 or source.surface_get_primitive_type(0)!=Mesh.PRIMITIVE_TRIANGLES:
        return null
    if (source.surface_get_format(0)&(Mesh.ARRAY_FORMAT_INDEX|Mesh.ARRAY_FORMAT_TEX_UV|Mesh.ARRAY_FORMAT_TEX_UV2))!=0:
        return null
    var arrays:Array=source.surface_get_arrays(0)
    var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
    var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
    if vertices.size()!=Continuous.TRIANGLES*3 or normals.size()!=vertices.size():
        return null
    var bounds:AABB=source.get_aabb()
    if not bounds.position.is_finite() or not bounds.size.is_finite() or minf(bounds.size.x,minf(bounds.size.y,bounds.size.z))<=0.0:return null
    var uv:=PackedVector2Array()
    var tangents:=PackedFloat32Array()
    uv.resize(vertices.size())
    tangents.resize(vertices.size()*4)
    var front:int=0
    for i in range(0,vertices.size(),3):
        var e1:Vector3=vertices[i+1]-vertices[i]
        var e2:Vector3=vertices[i+2]-vertices[i]
        var face:Vector3=e2.cross(e1).normalized()
        if face.z<-.42:
            front+=1
            for j in range(3):uv[i+j]=_front_uv(vertices[i+j],bounds)
        else:
            # Flat atlas island: no relief behind or on the side/caps.
            uv[i]=Vector2(.82,.25)
            uv[i+1]=Vector2(.94,.25)
            uv[i+2]=Vector2(.82,.45)
        var a:Vector2=uv[i+1]-uv[i]
        var b:Vector2=uv[i+2]-uv[i]
        var det:float=a.cross(b)
        if not is_finite(det) or absf(det)<1e-9:return null
        var raw:Vector3=(e1*b.y-e2*a.y)/det
        var bitangent:Vector3=(e2*a.x-e1*b.x)/det
        for j in range(3):
            var k:int=i+j
            var n:Vector3=normals[k]
            var t:Vector3=(raw-n*raw.dot(n)).normalized()
            if not t.is_finite() or absf(t.length()-1.0)>.0001 or absf(n.dot(t))>.0001:return null
            tangents[4*k]=t.x
            tangents[4*k+1]=t.y
            tangents[4*k+2]=t.z
            tangents[4*k+3]=1.0 if n.cross(t).dot(bitangent)>=0.0 else -1.0
    if front<12:return null
    arrays[Mesh.ARRAY_TEX_UV]=uv
    arrays[Mesh.ARRAY_TANGENT]=tangents
    var mesh:=ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    mesh.surface_set_material(0,source.surface_get_material(0))
    mesh.surface_set_name(0,source.surface_get_name(0))
    var output:Array=mesh.surface_get_arrays(0)
    if mesh.get_aabb()!=source.get_aabb() or mesh.get_faces()!=source.get_faces() or output[Mesh.ARRAY_VERTEX]!=vertices or not Surface._basis_valid(output):return null
    var decoded:PackedVector3Array=output[Mesh.ARRAY_NORMAL]
    for i in range(decoded.size()):
        if decoded[i].dot(normals[i])<.99999:return null
    return mesh

static func select(actor:Node3D,enabled:bool)->bool:
    if not Head.eligible(actor) or not actor.has_meta(Continuous.FLAG) or not actor.has_meta(Rounded.FLAG) or actor.has_meta(Surface.FLAG):return false
    var head:Node3D=actor.find_child("CabezaRig",true,false) as Node3D
    if not is_instance_valid(head):return false
    var part:MeshInstance3D=head.get_node_or_null(NodePath(Jaw.CHIN)) as MeshInstance3D
    if not Head._opaque(part,head) or not part.visible or not part.mesh is ArrayMesh:return false
    var active:bool=actor.has_meta(FLAG)
    var bank:Dictionary={}
    if actor.has_meta(BANK):
        var value:Variant=actor.get_meta(BANK)
        if not value is Dictionary:return false
        bank=value
    elif active:return false
    else:
        if not enabled:return true
        var original:StandardMaterial3D=part.material_override as StandardMaterial3D
        var mesh:ArrayMesh=mesh_with_uv(part.mesh as ArrayMesh)
        var material:StandardMaterial3D=_coat(original)
        if mesh==null or material==null:return false
        bank={"id":part.get_instance_id(),"mesh":part.mesh,"material":original,"next_mesh":mesh,"next_material":material,"transform":part.transform}
    var old:ArrayMesh=bank.get("mesh") as ArrayMesh
    var next:ArrayMesh=bank.get("next_mesh") as ArrayMesh
    var old_mat:StandardMaterial3D=bank.get("material") as StandardMaterial3D
    var next_mat:StandardMaterial3D=bank.get("next_material") as StandardMaterial3D
    if old==null or next==null or old_mat==null or next_mat==null or old==next or old_mat==next_mat or old.get_aabb()!=next.get_aabb() or old.get_faces()!=next.get_faces():return false
    if not next_mat.normal_enabled or next_mat.normal_texture==null or next_mat.albedo_texture==null or next_mat.roughness_texture==null:return false
    if part.get_instance_id()!=bank.get("id",-1) or part.transform!=bank.get("transform") or part.mesh!=(next if active else old) or part.material_override!=(next_mat if active else old_mat):return false
    if active==enabled:return true
    part.mesh=next if enabled else old
    part.material_override=next_mat if enabled else old_mat
    if enabled:
        actor.set_meta(BANK,bank)
        actor.set_meta(FLAG,true)
    else:
        actor.remove_meta(FLAG)
    return true
