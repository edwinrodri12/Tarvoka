extends RefCounted
## Presentation-only receipt for a confirmed enemy bomber relocation.
## The movement engine returns endpoints, not a routed flight path. Replay
## only a straight, entirely public, unobstructed segment; otherwise snap
## to the authoritative new cell and never expose an inferred route.
const Visibility=preload("res://scripts/core/Visibility.gd")
const Rules=preload("res://scripts/core/Rules.gd")
const Domains=preload("res://scripts/core/Domains.gd")
const Logistics=preload("res://scripts/core/Logistics.gd")
const Art=preload("res://scripts/ui/A08BomberV1.gd")

static func _unique(state:Dictionary,id:String) -> Dictionary:
    var found:Dictionary={}
    for unit in state.get("units",[]):
        if unit is Dictionary and unit.get("id")==id:
            if not found.is_empty():
                return {}
            found=unit
    return found

static func capture(facts:Dictionary,before:Dictionary,current:Dictionary,scene:Node3D,
        viewer:int,ai_running:bool,observable:bool) -> Dictionary:
    if viewer!=0 or not ai_running or not observable or not is_instance_valid(scene) or facts.get("kind")!="move":
        return {}
    var result:Variant=facts.get("result")
    if not result is Dictionary or result.get("valid")!=true or result.get("action")!="move" or not result.get("state") is Dictionary:
        return {}
    var after:Dictionary=result["state"]
    if not is_same(after,current) or after.get("faction")!=1 or before.get("terrain")!=after.get("terrain"):
        return {}
    var id:Variant=result.get("unit_id")
    var destination:Variant=result.get("destination")
    if not id is String or id.is_empty() or facts.get("unit_id")!=id or not destination is Vector2i:
        return {}
    var old:Dictionary=_unique(before,id)
    var now:Dictionary=_unique(after,id)
    for unit in [old,now]:
        if unit.get("role")!="bomber" or unit.get("faction")!=1 or not unit.get("pos") is Vector2i or not unit.get("hp") is int or int(unit["hp"])<=0:
            return {}
    if old["hp"]!=now["hp"] or now["pos"]!=destination or now.get("moved")!=true:
        return {}
    var origin:Vector2i=old["pos"]
    var target:Vector2i=destination
    var delta:Vector2i=target-origin
    var distance:int=absi(delta.x)+absi(delta.y)
    if distance<=0 or (delta.x!=0 and delta.y!=0) or distance>Logistics.movement_budget(old):
        return {}
    if not Rules.inside(origin,before["terrain"]) or not Rules.inside(target,before["terrain"]):
        return {}
    var model:=scene.get_node_or_null("Unidad3D_"+str(id)) as Node3D
    if not Art.has_model(model) or model.get_parent()!=scene or model.is_queued_for_deletion() or not model.visible or model.get_meta("cell",null)!=origin or model.get_meta("faction",null)!=1 or model.get_meta("visual_layer","")!="air":
        return {}
    var seen_before:Dictionary=Visibility.visible_cells(before,viewer)
    var seen_after:Dictionary=Visibility.visible_cells(after,viewer)
    var step:=Vector2i(signi(delta.x),signi(delta.y))
    var segment:Dictionary={}
    for i in range(distance+1):
        var cell:Vector2i=origin+step*i
        if not seen_before.has(cell) or not seen_after.has(cell):
            return {}
        segment[cell]=true
    # This is intentionally stricter than the tactical transit rule:
    # no interpolation through another visible aircraft in either frame.
    for state in [before,after]:
        for other in state.get("units",[]):
            if other is Dictionary and other.get("id")!=id and int(other.get("hp",0))>0 and segment.has(other.get("pos")) and Domains.layer(other)=="air":
                return {}
    return {"after":after,"snapshot":after.duplicate(true),"record":{"id":id,"origin":origin,"target":target,"heading":step,"hp":now["hp"]}}

static func consume(receipt:Dictionary,current:Dictionary) -> Dictionary:
    var record:Dictionary={}
    if not receipt.is_empty() and is_same(receipt.get("after"),current) and receipt.get("snapshot")==current:
        record=receipt.get("record",{})
    receipt.clear()
    return record
