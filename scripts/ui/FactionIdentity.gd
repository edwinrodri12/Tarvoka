extends RefCounted
class_name TarvokaFactionIdentity

const Style = preload("res://scripts/ui/VisualStyle.gd")
const Commands = preload("res://scripts/core/MatchCommands.gd")

# Two engine sides. Only the optional Evolution rules use identity for orders.
const STATE_FIELD := "visual_factions"
const BLUE := "0"
const RED := "1"
# A "seat" is one of the two sides or, when several commands share them,
# SEAT + the command: each one fights under its own nation.
const SEAT := 2
static var SEATS := [0,1,2,3,4,5,6,7,8,9]
static var _rosters: Dictionary = {}
static var _rosters_lock := Mutex.new() # The screen and the computer both ask.

# Nation of every command. The first of each side uses the two chosen before
# the battle; the rest their own wish or, without one, the free nation whose
# colour stands out the most. No nation fights twice.
static func roster(values: Dictionary, sides: Array, wishes: Array = []) -> Array:
    var key: Array = [values.get(BLUE),values.get(RED),sides,wishes]
    _rosters_lock.lock()
    var known: Array = _rosters.get(key,[])
    _rosters_lock.unlock()
    if not known.is_empty():
        return known
    var chosen: Array = []
    chosen.resize(sides.size())
    var used: Array = []
    for side in [0,1]:
        chosen[sides.find(side)] = values[str(side)]
        used.append(index_for(values[str(side)]))
    for command in range(mini(wishes.size(),sides.size())):
        var wish: int = index_for(str(wishes[command]))
        if chosen[command] == null and wish >= 0 and wish not in used:
            chosen[command] = str(wishes[command])
            used.append(wish)
    for command in range(sides.size()):
        if chosen[command] != null:
            continue
        var best := -1
        var best_gap := -1.0
        for i in range(Style.FACTIONS.size()):
            if i in used:
                continue
            var gap := INF
            var tint: Color = Style.faction_color(i)
            for other in used:
                var rival: Color = Style.faction_color(other)
                gap = minf(gap,Vector3(tint.r-rival.r,tint.g-rival.g,tint.b-rival.b).length())
            if gap > best_gap:
                best = i
                best_gap = gap
        used.append(best)
        chosen[command] = str(Style.FACTIONS[best]["key"])
    _rosters_lock.lock()
    _rosters[key.duplicate(true)] = chosen
    _rosters_lock.unlock()
    return chosen

# Seat of a unit or building whose side the viewer is allowed to know.
static func seat_of(state: Dictionary, thing: Dictionary, side: int) -> int:
    if side in [0,1] and Commands.present(state.get("economy")) and Commands.of(thing) >= 0:
        return SEAT+Commands.of(thing)
    return side

# Things that belong to a whole side, such as field camps.
static func banner_seat(state: Dictionary, side: int) -> int:
    if side in [0,1] and Commands.present(state.get("economy")):
        return SEAT+Commands.in_hand(state["economy"],side)
    return side

static func _key(state: Dictionary, seat: int) -> String:
    var economy: Variant = state.get("economy")
    if Commands.present(economy):
        # A side answers with the command whose treasury it shows.
        var command: int = seat-SEAT if seat >= SEAT else Commands.in_hand(economy,seat)
        var data: Dictionary = economy[Commands.FIELD]
        return str(roster(from_state(state),Commands.edges(economy),data.get(Commands.NATIONS,[]))[command]) if command < Commands.count(economy) else ""
    return str(from_state(state)[str(seat)]) if seat < SEAT else ""

static func defaults() -> Dictionary:
    return {BLUE:"alianza_norte", RED:"pacto_escarlata"}

static func index_for(key: String) -> int:
    for i in range(Style.FACTIONS.size()):
        if str(Style.FACTIONS[i].get("key","")) == key:
            return i
    return -1

static func is_valid(values: Variant) -> bool:
    if not values is Dictionary or values.size() != 2:
        return false
    if not values.has(BLUE) or not values.has(RED):
        return false
    if not values[BLUE] is String or not values[RED] is String:
        return false
    return index_for(str(values[BLUE])) >= 0 and index_for(str(values[RED])) >= 0 and values[BLUE] != values[RED]

static func resolved(values: Variant) -> Dictionary:
    return values.duplicate(true) if is_valid(values) else defaults()

static func from_state(state: Dictionary) -> Dictionary:
    return resolved(state.get(STATE_FIELD, {}))

static func name_for(state: Dictionary, side: int) -> String:
    if side not in SEATS:
        return ""
    var info: Dictionary = Style.faction_info(index_for(_key(state,side)))
    return str(info.get("name",""))

# What a sentence calls a side: its nation, or the colour of the board in
# old battles that never chose one. Several commands have no common name.
static func team_name(state: Dictionary, side: int, viewer: int = 0) -> String:
    if Commands.present(state.get("economy")):
        return "Tu bando" if side == viewer else "Bando rival"
    if not state.has(STATE_FIELD):
        return "Azul" if side == 0 else "Rojo"
    return name_for(state,side)

static func color_for(state: Dictionary, side: int) -> Color:
    if side not in SEATS:
        return Color.WHITE
    return Style.faction_color(index_for(_key(state,side)))

static func key_for(state: Dictionary, side: int) -> String:
    return _key(state,side) if side in SEATS else ""
