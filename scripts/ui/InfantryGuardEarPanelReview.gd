extends RefCounted
class_name TarvokaInfantryGuardEarPanelReview

# Detached, optional ear-cup finish. No new geometry or actor references.
const Face=preload("res://scripts/ui/InfantryGuardFaceFinish.gd")
const Head=preload("res://scripts/ui/InfantryGuardHeadComparison.gd")
const BasisCheck=preload("res://scripts/ui/InfantryGuardMaskSurfaceReview.gd")
const FLAG:String="tarvoka_guard_ear_panel_review"
const BANK:String=FLAG+"_bank"
const SIZE:Vector2i=Vector2i(128,128)

static func _distance(p:Vector2,c:Vector2,half:Vector2,r:float)->float:
    var q:Vector2=(p-c).abs()-half+Vector2.ONE*r
    return q.max(Vector2.ZERO).length()+minf(maxf(q.x,q.y),0.0)-r

static func _height(uv:Vector2)->float:
    # Front-facing cap and its two bevel rings share an atlas island.
    # Inner seat and cylindrical sidewalls sample the quiet right island.
    var p:=Vector2((uv.x-.40)/.35,(uv.y-.50)/.40)
    var radius:float=p.length()
    if radius>.94:return 0.0
    var seam:float=1.0-smoothstep(.015,.037,absf(radius-.73))
    var inset:float=1.0-smoothstep(.012,.032,absf(_distance(p,Vector2.ZERO,Vector2(.40,.30),.10)))
    var slots:float=0.0
    for y in [-.15,0.0,.15]:
        slots=maxf(slots,1.0-smoothstep(-.008,.025,_distance(p,Vector2(0,y),Vector2(.26,.045),.028)))
    var screw:float=0.0
    for x in [-.48,.48]:
        for y in [-.28,.28]:
            screw=maxf(screw,1.0-smoothstep(.045,.085,p.distance_to(Vector2(x,y))))
    return -maxf(.005*seam,maxf(.004*inset,maxf(.013*slots,.009*screw)))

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
            var depth:float=clampf(-grid[i]/.013,0.0,1.0)
            # Quiet surface stays exactly at source tone; recessed regions
            # remain opaque and get rougher, not transparent.
            var tone:float=lerpf(1.0,.38,depth)
            var rough:float=lerpf(source.roughness,minf(1.0,source.roughness+.16),depth)
            var dx:float=(grid[i+1]-grid[i-1])/(2.0*step.x)
            var dy:float=(grid[i+stride]-grid[i-stride])/(2.0*step.y)
            var normal:=Vector3(-dx*.22,-dy*.22,1.0).normalized()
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

