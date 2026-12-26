extends RefCounted

static func definition() -> Dictionary:
    return {
        "title":"La victoria que nos separó","faction":0,"counterpart":"RIBERA · OPERACIÓN CONJUNTA",
        "briefing":"Alianza Norte necesita abrir el paso fluvial. Sus socios exigen la entrega del inventario del Sindicato antes de mantener la escolta.",
        "objective":"Con G toma el puente y con R recupera la aduana. Mantén ambas posiciones durante la respuesta enemiga.",
        "optional":"Retira al dron de combate a la pista si quieres conservar la grabación. Selecciona la unidad y usa APOYO sobre cada marcador.",
        "closing":"El puente quedó abierto. Los socios de Norte retiran sus patrullas al ver las cifras del convoy. Ónix pide nueve minutos de registros para explicar el apagón.",
        "limit":8,"map":["ff.^..^..f",".===f..=..","..=======.","ff..~~..f.","==========","...f~~..ff","..========","f..f~~..ff"],
        "units":{"G":["line",2,4],"R":["scout",2,6],"U":["ucav",2,2],"A":["mobile_aa",3,3],
            "P":["line",5,4,{"hp":5}],"D":["fpv",7,2],"N":["scout",9,6]},
        "opponents":{"P":{"targets":["G","R"]},"D":{"goal":Vector2i(5,3),"targets":["G","A"]},
            "N":{"from":2,"goal":Vector2i(7,6),"targets":["R","G"]}},
        "essential":["G","R"],"context":opening,"deploy":deploy,"openings":["support","isolated"],
        "tasks":{
            "bridge":{"cell":Vector2i(5,4),"actor":"G","label":"PUENTE"},
            "customs":{"cell":Vector2i(7,6),"actor":"R","label":"ADUANA"},
            "tape":{"cell":Vector2i(2,2),"actor":"U","label":"PISTA","after":["bridge"]}
        },
        "required":["bridge","customs"],"round":resolve,"victory":victory,"progress":progress,
        "events":{"support":"La retaguardia rescatada en C24 entregó una segunda carga para el dron de combate.",
            "isolated":"El repliegue occidental dejó una sola carga para el dron de combate.",
            "bridge":"NORTE: Puente abierto. Mantengan una escuadra en el cruce.",
            "customs":"ADUANA: El manifiesto coincide con las cifras de Violeta. Nuestros socios suspenden la operación.",
            "tape":"PISTA: Copia del vuelo archivada para la investigación."}
    }

static func opening(records: Dictionary) -> String:
    return "support" if records.get(24,{}).get("decision",{}).get("rear_guard_saved",false) else "isolated"

static func deploy(op: Object, state: Dictionary) -> void:
    op.unit(state,"U")["ammo"] = 2 if state["context"] == "support" else 1

static func resolve(op: Object, state: Dictionary) -> void:
    if op.present(state,"G",Vector2i(5,4)) and op.present(state,"R",Vector2i(7,6)) and state["done"].has("bridge") and state["done"].has("customs"):
        state["counters"]["held"] = true

static func victory(_op: Object, state: Dictionary) -> bool:
    return state["counters"].get("held",false)

static func progress(_op: Object, _state: Dictionary) -> String:
    return "Defiende PUENTE y ADUANA hasta el fin de ronda."
