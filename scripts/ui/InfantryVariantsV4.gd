extends RefCounted
class_name TarvokaInfantryVariantsV4

# Four distinct physical 3D specialist kits plus existing native Engineer
# (five camp/specialist-related models including Engineer; six core including Guard) for infantry
# skeleton. Studio-only art. No changes to game balance, combat, capture,
# ammunition, healing or camp mechanics.
const ROLES := [
    "infantry_sniper","infantry_logistic",
    "infantry_medic","infantry_commando"
]
const FLAG := "tarvoka_infantry_variant_v4"
const KIT_V5 := "tarvoka_infantry_specialist_kit_v5"
const Sculpt = preload("res://scripts/ui/InfantrySculptFinishV2.gd")
const ROUNDED_KIT := ["V4_CapaCamuflajePrecision","V4_BolsaSuministros","V4_KitMedicoVerde",
    "V4_BotiquinCintura","V4_FundaInstrumentos"]
const MARKER := {
    "infantry_sniper":"V4_CanonPrecision",
    "infantry_logistic":"V4_BolsaSuministros",
    "infantry_medic":"V4_KitMedicoVerde",
    "infantry_commando":"V4_VisoresComando"
}

static func supports(role: String) -> bool:
    return role in ROLES

static func _mat(color: Color, metal: float=0.03, rough: float=0.70) -> StandardMaterial3D:
    var mat:=StandardMaterial3D.new()
    color.a=1.0
    mat.albedo_color=color
    mat.metallic=metal
    mat.roughness=rough
    mat.transparency=BaseMaterial3D.TRANSPARENCY_DISABLED
    return mat

static func _box(parent: Node3D, part: String, pos: Vector3,
        dims: Vector3, mat: StandardMaterial3D,
        degrees: Vector3=Vector3.ZERO) -> MeshInstance3D:
    var mesh:=BoxMesh.new()
    mesh.size=dims
    var piece:=MeshInstance3D.new()
    piece.name=part
    piece.mesh=mesh
    if part in ROUNDED_KIT or part.begins_with("V4_ModuloSuministro_") or part.begins_with("V4_HombreraEspecial_"):
        var profile: Array[Vector3] = [
            Vector3(dims.x*0.38,-dims.y*0.50,dims.z*0.38),
            Vector3(dims.x*0.50,-dims.y*0.37,dims.z*0.50),
            Vector3(dims.x*0.50,dims.y*0.37,dims.z*0.50),
            Vector3(dims.x*0.38,dims.y*0.50,dims.z*0.38)]
        piece.mesh=Sculpt._organic_mesh(profile,12,PackedFloat32Array(),0.42)
        piece.set_meta(KIT_V5,true)
    piece.material_override=mat
    piece.position=pos
    piece.rotation_degrees=degrees
    parent.add_child(piece)
    return piece

static func _tube(parent: Node3D, part: String, pos: Vector3,
        length: float, radius: float, mat: StandardMaterial3D,
        degrees: Vector3=Vector3(0,0,90)) -> MeshInstance3D:
    var mesh:=CylinderMesh.new()
    mesh.top_radius=radius
    mesh.bottom_radius=radius
    mesh.height=length
    mesh.radial_segments=12
    var piece:=MeshInstance3D.new()
    piece.name=part
    piece.mesh=mesh
    piece.position=pos
    piece.rotation_degrees=degrees
    piece.material_override=mat
    parent.add_child(piece)
    return piece

static func _orb(parent: Node3D, part: String, pos: Vector3,
        dims: Vector3, mat: StandardMaterial3D) -> MeshInstance3D:
    var mesh:=SphereMesh.new()
    mesh.radius=0.5
    mesh.height=1.0
    mesh.radial_segments=12
    mesh.rings=6
    var piece:=MeshInstance3D.new()
    piece.name=part
    piece.mesh=mesh
    piece.position=pos
    piece.scale=dims
    piece.material_override=mat
    parent.add_child(piece)
    return piece

static func apply(model: Node3D, role: String, faction_color: Color,
        hero: bool) -> bool:
    if model==null or not supports(role):
        return false
    if not bool(model.get_meta("tarvoka_infantry_sculpt_finish_v2",false)):
        return false
    if model.has_meta(FLAG):
        return false
    var upper: Node3D=model.find_child("TorsoRig",true,false) as Node3D
    var head: Node3D=model.find_child("CabezaRig",true,false) as Node3D
    var gun: Node3D=model.find_child("ArmamentoRig",true,false) as Node3D
    if upper==null or head==null or gun==null:
        return false
    var color:=Color(faction_color.r,faction_color.g,faction_color.b,1.0)
    var accent:=_mat(color,0.12,0.46)
    var armor:=_mat(Color("#617373"),0.25,0.52)
    var dark:=_mat(Color("#222d31"),0.08,0.78)
    var steel:=_mat(Color("#a3b1b4"),0.56,0.32)
    var glass:=_mat(Color("#204a60"),0.23,0.13)
    var pack:=_mat(Color("#536f5d"),0.02,0.84)
    var white:=_mat(Color("#e8efea"),0.01,0.72)
    match role:
        "infantry_sniper":
            # Long precision barrel, dedicated glass optic and two bipod feet.
            _tube(gun,"V4_CanonPrecision",Vector3(1.02,0.01,-0.02),
                0.58,0.034,steel)
            _tube(gun,"V4_BocachaPrecision",Vector3(1.30,0.01,-0.02),
                0.11,0.065,dark)
            _tube(gun,"V4_OpticaPrecision",Vector3(0.20,0.22,-0.01),
                0.45,0.075,dark)
            _orb(gun,"V4_CristalPrecision",Vector3(0.44,0.22,-0.01),
                Vector3(0.03,0.12,0.12),glass)
            _box(upper,"V4_CapaCamuflajePrecision",Vector3(0,0.30,0.20),
                Vector3(0.59,0.28,0.38),pack)
            _box(upper,"V4_FaccionPrecision",Vector3(0,0.12,-0.407),
                Vector3(0.30,0.10,0.035),accent)
            if hero:
                for side in [-1,1]:
                    _tube(gun,"V4_BipodePrecision_%d"%side,
                        Vector3(0.89,-0.23,float(side)*0.085),
                        0.43,0.022,steel,Vector3(0,0,18+side*15))
        "infantry_logistic":
            # A supply specialist ON FOOT, distinct from the G16 truck.
            _box(upper,"V4_BolsaSuministros",Vector3(0,0.03,0.58),
                Vector3(0.61,0.66,0.34),pack)
            for side in [-1,1]:
                _box(upper,"V4_ModuloSuministro_%d"%side,
                    Vector3(float(side)*0.36,-0.12,0.47),
                    Vector3(0.22,0.35,0.23),armor)
                _box(upper,"V4_MarcaCarga_%d"%side,
                    Vector3(float(side)*0.37,0.09,0.592),
                    Vector3(0.17,0.075,0.028),accent)
            _box(upper,"V4_EtiquetaLogistica",Vector3(0,0.21,0.769),
                Vector3(0.42,0.13,0.035),accent)
            if hero:
                for side in [-1,1]:
                    _tube(upper,"V4_CantimploraSuministro_%d"%side,
                        Vector3(float(side)*0.31,-0.34,0.36),
                        0.28,0.072,steel,Vector3.ZERO)
        "infantry_medic":
            # Neutral white medical plus over green, not a Red Cross emblem.
            _box(upper,"V4_KitMedicoVerde",Vector3(-0.27,-0.08,0.55),
                Vector3(0.48,0.53,0.27),pack)
            _box(upper,"V4_MarcaMedicaVertical",
                Vector3(-0.27,-0.08,0.702),
                Vector3(0.11,0.34,0.038),white)
            _box(upper,"V4_MarcaMedicaHorizontal",
                Vector3(-0.27,-0.08,0.726),
                Vector3(0.32,0.11,0.038),white)
            _box(upper,"V4_InsigniaMedicaFaccion",
                Vector3(0,0.22,-0.389),
                Vector3(0.44,0.12,0.04),accent)
            _box(upper,"V4_BotiquinCintura",Vector3(0.35,-0.38,-0.05),
                Vector3(0.23,0.24,0.20),pack)
            if hero:
                _tube(upper,"V4_VendaEsteril",Vector3(0.36,-0.15,0.38),
                    0.26,0.09,white,Vector3(90,0,0))
                _box(upper,"V4_FundaInstrumentos",Vector3(-0.34,-0.34,0.25),
                    Vector3(0.12,0.24,0.09),steel)
        "infantry_commando":
            # FS-24: three night optics, suppressed rifle and field radio.
            for side in [-1,0,1]:
                var lens_name:String=(
                    "V4_VisoresComando" if side==0 else
                    "V4_OpticaComando_%d"%side)
                _tube(head,lens_name,Vector3(float(side)*0.14,0.40,-0.36),
                    0.19,0.065,dark,Vector3(90,0,0))
                _orb(head,"V4_CristalNV_%d"%side,
                    Vector3(float(side)*0.14,0.40,-0.47),
                    Vector3(0.11,0.11,0.04),glass)
            _tube(gun,"V4_SilenciadorComando",Vector3(1.02,0,0),
                0.38,0.062,dark)
            _tube(upper,"V4_AntenaComando",Vector3(0.27,0.53,0.40),
                0.59,0.019,steel,Vector3.ZERO)
            _box(upper,"V4_InsigniaFS24",Vector3(0.25,0.25,-0.30),
                Vector3(0.16,0.12,0.036),accent)
            if hero:
                for side in [-1,1]:
                    _box(upper,"V4_HombreraEspecial_%d"%side,
                        Vector3(float(side)*0.43,0.25,-0.02),
                        Vector3(0.19,0.13,0.27),dark)
        _:
            return false
    if role=="infantry_logistic":
        var pack_badge: Node3D=model.find_child("V4_EtiquetaLogistica",true,false) as Node3D
        if pack_badge!=null:
            pack_badge.position.z=0.756
    if role=="infantry_medic":
        var cross_v: Node3D=model.find_child("V4_MarcaMedicaVertical",true,false) as Node3D
        var cross_h: Node3D=model.find_child("V4_MarcaMedicaHorizontal",true,false) as Node3D
        if cross_v!=null and cross_h!=null:
            cross_v.position.z=0.692
            cross_h.position.z=0.705
    # Align the existing native flash to the visible specialist silhouette.
    var flash: Node3D=gun.find_child("V2_DestelloDisparo3D",true,false) as Node3D
    if flash!=null:
        if role=="infantry_sniper":
            flash.position.x=1.355
        elif role=="infantry_commando":
            flash.position.x=1.21
    # Compact physical service props, distinct from the carried kits.
    # They are hidden except during the original visual work animation.
    if role in ["infantry_medic","infantry_logistic"]:
        var service:=Node3D.new()
        service.name=Sculpt.SERVICE_RIG
        upper.add_child(service)
        service.visible=false
        if role=="infantry_medic":
            _box(service,"V6_MedicalPouch",Vector3(0,0.045,-0.035),Vector3(0.22,0.15,0.13),pack)
            _box(service,"V6_MedicalBandage",Vector3(0,0.08,-0.108),Vector3(0.13,0.045,0.02),white)
        else:
            _box(service,"V6_SupplyCase",Vector3(0,0.04,-0.045),Vector3(0.25,0.18,0.15),armor)
            _box(service,"V6_SupplyFaction",Vector3(0,0.07,-0.128),Vector3(0.18,0.05,0.02),accent)
        _box(service,"V6_ServiceHandle",Vector3(0,-0.04,0.018),Vector3(0.13,0.035,0.04),dark)
    if not _refine_specialist(model,role,hero,accent,dark,pack,white):
        return false
    if not _refine_v14_kit(model,role,hero):
        return false
    if not _refine_signature_v40(model,role,hero):
        return false
    if not _refine_medical_marks_v42(model,role,hero):
        return false
    if not _refine_medical_front_v44(model,role,hero):
        return false
    if not Sculpt.refine_v17_kit(model,role,hero):
        return false
    if not _refine_v20_accessories(model,role,hero):
        return false
    if not _refine_medic_v64(model,role,hero):
        return false
    if not _refine_medic_service_v65(model,role,hero):
        return false
    if not _refine_medic_waist_v66(model,role,hero):
        return false
    if not _refine_medic_helmet_v67(model,role,hero):
        return false
    if not _refine_medic_armor_v69(model,role,hero):
        return false
    if not _refine_medic_case_v70(model,role,hero):
        return false
    if not _refine_medic_harness_v75(model,role,hero):
        return false
    if not _refine_medic_case_v76(model,role,hero):
        return false
    if not _refine_medic_shoulders_v77(model,role,hero):
        return false
    if not _refine_medic_dorsal_v82(model,role,hero):
        return false
    if not _refine_medic_pack_closure_v83(model,role,hero):
        return false
    if not _refine_medic_strap_identifiers_v85(model,role,hero):
        return false
    if not _refine_medic_front_plates_v86(model,role,hero):
        return false
    if not _refine_logistic_pack_v94(model,role,hero):
        return false
    if not _refine_logistic_canteens_v95(model,role,hero):
        return false
    # Dedicated optic colors stay distinct from the common helmet visor.
    # Reuse the existing closed lens meshes and their exact mount positions.
    if role=="infantry_commando":
        for side in [-1,0,1]:
            var lens: MeshInstance3D=_node(model,"V4_CristalNV_%d"%side) as MeshInstance3D
            if lens==null:
                return false
            lens.material_override=_mat(Color("#316a62") if side==0 else Color("#285650"),0.16,0.085)
    elif role=="infantry_sniper":
        var lens: MeshInstance3D=_node(model,"V4_CristalPrecision") as MeshInstance3D
        if lens==null:
            return false
        lens.material_override=_mat(Color("#365e74"),0.16,0.085)
    # Base sculpt is finished before these specialist pieces exist.
    # Apply the same cached surface classes and damage palette only to
    # the newly attached parts; base material identities stay unchanged.
    if not Sculpt._finish_family_materials(model,hero):
        return false
    model.set_meta(KIT_V5,true)
    model.set_meta(FLAG,role)
    model.set_meta("tarvoka_infantry_variant_visual_only",true)
    model.set_meta("tarvoka_infantry_variant_hero",hero)
    return true

