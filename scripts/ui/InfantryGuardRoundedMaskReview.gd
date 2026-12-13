extends RefCounted
class_name TarvokaInfantryGuardRoundedMaskReview

# Optional isolated sculpt candidate, NOT a production/default replacement.
# Keep the five existing vertical profile rings and exact attachment envelope.
# Sixteen superellipse samples soften the cheek silhouette without new nodes.
const Jaw=preload("res://scripts/ui/InfantryGuardJawReview.gd")
const Mask=preload("res://scripts/ui/InfantryGuardLowerMaskReview.gd")
const Face=preload("res://scripts/ui/InfantryGuardFaceFinish.gd")
const Head=preload("res://scripts/ui/InfantryGuardHeadComparison.gd")
const Surface=preload("res://scripts/ui/InfantryGuardMaskSurfaceReview.gd")
const FLAG:String="tarvoka_guard_rounded_mask_review"
const BANK:String=FLAG+"_bank"
const SEGMENTS:int=16
const TRIANGLES:int=160
const COS_LIMIT:float=0.72
const MIN_FACE_DOT:float=0.85

static func _outline(i:int)->Vector2:
    # Exact cardinal values and paired quarter samples, without tiny sin(TAU)
    # residues at the wrap seam. Superellipse exponent .5 retains armor flats.
    var quarter:int=posmod(i,SEGMENTS)/4
    var sample:int=posmod(i,4)
    var angle:float=float(sample)*TAU/float(SEGMENTS)
    var x:float=sqrt(maxf(0.0,cos(angle)))
    var z:float=sqrt(maxf(0.0,sin(angle)))
    match quarter:
        0:return Vector2(x,z)
        1:return Vector2(-z,x)
        2:return Vector2(-x,-z)
        _:return Vector2(z,-x)

static func _point(bounds:AABB,side:int,row:int,index:int)->Vector3:
    var profile:Vector4=Mask.PROFILE[row]
    var o:Vector2=_outline(index)
    return bounds.get_center()+bounds.size*0.5*Vector3((o.x*profile.y+profile.z)*float(side),profile.x,o.y*profile.y+profile.w)

static func _cap(bounds:AABB,side:int,row:int)->Vector3:
    var p:Vector4=Mask.PROFILE[row]
    return bounds.get_center()+bounds.size*0.5*Vector3(p.z*float(side),p.x,p.w)

static func _emit(faces:PackedVector3Array,a:Vector3,b:Vector3,c:Vector3,center:Vector3)->void:
    faces.append(a)
    if (b-a).cross(c-a).dot((a+b+c)/3.0-center)>0.0:
        faces.append(c)
        faces.append(b)
    else:
        faces.append(b)
        faces.append(c)

static func plate(source:ArrayMesh,side:int)->ArrayMesh:
    if side not in [-1,1] or source==null or source.get_surface_count()!=1 or source.get_blend_shape_count()!=0 or source.get_faces().size()!=240 or source.surface_get_primitive_type(0)!=Mesh.PRIMITIVE_TRIANGLES:
        return null
    if (source.surface_get_format(0)&(Mesh.ARRAY_FORMAT_TEX_UV|Mesh.ARRAY_FORMAT_TEX_UV2|Mesh.ARRAY_FORMAT_INDEX))!=0:
        return null
    var material:Material=source.surface_get_material(0)
    if material!=null and (not material is StandardMaterial3D or (material as StandardMaterial3D).normal_enabled):
        return null
    var bounds:AABB=source.get_aabb()
    if not bounds.position.is_finite() or not bounds.size.is_finite() or minf(bounds.size.x,minf(bounds.size.y,bounds.size.z))<=0.0:
        return null
    var center:Vector3=bounds.get_center()
    var faces:=PackedVector3Array()
    for row in range(Mask.PROFILE.size()-1):
        for i in range(SEGMENTS):
            var a:Vector3=_point(bounds,side,row,i)
            var b:Vector3=_point(bounds,side,row,i+1)
            var c:Vector3=_point(bounds,side,row+1,i+1)
            var d:Vector3=_point(bounds,side,row+1,i)
            _emit(faces,a,b,c,center)
            _emit(faces,a,c,d,center)
    var wall_corners:int=faces.size()
    for row in [0,Mask.PROFILE.size()-1]:
        for i in range(SEGMENTS):
            _emit(faces,_cap(bounds,side,row),_point(bounds,side,row,i),_point(bounds,side,row,i+1),center)
    return shaded_profile(source,faces,wall_corners,bounds,TRIANGLES)

