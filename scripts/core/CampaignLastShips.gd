extends RefCounted

static func definition() -> Dictionary:
    return {
        "title":"Los últimos barcos","faction":6,"counterpart":"TREGUA NAVAL · DOS CONVOYES",
        "briefing":"Un carguero lleva antibióticos y el otro semillas. Dos submarinos amenazan los canales mientras se firma la tregua.",
        "objective":"Escolta A al puerto norte y B al sur. Usa APOYO en ambos destinos y mantén vivos los dos cargueros hasta el cierre de la quinta ronda.",
        "optional":"Las corbetas C y D tienen munición limitada. Los canales quedan separados por el rompeolas. Busca el contacto dentro de la niebla.",
        "closing":"Los dos cargamentos llegan a destino. El puerto puede alimentar a la población mientras Escarlata decide quién administrará la base.",
        "limit":8,"map":["..~~~~~~..",".~~~~~~~~.","~~~~~~~~~~","~~..~~..~~","~~..~~..~~","~~~~~~~~~~",".~~~~~~~~.","..~~~~~~.."],
        "units":{"A":["landing_ship",1,2],
            "B":["landing_ship",1,5],
            "C":["corvette",2,1,{"ammo":2}],
            "D":["corvette",2,6,{"ammo":2}],
            "X":["submarine",7,1,{"hp":9}],
            "Y":["submarine",7,6,{"hp":9}]},
        "opponents":{"X":{"goal":Vector2i(4,2),"targets":["A","C"]},"Y":{"goal":Vector2i(4,5),"targets":["B","D"]}},
        "essential":["A","B"],
        "tasks":{
            "med":{"actor":"A","cell":Vector2i(8,2),"label":"MEDICINAS"},
            "food":{"actor":"B","cell":Vector2i(8,5),"label":"SEMILLAS"}
        },
        "required":["med","food"],
        "fog":true,"round":watch,"victory":ready,
        "events":{
            "med":"El hospital confirma la recepción de antibióticos.",
            "food":"Las semillas quedan a cargo de la cooperativa."
        }
    }

static func watch(op: Object, state: Dictionary) -> void:
    if state["turn"] >= 5 and op.present(state,"A",Vector2i(8,2)) and op.present(state,"B",Vector2i(8,5)):
        state["counters"]["truce"] = true

static func ready(_op: Object, state: Dictionary) -> bool:
    return state["counters"].has("truce")