const KIT_V9 := "tarvoka_infantry_specialist_silhouette_v9"
const KIT_V9_MAIN := {
    "infantry_sniper":"V4_CapaCamuflajePrecision",
    "infantry_logistic":"V4_BolsaSuministros",
    "infantry_medic":"V4_KitMedicoVerde",
    "infantry_commando":"OpticaComandoBase"
}

static func _node(model: Node3D,label: String) -> Node3D:
    return model.find_child(label,true,false) as Node3D

static func _hide(model: Node3D,label: String) -> void:
    var part: Node3D=_node(model,label)
    if part!=null:
        part.visible=false

static func _reshape(model: Node3D,label: String,profile: Array[Vector3],
        pos: Vector3,hero: bool,shape: float=0.58) -> bool:
    var part: MeshInstance3D=_node(model,label) as MeshInstance3D
    if part==null:
        return false
    part.mesh=Sculpt._organic_mesh(profile,16 if hero else 10,PackedFloat32Array(),shape)
    part.position=pos
    part.scale=Vector3.ONE
    part.set_meta(KIT_V9,true)
    return true

# Distinct closed kit silhouettes, not new tactical abilities. Replace
# redundant V1 blocks only on the finished model. Keep the V1 comparison.
static func _refine_specialist(model: Node3D,role: String,hero: bool,
        accent: StandardMaterial3D,dark: StandardMaterial3D,pack: StandardMaterial3D,
        white: StandardMaterial3D) -> bool:
    var upper: Node3D=_node(model,"TorsoRig")
    var head: Node3D=_node(model,"CabezaRig")
    if upper==null or head==null:
        return false
    match role:
        "infantry_sniper":
            # Low-profile soft reconnaissance mantle; no rigid box on neck.
            if not _reshape(model,"V4_CapaCamuflajePrecision",[
                    Vector3(0.16,-0.18,0.075),Vector3(0.26,-0.11,0.12),
                    Vector3(0.315,0.00,0.135),Vector3(0.28,0.07,0.11),
                    Vector3(0.15,0.12,0.065)],Vector3(0,0.23,0.27),hero,0.8):
                return false
            var mantle: MeshInstance3D=_node(model,"V4_CapaCamuflajePrecision") as MeshInstance3D
            mantle.material_override=pack
            if hero:
                for side in [-1,1]:
                    _box(upper,"V9_MantleSeam_%d"%side,Vector3(float(side)*0.18,0.26,0.395),
                        Vector3(0.022,0.14,0.016),dark,Vector3(0,0,float(side)*18))
            var rear: Node3D=_node(model,"V2_MochilaOrganica")
            if rear!=null:
                rear.scale=Vector3(0.87,0.85,0.73)
            var tag: Node3D=_node(model,"V2_FaccionMochilaDorsal")
            if tag!=null:
                tag.position.z=0.467
            _hide(model,"MiraPrecisionBase")
            _hide(model,"CanonPrecisionBase")
        "infantry_logistic":
            # One visible transport pack replaces overlapping prototype
            # boxes. The underlying V2 shape is retained for comparison QA.
            _hide(model,"CargaLogisticaBase")
            _hide(model,"V2_MochilaOrganica")
            _hide(model,"V2_CierreMochila")
            _hide(model,"V2_FaccionMochilaDorsal")
            _hide(model,"V3_IdentidadMochilaMapa")
            if not _reshape(model,"V4_BolsaSuministros",[
                    Vector3(0.20,-0.32,0.105),Vector3(0.287,-0.275,0.157),
                    Vector3(0.31,-0.13,0.175),Vector3(0.31,0.18,0.175),
                    Vector3(0.255,0.29,0.145),Vector3(0.19,0.33,0.105)],
                    Vector3(0,0.03,0.53),hero,0.48):
                return false
            var tag: Node3D=_node(model,"V4_EtiquetaLogistica")
            if tag!=null:
                tag.position=Vector3(0,0.16,0.707)
            for side in [-1,1]:
                _hide(model,"V2_BolsilloCurvo_%d"%side)
                var module: Node3D=_node(model,"V4_ModuloSuministro_%d"%side)
                if module!=null:
                    module.position=Vector3(float(side)*0.31,-0.10,0.49)
                var label: Node3D=_node(model,"V4_MarcaCarga_%d"%side)
                if label!=null:
                    label.position=Vector3(float(side)*0.31,-0.015,0.608)
                _box(upper,"V9_CargaCincha_%d"%side,Vector3(float(side)*0.19,0.02,0.706),
                    Vector3(0.045,0.43,0.022),dark)
            if hero:
                _box(upper,"V9_CargaAsa",Vector3(0,0.37,0.53),Vector3(0.20,0.045,0.055),dark)
        "infantry_medic":
            _hide(model,"BotiquinMedicoBase")
            _hide(model,"IdentificadorMedicoBase")
            # A compact medical bag, diagonal strap and front white symbol
            # identify the role at tactical distance, without changing faction.
            if not _reshape(model,"V4_KitMedicoVerde",[
                    Vector3(0.15,-0.245,0.093),Vector3(0.215,-0.19,0.133),
                    Vector3(0.24,-0.10,0.145),Vector3(0.24,0.13,0.145),
                    Vector3(0.20,0.22,0.122),Vector3(0.15,0.265,0.09)],
                    Vector3(-0.27,-0.08,0.535),hero,0.52):
                return false
            var cross_v: Node3D=_node(model,"V4_MarcaMedicaVertical")
            var cross_h: Node3D=_node(model,"V4_MarcaMedicaHorizontal")
            if cross_v!=null and cross_h!=null:
                cross_v.position=Vector3(-0.27,-0.075,0.682)
                cross_h.position=Vector3(-0.27,-0.075,0.696)
            _box(upper,"V9_MedicalHarness",Vector3(-0.14,-0.02,-0.315),
                Vector3(0.065,0.49,0.043),dark,Vector3(0,0,-26))
            _box(upper,"V9_MedicalFrontVertical",Vector3(0.205,-0.075,-0.359),
                Vector3(0.055,0.15,0.024),white)
            _box(upper,"V9_MedicalFrontHorizontal",Vector3(0.205,-0.075,-0.368),
                Vector3(0.14,0.05,0.024),white)
        "infantry_commando":
            # Retain the exact three optics. The inherited square bracket
            # becomes a fitted housing, and the duplicate radio mast is hidden.
            if not _reshape(model,"OpticaComandoBase",[
                    Vector3(0.145,-0.068,0.061),Vector3(0.22,-0.045,0.077),
                    Vector3(0.23,0.021,0.083),Vector3(0.18,0.065,0.055)],
                    Vector3(0,0.41,-0.345),hero,0.52):
                return false
            var mount: MeshInstance3D=_node(model,"OpticaComandoBase") as MeshInstance3D
            mount.material_override=dark
            _hide(model,"AntenaComandoBase")
            for side in [-1,1]:
                var plate: Node3D=_node(model,"V4_HombreraEspecial_%d"%side)
                var arm: Node3D=_node(model,"BrazoRig_%d"%side)
                if plate!=null and arm!=null:
                    plate.get_parent().remove_child(plate)
                    arm.add_child(plate)
                    plate.position=Vector3(0,0.015,0.04)
                    plate.rotation_degrees=Vector3.ZERO
            # Keep a compact radio anchored to the original torso pack.
            _box(upper,"V9_FS24_Radio",Vector3(0.235,0.22,0.44),
                Vector3(0.14,0.25,0.11),dark)
            _box(upper,"V9_FS24_RadioFaction",Vector3(0.235,0.24,0.502),
                Vector3(0.11,0.075,0.021),accent)
        _:
            return false
    model.set_meta(KIT_V9,role)
    return true

const KIT_V14 := "tarvoka_infantry_specialist_finish_v14"

# Reshape existing equipment rather than adding more draw nodes.
static func _refine_v14_kit(model: Node3D,role: String,hero: bool) -> bool:
    var signature: MeshInstance3D=_node(model,str(KIT_V9_MAIN[role])) as MeshInstance3D
    if signature==null:
        return false
    match role:
        "infantry_sniper":
            var mantle: StandardMaterial3D=signature.material_override as StandardMaterial3D
            if mantle==null:
                return false
            signature.material_override=mantle.duplicate() as StandardMaterial3D
            (signature.material_override as StandardMaterial3D).albedo_color=Color("#596754")
            for side in [-1,1]:
                var seam: MeshInstance3D=_node(model,"V9_MantleSeam_%d"%side) as MeshInstance3D
                if seam!=null:
                    seam.position.z=0.385
                    seam.scale=Vector3(0.75,0.92,0.8)
        "infantry_logistic":
            for side in [-1,1]:
                var module: MeshInstance3D=_node(model,"V4_ModuloSuministro_%d"%side) as MeshInstance3D
                if module==null:
                    return false
                module.mesh=Sculpt._organic_mesh([
                    Vector3(0.078,-0.165,0.081),Vector3(0.108,-0.135,0.111),
                    Vector3(0.11,0.10,0.114),Vector3(0.094,0.151,0.095),
                    Vector3(0.069,0.172,0.071)],14 if hero else 10,PackedFloat32Array(),0.48)
        "infantry_medic":
            var bag: StandardMaterial3D=signature.material_override as StandardMaterial3D
            if bag==null:
                return false
            signature.material_override=bag.duplicate() as StandardMaterial3D
            (signature.material_override as StandardMaterial3D).albedo_color=Color("#46695b")
            var harness: MeshInstance3D=_node(model,"V9_MedicalHarness") as MeshInstance3D
            if harness==null:
                return false
            harness.mesh=Sculpt._organic_mesh([
                Vector3(0.025,-0.24,0.012),Vector3(0.035,-0.18,0.020),
                Vector3(0.035,0.18,0.020),Vector3(0.025,0.24,0.012)],10,PackedFloat32Array(),0.55)
        "infantry_commando":
            var radio: MeshInstance3D=_node(model,"V9_FS24_Radio") as MeshInstance3D
            if radio==null:
                return false
            radio.mesh=Sculpt._organic_mesh([
                Vector3(0.052,-0.124,0.040),Vector3(0.070,-0.097,0.055),
                Vector3(0.070,0.090,0.055),Vector3(0.052,0.124,0.040)],12,PackedFloat32Array(),0.48)
        _:
            return false
    model.set_meta(KIT_V14,role)
    return true

