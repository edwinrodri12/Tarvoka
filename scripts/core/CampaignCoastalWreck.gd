extends RefCounted

const Maps = preload("res://scripts/core/CampaignMaps.gd")

static func definition() -> Dictionary:
    return {
        "title":"Piezas de otro origen","faction":1,"counterpart":"BAJÍOS · RESTOS DEL DRON",
        "briefing":"Escarlata busca un dron caído junto a un campo minado. El submarino reconoce el fondo y el equipo de ingeniería examina la playa.",
        "objective":"Con S revisa la boya y el canal. I debe despejar la única entrada y recuperar los restos sin cruzar la zona marcada antes de tiempo.",
        "optional":"Usa APOYO en cada punto. El submarino consume dos unidades de combustible por ronda. Devuelve S a la boya tras el rescate.",
        "closing":"Los números de serie pertenecen a dos proveedores distintos. Un parte de avería se archivó como resuelto antes de probar el repuesto.",
        "limit":9,"map":["~~~~~~~...","~~~~~~f...","~~~~~~....","~~~~~....f","~~~~~=====","~~~~~~...f","~~~~~~.f..","~~~~~~~..f"],
        "units":{"S":["submarine",1,6,{"fuel":18}],
            "I":["engineer",9,4],
            "P":["patrol",1,0,{"hp":5}]},
        "opponents":{"P":{"from":2,"goal":Vector2i(4,2),"targets":["S"]}},
        "essential":["I","S"],
        "tasks":{
            "buoy":{"actor":"S","cell":Vector2i(2,4),"label":"BOYA"},
            "channel":{"actor":"S","cell":Vector2i(4,3),"label":"CANAL","after":["buoy"]},
            "safe":{"actor":"I","cell":Vector2i(7,4),"label":"ACCESO"},
            "return":{"actor":"S","cell":Vector2i(2,4),"label":"REGRESO","after":["wreck"]},
            "wreck":{"actor":"I","cell":Vector2i(5,4),"label":"RESTOS","after":["safe","channel"]}
        },
        "required":["buoy","channel","safe","wreck","return"],
        "markers":{Vector2i(6,4):"MINAS"},"award":"VICTORIA · SUBMARINO DESBLOQUEADO","round":hazard,
        "events":{
            "buoy":"Boya de deriva recuperada.",
            "channel":"El registro acústico localiza los restos bajo el talud.",
            "safe":"Los técnicos marcan un paso seguro por la playa.",
            "return":"El submarino entrega el registro del canal.",
            "wreck":"Se conserva el dron para verificar el repuesto."
        }
    }

static func hazard(op: Object, state: Dictionary) -> void:
    if not "safe" in state["done"] and op.unit(state,"I")["pos"].x < 7+Maps.origin(state).x:
        op.lose(state,"team")
