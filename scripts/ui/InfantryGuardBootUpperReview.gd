extends RefCounted
class_name TarvokaInfantryGuardBootUpperReview

# Closed rounded boot upper, retaining the original sole, toe and rig.
const Boot=preload("res://scripts/ui/InfantryGuardBootFinish.gd")
const Head=preload("res://scripts/ui/InfantryGuardHeadComparison.gd")
const UV=preload("res://scripts/ui/InfantryGuardHelmetPanelReview.gd")
const TangentCheck=preload("res://scripts/ui/InfantryGuardMaskSurfaceReview.gd")
const FLAG:String="tarvoka_guard_boot_upper_review"
const BANK:String=FLAG+"_bank"
const SIZE:Vector2i=Vector2i(128,128)
const PIECES:Array[String]=["V2_BotaMoldeada_-1","V2_BotaMoldeada_1"]
const TRI_DELTA:int=212

static func _height(uv:Vector2)->float:
    var p:=Vector2(fposmod(uv.x,1.0),(uv.y-.15)/.80)
    var fade:float=smoothstep(.12,.22,p.x)*(1.0-smoothstep(.78,.88,p.x))*smoothstep(.08,.18,p.y)*(1.0-smoothstep(.82,.92,p.y))
    if fade<=0.0:return 0.0
    var seam:float=1.0-smoothstep(.005,.023,absf(p.x-.5))
    var cuff:float=1.0-smoothstep(.006,.032,absf(p.y-.24-.045*cos(p.x*TAU)))
    var lace:float=0.0
    for j in range(4):
        var y:float=.36+float(j)*.108
        var line:float=1.0-smoothstep(.007,.024,absf(p.y-y-.13*absf(p.x-.5)))
        lace=maxf(lace,line*smoothstep(.29,.36,p.x)*(1.0-smoothstep(.64,.71,p.x)))
    var grain:float=(.5+.5*sin(TAU*(p.x*19.0+p.y*13.0)))*(.5+.5*sin(TAU*(p.x*17.0-p.y*23.0)))
    return -fade*maxf(.004*seam,maxf(.006*cuff,maxf(.005*lace,.0008*grain)))

static func _coat(source:StandardMaterial3D,shared:StandardMaterial3D=null)->StandardMaterial3D:
    if source==null or source.normal_enabled or source.albedo_texture!=null or source.roughness_texture!=null or source.vertex_color_use_as_albedo or source.uv1_triplanar or source.uv1_scale!=Vector3.ONE or source.uv1_offset!=Vector3.ZERO or source.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or source.albedo_color.a<.999 or source.emission_enabled:return null
    if shared!=null:
        if shared.albedo_texture==null or shared.roughness_texture==null or shared.normal_texture==null:return null
        var copy:StandardMaterial3D=source.duplicate() as StandardMaterial3D
        if copy==null:return null
        copy.albedo_texture=shared.albedo_texture
        copy.roughness=1.0
        copy.roughness_texture=shared.roughness_texture
        copy.roughness_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_RED
        copy.normal_enabled=true
        copy.normal_scale=1.0
        copy.normal_texture=shared.normal_texture
        return copy
    var albedo:=Image.create(SIZE.x,SIZE.y,false,Image.FORMAT_RGB8)
    var rough:=Image.create(SIZE.x,SIZE.y,false,Image.FORMAT_R8)
    var normal:=Image.create(SIZE.x,SIZE.y,false,Image.FORMAT_RGB8)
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
            var depth:float=clampf(-grid[i]/.007,0.0,1.0)
            var tone:float=lerpf(1.0,.68,depth)
            var r:float=lerpf(source.roughness,minf(1.0,source.roughness+.10),depth)
            var dx:float=(grid[i+1]-grid[i-1])/(2.0*step.x)
            var dy:float=(grid[i+stride]-grid[i-stride])/(2.0*step.y)
            var n:=Vector3(-dx*.17,-dy*.17,1.0).normalized()
            albedo.set_pixel(x,y,Color(tone,tone,tone,1))
            rough.set_pixel(x,y,Color(r,0,0,1))
            normal.set_pixel(x,y,Color(n.x*.5+.5,n.y*.5+.5,n.z*.5+.5,1))
    if albedo.generate_mipmaps()!=OK or rough.generate_mipmaps()!=OK or normal.generate_mipmaps(true)!=OK:return null
    var mat:StandardMaterial3D=source.duplicate() as StandardMaterial3D
    if mat==null:return null
    mat.albedo_texture=ImageTexture.create_from_image(albedo)
    mat.roughness=1.0
    mat.roughness_texture=ImageTexture.create_from_image(rough)
    mat.roughness_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_RED
    mat.normal_enabled=true
    mat.normal_scale=1.0
    mat.normal_texture=ImageTexture.create_from_image(normal)
    return mat

static func _triangle_uv(v:PackedVector3Array,i:int,bounds:AABB)->PackedVector2Array:
    var top:bool=true
    var bottom:bool=true
    for j in range(3):
        top=top and absf(v[i+j].y-bounds.end.y)<1e-5
        bottom=bottom and absf(v[i+j].y-bounds.position.y)<1e-5
    if top or bottom:
        var result:=PackedVector2Array()
        for j in range(3):
            var p:Vector3=(v[i+j]-bounds.position)/bounds.size
            result.append(Vector2(.15+.20*p.x,.025+.075*p.z))
        return result
    return UV._triangle_uv(v,i,bounds)

