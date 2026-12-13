extends RefCounted

static func definition() -> Dictionary:
    return {
        "title":"Nueve minutos","faction":7,"counterpart":"OBSERVATORIOS · NIEBLA",
        "briefing":"Ónix busca tres pulsos que faltan en la cronología del apagón.",
        "objective":"Con D lee el pulso norte y el oriental. R debe conectar el observatorio sur y cotejar los tres registros en BASE.",
        "optional":"Usa APOYO sobre cada señal adyacente. Las montañas ocultan parte de la ruta. Vigila el combustible de D.",
        "closing":"Los tres relojes coinciden. Durante nueve minutos nadie recibió la alarma completa. El archivo de Norte registra una acción dentro de esa brecha.",
        "limit":9,"map":["ff.^^...ff",".===^...f.",".f..^..f..","..=.=..=..","..==^..=..",".==.^..=..",".========.","ff...f.^.."],
        "units":{"D":["uav_recon",1,2,{"fuel":16}],
            "R":["scout",1,5],
            "G":["line",3,5],
            "N":["line",9,6]},
        "opponents":{"N":{"from":3,"goal":Vector2i(5,6),"targets":["G","R"]}},
        "essential":["D","R"],
        "tasks":{
            "north":{"actor":"D","cell":Vector2i(3,1),"label":"NORTE","hidden":true,"radius":1},
            "south":{"actor":"R","cell":Vector2i(5,6),"label":"SUR","radius":1},
            "east":{"actor":"D","cell":Vector2i(8,3),"label":"ESTE","after":["north"],"hidden":true,"radius":1},
            "compare":{"actor":"R","cell":Vector2i(1,5),"label":"BASE","after":["north","south","east"]}
        },
        "required":["north","south","east","compare"],
        "fog":true,"night":true,
        "events":{
            "north":"El reloj de la torre siguió funcionando tras la caída del enlace.",
            "south":"El reloj de reserva arranca nueve minutos después.",
            "east":"Último pulso recuperado. Regresen con los datos.",
            "compare":"Tres pulsos sincronizados."
        }
    }
