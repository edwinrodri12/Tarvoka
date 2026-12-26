extends RefCounted

static func definition() -> Dictionary:
    return {
        "title":"El mapa de los ausentes","faction":3,"counterpart":"DOS REDES · DISTRIBUCIÓN ELÉCTRICA",
        "briefing":"Solar encuentra dos barrios de bandos rivales borrados del mapa de consumo. Falta potencia para mantener también el centro aéreo.",
        "objective":"Elige entre verificar las listas con U o usar su apoyo para asegurar la central. Con I restablece ambos barrios antes de la octava ronda.",
        "optional":"Si verificas las listas, usa APOYO en CENSO antes de conectar el este. En cobertura debes neutralizar la patrulla. El dron de combate tiene un solo disparo.",
        "closing":closing,
        "limit":8,"map":["f.f.^...f.",".==..=....","...f...==.","==========",".f.===..f.","...f......","..==.====.","f.f..^^..f"],
        "units":{"U":["ucav",2,2,{"ammo":1,"fuel":16}],
            "I":["engineer",1,3],
            "G":["line",4,4],
            "P":["scout",8,3,{"hp":5}]},
        "opponents":{"P":{"from":2,"goal":Vector2i(6,3),"targets":["I","G"],"halt":report}},
        "essential":["I","U"],
        "tasks":{
            "west":{"actor":"I","cell":Vector2i(3,3),"label":"OESTE"},
            "list":{"actor":"U","cell":Vector2i(6,1),"label":"CENSO","route":"survey"},
            "east":{"actor":"I","cell":Vector2i(7,3),"label":"ESTE","after":["west"],"condition":clear_line}
        },
        "required":["west","east"],
        "choices":{"survey":"VERIFICAR","cover":"CUBRIR"},"restrict":attack_allowed,
        "events":{
            "west":"El primer distrito recupera la luz.",
            "list":"Las listas incluyen viviendas ocupadas que figuraban vacías.",
            "east":"Ambas redes reciben energía. La pista queda sin alimentación.",
            "survey":"El dron de combate documentará las viviendas. Sus órdenes de ataque quedan suspendidas.",
            "cover":"El dron de combate da cobertura. El registro civil queda incompleto."
        }
    }

static func report(_op: Object, state: Dictionary) -> bool:
    return "list" in state["done"]

static func attack_allowed(_op: Object, state: Dictionary, id: String, _target: String) -> bool:
    return id != "U" or state["decision"] == "cover"

static func clear_line(op: Object, state: Dictionary) -> bool:
    return "list" in state["done"] if state["decision"] == "survey" else op.unit(state,"P")["hp"] <= 0

static func closing(state: Dictionary) -> String:
    if state["decision"] == "survey":
        return "Los dos barrios reciben energía y las familias vuelven al censo. Solar suspende el apoyo aéreo para sostener el suministro."
    return "Solar despeja la central y conecta los dos barrios. La auditoría de los hogares ausentes queda pendiente."
