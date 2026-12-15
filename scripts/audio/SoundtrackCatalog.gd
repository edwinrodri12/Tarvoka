extends RefCounted
# Exact measured master gains, relative to -18 LUFS before player headroom.
const ROOT := "res://assets/audio/music/"
const TRACKS := {
    "estandarte_de_acero_v3":[-2.91,true],
    "estandarte_de_acero_v3_battle":[-4.41,true],
    "alianza_norte":[-1.86,true],
    "pacto_escarlata":[-1.61,true],
    "union_verde":[-3.37,true],
    "confederacion_solar":[-4.09,true],
    "sindicato_violeta":[-4.46,true],
    "legion_ambar":[-3.47,true],
    "dominio_turquesa":[-5.08,true],
    "orden_onix":[-4.45,true],
    "punta_de_lanza":[-1.70,true],
    "muralla_de_hierro":[-3.93,true],
    "tormenta_de_acero":[-7.02,true],
    "oceanos_de_guerra":[-5.77,true],
    "ruptura_de_limites":[-8.14,false],
    "abismo_hostil":[-3.83,true],
    "alas_supersonicas":[-5.19,true],
    "cielo_en_llamas":[-5.86,true],
    "antes_del_primer_disparo":[-4.69,true],
    "fronteras_en_llamas":[-5.10,true],
    "precio_de_la_victoria":[-3.12,true],
    "expediente_nudo_siete":[-4.61,true],
    "precio_de_la_paz":[-4.26,true],
    "cuenta_regresiva":[-6.10,true],
    "ultima_linea":[-5.05,true],
    "silencio_de_radar":[-4.71,true],
    "sala_de_estrategia":[-5.54,true],
    "mapas_de_meridian":[-6.43,true],
    "la_bandera_permanece":[-4.60,false],
    "estandarte_caido":[-2.59,false],
    "mas_alla_de_meridian":[-3.37,false],
    "introduccion":[-3.08,false],
    "jefe_final":[-5.61,true],
    "poder_alianza_norte":[-6.26,false],
    "poder_confederacion_solar":[-5.66,false],
    "poder_dominio_turquesa":[-6.30,false],
    "poder_legion_ambar":[-5.51,false],
    "poder_orden_onix":[-5.41,false],
    "poder_pacto_escarlata":[-4.75,false],
    "poder_sindicato_violeta":[-5.74,false],
    "poder_union_verde":[-5.78,false],
    "seleccion_comandantes":[-5.65,true],
    "superpoder":[-6.06,false],
}
const FACTIONS := ["alianza_norte","pacto_escarlata","union_verde","confederacion_solar","sindicato_violeta","legion_ambar","dominio_turquesa","orden_onix"]
const DEFAULTS := {"menu":"estandarte_de_acero_v3","battle":"estandarte_de_acero_v3_battle","campaign":"antes_del_primer_disparo"}
const ACTS := ["antes_del_primer_disparo","fronteras_en_llamas","precio_de_la_victoria","expediente_nudo_siete","precio_de_la_paz"]
# Explicit narrative assignment, not inferred from hidden board state.
const OVERRIDES := {2:"silencio_de_radar",7:"oceanos_de_guerra",8:"muralla_de_hierro",9:"muralla_de_hierro",10:"punta_de_lanza",11:"punta_de_lanza",12:"muralla_de_hierro",13:"cielo_en_llamas",14:"muralla_de_hierro",15:"oceanos_de_guerra",16:"muralla_de_hierro",17:"silencio_de_radar",20:"oceanos_de_guerra",24:"ultima_linea",25:"alas_supersonicas",27:"abismo_hostil",29:"cuenta_regresiva",32:"silencio_de_radar",34:"muralla_de_hierro",37:"oceanos_de_guerra",44:"oceanos_de_guerra",45:"muralla_de_hierro",47:"tormenta_de_acero",49:"jefe_final",50:"precio_de_la_paz"}
const CRITICAL := ["cuenta_regresiva","ultima_linea","silencio_de_radar"]
static func faction(key: String) -> String:
    return key if key in FACTIONS else DEFAULTS["battle"]
static func power(key: String, super_power: bool=false) -> String:
    return "superpoder" if super_power else ("poder_"+key if key in FACTIONS else "ruptura_de_limites")
static func chapter(id: int) -> String:
    if id<1 or id>50:
        return ""
    return str(OVERRIDES.get(id,ACTS[int((id-1)/10.0)]))
static func gain(id: String) -> float:
    # Same eight dB of headroom for every normalized master; do not clamp tracks differently.
    return float(TRACKS[id][0])-8.0 if TRACKS.has(id) else -9.0
static func looped(id: String) -> bool:
    return TRACKS.has(id) and bool(TRACKS[id][1])
