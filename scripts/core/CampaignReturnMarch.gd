extends RefCounted

const Maps = preload("res://scripts/core/CampaignMaps.gd")

static func definition() -> Dictionary:
    return {
        "title":"La marcha del regreso","faction":5,"counterpart":"RETIRADA · COLUMNA MECANIZADA",
        "briefing":"Legión Ámbar repliega las últimas dos escuadras antes de que una patrulla corte la carretera.",
        "objective":"Desde la casilla vecina, embarca A y B en V con APOYO. Descárgalas en los dos refugios y retira a G tras ellas.",
        "optional":"V tiene nueve unidades de combustible. G dispone de dos disparos. La carretera del centro es la vía más corta.",
        "closing":"Las escuadras vuelven juntas. El salvoconducto terrestre permite que el Dominio organice la última salida de sus barcos.",
        "limit":10,"map":["ff.^f...ff","f.f....^..",".f..==..=.",".======.==","==========",".====.===.","..f.^..f..","ff.^^...ff"],
        "units":{"V":["apc",7,4,{"fuel":9}],
            "A":["line",7,3],
            "B":["scout",7,5],
            "G":["line",6,3,{"ammo":2}],
            "X":["scout",9,3,{"hp":4}]},
        "opponents":{"X":{"from":2,"goal":Vector2i(5,3),"targets":["G","V"]}},
        "essential":["G","V"],
        "tasks":{
            "a":{"actor":"V","cell":Vector2i(7,3),"label":"GRUPO A","radius":1,"effect":first},
            "b":{"actor":"V","cell":Vector2i(7,5),"label":"GRUPO B","radius":1,"after":["a"],"effect":second},
            "home":{"actor":"V","cell":Vector2i(1,4),"label":"REFUGIO","radius":1,"after":["b"],"effect":home},
            "camp":{"actor":"V","cell":Vector2i(2,5),"label":"CAMPO","radius":1,"after":["home"],"effect":camp},
            "rear":{"actor":"G","cell":Vector2i(2,3),"label":"RETIRADA","after":["camp"]}
        },
        "required":["a","b","home","camp","rear"],
        "stationary":["A","B"],
        "events":{
            "a":"Primer grupo embarcado.",
            "b":"La columna inicia el repliegue.",
            "home":"Primer grupo a salvo.",
            "camp":"Segundo grupo a salvo.",
            "rear":"La retaguardia se reúne con la columna."
        }
    }

const Transport = preload("res://scripts/core/CampaignTransport.gd")

static func first(_op: Object, state: Dictionary) -> bool:
    state["cargo"] = []
    return Transport.embark(state["field"],state["cargo"],"V","A",2)

static func second(_op: Object, state: Dictionary) -> bool:
    return Transport.embark(state["field"],state["cargo"],"V","B",2)

static func home(_op: Object, state: Dictionary) -> bool:
    return Transport.unload(state["field"],state["cargo"],"V",Maps.at(state,Vector2i(1,4)))

static func camp(_op: Object, state: Dictionary) -> bool:
    return Transport.unload(state["field"],state["cargo"],"V",Maps.at(state,Vector2i(2,5)))