const SIGNATURE_V40 := "tarvoka_infantry_specialty_signature_v40"
const SIGNATURE_ROLES_V40 := ["infantry_sniper","infantry_medic"]

# Reuse the main kit mesh and its original parent/position. Refine BEFORE
# V17 fits its three attachments to the actual rear surface.
static func _refine_signature_v40(model: Node3D,role: String,hero: bool)->bool:
    if not hero or role not in SIGNATURE_ROLES_V40:
        return true
    var part: MeshInstance3D=_node(model,str(KIT_V9_MAIN[role])) as MeshInstance3D
    if part==null or part.mesh==null:
        return false
    var before: AABB=part.mesh.get_aabb()
    var profile: Array[Vector3]=[]
    var shape: float=0.80
    if role=="infantry_sniper":
        # Wide folded upper mantle, tapered lower drape, shallow rear.
        # Original seam mounts remain inside the new contour.
        profile.assign([
            Vector3(0.158,-0.194,0.075),
            Vector3(0.226,-0.159,0.098),
            Vector3(0.282,-0.11,0.120),
            Vector3(0.317,-0.067,0.127),
            Vector3(0.350,0.00,0.135),
            Vector3(0.331,0.038,0.129),
            Vector3(0.281,0.077,0.110),
            Vector3(0.226,0.109,0.089),
            Vector3(0.150,0.132,0.065)])
        shape=0.73
    else:
        # Compact rectangular medical case with defined cap and lower
        # padding. Preserve the center rear face and existing white cross.
        profile.assign([
            Vector3(0.153,-0.267,0.090),
            Vector3(0.192,-0.239,0.117),
            Vector3(0.223,-0.197,0.133),
            Vector3(0.240,-0.10,0.145),
            Vector3(0.240,0.025,0.145),
            Vector3(0.240,0.13,0.145),
            Vector3(0.224,0.203,0.133),
            Vector3(0.207,0.232,0.122),
            Vector3(0.165,0.279,0.090)])
        shape=0.44
    part.mesh=Sculpt._organic_mesh(profile,24,PackedFloat32Array(),shape)
    part.set_meta("tarvoka_v40_original_bounds",before)
    model.set_meta(SIGNATURE_V40,role)
    return true

const MEDICAL_MARKS_V42 := "tarvoka_infantry_medical_marks_v42"

# Preserve white medical symbols but fit both sides of each closed thin
# relief to the actual curved surface, instead of projecting white boxes.
static func _fit_medical_mark_v42(mark: MeshInstance3D,shell: MeshInstance3D,
        center: Vector2,half_size: Vector2,rear: bool)->bool:
    if mark==null or shell==null or mark.get_parent()!=shell.get_parent():
        return false
    var w: float=half_size.x
    var h: float=half_size.y
    var source: ArrayMesh=Sculpt._organic_mesh([
        Vector3(w*0.82,-h,0.002),
        Vector3(w,-h*0.82,0.004),
        Vector3(w,h*0.82,0.004),
        Vector3(w*0.82,h,0.002)],16,PackedFloat32Array(),0.44)
    var vertices: PackedVector3Array=source.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
    var tool:=SurfaceTool.new()
    tool.begin(Mesh.PRIMITIVE_TRIANGLES)
    var samples: Dictionary={}
    for point in vertices:
        var xy:=Vector2(point.x+center.x,point.y+center.y)
        if not samples.has(xy):
            samples[xy]=Sculpt.kit_rear_surface(shell.mesh,xy.x,xy.y) if rear else Sculpt.boot_front_surface_v32(shell.mesh,xy.x,xy.y)
        var surface: float=samples[xy]
        if not is_finite(surface):
            return false
        tool.add_vertex(shell.transform*Vector3(xy.x,xy.y,surface+point.z))
    tool.generate_normals()
    mark.mesh=tool.commit()
    mark.transform=Transform3D.IDENTITY
    mark.set_meta("tarvoka_v42_surface",str(shell.name))
    mark.set_meta("tarvoka_v42_rear",rear)
    return true

static func _refine_medical_marks_v42(model: Node3D,role: String,hero: bool)->bool:
    if not hero or role!="infantry_medic":
        return true
    var bag: MeshInstance3D=_node(model,"V4_KitMedicoVerde") as MeshInstance3D
    var chest: MeshInstance3D=_node(model,"V2_CorazaPectoralHermetica") as MeshInstance3D
    if bag==null or chest==null:
        return false
    for label in ["V4_MarcaMedicaVertical","V4_MarcaMedicaHorizontal","V9_MedicalFrontVertical","V9_MedicalFrontHorizontal"]:
        var rear: bool=label.begins_with("V4_")
        var vertical: bool=label.ends_with("Vertical")
        var center: Vector2=Vector2(0,0.005) if rear else Vector2(0.165,-0.095)
        var half_size: Vector2
        if rear:
            half_size=Vector2(0.043,0.14) if vertical else Vector2(0.135,0.043)
        else:
            half_size=Vector2(0.022,0.062) if vertical else Vector2(0.063,0.022)
        var mark: MeshInstance3D=_node(model,label) as MeshInstance3D
        if not _fit_medical_mark_v42(mark,bag if rear else chest,center,half_size,rear):
            return false
    model.set_meta(MEDICAL_MARKS_V42,4)
    return true

const MEDICAL_FRONT_V44 := "tarvoka_infantry_medical_front_v44"

# The two original front markings were hidden by the weapon in several
# poses. Place a compact, contrasting medical identifier on the existing
# upper medical faction plate. Keep the original faction plate visible
# around it and retain the two V42 rear reliefs unchanged.
static func _refine_medical_front_v44(model: Node3D,role: String,hero: bool)->bool:
    if not hero or role!="infantry_medic":
        return true
    var plate: MeshInstance3D=_node(model,"V4_InsigniaMedicaFaccion") as MeshInstance3D
    var vertical: MeshInstance3D=_node(model,"V9_MedicalFrontVertical") as MeshInstance3D
    var horizontal: MeshInstance3D=_node(model,"V9_MedicalFrontHorizontal") as MeshInstance3D
    if plate==null or plate.mesh==null or vertical==null or horizontal==null:
        return false
    var front: float=Sculpt.boot_front_surface_v32(plate.mesh,0.0,0.0)
    if not is_finite(front):
        return false
    var backing: MeshInstance3D=_box(plate.get_parent() as Node3D,
        "V44_MedicalBacking",plate.transform*Vector3(0,0,front+0.0015),
        Vector3(0.146,0.106,0.009),_mat(Color("#233c34"),0.0,0.86))
    backing.rotation=plate.rotation
    backing.mesh=Sculpt._organic_mesh([
        Vector3(0.058,-0.053,0.003),
        Vector3(0.073,-0.041,0.0045),
        Vector3(0.073,0.041,0.0045),
        Vector3(0.058,0.053,0.003)],16,PackedFloat32Array(),0.48)
    backing.set_meta("tarvoka_v44_plate",str(plate.name))
    backing.set_meta("tarvoka_v44_contact",Vector3(0,0,front))
    if not _fit_medical_mark_v42(vertical,backing,Vector2.ZERO,Vector2(0.017,0.041),false):
        return false
    if not _fit_medical_mark_v42(horizontal,backing,Vector2.ZERO,Vector2(0.048,0.016),false):
        return false
    model.set_meta(MEDICAL_FRONT_V44,true)
    return true

const MEDIC_V64 := "tarvoka_medic_case_finish_v64"
const MEDIC_SEAMS_V81 := "tarvoka_medic_continuous_seams_v81"

# High-detail medic only: two closed, surface-fitted seams on the
# original medical case, plus a compact wrapped sterile roll. Keep
# the white medical identity, animation mounts and Android LOD8 intact.
static func _refine_medic_v64(model: Node3D,role: String,hero: bool)->bool:
    if role!="infantry_medic" or not hero:
        return true
    var bag: MeshInstance3D=_node(model,"V4_KitMedicoVerde") as MeshInstance3D
    var roll: MeshInstance3D=_node(model,"V4_VendaEsteril") as MeshInstance3D
    if bag==null or bag.mesh==null or roll==null or not roll.mesh is CylinderMesh:
        return false
    var seam_material: StandardMaterial3D=_mat(Color("#304d42"),0.02,0.83)
    # V81: preserve the two original seam nodes and 96 triangles each.
    # Eight longitudinal stations follow the real curved case, replacing
    # V64's long chord that buried the thin seam across the center.
    var stations: Array[float]=[-0.169,-0.147,-0.10,-0.035,0.035,0.10,0.147,0.169]
    for side in [-1,1]:
        var tool:=SurfaceTool.new()
        tool.begin(Mesh.PRIMITIVE_TRIANGLES)
        var samples: Dictionary={}
        var rings: Array[PackedVector3Array]=[]
        for row in range(stations.size()):
            var y: float=stations[row]
            var end_ring: bool=row==0 or row==stations.size()-1
            var w: float=0.009 if end_ring else 0.014
            var high: float=0.009 if end_ring else 0.012
            var contour: Array[Vector2]=[Vector2(-w,-0.004),Vector2(w,-0.004),
                Vector2(w,0.006),Vector2(w*0.65,high),Vector2(-w*0.65,high),Vector2(-w,0.006)]
            var ring:=PackedVector3Array()
            for point in contour:
                var xy:=Vector2(float(side)*0.175+point.x,y)
                if not samples.has(xy):
                    samples[xy]=Sculpt.kit_rear_surface(bag.mesh,xy.x,xy.y)
                var rear: float=samples[xy]
                if not is_finite(rear):
                    return false
                ring.append(Vector3(xy.x,xy.y,rear+point.y))
            rings.append(ring)
        for row in range(rings.size()-1):
            for i in range(6):
                var j: int=(i+1)%6
                for vertex in [rings[row][i],rings[row][j],rings[row+1][i],
                        rings[row][j],rings[row+1][j],rings[row+1][i]]:
                    tool.add_vertex(vertex)
        var low_y: float=stations[0]
        var top_y: float=stations[-1]
        var x: float=float(side)*0.175
        var low_z: float=Sculpt.kit_rear_surface(bag.mesh,x,low_y)
        var top_z: float=Sculpt.kit_rear_surface(bag.mesh,x,top_y)
        if not is_finite(low_z) or not is_finite(top_z):
            return false
        samples[Vector2(x,low_y)]=low_z
        samples[Vector2(x,top_y)]=top_z
        var low:=Vector3(x,low_y,low_z+0.003)
        var top:=Vector3(x,top_y,top_z+0.003)
        for i in range(6):
            var j: int=(i+1)%6
            for vertex in [low,rings[0][j],rings[0][i],top,rings[-1][i],rings[-1][j]]:
                tool.add_vertex(vertex)
        tool.generate_normals()
        var seam:=MeshInstance3D.new()
        seam.name="V64_MedicalCaseSeam_%d"%side
        seam.mesh=tool.commit()
        seam.material_override=seam_material
        seam.set_meta("tarvoka_v64_surface_samples",samples.size())
        seam.set_meta("tarvoka_v81_continuous_seam",true)
        bag.add_child(seam)
    # The former uniform white cylinder gains shaped caps and two
    # dark retaining bands. The original pivot/size envelope stays fixed.
    roll.mesh=Sculpt._organic_mesh([
        Vector3(0.054,-0.13,0.054),Vector3(0.075,-0.113,0.075),
        Vector3(0.081,-0.087,0.081),Vector3(0.081,0.087,0.081),
        Vector3(0.075,0.113,0.075),Vector3(0.054,0.13,0.054)],
        20,PackedFloat32Array(),1.0)
    roll.material_override=_mat(Color("#d3dfd3"),0.0,0.86)
    var band_material: StandardMaterial3D=_mat(Color("#3c5147"),0.02,0.88)
    for side in [-1,1]:
        var band:=MeshInstance3D.new()
        band.name="V64_MedicalRollBand_%d"%side
        band.mesh=Sculpt._organic_mesh([
            Vector3(0.079,-0.016,0.079),Vector3(0.088,-0.012,0.088),
            Vector3(0.088,0.012,0.088),Vector3(0.079,0.016,0.079)],
            16,PackedFloat32Array(),1.0)
        band.position.y=float(side)*0.060
        band.material_override=band_material
        roll.add_child(band)
    model.set_meta(MEDIC_V64,4)
    model.set_meta(MEDIC_SEAMS_V81,2)
    return true

