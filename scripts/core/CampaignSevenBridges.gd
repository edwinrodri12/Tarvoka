extends RefCounted

static func definition() -> Dictionary:
    return {
        "title":"Siete puentes","faction":7,"counterpart":"MERIDIAN · ENLACES DE LA MESA",
        "briefing":"Ónix tiene que conectar seis ramales y sincronizarlos en el séptimo puente antes de abrir la conferencia.",
        "objective":"Con I repara los tres puentes del norte. Con E enlaza los tres del sur. Reúnelos en el puente central y confirma con I.",
        "optional":"Usa APOYO en cada nodo. Protege ambos equipos con G. La sincronización exige a E junto al centro y a I sobre él.",
        "closing":"Se oyen las ocho delegaciones. Por primera vez desde el apagón, las intervenciones llegan con una misma hora. Ónix anota la octava señal como un eco.",
        "limit":10,"map":["fff..^..ff","==========","..==..===.","~~~~==~~~~","==========","..==..===.","==========","ff..^....f"],
        "units":{"I":["engineer",1,1],
            "E":["ew",1,6],
            "G":["line",4,4],
            "N":["scout",9,4,{"hp":4}]},
        "opponents":{"N":{"from":2,"goal":Vector2i(5,4),"targets":["I","E","G"]}},
        "essential":["I","E"],
        "tasks":{
            "n1":{"actor":"I","cell":Vector2i(2,1),"label":"N1"},
            "n2":{"actor":"I","cell":Vector2i(4,1),"label":"N2","after":["n1"]},
            "n3":{"actor":"I","cell":Vector2i(6,1),"label":"N3","after":["n2"]},
            "s1":{"actor":"E","cell":Vector2i(2,6),"label":"S1"},
            "s2":{"actor":"E","cell":Vector2i(4,6),"label":"S2","after":["s1"]},
            "s3":{"actor":"E","cell":Vector2i(6,6),"label":"S3","after":["s2"]},
            "link":{"actor":"I","cell":Vector2i(5,4),"label":"CENTRO","after":["s3","n3"],"condition":sync}
        },
        "required":["n1","n2","n3","s1","s2","s3","link"],
        "night":true,
        "events":{
            "n1":"La red del norte vuelve a medir la carga.",
            "n2":"El segundo puente recibe la hora del primero.",
            "n3":"Los tres ramales del norte están listos.",
            "s1":"Se escucha al primer puerto.",
            "s2":"Las estaciones del sur comparten una frecuencia.",
            "s3":"Las tres estaciones confirman el enlace.",
            "link":"Los siete puentes comparten reloj. Una octava señal contesta y se corta."
        }
    }

static func sync(op: Object, state: Dictionary) -> bool:
    return op.present(state,"E",Vector2i(5,4),1)
