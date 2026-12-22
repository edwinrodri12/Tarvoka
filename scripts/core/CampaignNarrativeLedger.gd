extends RefCounted
class_name TarvokaCampaignNarrativeLedger

# Derive story facts from the actual validated chapter checkpoints.
# Never maintain a second mutable progression file or infer facts from the
# planned chapter schedule. First completion archive outranks a replay.
const First = preload("res://scripts/core/CampaignMission.gd")
const FirstStore = preload("res://scripts/core/CampaignStore.gd")
const Recon = preload("res://scripts/core/CampaignReconMission.gd")
const ReconStore = preload("res://scripts/core/CampaignReconStore.gd")
const Rescue = preload("res://scripts/core/CampaignRescueMission.gd")
const RescueStore = preload("res://scripts/core/CampaignRescueStore.gd")
const Convoy = preload("res://scripts/core/CampaignConvoyMission.gd")
const ConvoyStore = preload("res://scripts/core/CampaignConvoyStore.gd")
const Evacuation = preload("res://scripts/core/CampaignEvacuationMission.gd")
const EvacuationStore = preload("res://scripts/core/CampaignEvacuationStore.gd")
const Supply = preload("res://scripts/core/CampaignLogisticsMission.gd")
const SupplyStore = preload("res://scripts/core/CampaignLogisticsStore.gd")
const Harbor = preload("res://scripts/core/CampaignHarborMission.gd")
const HarborStore = preload("res://scripts/core/CampaignHarborStore.gd")
const Pass = preload("res://scripts/core/CampaignPassMission.gd")
const PassStore = preload("res://scripts/core/CampaignPassStore.gd")
const Depot = preload("res://scripts/core/CampaignDepotMission.gd")
const DepotStore = preload("res://scripts/core/CampaignDepotStore.gd")
const Crossing = preload("res://scripts/core/CampaignCrossingMission.gd")
const CrossingStore = preload("res://scripts/core/CampaignCrossingStore.gd")
const Bridge = preload("res://scripts/core/CampaignBridgeMission.gd")
const BridgeStore = preload("res://scripts/core/CampaignBridgeStore.gd")
const Valley = preload("res://scripts/core/CampaignValleyMission.gd")
const ValleyStore = preload("res://scripts/core/CampaignValleyStore.gd")
const Refinery = preload("res://scripts/core/CampaignRefineryMission.gd")
const RefineryStore = preload("res://scripts/core/CampaignRefineryStore.gd")
const Catalog = preload("res://scripts/core/CampaignScenarioCatalog.gd")
const ScenarioStore = preload("res://scripts/core/CampaignScenarioStore.gd")
const CHAPTER_COUNT := Catalog.LAST_CHAPTER
const EVIDENCE := {
    "meridian_integrity":["c03_hospital_operativo","c03_ruta_evacuacion_abierta","c05_corredor_conservado","c06_entregas_completadas"],
    "coalition_trust":["c01_ejercicio_aprobado","c04_puesto_intacto","c05_evacuacion_completa","c07_convoy_humanitario","c07_intercepcion_sin_fuego"],
    "transparency":["c01_paquete_fuera_secuencia","c02_registros_originales","c03_archivo_salvado","c04_convoy_registrado","c04_puesto_intacto","c06_documentos_duplicados"]
}

static func _record(chapter: int,state: Dictionary) -> Dictionary:
    if state.is_empty():
        return {}
    var flags: Array = []
    var decision := {}
    match chapter:
        1:
            if First.available_unlocks(state) != ["G01"] or First.encode(state).is_empty():
                return {}
            flags = state["campaign_flags"].duplicate()
        2:
            if Recon.available_unlocks(state) != ["G03"] or Recon.encode(state).is_empty():
                return {}
            flags = ["c02_registros_originales"]
        3:
            flags = Rescue.narrative_flags(state)
            if not flags.is_empty():
                decision["archive_recovered"] = state["archive_recovered"]
        4:
            flags = Convoy.narrative_flags(state)
            if not flags.is_empty():
                decision["neutral_post_logged"] = state["post_logged"]
        5:
            flags = Evacuation.narrative_flags(state)
            if not flags.is_empty():
                decision["route"] = state["route"]
                decision["road_lost"] = state["road_lost"]
        6:
            flags = Supply.narrative_flags(state)
            if not flags.is_empty():
                decision["maintenance_record"] = state["decision"]
        7:
            flags = Harbor.narrative_flags(state)
            if not flags.is_empty():
                decision["inspection_policy"] = state["method"]
                decision["interception"] = state["neutralized"]
        8:
            flags = Pass.narrative_flags(state)
            if not flags.is_empty():
                decision["order"] = state["order"]
                decision["valley_deployed"] = state["pivot"]
        9:
            flags = Depot.narrative_flags(state)
            if not flags.is_empty():
                decision["order"] = state["order"]
        10:
            flags = Crossing.narrative_flags(state)
            if not flags.is_empty():
                decision["local_shot"] = state["local_shot"]
                decision["bridge_intact"] = state["bridge_intact"]
        11:
            flags = Bridge.narrative_flags(state)
            if not flags.is_empty():
                decision["bridge_intact"] = state["bridge_intact"]
        12:
            flags = Valley.narrative_flags(state)
            if not flags.is_empty():
                decision["used_town_reserves"] = state["town_aid"]
                decision["supply_route"] = state["route"]
        13:
            flags = Refinery.narrative_flags(state)
            if not flags.is_empty():
                decision["field_supply"] = "supply" in state["events_seen"]
        _:
            var record: Dictionary = Catalog.record(chapter,state)
            if record.is_empty():
                return {}
            flags = record["flags"]
            decision = record["decision"]
    if flags.is_empty():
        return {}
    return {"chapter":chapter,"flags":flags.duplicate(),"decision":decision}