const MEDIC_SERVICE_V65 := "tarvoka_medic_service_finish_v65"

# Sculpt the held medical pouch rather than altering the hand/prop rig.
# Both reliefs conform to the actual curved front face and retain the
# original opaque cloth palette; no extra geometry in tactical LOD8.
static func _refine_medic_service_v65(model: Node3D,role: String,hero: bool)->bool:
    if role!="infantry_medic" or not hero:
        return true
    var pouch: MeshInstance3D=_node(model,"V6_MedicalPouch") as MeshInstance3D
    var dressing: MeshInstance3D=_node(model,"V6_MedicalBandage") as MeshInstance3D
    var holder: Node3D=_node(model,Sculpt.SERVICE_RIG)
    var handle: Node3D=_node(model,"V6_ServiceHandle")
    if pouch==null or dressing==null or holder==null or handle==null:
        return false
    if pouch.get_parent()!=holder or dressing.get_parent()!=holder or handle.get_parent()!=holder:
        return false
    # The dressing remains the original mesh node, now a rounded
    # sealed relief instead of a floating rectangular strip.
    if not _fit_medical_mark_v42(dressing,pouch,Vector2(0,0.030),Vector2(0.062,0.020),false):
        return false
    dressing.material_override=_mat(Color("#d8e2d7"),0.0,0.88)
    var closure:=MeshInstance3D.new()
    closure.name="V65_MedicalPouchClosure"
    closure.material_override=_mat(Color("#2c473c"),0.0,0.86)
    holder.add_child(closure)
    if not _fit_medical_mark_v42(closure,pouch,Vector2(0,-0.031),Vector2(0.076,0.007),false):
        return false
    model.set_meta(MEDIC_SERVICE_V65,2)
    return true

const MEDIC_WAIST_V66 := "tarvoka_medic_waist_pouch_v66"
const MEDIC_WAIST_V84 := "tarvoka_medic_waist_bevel_v84"

# Sample the actual outward (+X) face of the right hip medical pouch.
# All coordinates are local to its existing closed mesh.
static func medic_waist_surface_v66(mesh: Mesh,y: float,z: float)->float:
    var faces: PackedVector3Array=mesh.get_faces()
    var origin:=Vector3(mesh.get_aabb().end.x+1.0,y,z)
    var closest: float=-INF
    for i in range(0,faces.size(),3):
        var hit: Variant=Geometry3D.ray_intersects_triangle(origin,Vector3.LEFT,faces[i],faces[i+1],faces[i+2])
        if hit is Vector3:
            closest=maxf(closest,(hit as Vector3).x)
    return closest

# Two small fitted components on the outside face: lid lip and lock.
# Reuse the original pouch, parent, center and LOD8 silhouette.
static func _refine_medic_waist_v66(model: Node3D,role: String,hero: bool)->bool:
    if role!="infantry_medic" or not hero:
        return true
    var pouch: MeshInstance3D=_node(model,"V4_BotiquinCintura") as MeshInstance3D
    if pouch==null or pouch.mesh==null:
        return false
    # V84: retain the original two reliefs, 96 triangles each. Eight
    # stations across the outward face replace long chords of the old
    # organic mesh; beveled exposed faces follow the actual pouch shell.
    var specs: Array[Dictionary]=[
        {"name":"V66_MedicHipFlap","center":0.062,"w":0.078,"h":0.022,"depth":0.009,"color":Color("#365348")},
        {"name":"V66_MedicHipLatch","center":0.012,"w":0.025,"h":0.019,"depth":0.010,"color":Color("#263c35")}]
    var stations: Array[float]=[-1.0,-0.78,-0.48,-0.16,0.16,0.48,0.78,1.0]
    for spec in specs:
        var w: float=spec["w"]
        var h: float=spec["h"]
        var depth: float=spec["depth"]
        var center: float=spec["center"]
        var tool:=SurfaceTool.new()
        tool.begin(Mesh.PRIMITIVE_TRIANGLES)
        var samples: Dictionary={}
        var rings: Array[PackedVector3Array]=[]
        for row in range(stations.size()):
            var z: float=w*stations[row]
            var end_ring: bool=row==0 or row==stations.size()-1
            var q: float=h*(0.58 if end_ring else (0.94 if row==1 or row==6 else 1.0))
            var high: float=depth*(0.75 if end_ring else 1.0)
            var contour: Array[Vector2]=[Vector2(-q,-0.004),Vector2(q,-0.004),
                Vector2(q,0.0045),Vector2(q*0.65,high),Vector2(-q*0.65,high),Vector2(-q,0.0045)]
            var ring:=PackedVector3Array()
            for point in contour:
                var yz:=Vector2(center+point.x,z)
                if not samples.has(yz):
                    samples[yz]=medic_waist_surface_v66(pouch.mesh,yz.x,yz.y)
                var surface: float=samples[yz]
                if not is_finite(surface):
                    return false
                ring.append(Vector3(surface+point.y,yz.x,yz.y))
            rings.append(ring)
        for row in range(rings.size()-1):
            for i in range(6):
                var j: int=(i+1)%6
                for vertex in [rings[row][i],rings[row][j],rings[row+1][i],
                        rings[row][j],rings[row+1][j],rings[row+1][i]]:
                    tool.add_vertex(vertex)
        var low_x: float=medic_waist_surface_v66(pouch.mesh,center,-w)
        var top_x: float=medic_waist_surface_v66(pouch.mesh,center,w)
        if not is_finite(low_x) or not is_finite(top_x):
            return false
        samples[Vector2(center,-w)]=low_x
        samples[Vector2(center,w)]=top_x
        var low:=Vector3(low_x+0.003,center,-w)
        var top:=Vector3(top_x+0.003,center,w)
        for i in range(6):
            var j: int=(i+1)%6
            for vertex in [low,rings[0][j],rings[0][i],top,rings[-1][i],rings[-1][j]]:
                tool.add_vertex(vertex)
        tool.generate_normals()
        var detail:=MeshInstance3D.new()
        detail.name=str(spec["name"])
        detail.mesh=tool.commit()
        detail.material_override=_mat(spec["color"],0.02,0.85)
        detail.set_meta("tarvoka_v66_samples",samples.size())
        detail.set_meta("tarvoka_v84_waist_bevel",true)
        pouch.add_child(detail)
    model.set_meta(MEDIC_WAIST_V66,2)
    model.set_meta(MEDIC_WAIST_V84,2)
    return true

const MEDIC_HELMET_V67 := "tarvoka_medic_helmet_identity_v67"
const MEDIC_HELMET_SURFACE_V68 := "tarvoka_medic_helmet_surface_v68"
const MEDIC_HELMET_SUBDIVISIONS_V68 := 4

# Canonicalize shared sample coordinates so adjacent fan triangles and
# perimeter walls use exactly the same surface vertices.
static func _medic_helmet_sample_v68(shell: Mesh,side: int,cy: float,cz: float,
        p: Vector2,cache: Dictionary)->Vector3:
    var key:=Vector2(snappedf(p.x,0.000001),snappedf(p.y,0.000001))
    if not cache.has(key):
        var y: float=cy+key.y
        var z: float=cz+float(side)*key.x
        var x: float=Sculpt.side_surface_v34(shell,side,y,z)
        cache[key]=Vector3(x,y,z)
    return cache[key]

static func _medic_helmet_face_v68(tool: SurfaceTool,side: int,a: Vector3,b: Vector3,c: Vector3)->void:
    var outside:=Vector3(float(side)*0.005,0,0)
    var inside:=Vector3(-float(side)*0.003,0,0)
    for vertex in [a+outside,b+outside,c+outside,a+inside,c+inside,b+inside]:
        tool.add_vertex(vertex)

# A single watertight medical plus per side, not two overlapping bars.
# The upper lateral shell is above the ear protection/rail and leaves
# the original front faction badge, rear shield and optics untouched.
static func _refine_medic_helmet_v67(model: Node3D,role: String,hero: bool)->bool:
    if role!="infantry_medic" or not hero:
        return true
    var shell: MeshInstance3D=_node(model,"V2_CascoEsferoideCerrado") as MeshInstance3D
    if shell==null or shell.mesh==null:
        return false
    var bounds: AABB=shell.mesh.get_aabb()
    var cy: float=bounds.position.y+bounds.size.y*0.75
    var cz: float=bounds.get_center().z-0.025
    var reach: float=0.054
    var half_stroke: float=0.018
    # CCW, star-shaped polygon with no internal duplicate edges.
    var outline: Array[Vector2]=[
        Vector2(-half_stroke,-reach),Vector2(half_stroke,-reach),Vector2(half_stroke,-half_stroke),Vector2(reach,-half_stroke),
        Vector2(reach,half_stroke),Vector2(half_stroke,half_stroke),Vector2(half_stroke,reach),Vector2(-half_stroke,reach),
        Vector2(-half_stroke,half_stroke),Vector2(-reach,half_stroke),Vector2(-reach,-half_stroke),Vector2(-half_stroke,-half_stroke)]
    var material: StandardMaterial3D=_mat(Color("#e8efea"),0.01,0.76)
    for side in [-1,1]:
        var cache: Dictionary={}
        var tool:=SurfaceTool.new()
        tool.begin(Mesh.PRIMITIVE_TRIANGLES)
        var n: int=MEDIC_HELMET_SUBDIVISIONS_V68
        var outside:=Vector3(float(side)*0.005,0,0)
        var inside:=Vector3(-float(side)*0.003,0,0)
        # A single coarse fan could cut through the curved helmet even
        # though all its vertices were above the shell. Subdivide the
        # actual projected surface and its matching perimeter, not merely
        # the outline. Keep the original symbol dimensions and node names.
        for i in range(outline.size()):
            var j: int=(i+1)%outline.size()
            var edge_start: Vector2=outline[i]
            var edge_end: Vector2=outline[j]
            for u in range(n):
                for v in range(n-u):
                    var sample_origin: Vector3=_medic_helmet_sample_v68(shell.mesh,side,cy,cz,(edge_start*float(u)+edge_end*float(v))/float(n),cache)
                    var sample_u: Vector3=_medic_helmet_sample_v68(shell.mesh,side,cy,cz,(edge_start*float(u+1)+edge_end*float(v))/float(n),cache)
                    var sample_v: Vector3=_medic_helmet_sample_v68(shell.mesh,side,cy,cz,(edge_start*float(u)+edge_end*float(v+1))/float(n),cache)
                    if not sample_origin.is_finite() or not sample_u.is_finite() or not sample_v.is_finite():
                        return false
                    _medic_helmet_face_v68(tool,side,sample_origin,sample_u,sample_v)
                    if u+v<n-1:
                        var sample_uv: Vector3=_medic_helmet_sample_v68(shell.mesh,side,cy,cz,(edge_start*float(u+1)+edge_end*float(v+1))/float(n),cache)
                        if not sample_uv.is_finite():
                            return false
                        _medic_helmet_face_v68(tool,side,sample_u,sample_uv,sample_v)
            for k in range(n):
                var sample_origin: Vector3=_medic_helmet_sample_v68(shell.mesh,side,cy,cz,edge_start.lerp(edge_end,float(k)/float(n)),cache)
                var sample_u: Vector3=_medic_helmet_sample_v68(shell.mesh,side,cy,cz,edge_start.lerp(edge_end,float(k+1)/float(n)),cache)
                if not sample_origin.is_finite() or not sample_u.is_finite():
                    return false
                for vertex in [sample_u+outside,sample_origin+outside,sample_origin+inside,sample_u+outside,sample_origin+inside,sample_u+inside]:
                    tool.add_vertex(vertex)
        tool.generate_normals()
        var mark:=MeshInstance3D.new()
        mark.name="V67_MedicHelmetPlus_%d"%side
        mark.mesh=tool.commit()
        mark.material_override=material
        mark.set_meta("tarvoka_v67_shell",str(shell.name))
        mark.set_meta("tarvoka_v67_side",side)
        mark.set_meta("tarvoka_v68_samples",cache.size())
        shell.add_child(mark)
    model.set_meta(MEDIC_HELMET_SURFACE_V68,2)
    model.set_meta(MEDIC_HELMET_V67,2)
    return true

const MEDIC_COMMERCIAL_V69 := "tarvoka_medic_commercial_finish_v69"

