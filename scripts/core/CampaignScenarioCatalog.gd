extends RefCounted

# Chapters with the common checkpoint and completion contract. The original
# chapters retain their own stores and gates for existing player profiles.
const FIRST_CHAPTER := 14
const LAST_CHAPTER := 50
const Operation = preload("res://scripts/core/CampaignOperation.gd")
const OPERATIONS := {
    30:preload("res://scripts/core/CampaignAllianceBreak.gd"),
    31:preload("res://scripts/core/CampaignNineMinutes.gd"),
    32:preload("res://scripts/core/CampaignMissingShell.gd"),
    33:preload("res://scripts/core/CampaignCoastalWreck.gd"),
    34:preload("res://scripts/core/CampaignCertificates.gd"),
    35:preload("res://scripts/core/CampaignOriginalBroadcast.gd"),
    36:preload("res://scripts/core/CampaignWitnessRoute.gd"),
    37:preload("res://scripts/core/CampaignTrucePorts.gd"),
    38:preload("res://scripts/core/CampaignSharedNode.gd"),
    39:preload("res://scripts/core/CampaignAmberHarbor.gd"),
    40:preload("res://scripts/core/CampaignCompleteFile.gd"),
    41:preload("res://scripts/core/CampaignFirstStep.gd"),
    42:preload("res://scripts/core/CampaignOutstandingAccounts.gd"),
    43:preload("res://scripts/core/CampaignReturnMarch.gd"),
    44:preload("res://scripts/core/CampaignLastShips.gd"),
    45:preload("res://scripts/core/CampaignEmptyFortress.gd"),
    46:preload("res://scripts/core/CampaignAbsentMap.gd"),
    47:preload("res://scripts/core/CampaignLastOrder.gd"),
    48:preload("res://scripts/core/CampaignSevenBridges.gd"),
    49:preload("res://scripts/core/CampaignMeridianHolds.gd"),
    50:preload("res://scripts/core/CampaignPriceOfPeace.gd")
}
const ENTRIES := {
    14:{
        "mission":preload("res://scripts/core/CampaignNightShiftMission.gd"),
        "scene":"res://scenes/CampaignChapter14.tscn",
        "counterpart":"COMPLEJO INDUSTRIAL · EVACUACIÓN NOCTURNA",
        "briefing":"Sindicato Violeta intenta terminar una tanda de producción antes de evacuar a la cuadrilla.",
        "objective":"Mantén la nave, termina sus tres lotes, fabrica la artillería autopropulsada y escolta a la cuadrilla a la salida oeste."
    },
    15:{
        "mission":preload("res://scripts/core/CampaignLandfallMission.gd"),
        "scene":"res://scenes/CampaignChapter15.tscn",
        "counterpart":"CORREDOR NAVAL · PUERTO DISPUTADO",
        "briefing":"Dominio Turquesa necesita desembarcar dos escuadras. El buque de desembarco depende de los patrulleros en ambos canales.",
        "objective":"Embarca, cruza entre las islas, desembarca ambas escuadras y ocupa el puerto con infantería."
    },
    16:{
        "mission":preload("res://scripts/core/CampaignRidgeMission.gd"),
        "scene":"res://scenes/CampaignChapter16.tscn",
        "counterpart":"TRES ACCESOS · PASO DE MONTAÑA",
        "briefing":"Legión Ámbar cubre tres pasos con infantería, terreno defensivo y el alcance del lanzacohetes.",
        "objective":"Sostén los tres accesos al cierre de seis rondas y usa la artillería sin exponerla a corta distancia."
    },
    17:{
        "mission":preload("res://scripts/core/CampaignSignalMission.gd"),
        "scene":"res://scenes/CampaignChapter17.tscn",
        "counterpart":"REPETIDOR AISLADO · RECONOCIMIENTO",
        "briefing":"Orden Ónix busca fragmentos de emisiones del apagón y despliega su primer dron de reconocimiento.",
        "objective":"Restablece el repetidor, lee dos fragmentos y retira la escuadra y el dron antes de diez rondas."
    },
    18:{
        "mission":preload("res://scripts/core/CampaignNeutralCityMission.gd"),
        "scene":"res://scenes/CampaignChapter18.tscn",
        "counterpart":"CIUDAD NEUTRAL · PUESTOS EXTERIORES",
        "briefing":"Pacto Escarlata debe asegurar la línea sin comprometer a la ciudad. El antiaéreo puede defender su perímetro aéreo.",
        "objective":"Controla los puestos exteriores e intercepta los dos drones antes de que penetren en la ciudad neutral."
    },
    19:{
        "mission":preload("res://scripts/core/CampaignWinterMission.gd"),
        "scene":"res://scenes/CampaignChapter19.tscn",
        "counterpart":"CORREDOR INVERNAL · CONVOY CIVIL",
        "briefing":"Unión Verde lleva alimentos por un ramal nevado. El desvío de los guardabosques evita parte de la exposición.",
        "objective":"Elige una de dos salidas y escolta todos los alimentos dentro de doce rondas."
    },
    20:{
        "mission":preload("res://scripts/core/CampaignStraitMission.gd"),
        "scene":"res://scenes/CampaignChapter20.tscn",
        "counterpart":"ESTRECHO · DESEMBARCO DE DOS ESCUADRAS",
        "briefing":"Dominio Turquesa intenta abrir un paso marítimo con una corbeta, una lancha misilera y un buque de desembarco.",
        "objective":"Escolta el buque de desembarco, desembarca en ambas playas y asegura el puerto para cerrar el Acto II."
    },
    21:{
        "mission":preload("res://scripts/core/CampaignContractsMission.gd"),
        "scene":"res://scenes/CampaignChapter21.tscn",
        "counterpart":"RUTA COMERCIAL · CONTRATOS DE ESCOLTA",
        "briefing":"Sindicato Violeta escolta maquinaria. Las estaciones revelan quién cobra cuando la ruta civil se interrumpe.",
        "objective":"Protege el transporte con el vehículo de interferencia y recupera los anexos para decidir qué hacer al entregar los equipos."
    },
    22:{
        "mission":preload("res://scripts/core/CampaignSurrenderMission.gd"),
        "scene":"res://scenes/CampaignChapter22.tscn",
        "counterpart":"CERCO EXTERIOR · CONSEJO CIVIL",
        "briefing":"Pacto Escarlata rodea la ciudad. El consejo discute una rendición que conserve los servicios civiles.",
        "objective":"Controla los puestos exteriores, envía un representante y respeta el alto el fuego hasta la respuesta."
    },
    23:{
        "mission":preload("res://scripts/core/CampaignDamMission.gd"),
        "scene":"res://scenes/CampaignChapter23.tscn",
        "counterpart":"PRESA · RESCATE AÉREO",
        "briefing":"Unión Verde defiende una presa y necesita sacar dos técnicos de la orilla oriental. Confederación Solar ofrece combustible a cambio de agua.",
        "objective":"Mantén la presa y evacúa a los dos técnicos con el helicóptero de transporte. Negocia combustible o confía en la reserva de a bordo."
    },
    24:{
        "mission":preload("res://scripts/core/CampaignRearGuardMission.gd"),
        "scene":"res://scenes/CampaignChapter24.tscn",
        "counterpart":"RETIRADA · SIN RELEVO",
        "briefing":"Alianza Norte debe sacar a la retaguardia antes de perder el paso occidental. No hay relevo en camino.",
        "objective":"Rescata al grupo y ordena la retirada. Si el paso cae, la campaña conserva el saldo de la derrota."
    },
    25:{
        "mission":preload("res://scripts/core/CampaignAirCorridorMission.gd"),
        "scene":"res://scenes/CampaignChapter25.tscn",
        "counterpart":"DOS CORREDORES · DEFENSA AÉREA",
        "briefing":"Confederación Solar necesita despejar dos corredores para que el personal civil pueda volver a cruzar.",
        "objective":"Combina el helicóptero de ataque y el antiaéreo con la reserva del camión logístico. Desactiva la batería e intercepta ambos drones."
    },
    26:{
        "mission":preload("res://scripts/core/CampaignHumanitarianMission.gd"),
        "scene":"res://scenes/CampaignChapter26.tscn",
        "counterpart":"CORREDOR HUMANITARIO · DOS CONTROLES",
        "briefing":"Orden Ónix debe sacar a las familias entre dos fuerzas. El oeste concede paso provisional y el este controla la calzada.",
        "objective":"Abre la ruta por alto el fuego o por el drenaje y escolta a ambos autobuses hasta la salida."
    },
    27:{
        "mission":preload("res://scripts/core/CampaignMissingConvoyMission.gd"),
        "scene":"res://scenes/CampaignChapter27.tscn",
        "counterpart":"ARRECIFES · BÚSQUEDA BAJO NIEBLA",
        "briefing":"Dominio Turquesa sigue las balizas de un convoy desaparecido y prepara el rescate entre los arrecifes.",
        "objective":"Rastrea dos balizas, escolta al buque de rescate y lleva a las tripulaciones al puerto."
    },
    28:{
        "mission":preload("res://scripts/core/CampaignDividedOrdersMission.gd"),
        "scene":"res://scenes/CampaignChapter28.tscn",
        "counterpart":"MANDO DIVIDIDO · INFRAESTRUCTURA EN DISPUTA",
        "briefing":"Legión Ámbar recibe dos órdenes al mismo tiempo. La reserva del vehículo de interferencia solo sostiene una respuesta.",
        "objective":"Protege la subestación con una guarnición o interfiere el repetidor y extrae el registro."
    },
    29:{
        "mission":preload("res://scripts/core/CampaignEnemyFiguresMission.gd"),
        "scene":"res://scenes/CampaignChapter29.tscn",
        "counterpart":"INVENTARIO · TESTIGOS BAJO PROTECCIÓN",
        "briefing":"Sindicato Violeta descubre una discrepancia entre las cifras del servidor y su propio parte de guerra.",
        "objective":"Protege a los testigos, captura el servidor y certifica el informe antes del cierre."
    }
}

static func entry(chapter: int) -> Dictionary:
    if OPERATIONS.has(chapter):
        var definition: Dictionary = OPERATIONS[chapter].definition()
        return {"counterpart":definition["counterpart"],"briefing":definition["briefing"],
            "objective":definition["objective"],"scene":"res://scenes/CampaignChapter%02d.tscn" % chapter}
    return ENTRIES.get(chapter,{})

static func mission(chapter: int) -> Object:
    if OPERATIONS.has(chapter):
        return Operation.new(chapter,OPERATIONS[chapter].definition())
    return entry(chapter).get("mission")

static func completed(chapter: int, state: Dictionary) -> bool:
    var rules: Object = mission(chapter)
    return rules != null and rules.completed(state)

static func record(chapter: int, state: Dictionary) -> Dictionary:
    var rules: Object = mission(chapter)
    return rules.narrative_record(state) if rules != null else {}
