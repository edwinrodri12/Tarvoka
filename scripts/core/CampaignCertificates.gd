extends RefCounted

static func definition() -> Dictionary:
    return {
        "title":"Certificados","faction":3,"counterpart":"TORRE SOLAR · MANTENIMIENTO",
        "briefing":"Solar recibe dos certificados idénticos con fechas incompatibles. El archivo perderá energía mientras la empresa corta la red.",
        "objective":"I repara los alimentadores norte y sur. Protege el archivo central de ambas patrullas hasta el final de la quinta ronda.",
        "optional":"Usa APOYO desde cada alimentador. Hay una copia opcional en el taller. El archivo cae si una patrulla ocupa su casilla.",
        "closing":"Los certificados se firmaron antes de terminar las inspecciones. Los contratos explican por qué se premiaba cerrar averías con rapidez.",
        "limit":8,"map":[".f..^..f..","..===...f.","f..=..f.==",".=========","f..=....==","..===..f..",".=...ff...","ff..^^.fff"],
        "units":{"I":["engineer",2,3],
            "G":["line",5,3],
            "B":["bulwark",6,4],
            "N":["line",9,2,{"hp":5}],
            "S":["scout",9,4,{"hp":4}]},
        "opponents":{"N":{"goal":Vector2i(5,3),"targets":["G","B"]},"S":{"from":3,"goal":Vector2i(5,3),"targets":["G","B"]}},
        "essential":["I"],
        "tasks":{
            "north":{"actor":"I","cell":Vector2i(3,1),"label":"NORTE","radius":1},
            "south":{"actor":"I","cell":Vector2i(3,5),"label":"SUR","radius":1},
            "receipt":{"actor":"I","cell":Vector2i(2,3),"label":"TALLER","after":["south"]}
        },
        "required":["north","south"],
        "markers":{Vector2i(5,3):"ARCHIVO"},"round":hold,"victory":ready,"failures":{"archive":"El rival ocupó el archivo."},
        "events":{
            "north":"El primer alimentador vuelve a funcionar.",
            "south":"El archivo tiene energía independiente.",
            "receipt":"Guardamos el albarán original de los repuestos."
        }
    }

static func hold(op: Object, state: Dictionary) -> void:
    if op.present(state,"N",Vector2i(5,3)) or op.present(state,"S",Vector2i(5,3)):
        op.lose(state,"archive")
    elif state["turn"] >= 5:
        state["counters"]["held"] = true

static func ready(_op: Object, state: Dictionary) -> bool:
    return state["counters"].has("held")
