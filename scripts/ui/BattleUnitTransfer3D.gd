extends RefCounted

# Synchronous, one rebuild only. Confirming an order rebuilds the whole public
# scene, and most of that time went into building again units that did not
# change. A model no animation has touched since it was built is handed to the
# next scene; any difference in its key falls back to a normal build. The same
# for the buildings and relays: nothing moves them, only their look matters.
# Ships and strike aircraft keep their own wreck and pose owners: never here.
# Engineers release their Android index before collect() runs.
# The G13 driver keeps ownership of its own active actor (FLAG) until the old
# scene is disposed.
const Cache = preload("res://scripts/ui/UnitModelTemplateCache.gd")
const G13Actions = preload("res://scripts/ui/G13BattleActionsV70.gd")
const ROLES := ["scout", "assault", "piercer", "tank", "bulwark",
    "ew", "logistics", "uav_recon", "attack_heli",
    "line", "engineer", "artillery", "apc", "ifv", "spg", "sam",
    "fpv", "mlrs", "mobile_aa",
	"infantry_commando", "infantry_sniper", "infantry_logistic", "infantry_medic"]
static var INFANTRY: Array = preload("res://scripts/core/UnitRoles.gd").INFANTRY
const TOKEN := &"battle_rebuild_key"
const REST := &"battle_rebuild_transform"
const COUNTS := &"battle_rebuild_counts"
# Set by every driver that moves, poses or decorates a live model.
const TOUCHED := &"tarvoka_model_touched"
# Everything the look of a building or a relay depends on, on its node. Its
# height is not part of it: whoever takes it puts it on its tile again.
const LOOK := &"battle_site_look"
var _detached := {}
var _buildings := {}
var reused := 0

# The old scene may be freed immediately after this call. Only model roots
# get detached, never a driver, transient effect or surrounding selection.
func collect(scene: Node3D, playing: Dictionary) -> void:
    for child in scene.get_children():
        if child.has_meta(LOOK) and not child.is_queued_for_deletion():
            scene.remove_child(child)
            _buildings[child.get_meta("battle_cell")] = child
            continue
        if not (child is Node3D and child.has_meta(TOKEN) and child.has_meta(REST)):
            continue
        if child.has_meta(TOUCHED) or child.has_meta(G13Actions.FLAG) or child.is_queued_for_deletion() or not child.visible:
            continue
        var name := str(child.name)
        if not name.begins_with("Unidad3D_"):
            continue
        var id := name.trim_prefix("Unidad3D_")
        if playing.has(id) or _detached.has(id):
            continue
        scene.remove_child(child)
        _detached[id] = child

# Called from the normal build path AFTER the fog filter, so a unit that went
# out of sight never claims its model. Models never cross unit IDs. The key
# (BattleTerrain3D._reuse_key) covers role, side, art, HP, evolution, quality,
# detail slot and, for infantry, the exact tile and ground.
func claim(id: String, key: Array) -> Node3D:
    var prior: Node3D = _detached.get(id)
    if not is_instance_valid(prior) or prior.get_meta(TOKEN) != key:
        return null
    _detached.erase(id)
    reused += 1
    return prior

# The building that stood on this tile, if it looks the same.
func building(cell: Vector2i, look: Array) -> Node3D:
    var prior: Node3D = _buildings.get(cell)
    if prior == null or prior.get_meta(LOOK) != look:
        return null
    _buildings.erase(cell)
    return prior

# A freshly built model, already placed on its tile. Counters are the render
# statistics it added, repeated when the next scene adopts it.
func register(model: Node3D, key: Array, counters: PackedInt32Array) -> void:
    model.set_meta(TOKEN,key)
    model.set_meta(REST,model.transform)
    model.set_meta(COUNTS,counters)

# Includes unclaimed models that died, went out of sight, changed art or
# were excluded by a failed scene build. No cache survives the frame.
func discard_remaining() -> void:
    for model in _detached.values()+_buildings.values():
        if is_instance_valid(model):
            model.free()
    _detached.clear()
    _buildings.clear()
