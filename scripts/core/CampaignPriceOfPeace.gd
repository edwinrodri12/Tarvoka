extends RefCounted

static func definition() -> Dictionary:
    return {
        "title":"El precio de la paz","faction":7,"counterpart":"CONFERENCIA · GOBIERNO DE MERIDIAN",
        "briefing":"Las ocho delegaciones esperan junto a la central. Un último corte dejaría a cada región a cargo de su propio suministro.",
        "objective":"R lleva las actas a la mesa. I conecta el generador y completa el mandato señalado con APOYO. Mantén la red hasta el cierre de la quinta ronda.",
        "optional":"Protege a los delegados con G y A. El mandato depende de los resultados archivados. El enlace adicional de R protege el suministro de los pueblos de la frontera.",
        "closing":closing,
        "limit":10,"map":["f..^..f..f",
            ".====..=..",
            "..=..==.f.",
            ".=========",
            "f..======.",
            ".==..==.f.",
            ".====..==.",
            "ff..^^...f"],
        "units":{"R":["scout",1,3],
            "I":["engineer",3,5],
            "G":["bulwark",5,3],
            "A":["mobile_aa",3,4],
            "N":["line",9,3,{"hp":6}],
            "D":["fpv",8,5],
            "X":["scout",9,6,{"hp":4}]},
        "opponents":{"N":{"from":2,"goal":Vector2i(4,3),"targets":["G","R"]},"D":{"from":2,"goal":Vector2i(5,5),"targets":["I","G"]},
            "X":{"from":4,"goal":Vector2i(5,5),"targets":["I","G"]}},
        "essential":["I","R"],
        "tasks":{
            "minutes":{"actor":"R","cell":Vector2i(4,3),"label":"MESA"},
            "power":{"actor":"I","cell":Vector2i(5,5),"label":"GENERADOR"},
            "commission":{"actor":"I","cell":Vector2i(3,2),"label":"COMISIÓN","after":["power","minutes"],"opening":"armistice"},
            "control":{"actor":"I","cell":Vector2i(7,4),"label":"CONTROL","after":["power","minutes"],"opening":"iron"},
            "partition":{"actor":"I","cell":Vector2i(2,6),"label":"DISTRITOS","after":["power","minutes"],"opening":"borders"},
            "towns":{"actor":"R","cell":Vector2i(2,1),"label":"PUEBLOS","after":["minutes"]}
        },
        "required":["minutes","power"],
        "context":opening,"openings":["armistice","iron","borders"],"round":monitor,"victory":complete,"progress":mandate,
        "award":"CAMPAÑA COMPLETADA · MERIDIAN","failures":{"siege":"Los delegados abandonaron la conferencia."},
        "events":{
            "minutes":"Las ocho delegaciones reciben el acta con las responsabilidades de cada mando.",
            "power":"Los servicios esenciales vuelven a estar conectados. Nudo Siete empieza a vaciar su cola de mensajes.",
            "commission":"La comisión compartida firma un estatuto de acceso común.",
            "control":"Los administradores quedan bajo una sola cadena de mando.",
            "partition":"Los distritos reciben claves independientes para sus redes.",
            "towns":"Queda garantizado un mínimo de energía para la frontera.",
            "armistice":"Hay acuerdo para administrar la red en común. I debe habilitar la comisión.",
            "iron":"El mando reunido exige la estación de control. Lleva a I al este.",
            "borders":"La negociación se ha fragmentado. I debe conectar las redes de distrito."
        }
    }

const Outcome = preload("res://scripts/core/CampaignMeridianOutcome.gd")
const TASKS := {"armistice":"commission","iron":"control","borders":"partition"}

static func opening(records: Dictionary) -> String:
    return Outcome.ending(records)

static func mandate(op: Object, state: Dictionary) -> String:
    var task: String = TASKS[state["context"]]
    return "Mandato cumplido · protege la mesa" if task in state["done"] else "Mandato · "+op.spec["tasks"][task]["label"]

static func monitor(op: Object, state: Dictionary) -> void:
    if op.present(state,"N",Vector2i(4,3)) or op.present(state,"X",Vector2i(5,5)):
        op.lose(state,"siege")
    elif state["turn"] >= 5 and TASKS[state["context"]] in state["done"]:
        state["counters"]["signed"] = true

static func complete(_op: Object, state: Dictionary) -> bool:
    return state["counters"].get("signed",false)

static func closing(state: Dictionary) -> String:
    var epilogue := ""
    match state["context"]:
        "armistice":
            epilogue = "Armisticio. Ocho delegaciones administran Meridian bajo inspecciones públicas. La comisión de Nudo Siete cita a los responsables. La primera votación sobre el agua acaba en empate, pero nadie abandona la mesa."
        "iron":
            epilogue = "Paz de Hierro. Un solo mando reabre las rutas y controla cada permiso de acceso. Terminan los combates. La primera protesta llega desde el puerto que antes alimentaba a toda la costa."
        "borders":
            epilogue = "Ocho Fronteras. La guerra termina por agotamiento. Cada estado sostiene su tramo de la red y levanta controles en los cruces. El puente que unía el valle vuelve a ser una frontera."
    if "towns" in state["done"]:
        epilogue += " Las luces de los pueblos siguen encendidas al caer la noche."
    return epilogue
