extends RefCounted
class_name TarvokaInfantryGuardVisorLaminateReview

# Inspection-only optical laminate on the existing opaque curved visor.
# No fake white highlight, alpha, emissive glow, additional nodes or triangles.
const Face=preload("res://scripts/ui/InfantryGuardFaceFinish.gd")
const Head=preload("res://scripts/ui/InfantryGuardHeadComparison.gd")
const Curved=preload("res://scripts/ui/InfantryGuardCurvedVisorReview.gd")
const MaskSurface=preload("res://scripts/ui/InfantryGuardMaskSurfaceReview.gd")
const FLAG:String="tarvoka_guard_visor_laminate_review"
const BANK:String=FLAG+"_bank"
const SIZE:Vector2i=Vector2i(256,128)

# Each horizontal station has a different vertical envelope. Match the
# original curved lens stations instead of painting a rectangular decal.
static func _envelope(x:float)->float:
    var t:float=absf(x)
    if t<=.40:return 1.0
    if t<=.75:return lerpf(1.0,.96,(t-.40)/.35)
    return lerpf(.96,.72,clampf((t-.75)/.25,0.0,1.0))

static func _sample(uv:Vector2,source_roughness:float)->Vector4:
    # Extend the optical border into a four-texel gutter. Linear filtering
    # at the exact projected UV edges must not mix in the white quiet island.
    if uv.x<.03 or uv.x>.82 or uv.y<.06 or uv.y>.94:return Vector4(1,1,1,source_roughness)
    var x:float=clampf((uv.x-.05)/.75*2.0-1.0,-1.0,1.0)
    var y:float=clampf((uv.y-.10)/.80*2.0-1.0,-1.0,1.0)/_envelope(x)
    # V2: thinner satin gasket with a broader falloff. Preserve the curved
    # lens silhouette, clearcoat and physically generated reflections.
    var p:=Vector2(absf(x),absf(y))
    var q:Vector2=p-Vector2(.965,.94)+Vector2.ONE*.16
    var d:float=q.max(Vector2.ZERO).length()+minf(maxf(q.x,q.y),0.0)-.16
    var seal:float=smoothstep(-.05,.035,d)
    var fine:float=1.0-smoothstep(.004,.018,absf(d+.065))
    var lower:float=smoothstep(-.62,.85,y)
    var side:float=smoothstep(.50,.96,absf(x))
    # Tint only; reflections remain renderer-generated from the actual
    # curved normals and original clearcoat. The quiet atlas island stays white.
    var shade:float=lerpf(1.0,.73,lower)*lerpf(1.0,.88,side)
    var rgb:Vector3=Vector3(shade*.92,shade*.98,shade).lerp(Vector3(.53,.57,.59),seal)
    rgb=rgb.lerp(Vector3(.62,.68,.70),fine*.35)
    var rough:float=lerpf(source_roughness,minf(.45,source_roughness+.20),maxf(seal*.85,fine*.30))
    return Vector4(rgb.x,rgb.y,rgb.z,rough)

static func _coat(source:StandardMaterial3D)->StandardMaterial3D:
    if source==null or source.normal_enabled or not source.clearcoat_enabled or source.albedo_texture!=null or source.roughness_texture!=null or source.vertex_color_use_as_albedo or source.uv1_triplanar or source.uv1_scale!=Vector3.ONE or source.uv1_offset!=Vector3.ZERO:return null
    if source.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or source.albedo_color.a<.999 or source.emission_enabled:return null
    var a:=Image.create(SIZE.x,SIZE.y,false,Image.FORMAT_RGB8)
    # Roughness is a scalar sampled only from red. Avoid two redundant
    # channels per texel, including all mip levels, without reducing resolution.
    var r:=Image.create(SIZE.x,SIZE.y,false,Image.FORMAT_R8)
    for y in range(SIZE.y):
        for x in range(SIZE.x):
            var uv:=Vector2((float(x)+.5)/float(SIZE.x),(float(y)+.5)/float(SIZE.y))
            var sample:Vector4=_sample(uv,source.roughness)
            a.set_pixel(x,y,Color(sample.x,sample.y,sample.z,1))
            r.set_pixel(x,y,Color(sample.w,0,0,1))
    if a.generate_mipmaps()!=OK or r.generate_mipmaps()!=OK:return null
    var mat:StandardMaterial3D=source.duplicate() as StandardMaterial3D
    if mat==null:return null
    mat.albedo_texture=ImageTexture.create_from_image(a)
    mat.roughness=1.0
    mat.roughness_texture=ImageTexture.create_from_image(r)
    mat.roughness_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_RED
    return mat