# Closed armor plate projected to the existing outward arm surface.
# Four contour rings and 20 sectors define a beveled, tapered silhouette;
# all points lie in the central section of the actual forearm shell.
static func _medic_forearm_plate_v69(shell: MeshInstance3D,side: int,mat: StandardMaterial3D)->bool:
    var bounds: AABB=shell.mesh.get_aabb()
    var center: Vector3=bounds.get_center()
    var half_y: float=bounds.size.y*0.31
    var half_z: float=bounds.size.z*0.32
    var depth: float=0.010
    var source: ArrayMesh=Sculpt._organic_mesh([
        Vector3(0.003,-half_y,half_z*0.61),
        Vector3(depth*0.76,-half_y*0.74,half_z*0.91),
        Vector3(depth,-half_y*0.27,half_z),
        Vector3(depth,half_y*0.27,half_z),
        Vector3(depth*0.76,half_y*0.74,half_z*0.91),
        Vector3(0.003,half_y,half_z*0.61)],20,PackedFloat32Array(),0.54)
    var samples: Dictionary={}
    var tool:=SurfaceTool.new()
    tool.begin(Mesh.PRIMITIVE_TRIANGLES)
    for point in source.get_faces():
        var yz:=Vector2(center.y+point.y,center.z+point.z)
        if not samples.has(yz):
            samples[yz]=Sculpt.side_surface_v34(shell.mesh,side,yz.x,yz.y)
        var surface: float=samples[yz]
        if not is_finite(surface):
            return false
        # Source X is thickness; no reflection of the triangle winding.
        tool.add_vertex(Vector3(surface+point.x+float(side)*0.002,yz.x,yz.y))
    tool.generate_normals()
    var plate:=MeshInstance3D.new()
    plate.name="V69_ArmorForearm_%d"%side
    plate.mesh=tool.commit()
    plate.material_override=mat
    plate.set_meta("tarvoka_v69_samples",samples.size())
    shell.add_child(plate)
    return true

static func _refine_medic_armor_v69(model: Node3D,role: String,hero: bool)->bool:
    if role!="infantry_medic" or not hero:
        return true
    var ceramic: StandardMaterial3D=_mat(Color("#8c9d99"),0.11,0.64)
    for side in [-1,1]:
        var shell: MeshInstance3D=_node(model,"V2_AntebrazoCerrado_%d"%side) as MeshInstance3D
        if shell==null or shell.mesh==null or not _medic_forearm_plate_v69(shell,side,ceramic):
            return false
    model.set_meta(MEDIC_COMMERCIAL_V69,2)
    return true

const MEDIC_CASE_V70 := "tarvoka_medic_case_hardware_v70"

# Keep the closed case and fitted white cross; two low-profile rounded
# fasteners sit on the actual rear surface above and outside the symbol.
static func _refine_medic_case_v70(model: Node3D,role: String,hero: bool)->bool:
    if role!="infantry_medic" or not hero:
        return true
    var bag: MeshInstance3D=_node(model,"V4_KitMedicoVerde") as MeshInstance3D
    if bag==null or bag.mesh==null:
        return false
    bag.material_override=_mat(Color("#405c50"),0.12,0.62)
    var hardware: StandardMaterial3D=_mat(Color("#293b3a"),0.27,0.51)
    for side in [-1,1]:
        var latch: MeshInstance3D=_box(bag.get_parent() as Node3D,
            "V70_MedicCaseLatch_%d"%side,Vector3.ZERO,Vector3(0.070,0.040,0.009),hardware)
        if not _fit_medical_mark_v42(latch,bag,Vector2(float(side)*0.105,0.184),Vector2(0.035,0.020),true):
            return false
    model.set_meta(MEDIC_CASE_V70,2)
    return true

# V75: a two-point load-bearing harness conforms to the real V72 chest.
# Reuse the original left strap and preserve medical and faction markings.
const MEDIC_HARNESS_V75 := "tarvoka_medic_harness_v75"

static func _refine_medic_harness_v75(model: Node3D,role: String,hero: bool)->bool:
    if role!="infantry_medic" or not hero:
        return true
    var chest: MeshInstance3D=_node(model,"V2_CorazaPectoralHermetica") as MeshInstance3D
    var left: MeshInstance3D=_node(model,"V9_MedicalHarness") as MeshInstance3D
    if chest==null or chest.mesh==null or left==null or left.get_parent()!=chest.get_parent():
        return false
    var upper: Node3D=chest.get_parent() as Node3D
    var fabric: StandardMaterial3D=_mat(Color("#344942"),0.0,0.92)
    var metal: StandardMaterial3D=_mat(Color("#7d9189"),0.18,0.61)
    var source: ArrayMesh=Sculpt._organic_mesh([
        Vector3(0.022,-0.16,0.006),Vector3(0.037,-0.13,0.012),
        Vector3(0.040,-0.04,0.013),Vector3(0.039,0.085,0.013),
        Vector3(0.028,0.16,0.006)],12,PackedFloat32Array(),0.54)
    var points: PackedVector3Array=source.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
    for side in [-1,1]:
        var strap: MeshInstance3D=left
        if side>0:
            strap=MeshInstance3D.new()
            strap.name="V75_MedicHarnessRight"
            upper.add_child(strap)
        var tool:=SurfaceTool.new()
        tool.begin(Mesh.PRIMITIVE_TRIANGLES)
        var samples: Dictionary={}
        for point in points:
            var xy:=Vector2(point.x+float(side)*(0.215+0.10*point.y),point.y+0.005)
            if not samples.has(xy):
                samples[xy]=Sculpt.boot_front_surface_v32(chest.mesh,xy.x,xy.y)
            var surface: float=samples[xy]
            if not is_finite(surface):
                return false
            tool.add_vertex(chest.transform*Vector3(xy.x,xy.y,surface+point.z-0.006))
        tool.generate_normals()
        strap.mesh=tool.commit()
        strap.transform=Transform3D.IDENTITY
        strap.material_override=fabric
        strap.set_meta("tarvoka_v75_surface",str(chest.name))
        strap.set_meta("tarvoka_v75_samples",samples.size())
        # Buckles are on the actual raised textile, not on the old flat vest.
        var center: Vector3=chest.transform*Vector3(float(side)*0.223,0.085,0)
        var buckle: MeshInstance3D=_box(upper,"V75_MedicHarnessBuckle_%d"%side,
            Vector3.ZERO,Vector3(0.048,0.042,0.008),metal)
        if not _fit_medical_mark_v42(buckle,strap,Vector2(center.x,center.y),Vector2(0.024,0.021),false):
            return false
    model.set_meta(MEDIC_HARNESS_V75,4)
    return true

# V76: protected medical case. Keep the closed V40 shell, white cross,
# all V17/V64/V70 contact positions and the original case mount.
const MEDIC_CASE_V76 := "tarvoka_medic_case_protection_v76"

static func _refine_medic_case_v76(model: Node3D,role: String,hero: bool)->bool:
    if role!="infantry_medic" or not hero:
        return true
    var bag: MeshInstance3D=_node(model,"V4_KitMedicoVerde") as MeshInstance3D
    if bag==null or bag.mesh==null:
        return false
    var rail_mat: StandardMaterial3D=_mat(Color("#7b8d84"),0.15,0.62)
    var seam_mat: StandardMaterial3D=_mat(Color("#273d36"),0.02,0.84)
    # Two low-profile molded impact rails outside the emblem and latches.
    # Sample the actual V40 curved rear rather than a flat offset plate.
    var source: ArrayMesh=Sculpt._organic_mesh([
        Vector3(0.105,-0.012,0.007),Vector3(0.135,-0.008,0.016),
        Vector3(0.135,0.008,0.016),Vector3(0.105,0.012,0.007)],
        16,PackedFloat32Array(),0.50)
    var points: PackedVector3Array=source.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
    for side in [-1,1]:
        var seam: MeshInstance3D=_node(model,"V64_MedicalCaseSeam_%d"%side) as MeshInstance3D
        if seam==null or seam.get_parent()!=bag:
            return false
        seam.material_override=seam_mat
        seam.set_meta("tarvoka_v76_contrast_seam",true)
        var tool:=SurfaceTool.new()
        tool.begin(Mesh.PRIMITIVE_TRIANGLES)
        var samples: Dictionary={}
        for point in points:
            var xy:=Vector2(point.x,point.y+float(side)*0.232)
            if not samples.has(xy):
                samples[xy]=Sculpt.kit_rear_surface(bag.mesh,xy.x,xy.y)
            var rear: float=samples[xy]
            if not is_finite(rear):
                return false
            tool.add_vertex(Vector3(xy.x,xy.y,rear+point.z+0.005))
        tool.generate_normals()
        var rail:=MeshInstance3D.new()
        rail.name="V76_MedicCaseRail_%d"%side
        rail.mesh=tool.commit()
        rail.material_override=rail_mat
        rail.set_meta("tarvoka_v76_samples",samples.size())
        bag.add_child(rail)
    model.set_meta(MEDIC_CASE_V76,4)
    return true

# V77: separate the soft-looking shoulder crown from rigid impact armor.
# Existing V72 shell, exact lateral faction badge and animated arm pivot stay.
const MEDIC_SHOULDERS_V77 := "tarvoka_medic_shoulders_v77"

# V78 uses identical 192 triangles per plate, but a regular projected
# outline and buried back avoid the V77 coarse faces clipping the shoulder.
const MEDIC_SHOULDERS_V78 := "tarvoka_medic_shoulders_v78"
const MEDIC_SHOULDERS_V79 := "tarvoka_medic_shoulders_v79"

# V79: the actual closed textile sleeve can extend farther back than
# the shoulder shell. Project onto their combined outward envelope in
# shoulder-local coordinates, not merely onto the ceramic base.
static func _medic_shoulder_point_v78(shell: MeshInstance3D,sleeve_faces: PackedVector3Array,face: int,xy: Vector2,depth: float,samples: Dictionary,sleeve_support: Dictionary)->Vector3:
    if not samples.has(xy):
        var outer_surface: float=Sculpt.boot_front_surface_v32(shell.mesh,xy.x,xy.y) if face<0 else Sculpt.kit_rear_surface(shell.mesh,xy.x,xy.y)
        if not is_finite(outer_surface):
            return Vector3.INF
        var origin:=Vector3(xy.x,xy.y,float(face))
        var direction:=Vector3(0,0,-float(face))
        for i in range(0,sleeve_faces.size(),3):
            var hit: Variant=Geometry3D.ray_intersects_triangle(origin,direction,sleeve_faces[i],sleeve_faces[i+1],sleeve_faces[i+2])
            if hit is Vector3:
                var z: float=(hit as Vector3).z
                if float(face)*z>float(face)*outer_surface:
                    outer_surface=z
                    sleeve_support[xy]=true
        samples[xy]=outer_surface
    var surface: float=samples[xy]
    if not is_finite(surface):
        return Vector3.INF
    return Vector3(xy.x,xy.y,surface+float(face)*depth)

static func _medic_shoulder_tri_v78(tool: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,face: int)->void:
    tool.add_vertex(a)
    tool.add_vertex(b if face>0 else c)
    tool.add_vertex(c if face>0 else b)

