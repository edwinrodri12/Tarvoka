extends RefCounted

const Maps = preload("res://scripts/core/CampaignMaps.gd")
const Power = preload("res://scripts/core/CampaignPower.gd")
const Level = preload("res://scripts/core/CampaignLevel.gd")

# Compact checkpoint for deterministic missions. The saved commands must
# reproduce the full state through the same rules used in play.
static func encode(chapter: String, state: Dictionary, build: Callable, execute: Callable,
        requires_opening: bool = false) -> String:
    if not state.get("history") is Array:
        return ""
    var wire := JSON.stringify({"chapter":chapter,"version":Maps.edition_of(state),"orders":state["history"]})
    return wire if decode(chapter, wire, build, execute, requires_opening) == state else ""

static func decode(chapter: String, wire: String, build: Callable, execute: Callable,
        requires_opening: bool = false) -> Dictionary:
    var parser := JSON.new()
    if parser.parse(wire) != OK or not parser.data is Dictionary:
        return {}
    var record: Dictionary = parser.data
    if record.size() != 3 or record.get("chapter") != chapter:
        return {}
    # JSON numbers are floats: compare by value, "in" would compare the type.
    var version: Variant = record.get("version")
    if not (version is float or version is int) or (version != Maps.FIRST and version != Maps.COUNTRY and version != Maps.LATEST):
        return {}
    var orders = record.get("orders")
    if not orders is Array or orders.size() > 128:
        return {}
    # Some chapters depend on an opening derived from the previous outcome.
    # Their setup state cannot accept player orders, so never resume it.
    if requires_opening and orders.is_empty():
        return {}
    # The orders name places: they only make sense on the map they were given on.
    var state: Dictionary = build.call(int(version))
    if Maps.edition_of(state) != int(version):
        return {}
    for order in orders:
        if not order is String or order.length() > 32:
            return {}
        var result: Dictionary
        if Level.is_order(order):
            result = Level.apply(state, order, chapter)
        elif Power.is_order(order):
            result = Power.activate(Power.number(chapter), state, order)
        else:
            result = execute.call(state, order)
        if not result["valid"]:
            return {}
        state = result["state"]
    return state
