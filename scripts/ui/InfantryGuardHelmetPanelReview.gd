extends RefCounted
class_name TarvokaInfantryGuardHelmetPanelReview

# Optional inspection-only surface finish. Keep the exact certified shell,
# its physically refitted faction stripe, neck, rig and silhouette.
const Shell=preload("res://scripts/ui/InfantryGuardHelmetShellReview.gd")
const Compare=preload("res://scripts/ui/InfantryGuardShellComparison.gd")
const Head=preload("res://scripts/ui/InfantryGuardHeadComparison.gd")
const Boot=preload("res://scripts/ui/InfantryGuardBootFinish.gd")
const BasisCheck=preload("res://scripts/ui/InfantryGuardMaskSurfaceReview.gd")
const FLAG:String="tarvoka_guard_helmet_panel_review"
const BANK:String=FLAG+"_bank"
const SIZE:Vector2i=Vector2i(256,128)

static func _distance(p:Vector2,c:Vector2,half:Vector2,r:float)->float:
    var q:Vector2=(p-c).abs()-half+Vector2.ONE*r
    return q.max(Vector2.ZERO).length()+minf(maxf(q.x,q.y),0.0)-r

static func _height(uv:Vector2)->float:
    # Cylindrical shell atlas, seam at front. Bottom cap is a separate
    # quiet island; no dark detail wraps onto the visor or badge.
    var p:=Vector2(uv.x,(uv.y-.15)/.80)
    if p.x<.10 or p.x>.90 or p.y<.10 or p.y>.88:return 0.0
    var fade:float=smoothstep(.10,.18,p.x)*(1.0-smoothstep(.82,.90,p.x))
    var crown:float=(1.0-smoothstep(.006,.018,absf(p.y-.30)))*fade
    var side:float=absf(_distance(Vector2(minf(p.x,1.0-p.x),p.y),Vector2(.25,.57),Vector2(.080,.205),.045))
    var gasket:float=1.0-smoothstep(.005,.016,side)
    var vents:float=0.0
    for y in [.48,.58,.68]:
        var d:float=_distance(p,Vector2(.50,y),Vector2(.080,.021),.012)
        vents=maxf(vents,1.0-smoothstep(-.004,.012,d))
    return -maxf(.004*crown,maxf(.006*gasket,.012*vents))

static func _coat(source:StandardMaterial3D)->StandardMaterial3D:
    if source==null or source.normal_enabled or source.albedo_texture!=null or source.roughness_texture!=null or source.vertex_color_use_as_albedo or source.uv1_triplanar or source.uv1_scale!=Vector3.ONE or source.uv1_offset!=Vector3.ZERO:return null
    var a:=Image.create(SIZE.x,SIZE.y,false,Image.FORMAT_RGB8)
    # Scalar roughness sampled from red: retain full resolution and mips.
    var r:=Image.create(SIZE.x,SIZE.y,false,Image.FORMAT_R8)
    var n:=Image.create(SIZE.x,SIZE.y,false,Image.FORMAT_RGB8)
    var step:=Vector2(1.0/float(SIZE.x),1.0/float(SIZE.y))
    var stride:int=SIZE.x+2
    var grid:=PackedFloat64Array()
    grid.resize(stride*(SIZE.y+2))
    for y in range(-1,SIZE.y+1):
        for x in range(-1,SIZE.x+1):
            grid[(y+1)*stride+x+1]=_height(Vector2((float(x)+.5)*step.x,(float(y)+.5)*step.y))
    for y in range(SIZE.y):
        for x in range(SIZE.x):
            var i:int=(y+1)*stride+x+1
            var depth:float=clampf(-grid[i]/.012,0.0,1.0)
            var tone:float=lerpf(1.0,.56,depth)
            var rough:float=lerpf(source.roughness,minf(1.0,source.roughness+.14),depth)
            var dx:float=(grid[i+1]-grid[i-1])/(2.0*step.x)
            var dy:float=(grid[i+stride]-grid[i-stride])/(2.0*step.y)
            var normal:=Vector3(-dx*.24,-dy*.24,1.0).normalized()
            a.set_pixel(x,y,Color(tone,tone,tone,1))
            r.set_pixel(x,y,Color(rough,0,0,1))
            n.set_pixel(x,y,Color(normal.x*.5+.5,normal.y*.5+.5,normal.z*.5+.5,1))
    if a.generate_mipmaps()!=OK or r.generate_mipmaps()!=OK or n.generate_mipmaps(true)!=OK:return null
    var mat:StandardMaterial3D=source.duplicate() as StandardMaterial3D
    if mat==null:return null
    mat.albedo_texture=ImageTexture.create_from_image(a)
    mat.roughness=1.0
    mat.roughness_texture=ImageTexture.create_from_image(r)
    mat.roughness_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_RED
    mat.normal_enabled=true
    mat.normal_scale=1.0
    mat.normal_texture=ImageTexture.create_from_image(n)
    return mat