static func _refine_medic_shoulders_v77(model: Node3D,role: String,hero: bool)->bool:
    if role!="infantry_medic" or not hero:
        return true
    var ceramic: StandardMaterial3D=_mat(Color("#52666a"),0.16,0.56)
    var outline: Array[Vector2]=[
        Vector2(0,1),Vector2(0.54,1),Vector2(0.84,0.84),Vector2(1,0.52),
        Vector2(1,0),Vector2(1,-0.52),Vector2(0.84,-0.84),Vector2(0.54,-1),
        Vector2(0,-1),Vector2(-0.54,-1),Vector2(-0.84,-0.84),Vector2(-1,-0.52),
        Vector2(-1,0),Vector2(-1,0.52),Vector2(-0.84,0.84),Vector2(-0.54,1)]
    var center:=Vector2(0,-0.015)
    for side in [-1,1]:
        var shell: MeshInstance3D=_node(model,"Hombrera_%d"%side) as MeshInstance3D
        var sleeve: MeshInstance3D=_node(model,"V2_MangaCerrada_%d"%side) as MeshInstance3D
        if shell==null or shell.mesh==null or sleeve==null or sleeve.mesh==null or shell.get_parent()!=sleeve.get_parent():
            return false
        var sleeve_faces: PackedVector3Array=sleeve.mesh.get_faces()
        var to_shell: Transform3D=shell.transform.affine_inverse()*sleeve.transform
        for i in range(sleeve_faces.size()):
            sleeve_faces[i]=to_shell*sleeve_faces[i]
        for face in [-1,1]:
            var samples: Dictionary={}
            var sleeve_support: Dictionary={}
            var top: Array[PackedVector3Array]=[]
            var bottom: Array[PackedVector3Array]=[]
            var top_center: Vector3=_medic_shoulder_point_v78(shell,sleeve_faces,face,center,0.021,samples,sleeve_support)
            var bottom_center: Vector3=_medic_shoulder_point_v78(shell,sleeve_faces,face,center,-0.006,samples,sleeve_support)
            if not top_center.is_finite() or not bottom_center.is_finite():
                return false
            for row in range(3):
                var radius: float=[0.34,0.68,1.0][row]
                var depth: float=0.010 if row==2 else 0.021
                var upper:=PackedVector3Array()
                var lower:=PackedVector3Array()
                for unit in outline:
                    var xy: Vector2=center+unit*Vector2(0.091,0.065)*radius
                    var up: Vector3=_medic_shoulder_point_v78(shell,sleeve_faces,face,xy,depth,samples,sleeve_support)
                    var down: Vector3=_medic_shoulder_point_v78(shell,sleeve_faces,face,xy,-0.006,samples,sleeve_support)
                    if not up.is_finite() or not down.is_finite():
                        return false
                    upper.append(up)
                    lower.append(down)
                top.append(upper)
                bottom.append(lower)
            var tool:=SurfaceTool.new()
            tool.begin(Mesh.PRIMITIVE_TRIANGLES)
            for i in range(outline.size()):
                var j: int=(i+1)%outline.size()
                _medic_shoulder_tri_v78(tool,top_center,top[0][i],top[0][j],face)
                _medic_shoulder_tri_v78(tool,bottom_center,bottom[0][i],bottom[0][j],-face)
                for row in range(2):
                    _medic_shoulder_tri_v78(tool,top[row][i],top[row+1][i],top[row+1][j],face)
                    _medic_shoulder_tri_v78(tool,top[row][i],top[row+1][j],top[row][j],face)
                    _medic_shoulder_tri_v78(tool,bottom[row][i],bottom[row+1][i],bottom[row+1][j],-face)
                    _medic_shoulder_tri_v78(tool,bottom[row][i],bottom[row+1][j],bottom[row][j],-face)
                _medic_shoulder_tri_v78(tool,top[2][j],top[2][i],bottom[2][i],face)
                _medic_shoulder_tri_v78(tool,top[2][j],bottom[2][i],bottom[2][j],face)
            tool.generate_normals()
            var plate:=MeshInstance3D.new()
            plate.name="V77_ArmorShoulder_%d_%d"%[side,face]
            plate.mesh=tool.commit()
            plate.material_override=ceramic
            plate.set_meta("tarvoka_v77_samples",samples.size())
            plate.set_meta("tarvoka_v78_rim",true)
            plate.set_meta("tarvoka_v79_sleeve_samples",sleeve_support.size())
            plate.set_meta("tarvoka_v79_envelope",true)
            shell.add_child(plate)
    model.set_meta(MEDIC_SHOULDERS_V77,4)
    model.set_meta(MEDIC_SHOULDERS_V78,4)
    model.set_meta(MEDIC_SHOULDERS_V79,4)
    return true

const KIT_V20 := "tarvoka_infantry_specialist_accessories_v20"
const KIT_COUNT_V20 := "tarvoka_infantry_specialist_accessory_count_v20"
const KIT_PARTS_V20 := {
    "infantry_sniper":["V9_MantleSeam_-1","V9_MantleSeam_1"],
    "infantry_logistic":["V9_CargaAsa","V6_SupplyCase","V6_ServiceHandle"],
    "infantry_medic":["V4_BotiquinCintura","V4_FundaInstrumentos","V6_MedicalPouch","V6_ServiceHandle"],
    "infantry_commando":["V4_HombreraEspecial_-1","V4_HombreraEspecial_1"]
}

# Reuse the actual accessory pivots and original extents. No added draw
# calls, no motion changes, and no modification to any faction emblems.
static func _refine_v20_accessories(model: Node3D,role: String,hero: bool) -> bool:
    if not KIT_PARTS_V20.has(role):
        return false
    model.set_meta(KIT_V20,role)
    model.set_meta(KIT_COUNT_V20,0)
    if not hero:
        return true
    var count: int=0
    for label in KIT_PARTS_V20[role]:
        var part: MeshInstance3D=_node(model,str(label)) as MeshInstance3D
        if part==null or part.mesh==null:
            return false
        var before: AABB=part.mesh.get_aabb()
        var r: Vector3=before.size*0.5
        if minf(r.x,minf(r.y,r.z))<=0.0 or not before.get_center().is_zero_approx():
            return false
        var shoulder: bool=str(label).begins_with("V4_HombreraEspecial_")
        var handle: bool=str(label).ends_with("Handle") or str(label).ends_with("Asa")
        var corner: float=0.66 if shoulder else (0.52 if handle else 0.78)
        var profile: Array[Vector3]=[
            Vector3(r.x*corner,-r.y,r.z*corner),
            Vector3(r.x*0.96,-r.y*0.76,r.z*0.96),
            Vector3(r.x,-r.y*0.42,r.z),
            Vector3(r.x,r.y*0.42,r.z),
            Vector3(r.x*0.96,r.y*0.76,r.z*0.96),
            Vector3(r.x*corner,r.y,r.z*corner)]
        part.mesh=Sculpt._organic_mesh(profile,16,PackedFloat32Array(),0.48)
        part.set_meta(KIT_V20,true)
        part.set_meta("tarvoka_v20_original_bounds",before)
        count+=1
    model.set_meta(KIT_COUNT_V20,count)
    return true

static func has_model(model: Node3D, role: String) -> bool:
    return model!=null and supports(role) and str(model.get_meta(FLAG,""))==role

# V82: seat the existing exact-color dorsal identifier on the real
# rounded backpack, instead of retaining the detached flat plate.
# Offset to the clear side of the medical case, not in front of its cross.
# Twelve perimeter stations, two layers and two caps: 48 triangles,
# unchanged node, pivot, material and tactical LOD.
const MEDIC_DORSAL_V82 := "tarvoka_medic_dorsal_badge_v82"

static func _refine_medic_dorsal_v82(model: Node3D,role: String,hero: bool)->bool:
    if role!="infantry_medic" or not hero:
        return true
    var pack: MeshInstance3D=_node(model,"V2_MochilaOrganica") as MeshInstance3D
    var badge: MeshInstance3D=_node(model,"V2_FaccionMochilaDorsal") as MeshInstance3D
    var medical_case: MeshInstance3D=_node(model,"V4_KitMedicoVerde") as MeshInstance3D
    if pack==null or badge==null or medical_case==null or pack.mesh==null or medical_case.mesh==null or not badge.mesh is ArrayMesh or badge.get_parent()!=pack.get_parent() or medical_case.get_parent()!=pack.get_parent():
        return false
    if badge.mesh.get_faces().size()!=144 or badge.material_override==null:
        return false
    var center:=Vector2(0.102,0.145)
    var outline: Array[Vector2]=[
        Vector2(-0.072,0.050),Vector2(0,0.050),Vector2(0.072,0.050),
        Vector2(0.107,0.036),Vector2(0.116,0),Vector2(0.107,-0.036),
        Vector2(0.072,-0.050),Vector2(0,-0.050),Vector2(-0.072,-0.050),
        Vector2(-0.107,-0.036),Vector2(-0.116,0),Vector2(-0.107,0.036)]
    var layers: Array[PackedVector3Array]=[]
    var samples: Dictionary={}
    var into_badge: Transform3D=badge.transform.affine_inverse()*pack.transform
    var into_case: Transform3D=medical_case.transform.affine_inverse()*pack.transform
    for layer in range(2):
        var ring:=PackedVector3Array()
        var shrink: float=1.0 if layer==0 else 0.94
        var depth: float=0.015 if layer==0 else -0.006
        for point in outline:
            var xy: Vector2=center+point*shrink
            var rear: float=Sculpt.kit_rear_surface(pack.mesh,xy.x,xy.y)
            if not is_finite(rear):
                return false
            samples[xy]=rear
            var surface_point:=Vector3(xy.x,xy.y,rear+depth)
            if (into_case*surface_point).x<=medical_case.mesh.get_aabb().end.x+0.01:
                return false
            ring.append(into_badge*surface_point)
        layers.append(ring)
    var central_rear: float=Sculpt.kit_rear_surface(pack.mesh,center.x,center.y)
    if not is_finite(central_rear):
        return false
    samples[center]=central_rear
    var front_center: Vector3=into_badge*Vector3(center.x,center.y,central_rear+0.015)
    var back_center: Vector3=into_badge*Vector3(center.x,center.y,central_rear-0.006)
    var tool:=SurfaceTool.new()
    tool.begin(Mesh.PRIMITIVE_TRIANGLES)
    for i in range(outline.size()):
        var j: int=(i+1)%outline.size()
        for v in [layers[0][i],layers[1][i],layers[0][j],
                layers[0][j],layers[1][i],layers[1][j],
                front_center,layers[0][i],layers[0][j],
                back_center,layers[1][j],layers[1][i]]:
            tool.add_vertex(v)
    tool.generate_normals()
    badge.mesh=tool.commit()
    badge.set_meta("tarvoka_v82_dorsal_samples",samples.size())
    badge.set_meta(MEDIC_DORSAL_V82,true)
    model.set_meta(MEDIC_DORSAL_V82,1)
    return true

# V83: conform the existing six-ring V30 backpack closure. Its previous
# back face was fully separated from the rounded backpack. Reproject
# every triangle onto the real shell with the original local relief.
# Preserve 192 triangles, original node/transform, staged PBR and paint.
const MEDIC_PACK_CLOSURE_V83 := "tarvoka_medic_pack_closure_v83"

static func _refine_medic_pack_closure_v83(model: Node3D,role: String,hero: bool)->bool:
    if role!="infantry_medic" or not hero:
        return true
    var pack: MeshInstance3D=_node(model,"V2_MochilaOrganica") as MeshInstance3D
    var closure: MeshInstance3D=_node(model,"V2_CierreMochila") as MeshInstance3D
    var medical_case: MeshInstance3D=_node(model,"V4_KitMedicoVerde") as MeshInstance3D
    if pack==null or closure==null or medical_case==null or pack.mesh==null or medical_case.mesh==null or not closure.mesh is ArrayMesh or closure.get_parent()!=pack.get_parent() or medical_case.get_parent()!=pack.get_parent():
        return false
    if closure.mesh.get_faces().size()!=576 or not closure.has_meta("tarvoka_v30_original_bounds") or not closure.has_meta(Sculpt.STAGE_MATS):
        return false
    var from_closure: Transform3D=pack.transform.affine_inverse()*closure.transform
    var into_closure: Transform3D=closure.transform.affine_inverse()*pack.transform
    var into_case: Transform3D=medical_case.transform.affine_inverse()*pack.transform
    var z_center: float=closure.mesh.get_aabb().get_center().z
    var points: PackedVector3Array=closure.mesh.get_faces()
    var tool:=SurfaceTool.new()
    tool.begin(Mesh.PRIMITIVE_TRIANGLES)
    var samples: Dictionary={}
    for point in points:
        var local: Vector3=from_closure*point
        var xy:=Vector2(local.x+0.10,local.y)
        if not samples.has(xy):
            samples[xy]=Sculpt.kit_rear_surface(pack.mesh,xy.x,xy.y)
        var rear: float=samples[xy]
        if not is_finite(rear):
            return false
        var projected:=Vector3(xy.x,xy.y,rear+point.z-z_center+0.004)
        if (into_case*projected).x<=medical_case.mesh.get_aabb().end.x+0.02:
            return false
        tool.add_vertex(into_closure*projected)
    tool.generate_normals()
    closure.mesh=tool.commit()
    closure.set_meta(MEDIC_PACK_CLOSURE_V83,true)
    closure.set_meta("tarvoka_v83_closure_samples",samples.size())
    model.set_meta(MEDIC_PACK_CLOSURE_V83,1)
    return true

