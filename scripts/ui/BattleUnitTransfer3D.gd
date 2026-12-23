extends RefCounted

# Synchronous, one rebuild only. These rigs use public motion and never
# receive independent camera LOD, weather swaps or wreck ownership. An
# idle Guard may keep its existing primitives for the next scene of the
# same battle. There is no Guard template outside that scene. Engineers
# still release their scene-owned indices. The G13 driver keeps ownership
# of its own active actor until the old scene is disposed.
const Cache = preload("res://scripts/ui/UnitModelTemplateCache.gd")
const Models = preload("res://scripts/ui/UnitModels3D.gd")
const G13Actions = preload("res://scripts/ui/G13BattleActionsV70.gd")
const ROLES := ["scout", "assault", "piercer", "tank", "bulwark",
    "ew", "logistics", "uav_recon", "attack_heli", "line", "mobile_aa"]
const TOKEN := &"battle_rebuild_key"
const REST := &"battle_rebuild_transform"
var _detached := {}
var reused := 0

# The old scene may be freed immediately after this call. Only model roots
# get detached, never a driver, transient effect or surrounding selection.
func collect(scene: Node3D, playing: Dictionary) -> void:
    for child in scene.get_children():
        if not (child is Node3D and child.has_meta(TOKEN) and child.has_meta(REST)):
            continue
        if child.is_queued_for_deletion() or not child.visible or child.has_meta(G13Actions.FLAG):
            continue
        var name := str(child.name)
        if not name.begins_with("Unidad3D_"):
            continue
        var id := name.trim_prefix("Unidad3D_")
        if playing.has(id) or _detached.has(id):
            continue
        scene.remove_child(child)
        _detached[id] = child

# Called from the normal build path AFTER fog, slot and LOD resolution.
# Even identical skins never cross unit IDs, positions, teams or roles.
func obtain(unit: Dictionary, art: String, paint: int, finish: bool, level: int) -> Node3D:
    var role := str(unit.get("role",""))
    var standard_guard := role == "line" and art == "line"
    if role not in ROLES or (not standard_guard and not Cache.supports(art)):
        return Cache.build(art,paint,finish,level)
    var key := [role, unit.pos, unit.faction, unit.hp, unit.get("kit"), unit.get("merit"),
        art, paint, finish, level]
    var id := str(unit.id)
    var prior: Node3D = _detached.get(id)
    if is_instance_valid(prior) and prior.get_meta(TOKEN) == key:
        _detached.erase(id)
        reused += 1
        Models.restore_model_pose(art,prior)
        prior.transform = prior.get_meta(REST)
        # Ground contact is sampled again from the NEW public terrain.
        prior.remove_meta("tarvoka_infantry_ground_contact")
        prior.remove_meta("tarvoka_infantry_ground_offset")
        return prior
    var model: Node3D = Cache.build(art,paint,finish,level)
    if model != null:
        model.set_meta(TOKEN,key)
        model.set_meta(REST,model.transform)
    return model

# Includes unclaimed models that died, went out of sight, changed art or
# were excluded by a failed scene build. No cache survives the frame.
func discard_remaining() -> void:
    for model in _detached.values():
        if is_instance_valid(model):
            model.free()
    _detached.clear()
