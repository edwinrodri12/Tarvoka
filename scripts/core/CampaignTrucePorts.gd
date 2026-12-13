extends RefCounted

static func definition() -> Dictionary:
    return {
        "title":"Puertos para una tregua","faction":6,"counterpart":"PUERTOS · CORREDOR DE AYUDA",
        "briefing":"Turquesa ofrece escolta a un carguero. Un submarino cruza el canal y el puerto neutral prohíbe abrir un segundo frente.",
        "objective":"Con F usa el sonar en SONDA. Lleva C a los dos muelles y entrega los lotes con APOYO. La patrulla neutral debe sobrevivir.",
        "optional":"La fragata M04 puede contener el contacto submarino tras el barrido. Evita el banco central y conserva la escolta.",
        "closing":"Los dos puertos aceptan mantener la ruta sin exigir una alianza. El primer cargamento permite reparar el nudo común.",
        "limit":9,"map":["..~~~~~~..","..~~~~~~~.",".~~~~~~~~.","~~~..~~~~~","~~~..~~~~~","~~~~~~~~~.",".~~~~~~~~.","..~~~~~~.."],
        "units":{"F":["frigate",2,2],
            "C":["landing_ship",1,4],
            "S":["submarine",6,3,{"hp":5}],
            "P":["patrol",8,1]},
        "opponents":{"S":{"from":2,"goal":Vector2i(5,5),"targets":["C","F"]},"P":{"targets":[]}},
        "essential":["C","F"],
        "tasks":{
            "sonar":{"actor":"F","cell":Vector2i(4,2),"label":"SONDA"},
            "west":{"actor":"C","cell":Vector2i(2,5),"label":"OESTE"},
            "east":{"actor":"C","cell":Vector2i(8,5),"label":"ESTE","after":["west","sonar"]}
        },
        "required":["sonar","west","east"],
        "fog":true,"restrict":identified,"award":"VICTORIA · PERFIL M04 DESBLOQUEADO",
        "events":{
            "sonar":"El sonar identifica el contacto militar. El otro eco es la patrulla neutral.",
            "west":"El primer puerto recibe los medicamentos.",
            "east":"El segundo puerto confirma la descarga."
        }
    }

static func identified(_op: Object, state: Dictionary, _id: String, target: String) -> bool:
    return target == "S" and "sonar" in state["done"]