static func mesh_with_uv(source:ArrayMesh)->ArrayMesh:
    if source==null or source.get_surface_count()!=1 or source.get_blend_shape_count()!=0 or source.get_faces().size()!=336 or source.surface_get_primitive_type(0)!=Mesh.PRIMITIVE_TRIANGLES:return null
    if (source.surface_get_format(0)&(Mesh.ARRAY_FORMAT_INDEX|Mesh.ARRAY_FORMAT_TEX_UV|Mesh.ARRAY_FORMAT_TEX_UV2))!=0:return null
    var arrays:Array=source.surface_get_arrays(0)
    var v:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
    var ns:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
    var bounds:AABB=source.get_aabb()
    if v.size()!=336 or ns.size()!=v.size() or not bounds.size.is_finite() or minf(bounds.size.x,minf(bounds.size.y,bounds.size.z))<=.01:return null
    var uv:=PackedVector2Array()
    var tangents:=PackedFloat32Array()
    uv.resize(v.size())
    tangents.resize(v.size()*4)
    var front_count:int=0
    for i in range(0,v.size(),3):
        var e1:Vector3=v[i+1]-v[i]
        var e2:Vector3=v[i+2]-v[i]
        var n_face:Vector3=e2.cross(e1).normalized()
        if not n_face.is_finite() or n_face.length_squared()<.99:return null
        var front:bool=n_face.z<-.25
        var coords:=PackedVector2Array([Vector2(.86,.35),Vector2(.95,.35),Vector2(.86,.65)])
        if front:
            front_count+=1
            for j in range(3):
                var q:Vector3=(v[i+j]-bounds.position)/bounds.size
                coords[j]=Vector2(.05+.75*q.x,.10+.80*(1.0-q.y))
        var a:Vector2=coords[1]-coords[0]
        var b:Vector2=coords[2]-coords[0]
        var det:float=a.cross(b)
        if not is_finite(det) or absf(det)<1e-9:return null
        var raw:Vector3=(e1*b.y-e2*a.y)/det
        var bitangent:Vector3=(e2*a.x-e1*b.x)/det
        for j in range(3):
            var k:int=i+j
            var n:Vector3=ns[k]
            var t:Vector3=(raw-n*raw.dot(n)).normalized()
            if t.length_squared()<.9:t=MaskSurface._safe_tangent(n)
            if not t.is_finite() or absf(t.length()-1.0)>.0002 or absf(n.dot(t))>.0002:return null
            uv[k]=coords[j]
            tangents[4*k]=t.x
            tangents[4*k+1]=t.y
            tangents[4*k+2]=t.z
            tangents[4*k+3]=1.0 if n.cross(t).dot(bitangent)>=0.0 else -1.0
    # The certified seven-station lens has exactly three forward strips.
    if front_count!=36:return null
    arrays[Mesh.ARRAY_TEX_UV]=uv
    arrays[Mesh.ARRAY_TANGENT]=tangents
    var mesh:=ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    mesh.surface_set_material(0,source.surface_get_material(0))
    mesh.surface_set_name(0,source.surface_get_name(0))
    var out:Array=mesh.surface_get_arrays(0)
    if mesh.get_aabb()!=bounds or mesh.get_faces()!=source.get_faces() or out[Mesh.ARRAY_VERTEX]!=v or not MaskSurface._basis_valid(out):return null
    for channel in range(Mesh.ARRAY_MAX):
        if channel not in [Mesh.ARRAY_NORMAL,Mesh.ARRAY_TANGENT,Mesh.ARRAY_TEX_UV] and out[channel]!=arrays[channel]:return null
    var decoded:PackedVector3Array=out[Mesh.ARRAY_NORMAL]
    for i in range(ns.size()):
        if decoded[i].dot(ns[i])<.99999:return null
    return mesh

static func select(actor:Node3D,enabled:bool)->bool:
    if not Head.active(actor):return false
    var head:Node3D=actor.find_child("CabezaRig",true,false) as Node3D
    if not is_instance_valid(head):return false
    var part:MeshInstance3D=head.get_node_or_null(NodePath(Face.VISOR)) as MeshInstance3D
    var highlight:MeshInstance3D=head.get_node_or_null(NodePath(Curved.REFLECTION)) as MeshInstance3D
    if not Head._opaque(part,head) or not Head._opaque(highlight,head) or not part.visible or highlight.visible or not part.mesh is ArrayMesh:return false
    var active:bool=actor.has_meta(FLAG)
    var bank:Dictionary={}
    if actor.has_meta(BANK):
        var stored:Variant=actor.get_meta(BANK)
        if not stored is Dictionary:return false
        bank=stored
    elif active:return false
    else:
        if not enabled:return true
        var mat:StandardMaterial3D=part.material_override as StandardMaterial3D
        var next:ArrayMesh=mesh_with_uv(part.mesh as ArrayMesh)
        var coat:StandardMaterial3D=_coat(mat)
        if next==null or coat==null:return false
        bank={"id":part.get_instance_id(),"mesh":part.mesh,"material":mat,"next":next,"coat":coat,"transform":part.transform,"highlight_id":highlight.get_instance_id(),"highlight_mesh":highlight.mesh,"highlight_material":highlight.material_override,"highlight_transform":highlight.transform}
    var old:ArrayMesh=bank.get("mesh") as ArrayMesh
    var next:ArrayMesh=bank.get("next") as ArrayMesh
    var mat:StandardMaterial3D=bank.get("material") as StandardMaterial3D
    var coat:StandardMaterial3D=bank.get("coat") as StandardMaterial3D
    if old==null or next==null or mat==null or coat==null or old==next or mat==coat or old.get_faces()!=next.get_faces() or old.get_aabb()!=next.get_aabb():return false
    if not coat.clearcoat_enabled or coat.normal_enabled or coat.emission_enabled or coat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or coat.albedo_color!=mat.albedo_color or coat.metallic!=mat.metallic or coat.albedo_texture==null or coat.roughness_texture==null:return false
    if part.get_instance_id()!=bank.get("id") or part.transform!=bank.get("transform") or part.mesh!=(next if active else old) or part.material_override!=(coat if active else mat):return false
    if highlight.get_instance_id()!=bank.get("highlight_id") or highlight.mesh!=bank.get("highlight_mesh") or highlight.material_override!=bank.get("highlight_material") or highlight.transform!=bank.get("highlight_transform"):return false
    if active==enabled:return true
    part.mesh=next if enabled else old
    part.material_override=coat if enabled else mat
    if enabled:
        actor.set_meta(BANK,bank)
        actor.set_meta(FLAG,true)
    else:
        actor.remove_meta(FLAG)
    return true
