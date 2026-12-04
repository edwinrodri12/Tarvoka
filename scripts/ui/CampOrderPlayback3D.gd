extends RefCounted
class_name TarvokaCampOrderPlayback3D

# Small bridge for the shared 3D view. Orders.confirm is the ONLY action
# entry point; its synchronous committed signal supplies the real result.
# The receipt is private, short-lived, and consumed exactly once after
# the normal scene refresh. No rule is repeated and no preview animates.
const Orders=preload("res://scripts/ui/Battle3DOrders.gd")
const Actions=preload("res://scripts/ui/CampBattleActions3D.gd")
const Visibility=preload("res://scripts/core/Visibility.gd")
const CONTROLLER_NAME:String="Camp_AccionesBatalla"

static func confirm(board:Control,quote:Dictionary,scene:Node,viewer:int)->Dictionary:
    var response:Dictionary={"committed":false,"playback":{}}
    if not is_instance_valid(board):
        return response
    var order:Variant=quote.get("order",{})
    if not order is Dictionary or order.get("kind") not in ["deploy_camp","attack_camp"]:
        response["committed"]=Orders.confirm(board,quote)
        return response
    var before:Variant=quote.get("state")
    var cell:Variant=order.get("cell")
    if not before is Dictionary or not cell is Vector2i or viewer not in [0,1]:
        return response
    var target:Dictionary={}
    if order["kind"]=="attack_camp":
        target=Actions.capture_public_target(scene,before,cell,viewer)
    # Even if the visual scene is unavailable, the existing legal command
    # must still commit exactly as before. A missing receipt is visual only.
    var eligible:bool=is_instance_valid(scene) and scene.get_meta("viewer",-1)==viewer and bool(scene.get_meta("visual_only",false))
    if order["kind"]=="attack_camp" and target.is_empty():
        eligible=false
    if not eligible:
        response["committed"]=Orders.confirm(board,quote)
        return response
    # Reuse the one authoritative receipt API from the other camp
    # front. It copies the event before any subsequent board mutation.
    var committed:Dictionary=Orders.confirm_camp_receipt(board,quote)
    response["committed"]=committed["committed"]
    var result:Dictionary=committed["result"]
    if not response["committed"] or result.is_empty():
        return response
    response["playback"]={"kind":order["kind"],"viewer":viewer,
        "before":before.duplicate(true),"result":result,"target":target,"human_state_ref":committed["state_ref"]}
    return response

# Capture an actual detailed AI action while its old public scene still
# exists. The board supplies the exact pre-action snapshot, not an older
# render approximation. Hidden/fast actions never produce a receipt.
static func capture_ai(board:Control,scene:Node,viewer:int,event:Dictionary)->Dictionary:
    if not is_instance_valid(board) or not is_instance_valid(scene) or scene.is_queued_for_deletion():
        return {}
    if viewer!=0 or scene.get_meta("viewer",-1)!=viewer or not bool(scene.get_meta("visual_only",false)):
        return {}
    if not bool(board.get("ai_enabled")) or not bool(board.get("ai_detailed")) or not bool(board.get("_ai_running")):
        return {}
    if not bool(board.get("_ai_last_action_observable")):
        return {}
    var kind:Variant=event.get("kind")
    var before:Variant=event.get("camp_visual_before")
    var result:Variant=event.get("result")
    if not kind is String or kind not in ["deploy_camp","attack_camp"] or not before is Dictionary or not result is Dictionary:
        return {}
    if before.get("faction",-1)!=1 or not result.get("valid",false) or result.get("action")!=kind:
        return {}
    if not result.get("state") is Dictionary or not is_same(result["state"],board.get("state")):
        return {}
    if not result.get("camp_pos") is Vector2i or not result.get("camp_kind") is String:
        return {}
    var cell:Vector2i=result["camp_pos"]
    var target:Dictionary={}
    if kind=="attack_camp":
        target=Actions.capture_public_target(scene,before,cell,viewer)
        if target.is_empty():
            return {}
    else:
        if Visibility.enabled(result["state"]) and not Visibility.visible_cells(result["state"],viewer).has(cell):
            return {}
    return {"kind":kind,"viewer":viewer,"before":before.duplicate(true),
        "result":result.duplicate(true),"target":target,"ai_state_ref":result["state"]}

# Must be called synchronously after the scene rebuild. Never retain or
# transfer this receipt over turns, load, close, or another confirmation.
static func play(board:Control,scene:Node,viewer:int,receipt:Dictionary)->bool:
    if receipt.is_empty():
        return false
    var data:Dictionary=receipt.duplicate()
    receipt.clear() # Consume on success AND rejection, including stale view.
    if not is_instance_valid(board) or not is_instance_valid(scene) or scene.is_queued_for_deletion():
        return false
    if not data.get("viewer") is int or data["viewer"]!=viewer or scene.get_meta("viewer",-1)!=viewer:
        return false
    if not data.get("before") is Dictionary or not data.get("result") is Dictionary or not data.get("target") is Dictionary:
        return false
    if not data["result"].get("state") is Dictionary or data["result"]["state"]!=board.get("state"):
        return false
    # A restored equal-value snapshot is not the committed AI event.
    # Keep the immutable visual copy and a separate identity reference;
    # never replay an old action after load, replacement or mode change.
    if data.has("human_state_ref"):
        if not is_same(data["human_state_ref"],board.get("state")):
            return false
    elif not data.has("ai_state_ref"):
        return false
    if data.has("ai_state_ref"):
        if not is_same(data["ai_state_ref"],board.get("state")):
            return false
        if viewer!=0 or not bool(board.get("ai_enabled")) or not bool(board.get("ai_detailed")) or not bool(board.get("_ai_running")) or not bool(board.get("_ai_last_action_observable")):
            return false
    if not data.get("kind") is String or data["kind"] not in ["deploy_camp","attack_camp"]:
        return false
    var controller:Node=scene.get_node_or_null(CONTROLLER_NAME)
    var created:bool=controller==null
    if created:
        controller=Actions.new()
        controller.name=CONTROLLER_NAME
        scene.add_child(controller)
    if not controller is Actions:
        return false
    var accepted:bool=controller.play_committed(data["kind"],data["before"],data["result"],viewer,data["target"])
    if not accepted and created:
        controller.free()
    return accepted