# V85: the two original flat faction tabs extend past the exposed fabric
# straps. Keep their exact paint, original pivots and 12 triangles each;
# fit a narrower closed rectangle to the unobstructed V30 strap surface.
const MEDIC_STRAP_IDS_V85 := "tarvoka_medic_strap_identifiers_v85"

static func _refine_medic_strap_identifiers_v85(model: Node3D,role: String,hero: bool)->bool:
    if role!="infantry_medic" or not hero:
        return true
    var pack: MeshInstance3D=_node(model,"V2_MochilaOrganica") as MeshInstance3D
    var medical_case: MeshInstance3D=_node(model,"V4_KitMedicoVerde") as MeshInstance3D
    if pack==null or medical_case==null or pack.mesh==null or medical_case.mesh==null:
        return false
    for side in [-1,1]:
        var strap: MeshInstance3D=_node(model,"V2_CinchaPortaequipo_%d"%side) as MeshInstance3D
        var badge: MeshInstance3D=_node(model,"V2_FaccionCincha_%d"%side) as MeshInstance3D
        if strap==null or badge==null or not strap.mesh is ArrayMesh or not badge.mesh is BoxMesh or badge.material_override==null or strap.get_parent()!=badge.get_parent() or pack.get_parent()!=badge.get_parent() or medical_case.get_parent()!=badge.get_parent():
            return false
        if strap.mesh.get_faces().size()!=576 or badge.mesh.get_faces().size()!=36:
            return false
        var x: float=float(side)*0.282
        # These positions are in the common torso, not the rotated strap.
        var outline: Array[Vector2]=[Vector2(x-0.011,0.267),Vector2(x+0.011,0.267),
            Vector2(x+0.011,0.209),Vector2(x-0.011,0.209)]
        var to_strap: Transform3D=strap.transform.affine_inverse()
        var to_badge: Transform3D=badge.transform.affine_inverse()
        var to_pack: Transform3D=pack.transform.affine_inverse()
        var to_case: Transform3D=medical_case.transform.affine_inverse()
        var layers: Array[PackedVector3Array]=[]
        for depth in [0.006,-0.004]:
            var ring:=PackedVector3Array()
            for xy in outline:
                var local: Vector3=to_strap*Vector3(xy.x,xy.y,0)
                var rear: float=Sculpt.kit_rear_surface(strap.mesh,local.x,local.y)
                if not is_finite(rear):
                    return false
                var torso: Vector3=strap.transform*Vector3(local.x,local.y,rear+float(depth))
                var pack_point: Vector3=to_pack*torso
                if is_finite(Sculpt.kit_rear_surface(pack.mesh,pack_point.x,pack_point.y)) or (to_case*torso).y<=medical_case.mesh.get_aabb().end.y+0.008:
                    return false
                ring.append(to_badge*torso)
            layers.append(ring)
        var front: PackedVector3Array=layers[0]
        var back: PackedVector3Array=layers[1]
        var tool:=SurfaceTool.new()
        tool.begin(Mesh.PRIMITIVE_TRIANGLES)
        for i in range(4):
            var j: int=(i+1)%4
            for v in [front[i],back[i],front[j],front[j],back[i],back[j]]:
                tool.add_vertex(v)
        for v in [front[0],front[1],front[2],front[0],front[2],front[3],
                back[0],back[2],back[1],back[0],back[3],back[2]]:
            tool.add_vertex(v)
        tool.generate_normals()
        badge.mesh=tool.commit()
        badge.set_meta(MEDIC_STRAP_IDS_V85,true)
        badge.set_meta("tarvoka_v85_strap_surface",str(strap.name))
    model.set_meta(MEDIC_STRAP_IDS_V85,2)
    return true


# V86: fit the two original faction plates and existing medical backing
# as a compact, physically seated front assembly. Retain exact paint,
# original plate pivots, closed topology, white cross and tactical LOD.
const MEDIC_FRONT_PLATES_V86 := "tarvoka_medic_front_plates_v86"

static func _medic_front_plate_v86(target: MeshInstance3D,shell: MeshInstance3D,
        center: Vector2,outline: Array[Vector2],outer: float,inner: float,fan: bool)->bool:
    if target==null or shell==null or target.get_parent()!=shell.get_parent() or shell.mesh==null:
        return false
    var into_target: Transform3D=target.transform.affine_inverse()*shell.transform
    var front:=PackedVector3Array()
    var back:=PackedVector3Array()
    for point in outline:
        var xy: Vector2=center+point
        var surface: float=Sculpt.boot_front_surface_v32(shell.mesh,xy.x,xy.y)
        if not is_finite(surface):
            return false
        front.append(into_target*Vector3(xy.x,xy.y,surface-outer))
        back.append(into_target*Vector3(xy.x,xy.y,surface+inner))
    var tool:=SurfaceTool.new()
    tool.begin(Mesh.PRIMITIVE_TRIANGLES)
    # CCW XY contour corresponds to Godot clockwise winding on -Z.
    for i in range(outline.size()):
        var j: int=(i+1)%outline.size()
        for vertex in [front[i],back[i],front[j],front[j],back[i],back[j]]:
            tool.add_vertex(vertex)
    if fan:
        var central: float=Sculpt.boot_front_surface_v32(shell.mesh,center.x,center.y)
        if not is_finite(central):
            return false
        var front_center: Vector3=into_target*Vector3(center.x,center.y,central-outer)
        var back_center: Vector3=into_target*Vector3(center.x,center.y,central+inner)
        for i in range(outline.size()):
            var j: int=(i+1)%outline.size()
            for vertex in [front_center,front[i],front[j],back_center,back[j],back[i]]:
                tool.add_vertex(vertex)
    else:
        if outline.size()!=4:
            return false
        for vertex in [front[0],front[1],front[2],front[0],front[2],front[3],
                back[0],back[2],back[1],back[0],back[3],back[2]]:
            tool.add_vertex(vertex)
    tool.generate_normals()
    target.mesh=tool.commit()
    target.set_meta(MEDIC_FRONT_PLATES_V86,true)
    target.set_meta("tarvoka_v86_front_surface",str(shell.name))
    return true

static func _refine_medic_front_plates_v86(model: Node3D,role: String,hero: bool)->bool:
    if role!="infantry_medic" or not hero:
        return true
    var chest: MeshInstance3D=_node(model,"V2_CorazaPectoralHermetica") as MeshInstance3D
    var base_badge: MeshInstance3D=_node(model,"V2_FaccionPechoArticulada") as MeshInstance3D
    var medical_badge: MeshInstance3D=_node(model,"V4_InsigniaMedicaFaccion") as MeshInstance3D
    var backing: MeshInstance3D=_node(model,"V44_MedicalBacking") as MeshInstance3D
    var vertical: MeshInstance3D=_node(model,"V9_MedicalFrontVertical") as MeshInstance3D
    var horizontal: MeshInstance3D=_node(model,"V9_MedicalFrontHorizontal") as MeshInstance3D
    if chest==null or base_badge==null or medical_badge==null or backing==null or vertical==null or horizontal==null:
        return false
    if not base_badge.mesh is ArrayMesh or not medical_badge.mesh is BoxMesh or not backing.mesh is ArrayMesh:
        return false
    if base_badge.mesh.get_faces().size()!=144 or medical_badge.mesh.get_faces().size()!=36 or backing.mesh.get_faces().size()!=384:
        return false
    if backing.get_parent()!=medical_badge.get_parent() or not backing.scale.is_equal_approx(Vector3.ONE):
        return false
    var local_center: Vector3=chest.transform.affine_inverse()*medical_badge.position
    var outline: Array[Vector2]=[Vector2(0.11,0.070),Vector2(0,0.070),Vector2(-0.11,0.070),
        Vector2(-0.171,0.05),Vector2(-0.185,0),Vector2(-0.171,-0.05),
        Vector2(-0.11,-0.070),Vector2(0,-0.070),Vector2(0.11,-0.070),
        Vector2(0.171,-0.05),Vector2(0.185,0),Vector2(0.171,0.05)]
    if not _medic_front_plate_v86(base_badge,chest,Vector2(local_center.x,local_center.y),outline,0.012,0.006,true):
        return false
    var badge_center: Vector3=base_badge.transform.affine_inverse()*medical_badge.position
    var rectangle: Array[Vector2]=[Vector2(0.105,0.059),Vector2(-0.105,0.059),
        Vector2(-0.105,-0.059),Vector2(0.105,-0.059)]
    if not _medic_front_plate_v86(medical_badge,base_badge,Vector2(badge_center.x,badge_center.y),rectangle,0.016,0.008,false):
        return false
    # Reproject the original V44 relief on the smaller fitted plate.
    # Preserve the original V44 contact contract and regenerate both
    # existing white cross bars from the actual backing surface.
    var center_front: float=Sculpt.boot_front_surface_v32(medical_badge.mesh,0.0,0.0)
    if not is_finite(center_front):
        return false
    var old_points: PackedVector3Array=backing.mesh.get_faces()
    var tool:=SurfaceTool.new()
    tool.begin(Mesh.PRIMITIVE_TRIANGLES)
    var samples: Dictionary={}
    for point in old_points:
        var xy:=Vector2(point.x,point.y)
        if not samples.has(xy):
            samples[xy]=Sculpt.boot_front_surface_v32(medical_badge.mesh,xy.x,xy.y)
        var surface: float=samples[xy]
        if not is_finite(surface):
            return false
        tool.add_vertex(Vector3(point.x,point.y,point.z+surface-center_front))
    tool.generate_normals()
    backing.mesh=tool.commit()
    backing.position=medical_badge.transform*Vector3(0,0,center_front+0.0015)
    backing.rotation=medical_badge.rotation
    backing.set_meta("tarvoka_v44_contact",Vector3(0,0,center_front))
    backing.set_meta(MEDIC_FRONT_PLATES_V86,true)
    backing.set_meta("tarvoka_v86_front_surface",str(medical_badge.name))
    if not _fit_medical_mark_v42(vertical,backing,Vector2.ZERO,Vector2(0.017,0.041),false):
        return false
    if not _fit_medical_mark_v42(horizontal,backing,Vector2.ZERO,Vector2(0.048,0.016),false):
        return false
    model.set_meta(MEDIC_FRONT_PLATES_V86,3)
    return true

# V94: replace the three existing flat logistic rear markers with
# watertight surface-fitted meshes. No new nodes, no change to LOD8,
# no changes to tactical stats or the medical V93 snapshot.
const LOGISTIC_PACK_V94 := "tarvoka_logistic_pack_fit_v94"
const LOGISTIC_PACK_NAMES_V94 := ["V4_EtiquetaLogistica","V9_CargaCincha_-1","V9_CargaCincha_1"]

static func _logistic_quad_v94(tool: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,d: Vector3)->void:
    for vertex in [a,b,c,a,c,d]:
        tool.add_vertex(vertex)

# V94.5: Mesh.get_faces() uses Godot's TriangleMesh, whose vertices are
# snapped to 0.0001 units. Read the actual unindexed render surface.
static func _logistic_render_triangles_v94(mesh: Mesh)->PackedVector3Array:
    if not mesh is ArrayMesh or mesh.get_surface_count()!=1 or mesh.surface_get_primitive_type(0)!=Mesh.PRIMITIVE_TRIANGLES:
        return PackedVector3Array()
    var arrays: Array=mesh.surface_get_arrays(0)
    var indices: Variant=arrays[Mesh.ARRAY_INDEX]
    if indices is PackedInt32Array and not (indices as PackedInt32Array).is_empty():
        return PackedVector3Array()
    var vertices: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
    if vertices.is_empty() or vertices.size()%3!=0:
        return PackedVector3Array()
    return vertices