static func _triangle_uv(v:PackedVector3Array,i:int,bounds:AABB)->PackedVector2Array:
    var result:=PackedVector2Array()
    var center:Vector3=bounds.get_center()
    var bottom:bool=true
    for j in range(3):bottom=bottom and absf(v[i+j].y-bounds.position.y)<1e-5
    if bottom:
        for j in range(3):
            var q:Vector3=(v[i+j]-bounds.position)/bounds.size
            result.append(Vector2(.15+.20*q.x,.025+.075*q.z))
        return result
    var angles:Array[float]=[]
    var lo:float=INF
    var hi:float=-INF
    var poles:int=0
    for j in range(3):
        var q:Vector3=v[i+j]-center
        var a:float=-1.0
        if Vector2(q.x,q.z).length_squared()>1e-12:
            a=fposmod(atan2(q.z/bounds.size.z,q.x/bounds.size.x)/TAU+.25,1.0)
            lo=minf(lo,a)
            hi=maxf(hi,a)
        else:poles+=1
        angles.append(a)
    if poles>1:return PackedVector2Array()
    var total:float=0.0
    for j in range(3):
        if angles[j]<0.0:continue
        if hi-lo>.5 and angles[j]<.5:angles[j]+=1.0
        total+=angles[j]
    for j in range(3):
        var y:float=(v[i+j].y-bounds.position.y)/bounds.size.y
        result.append(Vector2(total/2.0 if angles[j]<0.0 else angles[j],.15+.80*(1.0-y)))
    return result

static func mesh_with_uv(source:ArrayMesh)->ArrayMesh:
    if source==null or source.get_surface_count()!=1 or source.get_blend_shape_count()!=0 or source.get_faces().size()!=960 or source.surface_get_primitive_type(0)!=Mesh.PRIMITIVE_TRIANGLES:return null
    if (source.surface_get_format(0)&(Mesh.ARRAY_FORMAT_INDEX|Mesh.ARRAY_FORMAT_TEX_UV|Mesh.ARRAY_FORMAT_TEX_UV2))!=0:return null
    var arrays:Array=source.surface_get_arrays(0)
    var v:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
    var ns:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
    var bounds:AABB=source.get_aabb()
    if v.size()!=960 or ns.size()!=v.size() or not bounds.size.is_finite() or minf(bounds.size.x,minf(bounds.size.y,bounds.size.z))<=.01:return null
    var uv:=PackedVector2Array()
    var tangents:=PackedFloat32Array()
    uv.resize(v.size())
    tangents.resize(v.size()*4)
    for i in range(0,v.size(),3):
        var coords:PackedVector2Array=_triangle_uv(v,i,bounds)
        if coords.size()!=3:return null
        var a:Vector2=coords[1]-coords[0]
        var b:Vector2=coords[2]-coords[0]
        var det:float=a.cross(b)
        if not is_finite(det) or absf(det)<1e-9:return null
        var e1:Vector3=v[i+1]-v[i]
        var e2:Vector3=v[i+2]-v[i]
        var raw:Vector3=(e1*b.y-e2*a.y)/det
        var bitangent:Vector3=(e2*a.x-e1*b.x)/det
        var bottom:bool=true
        for j in range(3):
            bottom=bottom and absf(v[i+j].y-bounds.position.y)<1e-5
        for j in range(3):
            var k:int=i+j
            var n:Vector3=ns[k]
            # Cylindrical atlas: use its analytic increasing-U direction
            # on the elliptical shell. A per-triangle UV derivative
            # produces tangent discontinuities on shared ring vertices,
            # even when their smooth crown normals are identical.
            # Keep the planar bottom island and singular top pole local.
            var q:Vector3=v[k]-bounds.get_center()
            var tangent_source:Vector3=raw
            if not bottom and Vector2(q.x,q.z).length_squared()>1e-12:
                tangent_source=Vector3(-q.z*bounds.size.x/bounds.size.z,0.0,q.x*bounds.size.z/bounds.size.x)
            var t:Vector3=(tangent_source-n*tangent_source.dot(n)).normalized()
            if not t.is_finite() or absf(t.length()-1.0)>.0002 or absf(n.dot(t))>.0002:return null
            uv[k]=coords[j]
            tangents[4*k]=t.x
            tangents[4*k+1]=t.y
            tangents[4*k+2]=t.z
            tangents[4*k+3]=1.0 if n.cross(t).dot(bitangent)>=0.0 else -1.0
    arrays[Mesh.ARRAY_TEX_UV]=uv
    arrays[Mesh.ARRAY_TANGENT]=tangents
    var mesh:=ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    mesh.surface_set_material(0,source.surface_get_material(0))
    mesh.surface_set_name(0,source.surface_get_name(0))
    var out:Array=mesh.surface_get_arrays(0)
    if mesh.get_aabb()!=bounds or mesh.get_faces()!=source.get_faces() or out[Mesh.ARRAY_VERTEX]!=v or not BasisCheck._basis_valid(out):return null
    var decoded:PackedVector3Array=out[Mesh.ARRAY_NORMAL]
    for i in range(ns.size()):
        if decoded[i].dot(ns[i])<.99999:return null
    return mesh

