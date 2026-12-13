extends RefCounted

static func definition() -> Dictionary:
    return {
        "title":"La fortaleza vacía","faction":1,"counterpart":"FORTALEZA · CESIÓN DE CONTROL",
        "briefing":"Escarlata tiene una base vacía y un barrio lleno de familias. El mando local propone confiar la base a los observadores.",
        "objective":"Mantén a B en el barrio durante cuatro cierres de ronda. G evacúa la escuela. Después decide quién conserva la base.",
        "optional":"El blindado puede contener la incursión desde la avenida. Usa APOYO en ESCUELA y BARRIO. Entregar la base mejora la confianza y reduce el control territorial.",
        "closing":closing,
        "limit":8,"map":[".f^^...f..","...===.ff.",".====.===.","..==.=..=.","==========","f..=..f...",".===.===..","f...^^...f"],
        "units":{"B":["tank",2,4],
            "G":["line",1,6],
            "R":["scout",2,2],
            "N":["line",9,4,{"hp":6}],
            "E":["scout",8,2,{"hp":4}]},
        "opponents":{"N":{"goal":Vector2i(5,4),"targets":["B","G"]},"E":{"from":2,"goal":Vector2i(4,2),"targets":["R","G"]}},
        "essential":["B","G"],
        "tasks":{
            "school":{"actor":"G","cell":Vector2i(4,6),"label":"ESCUELA"},
            "district":{"actor":"B","cell":Vector2i(5,4),"label":"BARRIO","after":["school"],"condition":safe},
            "observers":{"actor":"R","cell":Vector2i(4,2),"label":"BASE"}
        },
        "required":["school","district"],
        "choices":{"cede":"CEDER BASE","retain":"RETENER BASE"},"choose_after":["district"],"round":watch,"progress":progress,"failures":{"district":"Se perdió la avenida del barrio."},
        "events":{
            "school":"Toda la escuela ha cruzado la avenida.",
            "district":"El barrio sigue bajo control civil.",
            "observers":"Los observadores atestiguan que el recinto estaba vacío.",
            "cede":"La comisión recibe las llaves.",
            "retain":"Se restablece la guardia."
        }
    }

static func progress(_op: Object, state: Dictionary) -> String:
    return "Rondas en el barrio %d/4" % state["counters"].get("rounds",0)

static func watch(op: Object, state: Dictionary) -> void:
    if op.present(state,"N",Vector2i(5,4)):
        op.lose(state,"district")
    elif op.present(state,"B",Vector2i(5,4)):
        state["counters"]["rounds"] = state["counters"].get("rounds",0)+1

static func safe(_op: Object, state: Dictionary) -> bool:
    return state["counters"].get("rounds",0) >= 4

static func closing(state: Dictionary) -> String:
    return "Escarlata entrega las llaves a los observadores. El barrio abre la avenida al reparto." if state["decision"] == "cede" else "Escarlata retiene la base. El barrio queda a salvo, pero persisten los controles."
