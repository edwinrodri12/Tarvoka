extends RefCounted
class_name TarvokaInfantryGuardIntegralMaskReview

# Opt-in lower-face inspection on the existing integral owner. Reuse the
# certified closed plates and chin mesh, not another actor or a new material.
const Jaw=preload("res://scripts/ui/InfantryGuardJawReview.gd")
const Mask=preload("res://scripts/ui/InfantryGuardLowerMaskReview.gd")
const Face=preload("res://scripts/ui/InfantryGuardFaceFinish.gd")
const FLAG:String="tarvoka_guard_integral_mask_review"
const BANK:String=FLAG+"_bank"
const OWNER:String="tarvoka_guard_integral_selection"
const LABELS:Array[String]=[Jaw.CHEEK%-1,Jaw.CHEEK%1,Jaw.CHIN]
const FACE_COUNTS:Array[int]=[240,240,132]

static func _opaque(mat:StandardMaterial3D)->bool:
    return mat!=null and mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and mat.albedo_color.a>=0.999

static func _plain_coat(mat:StandardMaterial3D)->bool:
    return _opaque(mat) and mat.albedo_texture==null and mat.roughness_texture==null and not mat.normal_enabled and not mat.emission_enabled and not mat.vertex_color_use_as_albedo

static func _parts(actor:Node3D)->Array[MeshInstance3D]:
    var parts:Array[MeshInstance3D]=[]
    if not is_instance_valid(actor) or actor.is_queued_for_deletion() or actor.get_meta("tarvoka_infantry_role","")!="line" or actor.get_meta("tarvoka_infantry_lod",0)!=8 or actor.get_meta(Face.FLAG,false)!=true or actor.has_meta(Jaw.FLAG) or actor.has_meta(Mask.FLAG):return parts
    var owner:Variant=actor.get_meta(OWNER,null)
    if not owner is Dictionary or typeof(owner.get("actor"))!=TYPE_INT or owner.get("actor")!=actor.get_instance_id():return parts
    var head:Node3D=actor.find_child("CabezaRig",true,false) as Node3D
    if not is_instance_valid(head):return parts
    for label in LABELS:
        var part:MeshInstance3D=head.get_node_or_null(NodePath(label)) as MeshInstance3D
        if not Face._valid(part,head):
            parts.clear()
            return parts
        parts.append(part)
    return parts

static func _build(actor:Node3D,parts:Array[MeshInstance3D])->Dictionary:
    var coat:StandardMaterial3D=parts[2].material_override as StandardMaterial3D
    # The reused plain chin material needs no UV/tangent data. Do not
    # silently put a textured or emissive shader onto a UV-less mesh.
    if not _plain_coat(coat):return {}
    var rows:Array[Dictionary]=[]
    for i in range(parts.size()):
        var part:MeshInstance3D=parts[i]
        if not part.mesh is SphereMesh:return {}
        var bounds:AABB=part.mesh.get_aabb()
        var next:ArrayMesh
        if i==2:
            if not bounds.get_center().is_zero_approx():return {}
            next=Jaw.Armor.molded_box(bounds.size,minf(bounds.size.x,minf(bounds.size.y,bounds.size.z))*0.29)
        else:
            next=Mask.plate(bounds,-1 if i==0 else 1)
        if next==null or next.get_faces().size()!=FACE_COUNTS[i] or not Face._same_bounds(bounds,next.get_aabb()):return {}
        rows.append({"id":part.get_instance_id(),"transform":part.transform,"original":part.mesh,"material":part.material_override,"candidate":next})
    return {"actor":actor.get_instance_id(),"rows":rows,"coat":coat}

static func _validate(actor:Node3D,parts:Array[MeshInstance3D],bank:Dictionary,active:bool)->bool:
    if bank.size()!=3 or typeof(bank.get("actor"))!=TYPE_INT or bank.get("actor")!=actor.get_instance_id():return false
    var rows:Variant=bank.get("rows")
    var coat:StandardMaterial3D=bank.get("coat") as StandardMaterial3D
    if not rows is Array or rows.size()!=3 or not _plain_coat(coat):return false
    var total:int=0
    for i in range(3):
        var row:Variant=rows[i]
        if not row is Dictionary or row.size()!=5:return false
        var part:MeshInstance3D=parts[i]
        var old:SphereMesh=row.get("original") as SphereMesh
        var next:ArrayMesh=row.get("candidate") as ArrayMesh
        var material:StandardMaterial3D=row.get("material") as StandardMaterial3D
        if old==null or next==null or not _opaque(material) or next.get_surface_count()!=1 or next.surface_get_primitive_type(0)!=Mesh.PRIMITIVE_TRIANGLES or next.get_faces().size()!=FACE_COUNTS[i] or not Face._same_bounds(old.get_aabb(),next.get_aabb()):return false
        if typeof(row.get("id"))!=TYPE_INT or row.get("id")!=part.get_instance_id() or row.get("transform")!=part.transform:return false
        if part.mesh!=(next if active else old) or part.material_override!=(coat if active else material):return false
        if i==2 and material!=coat:return false
        total+=int(old.get_faces().size()/3)
    return total>204

static func select(actor:Node3D,enabled:bool)->bool:
    var parts:Array[MeshInstance3D]=_parts(actor)
    if parts.size()!=3:return false
    var active:bool=actor.has_meta(FLAG)
    if active and (typeof(actor.get_meta(FLAG))!=TYPE_BOOL or actor.get_meta(FLAG)!=true):return false
    var bank:Dictionary={}
    if actor.has_meta(BANK):
        var stored:Variant=actor.get_meta(BANK)
        if not stored is Dictionary:return false
        bank=stored
    elif active:return false
    elif not enabled:return true
    else:bank=_build(actor,parts)
    if bank.is_empty() or not _validate(actor,parts,bank,active):return false
    if active==enabled:return true
    for i in range(3):
        var row:Dictionary=bank["rows"][i]
        parts[i].mesh=row["candidate"] if enabled else row["original"]
        parts[i].material_override=bank["coat"] if enabled else row["material"]
    if enabled:
        actor.set_meta(BANK,bank)
        actor.set_meta(FLAG,true)
    else:
        actor.remove_meta(FLAG)
    return true

static func evidence(actor:Node3D)->Dictionary:
    var parts:Array[MeshInstance3D]=_parts(actor)
    if parts.size()!=3 or not actor.has_meta(FLAG) or typeof(actor.get_meta(FLAG))!=TYPE_BOOL or actor.get_meta(FLAG)!=true:return {}
    var bank:Variant=actor.get_meta(BANK,null)
    if not bank is Dictionary or not _validate(actor,parts,bank,true):return {}
    var source_triangles:int=0
    var rows:Array[Dictionary]=[]
    for i in range(3):
        var p:MeshInstance3D=parts[i]
        source_triangles+=int((bank["rows"][i]["original"] as Mesh).get_faces().size()/3)
        rows.append({"name":LABELS[i],"triangles":int(FACE_COUNTS[i]/3),"mesh":str(p.mesh.get_instance_id()),"material":str(p.material_override.get_instance_id())})
    return {"actor":str(actor.get_instance_id()),"parts":rows,"triangles":204,"source_triangles":source_triangles,"new_textures":0}
