extends RefCounted
## A08 AI attack presentation receipt. Read-only capture; no engine order,
## no detached nodes, no private positions and no state mutation.
## Caller must clear previous receipt on EVERY committed action, consume
## before rebuilding the public scene, and discard on close/new board.
const Visibility=preload("res://scripts/core/Visibility.gd")
const Art=preload("res://scripts/ui/A08BomberV1.gd")
const Domains=preload("res://scripts/core/Domains.gd")
const Anchor=preload("res://scripts/ui/A08PayloadAnchor.gd")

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
    if viewer!=0 or not ai_running or not observable or not is_instance_valid(scene) or facts.get("kind")!="attack":
        return {}
    var result:Variant=facts.get("result")
    if not result is Dictionary or result.get("valid")!=true or result.get("action")!="attack" or not result.get("state") is Dictionary:
        return {}
    var after:Dictionary=result["state"]
    if not is_same(after,current) or after.get("faction")!=1 or before.get("terrain")!=after.get("terrain"):
        return {}
    var attacker:Variant=result.get("attacker_id")
    var defender:Variant=result.get("defender_id")
    if not attacker is String or not defender is String or attacker.is_empty() or defender.is_empty() or attacker==defender or facts.get("unit_id")!=attacker:
        return {}
    if _unique(after,attacker).get("faction")!=1 or _unique(after,defender).get("faction")!=0:
        return {}
    var public_before:Dictionary=Visibility.visible_cells(before,viewer)
    var public_after:Dictionary=Visibility.visible_cells(after,viewer)
    var participants:Dictionary={}
    var target_before:Dictionary=_unique(before,defender)
    var target_after:Dictionary=_unique(after,defender)
    for id in [attacker,defender]:
        var old:Dictionary=_unique(before,id)
        var now:Dictionary=_unique(after,id)
        if old.get("role")!="bomber" or now.get("role")!="bomber" or old.get("faction")!=now.get("faction") or old.get("pos")!=now.get("pos"):
            continue
        if not old.get("hp") is int or not now.get("hp") is int or not old.get("pos") is Vector2i:
            continue
        var loss:int=int(old["hp"])-int(now["hp"])
        var damage:Variant=result.get("damage" if id==defender else "counter_damage",0)
        if not damage is int or loss<0 or int(now["hp"])<0 or loss>int(damage):
            continue
        var cell:Vector2i=old["pos"]
        # Offense is separate from received damage: a surviving bomber can
        # release its payload without receiving a counterattack. Both
        # endpoints must be visible before AND after the exchange.
        var heading:Vector2i=Vector2i.ZERO
        var target_domain:String=""
        if id==attacker and int(now["hp"])>0 and result.get("damage") is int and int(result["damage"])>0 and target_before.get("pos") is Vector2i and target_before.get("pos")==target_after.get("pos") and target_before.get("hp") is int and target_after.get("hp") is int:
            var target_cell:Vector2i=target_before["pos"]
            var target_loss:int=int(target_before["hp"])-int(target_after["hp"])
            if target_loss>0 and target_loss<=int(result["damage"]) and int(target_after["hp"])>=0 and target_before.get("faction")==0 and public_before.has(target_cell) and public_after.has(target_cell):
                var domain:String=Domains.domain(target_before)
                if domain in [Domains.GROUND,Domains.NAVAL] and Domains.domain(target_after)==domain:
                    heading=target_cell-cell
                    target_domain=domain
        if loss==0 and heading==Vector2i.ZERO:
            continue
        if not public_before.has(cell) or not public_after.has(cell):
            continue
        var model:=scene.get_node_or_null("Unidad3D_"+id) as Node3D
        if not Art.has_model(model) or model.get_parent()!=scene or not model.visible or model.has_meta("tarvoka_a08_crash_visual_only"):
            continue
        participants[id]={"model":model,"cell":cell,"faction":old["faction"],"hp":old["hp"],"after_hp":now["hp"],"attack_heading":heading}
        if heading!=Vector2i.ZERO:
            participants[id]["attack_target"]=cell+heading
            participants[id]["target_domain"]=target_domain
            var anchor:Dictionary=Anchor.capture(scene,defender,cell+heading,0,viewer)
            if not anchor.is_empty():
                anchor["after_hp"]=target_after["hp"]
                participants[id]["target_anchor"]=anchor
    if participants.is_empty():
        return {}
    return {"after":after,"after_snapshot":after.duplicate(true),"participants":participants}

static func consume(receipt:Dictionary,current:Dictionary) -> Dictionary:
    # Clear in place even on failure; reject replaced or mutated snapshots.
    var result:Dictionary={}
    if not receipt.is_empty() and is_same(receipt.get("after"),current) and receipt.get("after_snapshot")==current:
        result=receipt.get("participants",{})
    receipt.clear()
    return result
