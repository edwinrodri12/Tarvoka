extends RefCounted

static func definition() -> Dictionary:
    return {
        "title":"El expediente completo","faction":7,"counterpart":"ARCHIVO DE COSTA · NUDO SIETE",
        "briefing":"Ónix necesita cotejar el archivo de tierra con la copia de una embarcación aislada. El canal está bloqueado.",
        "objective":"Recupera el registro con R y la copia del canal con C. El dron naval puede despejar la ruta una sola vez. Decide qué hacer con el expediente.",
        "optional":"Usa APOYO en cada archivo. Conserva el dron naval si prefieres que la corbeta asuma el riesgo. La elección determina quién podrá evaluar las pruebas.",
        "closing":closing,
        "limit":9,"map":["..f..~~~~~","....~~~~~~",".==..~~~~~","..===~~~~~","..==~~~~~~","f..==~~~~~","..f..~~~~~","f...~~~~~~"],
        "units":{"R":["scout",1,5],
            "C":["corvette",6,6],
            "U":["usv",8,6],
            "L":["missile_boat",7,3,{"hp":5}],
            "G":["line",3,5],
            "N":["line",4,1]},
        "opponents":{"L":{"targets":["C","U"]},"N":{"from":2,"goal":Vector2i(3,2),"targets":["R","G"]}},
        "essential":["C","R"],
        "tasks":{
            "land":{"actor":"R","cell":Vector2i(3,2),"label":"TIERRA"},
            "sea":{"actor":"C","cell":Vector2i(7,2),"label":"CANAL"},
            "seal":{"actor":"R","cell":Vector2i(2,4),"label":"SELLO","after":["land","sea"]}
        },
        "required":["land","sea","seal"],
        "choices":{"keep":"CUSTODIAR","transmit":"PUBLICAR","delay":"APLAZAR"},"choose_after":["seal"],"award":"FIN DEL ACTO IV · DRON NAVAL DESBLOQUEADO",
        "events":{
            "land":"El archivo reúne fallos de mantenimiento, órdenes contradictorias y fuego propio.",
            "sea":"La copia naval confirma varios encubrimientos posteriores al accidente.",
            "seal":"El expediente queda fechado bajo custodia de Ónix.",
            "keep":"Custodia conjunta solicitada.",
            "transmit":"Las ocho delegaciones reciben los registros.",
            "delay":"Se aplaza la entrega."
        }
    }

static func closing(state: Dictionary) -> String:
    var summary := "Nudo Siete cayó por varios fallos simultáneos. Cada mando ocultó una parte del accidente. "
    match state["decision"]:
        "transmit":
            return summary+"Las ocho delegaciones reciben la misma copia y deben responder en público."
        "keep":
            return summary+"Ónix preserva los originales para una comisión conjunta."
        _:
            return summary+"La publicación se pospone. Cada frontera conserva su versión de los hechos."
