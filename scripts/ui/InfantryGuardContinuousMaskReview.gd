extends RefCounted
class_name TarvokaInfantryGuardContinuousMaskReview

# Isolated silhouette candidate: a continuous central plate in place of
# the small chin guard, reaching the underside of the existing visor.
# No extra nodes, materials, rig changes, or default gameplay changes.
const Rounded=preload("res://scripts/ui/InfantryGuardRoundedMaskReview.gd")
const Head=preload("res://scripts/ui/InfantryGuardHeadComparison.gd")
const Face=preload("res://scripts/ui/InfantryGuardFaceFinish.gd")
const Jaw=preload("res://scripts/ui/InfantryGuardJawReview.gd")
const Surface=preload("res://scripts/ui/InfantryGuardMaskSurfaceReview.gd")
const FLAG:String="tarvoka_guard_continuous_mask_review"
const BANK:String=FLAG+"_bank"
const TRIANGLES:int=192
# normalized y, half width, half depth, rear/forward offset
const PROFILE:Array[Vector4]=[
    Vector4(-1.0,.56,.56,0.0),Vector4(-.55,.88,.85,0.0),
    Vector4(0.0,1.0,1.0,0.0),Vector4(.70,.98,.86,-.08),
    Vector4(1.50,.89,.64,-.16),Vector4(1.87,.82,.48,-.20)]

static func envelope(source:AABB)->AABB:
    return AABB(source.position,source.size*Vector3(1.0,(1.0+PROFILE[-1].x)*0.5,1.0))

static func _point(bounds:AABB,row:int,index:int)->Vector3:
    var p:Vector4=PROFILE[row]
    var o:Vector2=Rounded._outline(index)
    return bounds.get_center()+bounds.size*0.5*Vector3(o.x*p.y,p.x,o.y*p.z+p.w)

static func _cap(bounds:AABB,row:int)->Vector3:
    var p:Vector4=PROFILE[row]
    return bounds.get_center()+bounds.size*0.5*Vector3(0.0,p.x,p.w)

static func plate(source:ArrayMesh)->ArrayMesh:
    if source==null or source.get_surface_count()!=1 or source.get_blend_shape_count()!=0 or source.get_faces().size()!=132 or source.surface_get_primitive_type(0)!=Mesh.PRIMITIVE_TRIANGLES:
        return null
    if (source.surface_get_format(0)&(Mesh.ARRAY_FORMAT_INDEX|Mesh.ARRAY_FORMAT_TEX_UV|Mesh.ARRAY_FORMAT_TEX_UV2))!=0:
        return null
    var material:Material=source.surface_get_material(0)
    if material!=null and (not material is StandardMaterial3D or (material as StandardMaterial3D).normal_enabled):
        return null
    var bounds:AABB=source.get_aabb()
    if not bounds.position.is_finite() or not bounds.size.is_finite() or minf(bounds.size.x,minf(bounds.size.y,bounds.size.z))<=0.0:
        return null
    var center:Vector3=envelope(bounds).get_center()
    var faces:=PackedVector3Array()
    for row in range(PROFILE.size()-1):
        for i in range(Rounded.SEGMENTS):
            var a:Vector3=_point(bounds,row,i)
            var b:Vector3=_point(bounds,row,i+1)
            var c:Vector3=_point(bounds,row+1,i+1)
            var d:Vector3=_point(bounds,row+1,i)
            Rounded._emit(faces,a,b,c,center)
            Rounded._emit(faces,a,c,d,center)
    var wall_corners:int=faces.size()
    for row in [0,PROFILE.size()-1]:
        for i in range(Rounded.SEGMENTS):
            Rounded._emit(faces,_cap(bounds,row),_point(bounds,row,i),_point(bounds,row,i+1),center)
    return Rounded.shaded_profile(source,faces,wall_corners,envelope(bounds),TRIANGLES)

static func _head_bounds(part:MeshInstance3D,mesh:Mesh)->AABB:
    return part.transform*mesh.get_aabb()

static func select(actor:Node3D,enabled:bool)->bool:
    if not Head.eligible(actor) or not actor.has_meta(Rounded.FLAG) or actor.has_meta(Surface.FLAG):
        return false
    var head:Node3D=actor.find_child("CabezaRig",true,false) as Node3D
    if not is_instance_valid(head):
        return false
    var chin:MeshInstance3D=head.get_node_or_null(NodePath(Jaw.CHIN)) as MeshInstance3D
    var visor:MeshInstance3D=head.get_node_or_null(NodePath(Face.VISOR)) as MeshInstance3D
    if not Head._opaque(chin,head) or not Head._opaque(visor,head) or not chin.visible or not visor.visible or not chin.mesh is ArrayMesh or (chin.material_override as StandardMaterial3D).normal_enabled:
        return false
    for side in [-1,1]:
        var cheek:MeshInstance3D=head.get_node_or_null(NodePath(Jaw.CHEEK%side)) as MeshInstance3D
        if not Head._opaque(cheek,head) or not cheek.visible or cheek.mesh.get_faces().size()!=Rounded.TRIANGLES*3 or cheek.material_override!=chin.material_override:
            return false
    var active:bool=actor.has_meta(FLAG)
    var bank:Dictionary={}
    if actor.has_meta(BANK):
        var stored:Variant=actor.get_meta(BANK)
        if not stored is Dictionary:
            return false
        bank=stored
    elif active:
        return false
    else:
        if chin.mesh.get_faces().size()!=132:
            return false
        if not enabled:
            return true
        var candidate:ArrayMesh=plate(chin.mesh as ArrayMesh)
        if candidate==null:
            return false
        bank={"id":chin.get_instance_id(),"original":chin.mesh,"candidate":candidate,"transform":chin.transform,"material":chin.material_override}
    var old:ArrayMesh=bank.get("original") as ArrayMesh
    var candidate:ArrayMesh=bank.get("candidate") as ArrayMesh
    if old==null or candidate==null or old==candidate or old.get_faces().size()!=132 or candidate.get_faces().size()!=TRIANGLES*3 or not Face._same_bounds(envelope(old.get_aabb()),candidate.get_aabb()):
        return false
    if chin.get_instance_id()!=bank.get("id",-1) or chin.mesh!=(candidate if active else old) or chin.transform!=bank.get("transform") or chin.material_override!=bank.get("material"):
        return false
    var original_bounds:AABB=_head_bounds(chin,old)
    var next_bounds:AABB=_head_bounds(chin,candidate)
    var visor_bounds:AABB=_head_bounds(visor,visor.mesh)
    # Permit only the intentional shallow contact under the visor.
    # The original lateral, bottom and front/back extrema remain exact.
    var overlap:float=next_bounds.end.y-visor_bounds.position.y
    if overlap<.002 or overlap>.009 or next_bounds.position.z<visor_bounds.position.z or not is_equal_approx(next_bounds.position.x,original_bounds.position.x) or not is_equal_approx(next_bounds.size.x,original_bounds.size.x) or not is_equal_approx(next_bounds.position.z,original_bounds.position.z) or not is_equal_approx(next_bounds.size.z,original_bounds.size.z) or not is_equal_approx(next_bounds.position.y,original_bounds.position.y):
        return false
    if active==enabled:
        return true
    chin.mesh=candidate if enabled else old
    if enabled:
        actor.set_meta(BANK,bank)
        actor.set_meta(FLAG,true)
    else:
        actor.remove_meta(FLAG)
    return true