# Shared normal/tangent construction for sealed ring profiles. The caller
# supplies the envelope contract, never snapped collision coordinates.
static func shaded_profile(source:ArrayMesh,faces:PackedVector3Array,wall_corners:int,bounds:AABB,triangles:int)->ArrayMesh:
    if source==null or faces.size()!=triangles*3 or wall_corners<=0 or wall_corners>=faces.size() or wall_corners%3!=0:
        return null
    var material:Material=source.surface_get_material(0)
    var face_normals:Array[Vector3]=[]
    var incidence:Dictionary={}
    for i in range(0,faces.size(),3):
        var n:Vector3=(faces[i+2]-faces[i]).cross(faces[i+1]-faces[i])
        if not n.is_finite() or n.length_squared()<1e-14:
            return null
        n=n.normalized()
        face_normals.append(n)
        if i>=wall_corners:
            continue
        for j in range(3):
            var point:Vector3=faces[i+j]
            var angle:float=(faces[i+(j+1)%3]-point).angle_to(faces[i+(j+2)%3]-point)
            if not is_finite(angle) or angle<=0.0:
                return null
            var rows:Array=incidence.get(point,[])
            rows.append({"n":n,"angle":angle})
            incidence[point]=rows
    var normals:=PackedVector3Array()
    var tangents:=PackedFloat32Array()
    normals.resize(faces.size())
    tangents.resize(faces.size()*4)
    for i in range(faces.size()):
        var n:Vector3=face_normals[int(i/3)]
        var next:Vector3=n
        if i<wall_corners:
            var sum:=Vector3.ZERO
            for row in incidence[faces[i]]:
                var other:Vector3=row["n"]
                if other.dot(n)>=COS_LIMIT:
                    sum+=other*float(row["angle"])
            if sum.length_squared()<1e-12:
                return null
            next=n.lerp(sum.normalized(),0.80).normalized()
        if not next.is_finite() or next.dot(n)<MIN_FACE_DOT:
            return null
        normals[i]=next
        var tangent:Vector3=Surface._safe_tangent(next)
        tangents[4*i]=tangent.x
        tangents[4*i+1]=tangent.y
        tangents[4*i+2]=tangent.z
        tangents[4*i+3]=1.0
    var arrays:Array=[]
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX]=faces
    arrays[Mesh.ARRAY_NORMAL]=normals
    arrays[Mesh.ARRAY_TANGENT]=tangents
    var mesh:=ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    mesh.surface_set_material(0,material)
    mesh.surface_set_name(0,source.surface_get_name(0))
    if mesh.get_faces().size()!=triangles*3 or not Face._same_bounds(bounds,mesh.get_aabb()):
        return null
    var output:Array=mesh.surface_get_arrays(0)
    if output[Mesh.ARRAY_VERTEX]!=faces or not Surface._basis_valid(output):
        return null
    var decoded:PackedVector3Array=output[Mesh.ARRAY_NORMAL]
    for i in range(decoded.size()):
        if decoded[i].dot(face_normals[int(i/3)])<MIN_FACE_DOT-0.0002:
            return null
    return mesh

static func select(actor:Node3D,enabled:bool)->bool:
    if not Head.eligible(actor) or not actor.has_meta(Jaw.FLAG) or not actor.has_meta(Mask.FLAG) or actor.has_meta(Surface.FLAG):
        return false
    var head:Node3D=actor.find_child("CabezaRig",true,false) as Node3D
    if not is_instance_valid(head):
        return false
    var chin:MeshInstance3D=head.get_node_or_null(NodePath(Jaw.CHIN)) as MeshInstance3D
    if not Head._opaque(chin,head) or not chin.visible or not chin.mesh is ArrayMesh or chin.mesh.get_faces().size()!=132:
        return false
    var current:bool=actor.has_meta(FLAG)
    var rows:Array=[]
    if actor.has_meta(BANK):
        var stored:Variant=actor.get_meta(BANK)
        if not stored is Array or stored.size()!=2:
            return false
        rows=stored
    elif current:
        return false
    else:
        if not enabled:
            return true
        for side in [-1,1]:
            var p:MeshInstance3D=head.get_node_or_null(NodePath(Jaw.CHEEK%side)) as MeshInstance3D
            if not Head._opaque(p,head) or not p.visible or not p.mesh is ArrayMesh or p.material_override!=chin.material_override or (p.material_override as StandardMaterial3D).normal_enabled:
                return false
            var next:ArrayMesh=plate(p.mesh as ArrayMesh,side)
            if next==null:
                return false
            rows.append({"id":p.get_instance_id(),"original":p.mesh,"candidate":next,"material":p.material_override,"transform":p.transform})
    var parts:Array[MeshInstance3D]=[]
    var targets:Array[Mesh]=[]
    for i in range(2):
        if not rows[i] is Dictionary:
            return false
        var row:Dictionary=rows[i]
        var side:int=-1 if i==0 else 1
        var p:MeshInstance3D=head.get_node_or_null(NodePath(Jaw.CHEEK%side)) as MeshInstance3D
        var old:ArrayMesh=row.get("original") as ArrayMesh
        var next:ArrayMesh=row.get("candidate") as ArrayMesh
        if not Head._opaque(p,head) or not p.visible or p.get_instance_id()!=row.get("id",-1) or old==null or next==null or old==next or old.get_faces().size()!=240 or next.get_faces().size()!=TRIANGLES*3 or not Face._same_bounds(old.get_aabb(),next.get_aabb()):
            return false
        if p.mesh!=(next if current else old) or p.material_override!=row.get("material") or p.material_override!=chin.material_override or p.transform!=row.get("transform") or (p.material_override as StandardMaterial3D).normal_enabled:
            return false
        parts.append(p)
        targets.append(next if enabled else old)
    if current==enabled:
        return true
    for i in range(parts.size()):
        parts[i].mesh=targets[i]
    if enabled:
        actor.set_meta(BANK,rows)
        actor.set_meta(FLAG,true)
    else:
        actor.remove_meta(FLAG)
    return true
