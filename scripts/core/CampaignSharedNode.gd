extends RefCounted

static func definition() -> Dictionary:
    return {
        "title":"El enemigo al lado","faction":0,"counterpart":"NORTE Y ESCARLATA · NODO COMPARTIDO",
        "briefing":"Dos antiguas fuerzas rivales tienen las llaves del mismo nodo. Norte puede dar cobertura aérea si Escarlata mantiene el hospital despejado.",
        "objective":"Activa los dos terminales con N y E en la misma ronda. El bombardero solo puede intervenir fuera del perímetro del hospital.",
        "optional":"Usa APOYO en LLAVE N y LLAVE E. El reconocimiento previo de R en TORRE permite verificar la orden. El hospital ocupa la casilla central.",
        "closing":"Norte y Escarlata giran sus llaves a la vez. El canal común vuelve a funcionar. Ámbar escucha dos órdenes nuevas de sus propios puestos.",
        "limit":9,"map":["..f....f..",".===.====.","..==..==..","f..====..f",".========.","..==..==..",".===.====.","..f....f.."],
        "units":{"N":["engineer",1,2],
            "E":["engineer",1,5],
            "B":["bomber",1,3,{"ammo":1}],
            "R":["scout",2,4],
            "X":["line",5,2,{"hp":5}],
            "Y":["line",8,5,{"hp":4}]},
        "opponents":{"X":{"targets":["N"]},"Y":{"from":3,"goal":Vector2i(5,5),"targets":["E","R"]}},
        "essential":["N","E"],
        "tasks":{
            "north":{"actor":"N","cell":Vector2i(5,2),"label":"LLAVE N"},
            "south":{"actor":"E","cell":Vector2i(5,5),"label":"LLAVE E"},
            "verify":{"actor":"R","cell":Vector2i(4,4),"label":"TORRE"}
        },
        "required":["north","south"],
        "markers":{Vector2i(5,4):"HOSPITAL"},"round":reset_keys,"restrict":protected,"award":"VICTORIA · BOMBARDERO DESBLOQUEADO",
        "events":{
            "north":"Norte espera la otra llave.",
            "south":"Escarlata registra la apertura.",
            "verify":"La orden conjunta está autenticada."
        }
    }

static func reset_keys(_op: Object, state: Dictionary) -> void:
    state["done"].erase("north")
    state["done"].erase("south")

static func protected(op: Object, state: Dictionary, id: String, target: String) -> bool:
    if id != "B":
        return true
    var hospital := Vector2i(5,4)
    return not op.present(state,target,hospital,1) and not op.present(state,id,hospital,1)
