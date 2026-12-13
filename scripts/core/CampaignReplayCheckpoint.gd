extends RefCounted

# Compact checkpoint for deterministic missions. The saved commands must
# reproduce the full state through the same rules used in play.
static func encode(chapter: String, state: Dictionary, build: Callable, execute: Callable) -> String:
    if not state.get("history") is Array:
        return ""
    var wire := JSON.stringify({"chapter":chapter,"version":1,"orders":state["history"]})
    return wire if decode(chapter, wire, build, execute) == state else ""

static func decode(chapter: String, wire: String, build: Callable, execute: Callable) -> Dictionary:
    var parser := JSON.new()
    if parser.parse(wire) != OK or not parser.data is Dictionary:
        return {}
    var record: Dictionary = parser.data
    if record.size() != 3 or record.get("chapter") != chapter or record.get("version") != 1:
        return {}
    var orders = record.get("orders")
    if not orders is Array or orders.size() > 128:
        return {}
    var state: Dictionary = build.call()
    for order in orders:
        if not order is String or order.length() > 32:
            return {}
        var result: Dictionary = execute.call(state, order)
        if not result["valid"]:
            return {}
        state = result["state"]
    return state
