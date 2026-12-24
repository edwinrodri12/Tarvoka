extends RefCounted

static func definition() -> Dictionary:
    return {
        "title":"La última orden","faction":0,"counterpart":"ORDEN DE SUSPENSIÓN · FRENTE INTERIOR",
        "briefing":"Una unidad de Norte sigue avanzando con una orden anterior al alto el fuego. Una estación automática bloquea las comunicaciones.",
        "objective":"Lleva R a la radio y luego al mando. Cancela la orden antes de que la columna X alcance el cruce. Evita todo daño a X.",
        "optional":"El lanzador solo puede intervenir contra la estación S fuera del corredor civil. También puedes aislarla con E desde el panel usando APOYO.",
        "closing":closing,
        "limit":7,"map":["..f...^..f","..===...f.","..=....=..",".=========","f...==....","==========","f..=====..",".^^....ff."],
        "units":{"R":["scout",1,3],
            "E":["ew",3,4],
            "A":["artillery",3,2],
            "X":["bulwark",9,5],
            "S":["ew",6,2,{"hp":4}]},
        "opponents":{"X":{"from":2,"goal":Vector2i(3,5),"targets":[],"halt":stop},"S":{"targets":[]}},
        "essential":["X","R"],
        "tasks":{
            "radio":{"actor":"R","cell":Vector2i(4,3),"label":"RADIO"},
            "isolate":{"actor":"E","cell":Vector2i(5,4),"label":"PANEL"},
            "cancel":{"actor":"R","cell":Vector2i(7,3),"label":"MANDO","after":["radio"],"condition":clear}
        },
        "required":["radio","cancel"],
        "markers":{Vector2i(3,5):"CRUCE"},"round":deadline,"restrict":limit_fire,"failures":{"crossing":"La columna atravesó la línea de tregua."},
        "events":{
            "radio":"La orden de avance se emitió antes de la tregua.",
            "isolate":"El canal de la estación queda aislado.",
            "cancel":"Norte confirma la suspensión del avance."
        }
    }

static func limit_fire(_op: Object, _state: Dictionary, id: String, target: String) -> bool:
    return id == "A" and target == "S"

static func clear(op: Object, state: Dictionary) -> bool:
    return "isolate" in state["done"] or op.unit(state,"S")["hp"] == 0

static func stop(_op: Object, state: Dictionary) -> bool:
    return "cancel" in state["done"]

static func deadline(op: Object, state: Dictionary) -> void:
    if op.present(state,"X",Vector2i(3,5)):
        op.lose(state,"crossing")

static func closing(state: Dictionary) -> String:
    if "isolate" in state["done"]:
        return "La columna se detiene. El panel y su registro quedan intactos para la comisión."
    return "La columna vuelve sin bajas. La estación destruida deja un vacío en la red que Ónix deberá cubrir."
