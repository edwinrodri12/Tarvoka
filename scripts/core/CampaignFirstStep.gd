extends RefCounted

const Maps = preload("res://scripts/core/CampaignMaps.gd")
const Field = preload("res://scripts/core/CampaignGroundField.gd")

static func definition() -> Dictionary:
    return {
        "title":"Nadie da el primer paso","faction":2,"counterpart":"ALTO EL FUEGO · ZONA DE SEPARACIÓN",
        "briefing":"Unión Verde debe interponerse entre dos columnas. Si se encuentran en el mercado, la negociación se suspenderá.",
        "objective":"Lleva A y B a sus puestos antes de la tercera ronda, detén cada columna con APOYO y abre la mesa con R. Después, R frena en NORTE a una tercera columna y V1 sienta al enlace civil. Está prohibido atacar.",
        # As it was before the third column came (CampaignMaps).
        "before":{"objective":"Lleva A y B a sus puestos antes de la tercera ronda. Usa APOYO para detener cada columna y abre la mesa con R. Está prohibido atacar."},
        "optional":"El registro de Ónix determina si la delegación dispone de una ronda extra. Mantén libres los accesos al mercado.",
        "closing":"Los dos puestos aceptan un enlace civil. La mesa exige que las primeras entregas de energía lleguen a las plantas de alimentos.",
        "limit":7,"map":["f.f...f..f","..=..=....","==========","ff..==..ff",".=========",".f..==.f..","..======..","ff......ff"],
        "units":{"A":["line",3,5],
            "B":["line",6,5],
            "R":["scout",4,6],
            "X":["line",0,2],
            "Y":["line",9,2]},
        "opponents":{"X":{"from":2,"goal":Vector2i(4,2),"targets":["A"],"halt":west},"Y":{"from":2,"goal":Vector2i(5,2),"targets":["B"],"halt":east},
            "W1":{"from":2,"goal":Vector2i(5,2),"targets":[],"halt":north}},
        "essential":["A","B","R"],
        "tasks":{
            "west":{"actor":"A","cell":Vector2i(3,2),"label":"OESTE"},
            "east":{"actor":"B","cell":Vector2i(6,2),"label":"ESTE"},
            "table":{"actor":"R","cell":Vector2i(4,2),"label":"MESA","after":["west","east"]},
            "north":{"actor":"R","with":"W1","cell":Vector2i(5,1),"label":"NORTE","radius":1,"after":["table"],"condition":arrived},
            "liaison":{"actor":"V1","cell":Vector2i(4,2),"label":"ENLACE","after":["table","north"]}
        },
        "required":["west","east","table","north","liaison"],
        "restrict":no_fire,"context":opening,"openings":["public","private"],"round":check_line,"failures":{"clash":"Las columnas cruzaron el límite del mercado."},
        "events":{
            "west":"La primera columna detiene su avance.",
            "east":"Se abren los dos accesos al mercado.",
            "table":"Las patrullas reconocen a la delegación civil.",
            "third":"VIGÍA: Una tercera columna baja por la carretera del norte y nadie la ha avisado. R puede hablar con ella en NORTE cuando esté cerca.",
            "north":"La tercera columna se detiene. Su oficial pregunta quién manda en la mesa.",
            "liaison":"El enlace civil ocupa su sitio. Ahora mandan los que no llevan uniforme.",
            "public":"El expediente publicado permite retrasar la llegada hasta la tercera ronda.",
            "private":"La información sigue reservada. Las columnas avanzan en la segunda ronda."
        }
    }

static func opening(records: Dictionary) -> String:
    return "public" if records.get(40,{}).get("decision",{}).get("choice") == "transmit" else "private"

static func no_fire(_op: Object, _state: Dictionary, _source: String, _target: String) -> bool:
    return false

static func west(_op: Object, state: Dictionary) -> bool:
    return "west" in state["done"] or (state["context"] == "public" and state["turn"] == 2)

static func east(_op: Object, state: Dictionary) -> bool:
    return "east" in state["done"] or (state["context"] == "public" and state["turn"] == 2)

static func north(_op: Object, state: Dictionary) -> bool:
    return "north" in state["done"]

# Nobody is stopped from afar: the column has to be there.
static func arrived(op: Object, state: Dictionary) -> bool:
    return Field.distance(op.unit(state,"R")["pos"],op.unit(state,"W1")["pos"]) <= 2

static func check_line(op: Object, state: Dictionary) -> void:
    var from: Vector2i = Maps.origin(state)
    if op.unit(state,"X")["pos"].x >= 4+from.x or op.unit(state,"Y")["pos"].x <= 5+from.x:
        op.lose(state,"clash")
    elif Maps.reinforced(state):
        if op.unit(state,"W1")["pos"].y >= 2+from.y:
            op.lose(state,"clash")
        elif state["turn"] == 1:
            state["events_seen"].append("third")
