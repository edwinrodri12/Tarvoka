extends RefCounted

const Maps = preload("res://scripts/core/CampaignMaps.gd")

static func definition() -> Dictionary:
    return {
        "title":"Nadie da el primer paso","faction":2,"counterpart":"ALTO EL FUEGO · ZONA DE SEPARACIÓN",
        "briefing":"Unión Verde debe interponerse entre dos columnas. Si se encuentran en el mercado, la negociación se suspenderá.",
        "objective":"Lleva A y B a sus puestos antes de la tercera ronda. Usa APOYO para detener cada columna y abre la mesa con R. Está prohibido atacar.",
        "optional":"El registro de Ónix determina si la delegación dispone de una ronda extra. Mantén libres los accesos al mercado.",
        "closing":"Los dos puestos aceptan un enlace civil. La mesa exige que las primeras entregas de energía lleguen a las plantas de alimentos.",
        "limit":7,"map":["f.f...f..f","..=..=....","==========","ff..==..ff",".=========",".f..==.f..","..======..","ff......ff"],
        "units":{"A":["line",3,5],
            "B":["line",6,5],
            "R":["scout",4,6],
            "X":["line",0,2],
            "Y":["line",9,2]},
        "opponents":{"X":{"from":2,"goal":Vector2i(4,2),"targets":["A"],"halt":west},"Y":{"from":2,"goal":Vector2i(5,2),"targets":["B"],"halt":east}},
        "essential":["A","B","R"],
        "tasks":{
            "west":{"actor":"A","cell":Vector2i(3,2),"label":"OESTE"},
            "east":{"actor":"B","cell":Vector2i(6,2),"label":"ESTE"},
            "table":{"actor":"R","cell":Vector2i(4,2),"label":"MESA","after":["west","east"]}
        },
        "required":["west","east","table"],
        "restrict":no_fire,"context":opening,"openings":["public","private"],"round":check_line,"failures":{"clash":"Las columnas cruzaron el límite del mercado."},
        "events":{
            "west":"La primera columna detiene su avance.",
            "east":"Se abren los dos accesos al mercado.",
            "table":"Las patrullas reconocen a la delegación civil.",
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

static func check_line(op: Object, state: Dictionary) -> void:
    if op.unit(state,"X")["pos"].x >= 4+Maps.origin(state).x or op.unit(state,"Y")["pos"].x <= 5+Maps.origin(state).x:
        op.lose(state,"clash")