static func select(actor:Node3D,enabled:bool)->bool:
    if not Compare.active(actor):return false
    var head:Node3D=actor.find_child("CabezaRig",true,false) as Node3D
    if not is_instance_valid(head):return false
    var part:MeshInstance3D=head.get_node_or_null(NodePath(Boot.HELMET)) as MeshInstance3D
    var band:MeshInstance3D=head.get_node_or_null(NodePath(Shell.BAND)) as MeshInstance3D
    if not Head._opaque(part,head) or not Head._opaque(band,head) or not part.visible or not band.visible or not part.mesh is ArrayMesh:return false
    var active:bool=actor.has_meta(FLAG)
    var bank:Dictionary={}
    if actor.has_meta(BANK):
        var stored:Variant=actor.get_meta(BANK)
        if not stored is Dictionary:return false
        bank=stored
    elif active:return false
    else:
        if not enabled:return true
        var material:StandardMaterial3D=part.material_override as StandardMaterial3D
        var next:ArrayMesh=mesh_with_uv(part.mesh as ArrayMesh)
        var coat:StandardMaterial3D=_coat(material)
        if next==null or coat==null:return false
        bank={"id":part.get_instance_id(),"mesh":part.mesh,"material":material,"next":next,"coat":coat,"transform":part.transform,"band_id":band.get_instance_id(),"band_mesh":band.mesh,"band_material":band.material_override,"band_transform":band.transform}
    var old:ArrayMesh=bank.get("mesh") as ArrayMesh
    var next:ArrayMesh=bank.get("next") as ArrayMesh
    var mat:StandardMaterial3D=bank.get("material") as StandardMaterial3D
    var coat:StandardMaterial3D=bank.get("coat") as StandardMaterial3D
    if old==null or next==null or mat==null or coat==null or old==next or mat==coat or old.get_faces()!=next.get_faces() or old.get_aabb()!=next.get_aabb():return false
    if not coat.normal_enabled or coat.normal_texture==null or coat.albedo_texture==null or coat.roughness_texture==null:return false
    if part.get_instance_id()!=bank.get("id") or part.transform!=bank.get("transform") or part.mesh!=(next if active else old) or part.material_override!=(coat if active else mat):return false
    if band.get_instance_id()!=bank.get("band_id") or band.mesh!=bank.get("band_mesh") or band.material_override!=bank.get("band_material") or band.transform!=bank.get("band_transform"):return false
    if active==enabled:return true
    part.mesh=next if enabled else old
    part.material_override=coat if enabled else mat
    if enabled:
        actor.set_meta(BANK,bank)
        actor.set_meta(FLAG,true)
    else:
        actor.remove_meta(FLAG)
    return true