static func mesh_with_uv(source:ArrayMesh)->ArrayMesh:
    if source==null or source.get_surface_count()!=1 or source.get_blend_shape_count()!=0 or source.get_faces().size()!=480 or source.surface_get_primitive_type(0)!=Mesh.PRIMITIVE_TRIANGLES:return null
    if (source.surface_get_format(0)&(Mesh.ARRAY_FORMAT_INDEX|Mesh.ARRAY_FORMAT_TEX_UV|Mesh.ARRAY_FORMAT_TEX_UV2))!=0:return null
    var arrays:Array=source.surface_get_arrays(0)
    var v:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
    var ns:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
    var bounds:AABB=source.get_aabb()
    if v.size()!=480 or ns.size()!=v.size() or not bounds.size.is_finite() or minf(bounds.size.x,minf(bounds.size.y,bounds.size.z))<=.01:return null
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
        for j in range(3):
            var k:int=i+j
            var n:Vector3=ns[k]
            var t:Vector3=(raw-n*raw.dot(n)).normalized()
            if t.length_squared()<.9:t=TangentCheck._safe_tangent(n)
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
    if mesh.get_aabb()!=bounds or mesh.get_faces()!=source.get_faces() or out[Mesh.ARRAY_VERTEX]!=v or not TangentCheck._basis_valid(out):return null
    for channel in range(Mesh.ARRAY_MAX):
        if channel not in [Mesh.ARRAY_NORMAL,Mesh.ARRAY_TANGENT,Mesh.ARRAY_TEX_UV] and out[channel]!=arrays[channel]:return null
    var decoded:PackedVector3Array=out[Mesh.ARRAY_NORMAL]
    for i in range(ns.size()):
        if decoded[i].dot(ns[i])<.99999:return null
    return mesh

static func _eligible(actor:Node3D)->bool:
    return is_instance_valid(actor) and not actor.is_queued_for_deletion() and str(actor.get_meta("tarvoka_infantry_role",""))=="line" and int(actor.get_meta("tarvoka_infantry_lod",0))==8 and actor.get_meta(Boot.FLAG,false)==true

static func _closed(mesh:ArrayMesh)->bool:
    var faces:PackedVector3Array=mesh.get_faces()
    if faces.size()!=480:return false
    var edges:Dictionary={}
    for i in range(0,faces.size(),3):
        if (faces[i+1]-faces[i]).cross(faces[i+2]-faces[i]).length_squared()<1e-14:return false
        for j in range(3):
            var a:String=str(faces[i+j])
            var b:String=str(faces[i+(j+1)%3])
            var key:String=a+"|"+b if a<b else b+"|"+a
            var row:Vector2i=edges.get(key,Vector2i.ZERO)
            row.x+=1
            row.y+=1 if a<b else -1
            edges[key]=row
    for key in edges:
        if edges[key]!=Vector2i(2,0):return false
    return edges.size()==240

static func rounded(source:ArrayMesh)->ArrayMesh:
    if source==null or source.get_faces().size()!=162:return null
    var bounds:AABB=source.get_aabb()
    if not bounds.size.is_finite() or not is_equal_approx(bounds.position.y,-.895) or not is_equal_approx(bounds.end.y,-.68):return null
    # Five smooth elliptical rings; fit the original exact local AABB.
    var rings:Array[Vector3]=[Vector3(.115,-.895,.16),Vector3(.119,-.858,.178),Vector3(.12,-.81,.19),Vector3(.117,-.745,.171),Vector3(.11,-.68,.14)]
    var natural:=AABB(Vector3(-.12,-.895,-.19),Vector3(.24,.215,.38))
    var points:Array[PackedVector3Array]=[]
    for ring in rings:
        var row:=PackedVector3Array()
        for i in range(16):
            var angle:float=TAU*float(i)/16.0
            var p:=Vector3(cos(angle)*ring.x,ring.y,sin(angle)*ring.z)
            row.append(bounds.position+(p-natural.position)/natural.size*bounds.size)
        points.append(row)
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    st.set_smooth_group(0)
    for row in range(4):
        for i in range(16):
            var j:int=(i+1)%16
            for p in [points[row][i],points[row][j],points[row+1][i],points[row][j],points[row+1][j],points[row+1][i]]:
                st.add_vertex(p)
    st.set_smooth_group(-1)
    var low:=Vector3(bounds.get_center().x,bounds.position.y,bounds.get_center().z)
    var high:=Vector3(bounds.get_center().x,bounds.end.y,bounds.get_center().z)
    for i in range(16):
        var j:int=(i+1)%16
        for p in [low,points[0][j],points[0][i],high,points[4][i],points[4][j]]:st.add_vertex(p)
    st.generate_normals()
    var candidate:ArrayMesh=st.commit()
    if candidate==null or not candidate.get_aabb().position.is_equal_approx(bounds.position) or not candidate.get_aabb().size.is_equal_approx(bounds.size) or not _closed(candidate):return null
    return mesh_with_uv(candidate)

