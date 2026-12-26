extends RefCounted

static func definition() -> Dictionary:
    return {
        "title":"Cuentas pendientes","faction":4,"counterpart":"PLANTAS · SUMINISTRO CIVIL",
        "briefing":"Violeta debe devolver la corriente a la cadena de frío. El transporte de componentes está detenido en el almacén.",
        "objective":"Usa APOYO con T en DEPÓSITO junto a V para abastecerlo. Envía V al almacén frío e I a la planta. Elige el destino de la reserva.",
        "optional":"Cada transferencia gasta la carga real del camión logístico. Alimentar el hospital mejora la red civil. La fábrica conserva capacidad militar.",
        "closing":closing,
        "limit":9,"map":["f.f..^...f","..===.=.f.","..==.===..",".==.f...=.","==========",".=.ff..f..",".=======..","f..f..^..f"],
        "units":{"T":["logistics",1,3,{"supply_fuel":8,"supply_ammo":1}],
            "V":["apc",3,4,{"fuel":0}],
            "I":["engineer",2,6],
            "G":["line",5,6],
            "P":["scout",9,6]},
        "opponents":{"P":{"from":3,"goal":Vector2i(6,6),"targets":["I","G"]}},
        "essential":["T","V","I"],
        "tasks":{
            "load":{"actor":"T","cell":Vector2i(2,4),"label":"DEPÓSITO","effect":supply},
            "plant":{"actor":"I","cell":Vector2i(6,6),"label":"PLANTA"},
            "cold":{"actor":"V","cell":Vector2i(8,4),"label":"FRÍO","after":["load"]}
        },
        "required":["load","plant","cold"],
        "choices":{"clinic":"HOSPITAL","factory":"FÁBRICA"},"choose_after":["plant","cold"],
        "events":{
            "load":"Los repuestos pueden salir del depósito.",
            "plant":"La planta vuelve a alimentar los refrigeradores.",
            "cold":"Los repuestos llegan antes del deterioro del lote.",
            "clinic":"Reserva civil asignada.",
            "factory":"Reserva industrial asignada."
        }
    }

const Logistics = preload("res://scripts/core/Logistics.gd")

static func supply(_op: Object, state: Dictionary) -> bool:
    var result := Logistics.resupply(state["field"],"V")
    if not result["valid"] or result.get("source_id") != "T" or result["fuel"] < 5:
        return false
    state["field"] = result["state"]
    return true

static func closing(state: Dictionary) -> String:
    return "El hospital recibe la reserva. Violeta aplaza la producción." if state["decision"] == "clinic" else "La fábrica conserva la reserva. El hospital sigue dependiendo del reparto diario."