static func record_for(chapter: int,current: Dictionary,archive: Dictionary) -> Dictionary:
    var record: Dictionary = _record(chapter,archive)
    if not record.is_empty():
        record["source"] = "archive"
        return record
    record = _record(chapter,current)
    if not record.is_empty():
        record["source"] = "current"
    return record

# Evidence categories are factual provenance, not weighted reputation
# scores or alternate gameplay unlocks. The eventual ending may consume
# these records only according to an approved narrative scoring design.
static func from_states(current: Array,archives: Array) -> Dictionary:
    if current.size() != CHAPTER_COUNT or archives.size() != CHAPTER_COUNT:
        return {}
    var records: Array[Dictionary] = []
    for i in range(CHAPTER_COUNT):
        if not current[i] is Dictionary or not archives[i] is Dictionary:
            return {}
        records.append(record_for(i+1,current[i],archives[i]))
    return _summarize(records)

static func _summarize(records: Array[Dictionary]) -> Dictionary:
    var result := {"completed":[],"flags":[],"chapters":{},"evidence":{"meridian_integrity":[],"coalition_trust":[],"transparency":[]}}
    for record in records:
        if record.is_empty():
            continue
        result["completed"].append(record["chapter"])
        result["chapters"][record["chapter"]] = record
        for flag in record["flags"]:
            if flag in result["flags"]:
                continue
            result["flags"].append(flag)
            for category in EVIDENCE:
                if flag in EVIDENCE[category]:
                    result["evidence"][category].append(flag)
    return result

# Cache only verified first completions, never live slots or recovery reads.
# Comparing exact bytes detects replacements even inside one filesystem tick.
# A single entry per chapter bounds retained archive data to 800 KiB.
static var _verified_archives := {}

static func _archive_bytes(path: String) -> PackedByteArray:
    if FileAccess.file_exists(path+".bak") or not FileAccess.file_exists(path):
        return PackedByteArray()
    var file := FileAccess.open(path,FileAccess.READ)
    if not file or file.get_length() > 16384:
        return PackedByteArray()
    return file.get_buffer(file.get_length())

static func _archived_record(chapter: int,path: String,storage: Object) -> Dictionary:
    var data := _archive_bytes(path)
    var cached: Dictionary = _verified_archives.get(chapter,{})
    if not data.is_empty() and cached.get("data") == data:
        return cached["record"].duplicate(true)
    _verified_archives.erase(chapter)
    var record := record_for(chapter,{},storage.load(path))
    if not data.is_empty() and not record.is_empty() and data == _archive_bytes(path):
        _verified_archives[chapter] = {"data":data,"record":record.duplicate(true)}
    return record

# Stop at the requested chapter. Read the first completion before decoding
# a live replay. A valid but unfinished archive still needs the live slot.
static func snapshot(through: int = CHAPTER_COUNT) -> Dictionary:
    var stores: Array = [FirstStore,ReconStore,RescueStore,ConvoyStore,EvacuationStore,SupplyStore,HarborStore,PassStore,DepotStore,CrossingStore,BridgeStore,ValleyStore,RefineryStore]
    var paths: Array = ["user://tarvoka_campaign_c01_completed_v1.json",
         "user://tarvoka_campaign_c02_completed_v1.json",
         "user://tarvoka_campaign_c03_completed_v1.json",
         "user://tarvoka_campaign_c04_completed_v1.json",
         "user://tarvoka_campaign_c05_completed_v1.json",
         "user://tarvoka_campaign_c06_completed_v1.json",
         "user://tarvoka_campaign_c07_completed_v1.json",
         "user://tarvoka_campaign_c08_completed_v1.json",
         "user://tarvoka_campaign_c09_completed_v1.json",
         "user://tarvoka_campaign_c10_completed_v1.json",
         "user://tarvoka_campaign_c11_completed_v1.json",
         "user://tarvoka_campaign_c12_completed_v1.json",
         "user://tarvoka_campaign_c13_completed_v1.json"]
    var records: Array[Dictionary] = []
    for chapter in range(1,mini(through,CHAPTER_COUNT)+1):
        var storage: Object = stores[chapter-1] if chapter < Catalog.FIRST_CHAPTER else ScenarioStore.new(chapter)
        var path: String = paths[chapter-1] if chapter < Catalog.FIRST_CHAPTER else storage.archive_path()
        var record := _archived_record(chapter,path,storage)
        if record.is_empty():
            record = record_for(chapter,storage.load(),{})
        records.append(record)
    return _summarize(records)

# This factual recap is also usable in isolated scene tests. Optional road
# preservation changes dialogue, not G16 stats or a new global resource.
static func supply_briefing(c05: Dictionary,archive: Dictionary) -> String:
    var record: Dictionary = record_for(5,c05,archive)
    if record.is_empty():
        return ""
    if "c05_corredor_conservado" in record["flags"]:
        return "INFORME VERDE: La carretera del corredor quedó abierta para la ayuda al hospital."
    return "INFORME VERDE: Los civiles llegaron a salvo, pero el hospital recibió menos ayuda por el cierre del corredor."
