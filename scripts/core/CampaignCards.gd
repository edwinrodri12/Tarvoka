extends RefCounted

# What the story says before each chapter: the campaign map and the passage
# from one chapter to the next show the same words. The later chapters keep
# theirs in the common catalog.
const Catalog = preload("res://scripts/core/CampaignScenarioCatalog.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const OPENING := {
	1:{"counterpart":"",
		"briefing":"La Red de Meridian lleva décadas conectando ocho naciones. Hoy, la Alianza Norte y el Pacto Escarlata realizan un ejercicio conjunto en el corredor de Arven.",
		"objective":"Asegura dos balizas con Guardia y mantenlas ante la respuesta rival; el carro de combate las cubre. También ganas si eliminas a todo el adversario."},
	2:{"counterpart":"CONTACTOS NEUTRALES",
		"briefing":"Orden Ónix investiga dos minutos sin registros. Los repetidores conservan información que debe regresar al centro de análisis.",
		"objective":"Confirma ambos repetidores con el dron o con un Rastreador y saca al equipo a pie por la extracción. Diez turnos; sin ataques."},
	3:{"counterpart":"RESCATE CIVIL · SIN ENEMIGOS",
		"briefing":"Sindicato Violeta debe restablecer la energía del hospital y abrir una salida tras el incidente de Nudo Siete. El origen de la emergencia todavía no se conoce.",
		"objective":"Repara subestación y hospital con ingenieros. Verifica la evacuación. El helicóptero pasa sobre los escombros. Archivo opcional; doce turnos."},
	4:{"counterpart":"CONTACTOS SIN IDENTIFICAR",
		"briefing":"Pacto Escarlata busca un convoy de rescate desaparecido. Investiga los últimos registros antes de atribuir responsabilidades.",
		"objective":"Inspecciona dos contactos, recupera el registro y escolta el convoy hasta la salida. Protege el puesto neutral. Catorce turnos."},
	5:{"counterpart":"PAUSA NEGOCIADA · EVACUACIÓN",
		"briefing":"Unión Verde abre dos pasos para evacuar a los primeros civiles. El avance rival tiene una pausa anunciada; conserva la carretera o usa el bosque.",
		"objective":"Asegura ambos pasos con infantería, elige ruta y escolta dos grupos hasta la salida. Doce turnos; conservar la carretera es opcional."},
	6:{"counterpart":"CORREDOR DE SUMINISTRO · RIESGO LOCAL",
		"briefing":"Confederación Solar envía reservas finitas a los equipos de reparación. El primer suministro revela una fecha irregular en el registro.",
		"objective":"Abastece ambos equipos, decide si copiar el registro y regresa a la base. Reserva combustible y evita el alcance rival. Dieciséis turnos."},
	7:{"counterpart":"INSPECCIÓN NAVAL · CARGAMENTO CIVIL",
		"briefing":"Dominio Turquesa inspecciona el único puerto por el que todavía pueden entrar alimentos y medicinas.",
		"objective":"Identifica ambos contactos, intercepta la embarcación armada y permite la entrada del carguero en doce turnos."},
	8:{"counterpart":"PASO MONTAÑOSO · ORDEN CONTRADICTORIA",
		"briefing":"Legión Ámbar debe proteger la retirada mientras su general exige un avance preventivo hacia el valle.",
		"objective":"Sostén ambos accesos durante siete rondas y deja abierta la salida. Responde a la orden al inicio de la tercera ronda."},
	9:{"counterpart":"DEPÓSITO FRONTERIZO · CANAL DE RETIRADA",
		"briefing":"Alianza Norte coloca un Lanzador para defender el depósito mientras identifica el convoy desaparecido.",
		"objective":"Sostén el depósito durante seis rondas. Mantén abierta una salida para el Lanzador y decide si autorizar fuego."},
	10:{"counterpart":"CORREDOR DISPUTADO · ALIANZA NORTE",
		"briefing":"Pacto Escarlata necesita reabrir el cruce para abastecer a sus rescatistas. Norte ha declarado una zona de exclusión.",
		"objective":"Toma y sostén el puesto durante una ronda completa. Lleva el transporte al punto de apoyo y protege el puente."},
	11:{"counterpart":"CONTROL ORIENTAL · CRUCE EN DISPUTA",
		"briefing":"Alianza Norte necesita abrir la carretera a las ambulancias. El transporte blindado puede desembarcar una escuadra al otro lado.",
		"objective":"Desembarca al este. Conserva el puente hasta que la ambulancia llegue al pueblo, o repliega las fuerzas al oeste antes de inutilizarlo."},
	12:{"counterpart":"RESERVAS CIVILES · VALLE AGRÍCOLA",
		"briefing":"Unión Verde protege el agua y las granjas. El estado del puente determina qué reservas llegan al principio.",
		"objective":"Defiende ambos centros y completa cinco envíos de agua y cinco de alimentos antes de que terminen seis rondas."},
	13:{"counterpart":"REFINERÍA · AMENAZA AÉREA",
		"briefing":"Confederación Solar debe recuperar una refinería antes de perder el suministro. Un dron se acerca desde el noreste.",
		"objective":"Fabrica el tanque, activa la batería antiaérea y toma la planta intacta con infantería."}
}
# The unit each chapter puts in the player's hands for the first time.
const NEW_UNIT := {
	2:"scout",3:"engineer",4:"piercer",6:"logistics",7:"patrol",8:"bulwark",9:"artillery",
	11:"apc",12:"ifv",13:"tank",14:"spg",15:"landing_ship",16:"mlrs",17:"uav_recon",18:"mobile_aa",
	20:"corvette",21:"ew",22:"fpv",23:"transport_heli",24:"sam",25:"attack_heli",26:"loitering",
	29:"ucav",32:"fighter",33:"submarine",37:"frigate",38:"bomber",39:"destroyer",40:"usv"
}

# The vehicle or aircraft on loan in the first chapters (CampaignMaps). It is
# shown before the mission; the family itself is learnt later in the story.
const REINFORCEMENT := {1:"tank",2:"uav_recon",3:"transport_heli",4:"ifv",5:"apc",8:"tank",10:"attack_heli"}

static func card(chapter: int) -> Dictionary:
	return OPENING[chapter] if OPENING.has(chapter) else Catalog.entry(chapter)

# Orders call the units by the letter they carry on the board. Whoever reads
# them before the battle also learns what each letter is.
static func letters(chapter: int, text: String) -> String:
	var rules: Object = Catalog.mission(chapter)
	if rules == null:
		return ""
	var opening: Dictionary = rules.begin({}) if Catalog.OPERATIONS.has(chapter) else rules.start()
	return key(text,opening)

static func key(text: String, mission: Dictionary) -> String:
	var found := []
	for unit in mission.get("field",{}).get("units",[]):
		var word := RegEx.create_from_string("(?<![\\p{L}\\d])%s(?![\\p{L}\\d])" % unit["id"])
		var place := word.search(text)
		if place != null:
			found.append([place.get_start(),"%s: %s%s" % [unit["id"],Roles.label(unit["role"]),
				" rival" if int(unit["faction"]) != 0 else ""]])
	if found.is_empty():
		return ""
	found.sort()
	var names := PackedStringArray()
	for entry in found:
		names.append(entry[1])
	return "En el mapa · "+" · ".join(names)
