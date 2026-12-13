extends RefCounted

static func definition() -> Dictionary:
    return {
        "title":"Una grabación auténtica","faction":4,"counterpart":"EMISORA · ESCUCHA NOCTURNA",
        "briefing":"Violeta tiene un fragmento que parece incriminar a Escarlata. La grabación completa se conserva en dos cabinas.",
        "objective":"R lee la cabina oeste. D localiza el repetidor oculto al nordeste. Extrae la emisión original en la cabina oriental y vuelve con R al sur.",
        "optional":"Usa APOYO para leer los registros. La ruta central está expuesta. La pista al sur conserva la copia emitida.",
        "closing":"La voz es auténtica. El fragmento difundido termina antes de que se oiga la orden de suspender el avance. Violeta reconoce el recorte.",
        "limit":10,"map":["f..^^..f..",".==....=f.",".=.^...=..","...^ff.=f.",".========.","f..f.====.",".===...f..","..^^..f..."],
        "units":{"R":["scout",1,5],
            "D":["uav_recon",2,2,{"fuel":13}],
            "G":["line",4,4],
            "N":["line",9,4,{"hp":5}]},
        "opponents":{"N":{"from":2,"goal":Vector2i(5,4),"targets":["G","R"]}},
        "essential":["R","D"],
        "tasks":{
            "west":{"actor":"R","cell":Vector2i(1,2),"label":"OESTE"},
            "relay":{"actor":"D","cell":Vector2i(7,1),"label":"REPETIDOR","hidden":true,"radius":1},
            "east":{"actor":"R","cell":Vector2i(7,4),"label":"ESTE","after":["west","relay"]},
            "cut":{"actor":"D","cell":Vector2i(5,6),"label":"PISTA","radius":1},
            "return":{"actor":"R","cell":Vector2i(3,6),"label":"SUR","after":["east"]}
        },
        "required":["west","relay","east","return"],
        "fog":true,"night":true,
        "events":{
            "west":"La grabación comienza cuatro segundos antes del fragmento emitido.",
            "relay":"Detectamos la portadora de la emisión completa.",
            "east":"La segunda frase ordena detener el avance.",
            "cut":"El corte coincide con el punto de montaje del informativo.",
            "return":"Se entregan la cinta y la transcripción."
        }
    }
