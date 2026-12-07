extends RefCounted
class_name TarvokaInfantryGuardEquipmentReview

# Optional battle art. The existing shoulder/physical grip actor is the
# rollback baseline. Never leave a partially refined actor on the map.
const Shoulder=preload("res://scripts/ui/InfantryGuardShoulderReview.gd")
const Boot=preload("res://scripts/ui/InfantryGuardBootFinish.gd")
const Trim=preload("res://scripts/ui/InfantryGuardHelmetTrim.gd")
const Armor=preload("res://scripts/ui/InfantryGuardArmorFinish.gd")
const Pack=preload("res://scripts/ui/InfantryGuardPackFinish.gd")
const FLAG: String="tarvoka_guard_equipment_review"
const PIECES: Array[String]=[
    "V2_CascoEsferoideCerrado","V2_Suela_-1","V2_Suela_1",
    "V3_IdentidadFrenteCascoMapa","V2_FaccionCasco",
    "Hombrera_-1","Hombrera_1","V3_IdentidadRodillaMapa_-1","V3_IdentidadRodillaMapa_1",
    "V3_IdentidadMochilaMapa","V2_FaccionMochilaDorsal","V2_CierreMochila"]
const FLAGS: Array[String]=[Boot.FLAG,Trim.FLAG,Armor.FLAG,Pack.FLAG,FLAG]

static func apply(model: Node3D)->bool:
    if not is_instance_valid(model) or model.is_queued_for_deletion() or str(model.get_meta("tarvoka_infantry_role",""))!="line" or int(model.get_meta("tarvoka_infantry_lod",0))!=8 or not bool(model.get_meta(Shoulder.FLAG,false)):
        return false
    for flag in FLAGS:
        if model.has_meta(flag):
            return false
    var snapshot: Array[Dictionary]=[]
    for label in PIECES:
        var part: MeshInstance3D=model.find_child(label,true,false) as MeshInstance3D
        if part==null or part.mesh==null or part.material_override==null:
            return false
        snapshot.append({"part":part,"mesh":part.mesh,"material":part.material_override,"transform":part.transform,"visible":part.visible})
    if Boot.apply(model) and Trim.apply(model) and Armor.apply(model) and Pack.apply(model):
        model.set_meta(FLAG,true)
        return true
    for row in snapshot:
        var part: MeshInstance3D=row["part"] as MeshInstance3D
        part.mesh=row["mesh"]
        part.material_override=row["material"]
        part.transform=row["transform"]
        part.visible=row["visible"]
    for flag in FLAGS:
        if model.has_meta(flag):
            model.remove_meta(flag)
    return false
