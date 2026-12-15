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
        "objective":"Mantén la nave, termina tres lotes, fabrica el G10 después del segundo lote y escolta a la cuadrilla a SALIDA. Nueve rondas."
    },
    15:{
        "mission":preload("res://scripts/core/CampaignLandfallMission.gd"),
        "scene":"res://scenes/CampaignChapter15.tscn",
        "counterpart":"CORREDOR NAVAL · PUERTO DISPUTADO",
        "briefing":"Dominio Turquesa necesita desembarcar dos escuadras. El buque de desembarco depende de los patrulleros en ambos canales.",
        "objective":"Embarca las dos escuadras en el M07, cruza con los patrulleros, desembárcalas al este y ocupa el puerto con infantería. Diez rondas; conservar los patrulleros es opcional."
    },
    16:{
        "mission":preload("res://scripts/core/CampaignRidgeMission.gd"),
        "scene":"res://scenes/CampaignChapter16.tscn",
        "counterpart":"TRES ACCESOS · PASO DE MONTAÑA",
        "briefing":"Legión Ámbar cubre tres pasos con infantería, terreno defensivo y el alcance del G12.",
        "objective":"Controla los tres accesos al cierre de la sexta ronda. Perder dos a la vez obliga a retirarse. El G12 no cubre distancias cortas."
    },
    17:{
        "mission":preload("res://scripts/core/CampaignSignalMission.gd"),
        "scene":"res://scenes/CampaignChapter17.tscn",
        "counterpart":"REPETIDOR AISLADO · RECONOCIMIENTO",
        "briefing":"Orden Ónix busca fragmentos de emisiones del apagón y despliega su primer dron de reconocimiento.",
        "objective":"Repara el repetidor con R, localiza y lee dos emisiones con el dron desde una casilla adyacente. Regresa con R a SALIDA y con el dron a PISTA. Diez rondas."
    },
    18:{
        "mission":preload("res://scripts/core/CampaignNeutralCityMission.gd"),
        "scene":"res://scenes/CampaignChapter18.tscn",
        "counterpart":"CIUDAD NEUTRAL · PUESTOS EXTERIORES",
        "briefing":"Pacto Escarlata debe asegurar la línea sin comprometer a la ciudad. El G13 puede defender su perímetro aéreo.",
        "objective":"Controla los dos puestos exteriores e intercepta el dron antes de que entre en la ciudad neutral. Ocho rondas; evita ocupar las casillas neutrales."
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
        "objective":"Escolta el M07, desembarca las dos escuadras en ambas playas y asegura el puerto para cerrar el Acto II. Doce rondas."
    },
    21:{
        "mission":preload("res://scripts/core/CampaignContractsMission.gd"),
        "scene":"res://scenes/CampaignChapter21.tscn",
        "counterpart":"RUTA COMERCIAL · CONTRATOS DE ESCOLTA",
        "briefing":"Sindicato Violeta escolta maquinaria. Las estaciones revelan quién cobra cuando la ruta civil se interrumpe.",
        "objective":"Escolta los equipos a la salida y recupera al menos un contrato con el G15. Decide qué hacer con los anexos. Diez rondas; leer e interferir consumen cargas."
    },
    22:{
        "mission":preload("res://scripts/core/CampaignSurrenderMission.gd"),
        "scene":"res://scenes/CampaignChapter22.tscn",
        "counterpart":"CERCO EXTERIOR · CONSEJO CIVIL",
        "briefing":"Pacto Escarlata rodea la ciudad. El consejo discute una rendición que conserve los servicios civiles.",
        "objective":"Controla los dos puestos exteriores, lleva a R al punto de enlace para negociar y respeta el alto el fuego hasta la respuesta. Ocho rondas."
    },
    23:{
        "mission":preload("res://scripts/core/CampaignDamMission.gd"),
        "scene":"res://scenes/CampaignChapter23.tscn",
        "counterpart":"PRESA · RESCATE AÉREO",
        "briefing":"Unión Verde defiende una presa y necesita sacar dos técnicos de la orilla oriental. Confederación Solar ofrece combustible a cambio de agua.",
        "objective":"Defiende la presa, embarca a T1 y T2 con el A06 en RESCATE y desembárcalos junto a PISTA. Nueve rondas; negocia combustible o confía en la reserva de a bordo."
    },
    24:{
        "mission":preload("res://scripts/core/CampaignRearGuardMission.gd"),
        "scene":"res://scenes/CampaignChapter24.tscn",
        "counterpart":"RETIRADA · SIN RELEVO",
        "briefing":"Alianza Norte debe sacar a la retaguardia antes de perder el paso occidental. No hay relevo en camino.",
        "objective":"Escolta a la retaguardia a SALIDA y ordena el repliegue. Siete rondas. Si no puedes rescatarla, desde la tercera ronda puedes retirarte con una escuadra cerca de SALIDA; la campaña continúa."
    },
    25:{
        "mission":preload("res://scripts/core/CampaignAirCorridorMission.gd"),
        "scene":"res://scenes/CampaignChapter25.tscn",
        "counterpart":"DOS CORREDORES · DEFENSA AÉREA",
        "briefing":"Confederación Solar necesita despejar dos corredores para que el personal civil pueda volver a cruzar.",
        "objective":"Desactiva la batería terrestre y derriba ambos drones antes de que lleguen a NORTE o SUR. Protege al A05 y al G13; usa la reserva del G16. Ocho rondas."
    },
    26:{
        "mission":preload("res://scripts/core/CampaignHumanitarianMission.gd"),
        "scene":"res://scenes/CampaignChapter26.tscn",
        "counterpart":"CORREDOR HUMANITARIO · DOS CONTROLES",
        "briefing":"Orden Ónix debe sacar a las familias entre dos fuerzas. El oeste concede paso provisional y el este controla la calzada.",
        "objective":"Habla con ambos enlaces usando R. Abre la ruta por alto el fuego o por el drenaje y escolta a las familias a SALIDA. Doce rondas."
    },
    27:{
        "mission":preload("res://scripts/core/CampaignMissingConvoyMission.gd"),
        "scene":"res://scenes/CampaignChapter27.tscn",
        "counterpart":"ARRECIFES · BÚSQUEDA BAJO NIEBLA",
        "briefing":"Dominio Turquesa sigue las balizas de un convoy desaparecido y prepara el rescate entre los arrecifes.",
        "objective":"Inspecciona las dos balizas con P, recoge a los náufragos con R y llévalos al puerto del sureste. Trece rondas; recuperar el manifiesto es opcional."
    },
    28:{
        "mission":preload("res://scripts/core/CampaignDividedOrdersMission.gd"),
        "scene":"res://scenes/CampaignChapter28.tscn",
        "counterpart":"MANDO DIVIDIDO · INFRAESTRUCTURA EN DISPUTA",
        "briefing":"Legión Ámbar recibe dos órdenes al mismo tiempo. La reserva del G15 solo sostiene una respuesta.",
        "objective":"Elige una orden: protege la subestación durante tres rondas con una escuadra dentro, o interfiere el canal oriental y extrae el registro con R. Nueve rondas."
    },
    29:{
        "mission":preload("res://scripts/core/CampaignEnemyFiguresMission.gd"),
        "scene":"res://scenes/CampaignChapter29.tscn",
        "counterpart":"INVENTARIO · TESTIGOS BAJO PROTECCIÓN",
        "briefing":"Sindicato Violeta descubre una discrepancia entre las cifras del servidor y su propio parte de guerra.",
        "objective":"Recoge el testimonio con G desde una casilla vecina, copia el servidor con R encima y certifica el informe con R mediante APOYO sobre TESTIGOS. Ocho rondas; el respaldo es opcional."
    }
}

static func entry(chapter: int) -> Dictionary:
    if OPERATIONS.has(chapter):
        var definition: Dictionary = OPERATIONS[chapter].definition()
        return {"counterpart":definition["counterpart"],"briefing":definition["briefing"],
            "objective":definition["objective"],"limit":int(definition["limit"]),"scene":"res://scenes/CampaignChapter%02d.tscn" % chapter}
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
