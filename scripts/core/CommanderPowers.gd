extends RefCounted

const Identity = preload("res://scripts/ui/FactionIdentity.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Progression = preload("res://scripts/core/FacilityProgression.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Actions = preload("res://scripts/core/BattleActions.gd")
const Doctrine = preload("res://scripts/core/CombatDoctrine.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Commands = preload("res://scripts/core/MatchCommands.gd")

# Economy.turn counts half-rounds even if side 1 deployed first.
static var INITIAL := [4, 4]
const COOLDOWN := 8
# Strengths set by duels of the computer, every leader against every other on
# both sides on four maps (24-dic, 448 duels): the eight take between 45 and
# 56 % of the points. Fewer duels than that say nothing.
# "mend" is what the supply and movement powers also repair.
const FIGURES := {"gold":300,"mend":2,"tide":2,"tide_all":true,"heal":4,"rain":2,"shadow":4,"hush":1,"pacto_escarlata":3,"roar":2,"legion_ambar":3,"orden_onix":1}
static var POWERS := {
    "alianza_norte": ["Puente polar", "Llena los depósitos y la munición de todas tus unidades y convoyes, y recupera hasta 2 PV en cada una.", "Todas tus unidades están sanas y abastecidas."],
    "pacto_escarlata": ["Segundo rugido", "Tus tres unidades de mayor ataque que ya atacaron y tienen munición vuelven a atacar sin moverse. Todo tu ejército recupera hasta 2 PV.", "Primero ataca con una unidad que conserve munición."],
    "union_verde": ["Raíces de acero", "Recupera hasta 4 PV en cada unidad aliada dañada.", "No hay unidades dañadas."],
    "confederacion_solar": ["Tesoro del alba", "Recibe 300 créditos al instante.", "Tesorería llena."],
    "sindicato_violeta": ["Silencio total", "Los enemigos visibles pierden 1 PV, sin bajar de 1, y no contraatacan hasta el fin de tu turno.", "No hay enemigos visibles capaces de responder."],
    "legion_ambar": ["Lluvia de fuego", "Inflige hasta 2 de daño a los tres enemigos visibles con más PV. Deja al menos 1 PV.", "Busca objetivos visibles con más de 1 PV."],
    "dominio_turquesa": ["Segunda marea", "Todas tus unidades recuperan hasta 2 PV, y las que se movieron sin terminar su acción pueden moverse otra vez con el combustible disponible.", "Mueve primero una unidad o espera a tener alguna dañada."],
    "orden_onix": ["Ala de sombra", "Golpea al enemigo visible de mayor ataque por hasta 4 de daño. Solo afecta a unidades con más de 1 PV y deja al menos 1.", "Busca un objetivo visible con más de 1 PV."]
}

static func valid(economy: Dictionary) -> bool:
    if not economy.has("command_ready"):
        return true
    var meter: Variant = economy["command_ready"]
    if Commands.present(economy):
        return false # Several commands count their own turns.
    if not Progression.enabled(economy) or not economy.get("turn") is int or not meter is Array or meter.size() != 2:
        return false
    for turn in meter:
        if not turn is int or turn > economy["turn"] + COOLDOWN:
            return false
        if turn != INITIAL[0] and turn < INITIAL[0] + COOLDOWN:
            return false
    # Opposing sides can never have activated on the same half-round.
    return meter[0] == INITIAL[0] or meter[1] == INITIAL[1] or (meter[0] - meter[1]) % 2 != 0

static func describe(state: Dictionary) -> Dictionary:
    return _quote(state, {})

static func activate(state: Dictionary) -> Dictionary:
    var changes := {}
    var quote := _quote(state, changes)
    var result := state.duplicate(true)
    if not quote.ready:
        return {"valid":false, "state":result, "summary":quote.reason}
    var economy: Dictionary = result.economy
    var side: int = result.faction
    if Commands.present(economy):
        economy[Commands.FIELD][Commands.CHARGE][Commands.active(economy)] = Commands.RECHARGE
    else:
        economy.command_ready = economy.get("command_ready", INITIAL).duplicate()
        economy.command_ready[side] = economy.turn + COOLDOWN
    for index in changes:
        if index == -1:
            economy.credits[side] += changes[index]
        else:
            result.units[index].merge(changes[index], true)
            if quote.key == "pacto_escarlata" and changes[index].has("acted"):
                result.units[index].erase("volley_spent")
    return {"valid":true, "state":result, "summary":quote.summary}

# Quote and apply the same changes without ever modifying the input army.
static func _quote(state: Dictionary, changes: Dictionary) -> Dictionary:
    var side: int = state.faction if state.get("faction") is int else -1
    var key := ""
    if side in [0,1]:
        if Commands.present(state.get("economy")):
            key = Identity.key_for(state,Identity.SEAT+Commands.active(state.economy))
        else:
            var identities: Variant = state.get(Identity.STATE_FIELD,Identity.defaults())
            if Identity.is_valid(identities):
                key = identities[str(side)]
    var profile: Array = POWERS.get(key, ["","",""])
    var quote := {"key":key, "name":profile[0], "description":profile[1], "ready":false, "charged":false, "remaining":0, "summary":"", "reason":"Poder no disponible."}
    var economy: Dictionary = state.economy if state.get("economy") is Dictionary else {}
    if not POWERS.has(key) or state.get("winner",-1) != -1 or not Progression.enabled(economy):
        return quote
    if not economy.get("turn") is int or not valid(economy):
        return quote
    var remaining := 0
    if Commands.present(economy):
        if not economy[Commands.FIELD].has(Commands.CHARGE):
            return quote
        remaining = economy[Commands.FIELD][Commands.CHARGE][Commands.active(economy)]
    else:
        remaining = ceili(maxi(0, economy.get("command_ready", INITIAL)[side] - economy.turn) / 2.0)
    quote.remaining = remaining
    if remaining > 0:
        quote.reason = "Disponible en tu próximo turno." if remaining == 1 else "Faltan %d turnos propios." % remaining
        return quote
    quote.charged = true
    quote.summary = _plan(state, side, key, changes)
    quote.ready = not changes.is_empty()
    quote.reason = "" if quote.ready else profile[2]
    return quote

static func _plan(state: Dictionary, side: int, key: String, changes: Dictionary, figures: Dictionary = FIGURES) -> String:
    if key == "confederacion_solar":
        var economy: Dictionary = state.economy
        var grant: int = mini(figures.gold, Economy.MAX_CREDITS - economy.credits[side])
        if grant > 0:
            changes[-1] = grant
        return "+%d créditos" % grant if grant > 0 else ""
    var hostile := key in ["sindicato_violeta","legion_ambar","orden_onix"]
    var target_side := 1 - side if hostile else side
    var fog := hostile and Visibility.enabled(state)
    var sight := Visibility.visible_cells(state, side) if fog else {}
    var targets := []
    var total := 0
    var units: Array = state.units
    var command: int = Commands.active(state.get("economy"))
    for i in range(units.size()):
        var unit: Dictionary = units[i]
        # The power of a leader reaches its own army, not that of its allies.
        if not hostile and command >= 0 and Commands.of(unit) != command:
            continue
        if unit.hp <= 0 or unit.faction != target_side or (fog and not Visibility.sees(state,side,sight,unit)):
            continue
        var role: String = unit.get("role","")
        match key:
            "alianza_norte":
                var stock := {}
                if unit.has("ammo") and unit.ammo < Logistics.ammo_capacity(role):
                    stock.ammo = Logistics.ammo_capacity(role)
                if unit.has("fuel") and unit.fuel < Logistics.fuel_capacity(role):
                    stock.fuel = Logistics.fuel_capacity(role)
                if unit.has("supply_ammo") and unit.supply_ammo < Logistics.TRUCK_AMMO_CAP:
                    stock.supply_ammo = Logistics.TRUCK_AMMO_CAP
                if unit.has("supply_fuel") and unit.supply_fuel < Logistics.TRUCK_FUEL_CAP:
                    stock.supply_fuel = Logistics.TRUCK_FUEL_CAP
                var patch: int = mini(figures.mend, Actions._maximum_hp(unit) - unit.hp)
                if patch > 0:
                    stock.hp = unit.hp + patch
                if not stock.is_empty():
                    changes[i] = stock
            "union_verde":
                var heal: int = mini(figures.heal, Actions._maximum_hp(unit) - unit.hp)
                if heal > 0:
                    changes[i] = {"hp":unit.hp + heal}
                    total += heal
            "dominio_turquesa":
                var surge := {}
                if unit.get("moved",false) and not unit.acted and Logistics.movement_budget(unit) > 0:
                    surge.moved = false
                    total += 1
                var tide: int = mini(figures.tide, Actions._maximum_hp(unit) - unit.hp)
                if tide > 0 and (figures.get("tide_all",false) or not surge.is_empty()):
                    surge.hp = unit.hp + tide
                if not surge.is_empty():
                    changes[i] = surge
            "sindicato_violeta":
                # Ammo and prior reactions are private even for visible units.
                # Suppress all eligible weapons without exposing either flag.
                if unit.attack <= 0 or role in Actions.ONE_WAY_ROLES:
                    continue
                if not Doctrine.valid(role) or Doctrine.reaction_percent(role) > 0:
                    changes[i] = {"reacted":true}
                    if figures.hush > 0 and unit.hp > 1:
                        changes[i].hp = unit.hp - mini(figures.hush,unit.hp-1)
            "pacto_escarlata":
                if unit.acted and unit.get("volley_spent",false) and unit.attack > 0 and Logistics.can_fire(unit):
                    targets.append(i)
            "legion_ambar","orden_onix":
                if unit.hp > 1:
                    targets.append(i)
    # Stable tie-break independent of roster ordering and hidden units.
    var stat := "hp" if key == "legion_ambar" else "attack"
    targets.sort_custom(func(a:int,b:int) -> bool:
        if units[a][stat] == units[b][stat]:
            return units[a].id < units[b].id
        return units[a][stat] > units[b][stat])
    var limit: int = figures.get(key,0)
    for n in range(mini(limit, targets.size())):
        var i: int = targets[n]
        if key == "pacto_escarlata":
            changes[i] = {"acted":false, "moved":true}
        else:
            var damage: int = mini(figures.shadow if key == "orden_onix" else figures.rain, units[i].hp - 1)
            total += damage
            changes[i] = {"hp":units[i].hp - damage}
    var count := changes.size()
    # The roar needs somebody who has fired; then it reaches the whole army.
    if key == "pacto_escarlata" and count > 0 and figures.get("roar",0) > 0:
        for i in range(units.size()):
            var unit: Dictionary = units[i]
            if unit.hp <= 0 or unit.faction != side or (command >= 0 and Commands.of(unit) != command):
                continue
            var patch: int = mini(figures.roar, Actions._maximum_hp(unit) - unit.hp)
            if patch > 0:
                changes[i] = changes.get(i,{})
                changes[i].hp = unit.hp + patch
                total += patch
    if count == 0:
        return ""
    match key:
        "alianza_norte": return "Unidades reabastecidas · %d" % count
        "pacto_escarlata": return "Ataques recuperados · %d" % count + (" · +%d PV" % total if total > 0 else "")
        "union_verde": return "+%d PV · Unidades reparadas · %d" % [total,count]
        "dominio_turquesa": return ("Movimientos recuperados · %d · " % total if total > 0 else "")+"Unidades atendidas · %d" % count
        "sindicato_violeta": return "Unidades silenciadas · %d" % count
        "orden_onix": return "−%d PV · %s" % [total,Roles.label(units[targets[0]].get("role","line"))]
    return "−%d PV · Objetivos alcanzados · %d" % [total,count]