# V94.4: vertical projection in mesh-local XY. Explicit edge inclusion
# avoids relying on engine ray/triangle boundary precision. Max Z is the
# real rear shell; no clamping to an imaginary box or silent fallback.
static func _logistic_shell_plane_v94(faces: PackedVector3Array,x: float,y: float)->float:
    if not is_finite(x) or not is_finite(y) or faces.size()%3!=0:
        return -INF
    var rear: float=-INF
    for i in range(0,faces.size(),3):
        var a: Vector3=faces[i]
        var b: Vector3=faces[i+1]
        var c: Vector3=faces[i+2]
        var ux: float=b.x-a.x
        var uy: float=b.y-a.y
        var uz: float=b.z-a.z
        var vx: float=c.x-a.x
        var vy: float=c.y-a.y
        var vz: float=c.z-a.z
        var nz: float=ux*vy-uy*vx
        if absf(nz)<0.0000000001:
            continue
        var px: float=x-a.x
        var py: float=y-a.y
        var direction: float=signf(nz)
        var eps: float=absf(nz)*0.00001
        var edge_ab: float=ux*py-uy*px
        var edge_bc: float=(c.x-b.x)*(y-b.y)-(c.y-b.y)*(x-b.x)
        var edge_ca: float=(a.x-c.x)*(y-c.y)-(a.y-c.y)*(x-c.x)
        if direction*edge_ab < -eps or direction*edge_bc < -eps or direction*edge_ca < -eps:
            continue
        var nx: float=uy*vz-uz*vy
        var ny: float=uz*vx-ux*vz
        var hit: float=a.z-(nx*px+ny*py)/nz
        if is_finite(hit):
            rear=maxf(rear,hit)
    return rear

static func _logistic_pack_grid_v94(pack: MeshInstance3D,target: MeshInstance3D,
        xs: PackedFloat32Array,ys: PackedFloat32Array)->ArrayMesh:
    var nx: int=xs.size()
    var ny: int=ys.size()
    if pack==null or target==null or pack.mesh==null or nx<2 or ny<2:
        return null
    for axis in [xs,ys]:
        for i in range(axis.size()):
            if not is_finite(axis[i]) or (i>0 and axis[i]<=axis[i-1]):
                return null
    if pack.get_parent()!=target.get_parent() or absf(target.transform.basis.determinant())<0.000001:
        return null
    var shell_faces: PackedVector3Array=_logistic_render_triangles_v94(pack.mesh)
    if shell_faces.is_empty():
        return null
    var into_target: Transform3D=target.transform.affine_inverse()*pack.transform
    var outer:=PackedVector3Array()
    var inner:=PackedVector3Array()
    for y in ys:
        for x in xs:
            var rear: float=_logistic_shell_plane_v94(shell_faces,x,y)
            if not is_finite(rear):
                return null
            outer.append(into_target*Vector3(x,y,rear+0.012))
            inner.append(into_target*Vector3(x,y,rear-0.006))
    var tool:=SurfaceTool.new()
    tool.begin(Mesh.PRIMITIVE_TRIANGLES)
    # Godot clockwise winding viewed from the positive Z rear.
    for j in range(ny-1):
        for i in range(nx-1):
            var a: int=j*nx+i
            var b: int=a+nx
            var c: int=b+1
            var d: int=a+1
            _logistic_quad_v94(tool,outer[a],outer[b],outer[c],outer[d])
            _logistic_quad_v94(tool,inner[a],inner[d],inner[c],inner[b])
    var border:=PackedInt32Array()
    for j in range(ny):
        border.append(j*nx)
    for i in range(1,nx):
        border.append((ny-1)*nx+i)
    for j in range(ny-2,-1,-1):
        border.append(j*nx+nx-1)
    for i in range(nx-2,0,-1):
        border.append(i)
    for k in range(border.size()):
        var a: int=border[k]
        var b: int=border[(k+1)%border.size()]
        _logistic_quad_v94(tool,outer[a],inner[a],inner[b],outer[b])
    tool.generate_normals()
    return tool.commit()

static func _refine_logistic_pack_v94(model: Node3D,role: String,hero: bool)->bool:
    if role!="infantry_logistic" or not hero:
        return true
    var pack: MeshInstance3D=_node(model,"V4_BolsaSuministros") as MeshInstance3D
    if pack==null or not pack.mesh is ArrayMesh or not pack.visible:
        return false
    var parts: Array[MeshInstance3D]=[]
    var meshes: Array[ArrayMesh]=[]
    for index in range(LOGISTIC_PACK_NAMES_V94.size()):
        var part: MeshInstance3D=_node(model,LOGISTIC_PACK_NAMES_V94[index]) as MeshInstance3D
        if part==null or not part.mesh is BoxMesh or part.mesh.get_faces().size()!=36 or part.get_parent()!=pack.get_parent() or part.material_override==null:
            return false
        # Badge lies below the existing upper flap; straps bypass both
        # latches and flap laterally. Exact faction material is retained.
        var xs:=PackedFloat32Array([-0.165,-0.08,0,0.08,0.165])
        var ys:=PackedFloat32Array([-0.015,0.04,0.105])
        if index>0:
            var x: float=-0.22 if index==1 else 0.22
            xs=PackedFloat32Array([x-0.020,x,x+0.020])
            ys=PackedFloat32Array([-0.225,-0.17,-0.13,-0.07,0.02,0.11,0.18,0.225])
        var mesh: ArrayMesh=_logistic_pack_grid_v94(pack,part,xs,ys)
        # A closed double-sided grid with perimeter walls has 4*(nx*ny-1)
        # triangles, or 12*(nx*ny-1) triangle vertices. Derive from the
        # actual coordinates, not a manually transcribed grid dimension.
        var expected_vertices: int=12*(xs.size()*ys.size()-1)
        if mesh==null or _logistic_render_triangles_v94(mesh).size()!=expected_vertices:
            return false
        parts.append(part)
        meshes.append(mesh)
    # Commit all three only after every projection succeeds.
    for index in range(parts.size()):
        parts[index].mesh=meshes[index]
        parts[index].set_meta(LOGISTIC_PACK_V94,true)
    model.set_meta(LOGISTIC_PACK_V94,3)
    return true

# V95: two sealed canteens with a molded body, raised protective band,
# tapered neck, knurled cap and concealed upper retention stem.
# A shared mesh and one vertex-colored material replace two cylinders.
# No new nodes or surfaces, no changes to mobile LOD or other roles.
const LOGISTIC_CANTEEN_V95 := "tarvoka_logistic_canteen_v95"
const CANTEEN_SIDES_V95 := 16
# (X radius, Y height, Z radius), zone, alternating rim relief.
const CANTEEN_PROFILE_V95 := [
    [Vector3(0.040,-0.120,0.030),0,0.0],
    [Vector3(0.055,-0.112,0.039),0,0.0],
    [Vector3(0.060,-0.097,0.043),1,0.0],
    [Vector3(0.060,-0.065,0.043),1,0.0],
    [Vector3(0.056,-0.050,0.040),1,0.0],
    [Vector3(0.057,-0.044,0.041),0,0.0],
    [Vector3(0.057,-0.034,0.041),0,0.0],
    [Vector3(0.060,-0.027,0.043),1,0.0],
    [Vector3(0.060,0.015,0.043),1,0.0],
    [Vector3(0.052,0.038,0.038),1,0.0],
    [Vector3(0.031,0.057,0.027),1,0.0],
    [Vector3(0.027,0.065,0.025),2,0.0],
    [Vector3(0.027,0.072,0.025),2,0.0],
    [Vector3(0.035,0.076,0.031),2,0.0],
    [Vector3(0.035,0.094,0.031),2,0.09],
    [Vector3(0.031,0.102,0.027),2,0.0],
    [Vector3(0.025,0.112,0.023),2,0.0],
    [Vector3(0.025,0.125,0.023),2,0.0]
]
const CANTEEN_COLORS_V95 := [Color("#293430"),Color("#687653"),Color("#39444a")]

static func _canteen_triangle_v95(tool: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,tone: Color)->void:
    for point in [a,b,c]:
        tool.set_color(tone)
        tool.add_vertex(point)

static func _canteen_mesh_v95()->ArrayMesh:
    var rings: Array[PackedVector3Array]=[]
    for record in CANTEEN_PROFILE_V95:
        var profile: Vector3=record[0]
        var ring:=PackedVector3Array()
        for i in range(CANTEEN_SIDES_V95):
            var angle: float=TAU*float(i)/float(CANTEEN_SIDES_V95)
            var relief: float=1.0-float(record[2])*float(i%2)
            ring.append(Vector3(profile.x*cos(angle)*relief,profile.y,profile.z*sin(angle)*relief))
        rings.append(ring)
    var tool:=SurfaceTool.new()
    tool.begin(Mesh.PRIMITIVE_TRIANGLES)
    for row in range(rings.size()-1):
        var tone: Color=CANTEEN_COLORS_V95[int(CANTEEN_PROFILE_V95[row][1])]
        for i in range(CANTEEN_SIDES_V95):
            var j: int=(i+1)%CANTEEN_SIDES_V95
            _canteen_triangle_v95(tool,rings[row][i],rings[row][j],rings[row+1][i],tone)
            _canteen_triangle_v95(tool,rings[row][j],rings[row+1][j],rings[row+1][i],tone)
    for i in range(CANTEEN_SIDES_V95):
        var j: int=(i+1)%CANTEEN_SIDES_V95
        _canteen_triangle_v95(tool,Vector3(0,-0.120,0),rings[0][j],rings[0][i],CANTEEN_COLORS_V95[0])
        _canteen_triangle_v95(tool,Vector3(0,0.125,0),rings[-1][i],rings[-1][j],CANTEEN_COLORS_V95[2])
    tool.generate_normals()
    return tool.commit()

# Actual module support: vertical interval via the same signed-edge
# triangle-plane solver, after transforming axes. No AABB-only attachment.
static func _canteen_mount_v95(module: MeshInstance3D,relative: Transform3D,mesh: ArrayMesh)->bool:
    var raw: PackedVector3Array=_logistic_render_triangles_v94(module.mesh)
    if raw.is_empty():
        return false
    var lower_faces:=PackedVector3Array()
    var upper_faces:=PackedVector3Array()
    for p in raw:
        lower_faces.append(Vector3(p.x,p.z,-p.y))
        upper_faces.append(Vector3(p.x,p.z,p.y))
    var top: Dictionary={}
    for p in _logistic_render_triangles_v94(mesh):
        if absf(p.y-0.125)>0.000001:
            continue
        top[p]=true
    if top.size()!=CANTEEN_SIDES_V95+1:
        return false
    for p in top:
        var q: Vector3=relative*p
        var low: float=-_logistic_shell_plane_v94(lower_faces,q.x,q.z)
        var high: float=_logistic_shell_plane_v94(upper_faces,q.x,q.z)
        if not is_finite(low) or not is_finite(high) or q.y-low<0.010 or q.y-low>0.050 or q.y>=high:
            return false
    return true

static func _refine_logistic_canteens_v95(model: Node3D,role: String,hero: bool)->bool:
    if role!="infantry_logistic" or not hero:
        return true
    var mesh: ArrayMesh=_canteen_mesh_v95()
    if mesh==null or _logistic_render_triangles_v94(mesh).size()!=2*CANTEEN_SIDES_V95*CANTEEN_PROFILE_V95.size()*3:
        return false
    var material: StandardMaterial3D=_mat(Color.WHITE,0.08,0.72)
    material.vertex_color_use_as_albedo=true
    material.vertex_color_is_srgb=true
    var parts: Array[MeshInstance3D]=[]
    var mounts: Array[Vector3]=[]
    var budgets: Array[int]=[]
    for side in [-1,1]:
        var part: MeshInstance3D=_node(model,"V4_CantimploraSuministro_%d"%side) as MeshInstance3D
        var module: MeshInstance3D=_node(model,"V4_ModuloSuministro_%d"%side) as MeshInstance3D
        if part==null or module==null or not part.mesh is CylinderMesh or not module.mesh is ArrayMesh or part.get_parent()!=module.get_parent() or not part.transform.basis.is_equal_approx(Basis.IDENTITY):
            return false
        var position: Vector3=module.position+Vector3(0,-0.26,-0.07)
        var relative: Transform3D=module.transform.affine_inverse()*Transform3D(part.transform.basis,position)
        if not _canteen_mount_v95(module,relative,mesh):
            return false
        parts.append(part)
        mounts.append(position)
        budgets.append(int(part.mesh.get_faces().size()/3))
    # Both supports validated before touching the original nodes.
    for i in range(parts.size()):
        parts[i].set_meta("tarvoka_v95_legacy_triangles",budgets[i])
        parts[i].mesh=mesh
        parts[i].position=mounts[i]
        parts[i].material_override=material
        parts[i].set_meta(LOGISTIC_CANTEEN_V95,true)
    model.set_meta(LOGISTIC_CANTEEN_V95,2)
    return true
