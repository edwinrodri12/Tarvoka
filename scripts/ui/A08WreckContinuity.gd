extends RefCounted
## Read-only eligibility for an already confirmed A08 visual wreck.
## Only a same-board refresh may call this predicate. An explicit new
## match/open, scene close or viewer change must discard old effects.
## The caller owns detached meshes and must free all rejected receipts.
## A receipt is visual-only: unit_id/faction/cell/viewer are captured
## from the confirmed public defeat, never added to the wreck Node.
const Visibility=preload("res://scripts/core/Visibility.gd")
const LIFE:float=2.0 # Must match Terrain.BomberWrecks.LIFE.

static func _retained_defeat(state:Dictionary,id:String,side:int,cell:Vector2i) -> bool:
    var units:Variant=state.get("units")
    if not units is Array:
        return false
    var matches:int=0
    for unit in units:
        if not unit is Dictionary or unit.get("id")!=id:
            continue
        matches+=1
        if unit.get("role")!="bomber" or not unit.get("hp") is int or unit["hp"]!=0:
            return false
        if not unit.get("faction") is int or unit["faction"]!=side or unit.get("pos")!=cell:
            return false
    return matches==1

static func can_carry(receipt:Dictionary,before:Dictionary,after:Dictionary,old_viewer:int,new_viewer:int) -> bool:
    if old_viewer not in [0,1] or new_viewer!=old_viewer or receipt.get("viewer")!=old_viewer:
        return false
    if not receipt.get("unit_id") is String or receipt["unit_id"].is_empty():
        return false
    if not receipt.get("faction") is int or receipt["faction"] not in [0,1]:
        return false
    if not receipt.get("cell") is Vector2i or not receipt.get("origin") is Vector3:
        return false
    if not receipt["origin"].is_finite():
        return false
    var elapsed:Variant=receipt.get("elapsed")
    if not (elapsed is float or elapsed is int) or not is_finite(float(elapsed)) or float(elapsed)<0.0 or float(elapsed)>=LIFE:
        return false
    if receipt.get("a08_adopted_once")!=true:
        return false
    if not before.get("terrain") is Array or before["terrain"]!=after.get("terrain"):
        return false
    var id:String=receipt["unit_id"]
    var side:int=receipt["faction"]
    var cell:Vector2i=receipt["cell"]
    if not _retained_defeat(before,id,side,cell) or not _retained_defeat(after,id,side,cell):
        return false
    # Require public cells on both sides of a refresh. Explored but hidden
    # cells are not sufficient; never restore a wreck from fog memory.
    return Visibility.visible_cells(before,old_viewer).has(cell) and Visibility.visible_cells(after,new_viewer).has(cell)
