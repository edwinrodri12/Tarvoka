extends RefCounted

const Maps = preload("res://scripts/core/CampaignMaps.gd")

static func definition() -> Dictionary:
    return {
        "title":"La ruta de los testigos","faction":2,"counterpart":"RIBERA · EVACUACIÓN AÉREA",
        "briefing":"Unión Verde dispone de un helicóptero de transporte para evacuar al técnico y a las familias. La escolta puede cubrir la salida o recopilar su testimonio.",
        "objective":"Con H usa APOYO sobre T y luego F desde una casilla vecina. Desembarca junto a REFUGIO y PATIO en el oeste.",
        "optional":"Declarar obliga a R a visitar la notaría. Si aseguras la carretera, la patrulla rival se detiene. Revisa el combustible de H.",
        "closing":closing,
        "limit":10,"map":["ff..~~..f.","....~~...f",".===~~....","...f~~.=..","....~~....","....~~.=..",".========.",".ff.~~f..f"],
        "units":{"H":["transport_heli",2,3,{"fuel":23}],
            "T":["engineer",7,3],
            "F":["line",7,5],
            "R":["scout",5,6],
            "N":["line",9,6]},
        "opponents":{"N":{"from":2,"goal":Vector2i(6,6),"targets":["R","F"],"halt":stand_down}},
        "essential":["H","R"],"stationary":["T","F"],
        "tasks":{
            "technician":{"actor":"H","cell":Vector2i(7,3),"label":"TÉCNICO","radius":1,"effect":board_tech},
            "families":{"actor":"H","cell":Vector2i(7,5),"label":"FAMILIAS","radius":1,"after":["technician"],"effect":board_group},
            "shelter":{"actor":"H","cell":Vector2i(1,4),"label":"REFUGIO","radius":1,"after":["families"],"effect":unload_tech},
            "yard":{"actor":"H","cell":Vector2i(3,4),"label":"PATIO","radius":1,"after":["shelter"],"effect":unload_group},
            "deposition":{"actor":"R","cell":Vector2i(6,6),"label":"NOTARÍA","route":"testify"}
        },
        "required":["technician","families","shelter","yard"],
        "choices":{"testify":"DECLARAR","secure":"CUBRIR RUTA"},"victory":ready,
        "events":{
            "technician":"El técnico lleva el historial de mantenimiento.",
            "families":"El segundo grupo ha embarcado.",
            "shelter":"El técnico llega al puesto médico.",
            "yard":"Las familias se reúnen en el patio.",
            "deposition":"La declaración se incorpora al archivo.",
            "testify":"R debe llegar a la notaría antes de la evacuación.",
            "secure":"La escolta protege el paso. Los testigos conservan sus documentos."
        }
    }

const Transport = preload("res://scripts/core/CampaignTransport.gd")

static func board_tech(_op: Object, state: Dictionary) -> bool:
    state["cargo"] = []
    return Transport.embark(state["field"],state["cargo"],"H","T",2)

static func board_group(_op: Object, state: Dictionary) -> bool:
    return Transport.embark(state["field"],state["cargo"],"H","F",2)

static func unload_tech(_op: Object, state: Dictionary) -> bool:
    return Transport.unload(state["field"],state["cargo"],"H",Maps.at(state,Vector2i(1,4)))

static func unload_group(_op: Object, state: Dictionary) -> bool:
    return Transport.unload(state["field"],state["cargo"],"H",Maps.at(state,Vector2i(3,4)))

static func stand_down(_op: Object, state: Dictionary) -> bool:
    return state["decision"] == "secure"

static func ready(_op: Object, state: Dictionary) -> bool:
    return state["decision"] == "secure" or "deposition" in state["done"]

static func closing(state: Dictionary) -> String:
    if state["decision"] == "testify":
        return "El registro queda bajo custodia pública. La columna pierde su acceso directo y solicita una ruta naval."
    return "El paso sigue abierto para el próximo convoy. La única declaración disponible sigue siendo privada."