static func mesh_with_uv(source:ArrayMesh,side:int)->ArrayMesh:
    if side not in [-1,1] or source==null or source.get_surface_count()!=1 or source.get_blend_shape_count()!=0 or source.get_faces().size()!=480 or source.surface_get_primitive_type(0)!=Mesh.PRIMITIVE_TRIANGLES:return null
    if (source.surface_get_format(0)&(Mesh.ARRAY_FORMAT_INDEX|Mesh.ARRAY_FORMAT_TEX_UV|Mesh.ARRAY_FORMAT_TEX_UV2))!=0:return null
    var arrays:Array=source.surface_get_arrays(0)
    var v:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
    var ns:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
    var bounds:AABB=source.get_aabb()
    if v.size()!=480 or ns.size()!=v.size() or not bounds.size.is_finite() or minf(bounds.size.x,minf(bounds.size.y,bounds.size.z))<=.01:return null
    var center:Vector3=bounds.get_center()
    var half:Vector3=bounds.size*.5
    var uv:=PackedVector2Array()
    var tangents:=PackedFloat32Array()
    uv.resize(v.size())
    tangents.resize(v.size()*4)
    var detail_faces:int=0
    for i in range(0,v.size(),3):
        var outer:bool=true
        for j in range(3):
            outer=outer and float(side)*(v[i+j].x-center.x)/half.x>=.4399
        var coords:PackedVector2Array=PackedVector2Array([Vector2(.86,.35),Vector2(.95,.35),Vector2(.86,.65)])
        if outer:
            detail_faces+=1
            for j in range(3):
                var q:Vector3=(v[i+j]-center)/half
                coords[j]=Vector2(.40+.35*q.z*float(side),.50-.40*q.y)
        var a:Vector2=coords[1]-coords[0]
        var b:Vector2=coords[2]-coords[0]
        var det:float=a.cross(b)
        if not is_finite(det) or absf(det)<1e-9:return null
        var e1:Vector3=v[i+1]-v[i]
        var e2:Vector3=v[i+2]-v[i]
        var raw:Vector3=(e1*b.y-e2*a.y)/det
        var bitangent:Vector3=(e2*a.x-e1*b.x)/det
        for j in range(3):
            var k:int=i+j
            var n:Vector3=ns[k]
            var t:Vector3=(raw-n*raw.dot(n)).normalized()
            if not outer and t.length_squared()<.9:t=BasisCheck._safe_tangent(n)
            if not t.is_finite() or absf(t.length()-1.0)>.0002 or absf(n.dot(t))>.0002:return null
            uv[k]=coords[j]
            tangents[4*k]=t.x
            tangents[4*k+1]=t.y
            tangents[4*k+2]=t.z
            tangents[4*k+3]=1.0 if n.cross(t).dot(bitangent)>=0.0 else -1.0
    # Two bevel rings (64 triangles) plus the exterior cap (16).
    if detail_faces!=80:return null
    arrays[Mesh.ARRAY_TEX_UV]=uv
    arrays[Mesh.ARRAY_TANGENT]=tangents
    var mesh:=ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    mesh.surface_set_material(0,source.surface_get_material(0))
    mesh.surface_set_name(0,source.surface_get_name(0))
    var out:Array=mesh.surface_get_arrays(0)
    if mesh.get_aabb()!=bounds or mesh.get_faces()!=source.get_faces() or out[Mesh.ARRAY_VERTEX]!=v or not BasisCheck._basis_valid(out):return null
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
    var active:bool=actor.has_meta(FLAG)
    var rows:Array=[]
    if actor.has_meta(BANK):
        var stored:Variant=actor.get_meta(BANK)
        if not stored is Array or stored.size()!=2:return false
        rows=stored
    elif active:return false
    else:
        if not enabled:return true
        var coats:Dictionary={}
        for side in [-1,1]:
            var part:MeshInstance3D=head.get_node_or_null(NodePath(Face.EAR%side)) as MeshInstance3D
            if not Head._opaque(part,head) or not part.visible or not part.mesh is ArrayMesh:return false
            var mat:StandardMaterial3D=part.material_override as StandardMaterial3D
            var next:ArrayMesh=mesh_with_uv(part.mesh as ArrayMesh,side)
            var coat:StandardMaterial3D=coats.get(mat.get_instance_id()) as StandardMaterial3D
            if coat==null:
                coat=_coat(mat)
                if coat==null:return false
                coats[mat.get_instance_id()]=coat
            if next==null:return false
            rows.append({"id":part.get_instance_id(),"mesh":part.mesh,"material":mat,"next":next,"coat":coat,"transform":part.transform})
    var live:Array[MeshInstance3D]=[]
    for index in range(2):
        if not rows[index] is Dictionary:return false
        var row:Dictionary=rows[index]
        var side:int=-1 if index==0 else 1
        var part:MeshInstance3D=head.get_node_or_null(NodePath(Face.EAR%side)) as MeshInstance3D
        if not Head._opaque(part,head) or not part.visible:return false
        var old:ArrayMesh=row.get("mesh") as ArrayMesh
        var next:ArrayMesh=row.get("next") as ArrayMesh
        var mat:StandardMaterial3D=row.get("material") as StandardMaterial3D
        var coat:StandardMaterial3D=row.get("coat") as StandardMaterial3D
        if old==null or next==null or mat==null or coat==null or old==next or mat==coat or old.get_aabb()!=next.get_aabb() or old.get_faces()!=next.get_faces() or old.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]!=next.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:return false
        if not coat.normal_enabled or coat.normal_texture==null or coat.albedo_texture==null or coat.roughness_texture==null:return false
        if part.get_instance_id()!=row.get("id") or part.transform!=row.get("transform") or part.mesh!=(next if active else old) or part.material_override!=(coat if active else mat):return false
        live.append(part)
    if active==enabled:return true
    for index in range(2):
        live[index].mesh=rows[index]["next"] if enabled else rows[index]["mesh"]
        live[index].material_override=rows[index]["coat"] if enabled else rows[index]["material"]
    if enabled:
        actor.set_meta(BANK,rows)
        actor.set_meta(FLAG,true)
    else:
        actor.remove_meta(FLAG)
    return true
