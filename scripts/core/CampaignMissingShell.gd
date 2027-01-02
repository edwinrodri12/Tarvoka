extends RefCounted

static func definition() -> Dictionary:
    return {
        "title":"El proyectil ausente","faction":0,"counterpart":"ARCHIVO · ESCOLTA AÉREA",
        "briefing":"Norte encuentra una salida de material en el intervalo de silencio. Hay que sacar el libro de guardia.",
        "objective":"Recupera el libro con R y vuelve al oeste. F debe interceptar los dos drones antes de que alcancen el archivo.",
        "optional":"F es un caza con dos disparos. Usa APOYO en ARCHIVO y SALIDA. El registro del hangar es opcional.",
        "closing":"La salida aparece en el libro pero falta en el parte oficial. Norte acepta investigar la posibilidad de fuego propio.",
        "limit":8,"map":["..f...^^f.",".===...f..","..f.===...","f....f....","==========","f..ff..f..",".==..====.","ff.^^...ff"],
        "units":{"F":["fighter",3,2,{"ammo":2}],
            "R":["scout",1,4],
            "X":["fpv",7,2],
            "Y":["fpv",9,6]},
        "opponents":{"X":{"goal":Vector2i(7,4),"targets":["R"]},"Y":{"from":2,"goal":Vector2i(7,4),"targets":["R"]}},
        "essential":["F","R"],
        "tasks":{
            "book":{"actor":"R","cell":Vector2i(7,4),"label":"ARCHIVO"},
            "log":{"actor":"F","cell":Vector2i(4,1),"label":"HANGAR"},
            "exit":{"actor":"R","cell":Vector2i(1,4),"label":"SALIDA","after":["book"],"condition":clear_sky}
        },
        "required":["book","exit"],
        "award":"VICTORIA · CAZA MULTIFUNCIÓN DESBLOQUEADO",
        "events":{
            "book":"La hoja del turno se conserva. Falta un asiento en la copia enviada.",
            "log":"El hangar también conserva una hora de salida.",
            "exit":"El libro de guardia cruza la línea."
        }
    }

static func clear_sky(op: Object, state: Dictionary) -> bool:
    return op.unit(state,"X")["hp"] <= 0 and op.unit(state,"Y")["hp"] <= 0