# Canonical identity for the sole's unchanged hardware dependency only.
static func canonical(actor:Node3D,part:MeshInstance3D)->Dictionary:
    if not is_instance_valid(part):return {}
    var actual:Dictionary={"id":part.get_instance_id(),"mesh":part.mesh,"material":part.material_override,"transform":part.transform,"visible":part.visible}
    if str(part.name) not in PIECES or not actor.has_meta(FLAG):return actual
    if not _eligible(actor) or actor.get_meta(FLAG)!=true:return {}
    var bank:Variant=actor.get_meta(BANK,{})
    if not bank is Dictionary or not bank.get("rows") is Array or bank["rows"].size()!=2:return {}
    var row:Variant=bank["rows"][PIECES.find(str(part.name))]
    if not row is Dictionary or not _valid(part,row,true):return {}
    return {"id":row["id"],"mesh":row["mesh"],"material":row["material"],"transform":row["transform"],"visible":true}

static func _valid(part:MeshInstance3D,row:Dictionary,active:bool)->bool:
    if not is_instance_valid(part) or not part.visible or not Head._opaque(part,part.get_parent() as Node3D):return false
    var old:ArrayMesh=row.get("mesh") as ArrayMesh
    var next:ArrayMesh=row.get("next") as ArrayMesh
    var mat:StandardMaterial3D=row.get("material") as StandardMaterial3D
    var coat:StandardMaterial3D=row.get("coat") as StandardMaterial3D
    if old==null or next==null or mat==null or coat==null or old==next or mat==coat:return false
    if old.get_faces().size()!=162 or not _closed(next) or not old.get_aabb().position.is_equal_approx(next.get_aabb().position) or not old.get_aabb().size.is_equal_approx(next.get_aabb().size):return false
    if not coat.normal_enabled or coat.normal_scale!=1.0 or coat.roughness!=1.0 or coat.roughness_texture_channel!=BaseMaterial3D.TEXTURE_CHANNEL_RED or coat.albedo_color!=mat.albedo_color or coat.metallic!=mat.metallic or mat.roughness!=row.get("source_roughness"):return false
    if row.get("maps")!=[coat.albedo_texture,coat.roughness_texture,coat.normal_texture]:return false
    if part.get_instance_id()!=row.get("id") or part.get_parent().get_instance_id()!=row.get("parent") or part.transform!=row.get("transform") or part.mesh!=(next if active else old) or part.material_override!=(coat if active else mat):return false
    return true

static func select(actor:Node3D,enabled:bool)->bool:
    if not _eligible(actor):return false
    var active:bool=actor.has_meta(FLAG)
    if active and actor.get_meta(FLAG)!=true:return false
    var bank:Dictionary={}
    if actor.has_meta(BANK):
        var stored:Variant=actor.get_meta(BANK)
        if not stored is Dictionary:return false
        bank=stored
    elif active:return false
    else:
        if not enabled:return true
        var rows:Array[Dictionary]=[]
        var coats:Dictionary={}
        var maps:Dictionary={}
        for label in PIECES:
            var part:MeshInstance3D=actor.find_child(label,true,false) as MeshInstance3D
            if not is_instance_valid(part) or not part.visible or not Head._opaque(part,part.get_parent() as Node3D) or not part.mesh is ArrayMesh:return false
            var old:ArrayMesh=part.mesh as ArrayMesh
            var mat:StandardMaterial3D=part.material_override as StandardMaterial3D
            if mat==null:return false
            var next:ArrayMesh=rounded(old)
            var coat:StandardMaterial3D=coats.get(mat.get_instance_id()) as StandardMaterial3D
            if coat==null:
                coat=_coat(mat,maps.get(mat.roughness) as StandardMaterial3D)
                if coat!=null:
                    coats[mat.get_instance_id()]=coat
                    maps[mat.roughness]=coat
            if next==null or coat==null:return false
            rows.append({"id":part.get_instance_id(),"parent":part.get_parent().get_instance_id(),"transform":part.transform,"mesh":old,"next":next,"material":mat,"coat":coat,"source_roughness":mat.roughness,"maps":[coat.albedo_texture,coat.roughness_texture,coat.normal_texture]})
        bank={"rows":rows}
    var saved:Variant=bank.get("rows")
    if not saved is Array or saved.size()!=2:return false
    var parts:Array[MeshInstance3D]=[]
    for i in range(PIECES.size()):
        var part:MeshInstance3D=actor.find_child(PIECES[i],true,false) as MeshInstance3D
        if not saved[i] is Dictionary or not _valid(part,saved[i],active):return false
        parts.append(part)
    if enabled==active:return true
    for i in range(parts.size()):
        parts[i].mesh=saved[i]["next"] if enabled else saved[i]["mesh"]
        parts[i].material_override=saved[i]["coat"] if enabled else saved[i]["material"]
    if enabled:
        actor.set_meta(BANK,bank)
        actor.set_meta(FLAG,true)
    else:actor.remove_meta(FLAG)
    return true
