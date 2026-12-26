extends RefCounted

static func definition() -> Dictionary:
    return {
        "title":"Meridian resiste","faction":0,"counterpart":"COALICIÓN · DOS ORILLAS",
        "briefing":"La convocatoria de la conferencia provoca un último intento de cerrar la red. Las fuerzas disponibles dependen de la alianza que sobrevivió a la investigación.",
        "objective":"Con F intercepta el dron y confirma el espacio aéreo. Asegura ambas orillas con G y R. C debe despejar el canal y señalizar el paso.",
        "optional":"Con APOYO, activa cada puesto. I puede abrir el hospital antes de elegir el mandato. Una mesa conjunta necesita confianza y pruebas. Un mando único exige supremacía.",
        "closing":closing,
        "limit":12,"map":["ff..^.f...~~~~~f...^..ff",
            ".f..^..f..~~~~~..f.^..f.",
            "..==.....f~~~~~.==...==.",
            "..========~~~~~..===....",
            ".f..f..^..~~~~~..f...ff.",
            ".^..==...f~~~~~..^..==..",
            ".^...=..=.~~~~~.ff..==..",
            ".f..==..=.~~~~~.....==..",
            "==========~~~~~=========",
            "f.==....=.~~~~~=========",
            "..=..==...~~~~~..===....",
            "..=..f..=.~~~~~..=..f...",
            ".========.~~~~~..======.",
            ".=====..f.~~~~~.f..=..f.",
            "ff..f..^..~~~~~..f.=....",
            ".f.^..^...~~~~~..f..^...",
            "...^.f...f~~~~~.f..f...f",
            "ff...fff..~~~~~ff...f.ff"],
        "units":{"G":["line",2,8],
            "R":["scout",20,12],
            "I":["engineer",4,13],
            "U":["ucav",4,7],
            "F":["fighter",5,3,{"ammo":2}],
            "C":["corvette",12,15],
            "P":["line",8,8,{"hp":5}],
            "D":["fpv",9,3],
            "S":["submarine",13,9,{"hp":5}],
            "N":["scout",22,9,{"hp":4}]},
        "opponents":{"P":{"targets":["G","I"]},"D":{"goal":Vector2i(6,8),"targets":["G","I"]},
            "S":{"from":2,"goal":Vector2i(12,11),"targets":["C"]},"N":{"from":3,"goal":Vector2i(17,9),"targets":["R"]}},
        "essential":["G","R","F","C"],
        "tasks":{
            "air":{"actor":"F","cell":Vector2i(10,3),"label":"CIELO","condition":air_clear},
            "west":{"actor":"G","cell":Vector2i(8,8),"label":"OESTE"},
            "east":{"actor":"R","cell":Vector2i(17,9),"label":"ESTE"},
            "relief":{"actor":"I","cell":Vector2i(8,12),"label":"HOSPITAL"},
            "sea":{"actor":"C","cell":Vector2i(12,6),"label":"CANAL","condition":sea_clear}
        },
        "required":["air","west","east","sea"],
        "context":opening,"openings":["partners","force","local"],"deploy":deploy,
        "choices":{"joint":"MESA CONJUNTA","command":"MANDO ÚNICO"},"choose_after":["air","west","east","sea"],
        "events":{
            "air":"La conferencia tiene un corredor aéreo.",
            "west":"La subestación occidental responde.",
            "east":"El enlace oriental reconoce la señal del oeste.",
            "relief":"Los equipos de ambos bandos comparten la reserva médica.",
            "sea":"Llegan los delegados. La coalición debe definir su mandato.",
            "partners":"La coalición aporta un dron de combate para proteger el acceso occidental.",
            "force":"El mando aporta un bombardero para abrir el acceso occidental.",
            "local":"Los equipos locales ofrecen un helicóptero de ataque para cubrir el acceso occidental.",
            "joint":"Se convoca a la mesa conjunta.",
            "command":"Se solicita un mando único."
        }
    }

const Outcome = preload("res://scripts/core/CampaignMeridianOutcome.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")

static func opening(records: Dictionary) -> String:
    return Outcome.coalition(records)

static func deploy(op: Object, state: Dictionary) -> void:
    var roles := {"partners":"ucav","force":"bomber","local":"attack_heli"}
    var support := Roles.make_unit("U",0,Vector2i(4,7),roles[state["context"]])
    Logistics.equip(support)
    var army: Array = state["field"]["units"]
    army[army.find(op.unit(state,"U"))] = support

static func air_clear(op: Object, state: Dictionary) -> bool:
    return op.unit(state,"D")["hp"] <= 0

static func sea_clear(op: Object, state: Dictionary) -> bool:
    return op.unit(state,"S")["hp"] <= 0

static func closing(state: Dictionary) -> String:
    if state["decision"] == "joint":
        return "Los delegados comparten la mesa. La integridad de la red, las pruebas y las promesas cumplidas decidirán si pueden administrarla juntos."
    return "La delegación solicita un mando único. Solo una coalición con suficiente control puede imponerlo a los ocho gobiernos."
