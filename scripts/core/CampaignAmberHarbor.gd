extends RefCounted

static func definition() -> Dictionary:
    return {
        "title":"Consecuencias de la verdad","faction":5,"counterpart":"MANDO COSTERO · DESOBEDIENCIA",
        "briefing":"Un destacamento de Ámbar ignora la orden de alto el fuego. Un destructor aliado vigila el canal mientras la delegación se acerca al puerto.",
        "objective":"Lleva a R al cuartel y después al muelle para relevar al mando. Con D protege la boya de la lancha y comunica el alto el fuego.",
        "optional":"La guarnición disidente debe sobrevivir. El destructor combate a distancia y carece de respuesta adyacente. Usa APOYO sobre los tres puntos.",
        "closing":"Ámbar retira al mando sin convertir el desacato en otra guerra. El destructor entrega a Ónix una copia de las comunicaciones costeras.",
        "limit":9,"map":["f..f..~~~~",".===..~~~~","..==..~~~~",".=====~~~~",".===..~~~~","f..=..~~~~",".===..~~~~","ff.f..~~~~"],
        "units":{"R":["scout",1,5],
            "G":["bulwark",3,4],
            "D":["destroyer",6,5],
            "P":["missile_boat",9,4,{"hp":6}],
            "M":["line",5,2]},
        "opponents":{"P":{"goal":Vector2i(7,4),"targets":["D"]},"M":{"from":3,"goal":Vector2i(4,3),"targets":["G","R"],"halt":relieved}},
        "essential":["R","D","M"],
        "tasks":{
            "hq":{"actor":"R","cell":Vector2i(3,2),"label":"CUARTEL"},
            "pier":{"actor":"R","cell":Vector2i(5,3),"label":"MUELLE","after":["hq"]},
            "buoy":{"actor":"D","cell":Vector2i(7,4),"label":"BOYA","after":["hq"],"condition":safe}
        },
        "required":["hq","pier","buoy"],
        "restrict":naval_only,"award":"VICTORIA · DESTRUCTOR DESBLOQUEADO",
        "events":{
            "hq":"La orden de relevo lleva las dos firmas requeridas.",
            "pier":"Los operadores entregan las claves al delegado.",
            "buoy":"La señal de alto el fuego llega a la flota."
        }
    }

static func naval_only(_op: Object, _state: Dictionary, _source: String, target: String) -> bool:
    return target == "P"

static func relieved(_op: Object, state: Dictionary) -> bool:
    return "pier" in state["done"]

static func safe(op: Object, state: Dictionary) -> bool:
    return op.unit(state,"P")["hp"] <= 0
