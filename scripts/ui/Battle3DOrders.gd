extends RefCounted
class_name TarvokaBattle3DOrders

# Single, guarded bridge to TouchBoard's EXISTING confirmation and combat
# lifecycle. Never write directly to BattleSession or save dictionaries.
const Hints = preload("res://scripts/core/TacticalHints.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Commands = preload("res://scripts/core/MatchCommands.gd")
# UI-only ownership: never serialize a ticket or the pending reference.
const PREVIEW_META: StringName=&"_tarvoka_3d_preview_ticket"

static func _retire_preview(board:Control)->void:
    if board.has_meta(PREVIEW_META):
        board.remove_meta(PREVIEW_META)

# Equal content does not establish identity. A→B→A, cancel/reprepare,
# a replacement dictionary from 2D, or another board must not revive A.
# RefCounted tokens keep identity even when a quote is duplicate(true).
static func owns_preview(board:Control,quote:Dictionary)->bool:
    if not is_instance_valid(board) or quote.get("valid",false)!=true:
        return false
    var record:Variant=board.get_meta(PREVIEW_META,{})
    var token:Variant=quote.get("ticket")
    var order:Variant=quote.get("order")
    var pending:Variant=board.get("pending_order")
    if not record is Dictionary or not token is RefCounted or not order is Dictionary or order.is_empty() or not pending is Dictionary:
        return false
    return is_same(token,record.get("ticket")) and is_same(pending,record.get("pending")) and pending==order

# Reject malformed public fields before typed terrain/visibility calls.
# No private roster fields are consulted by this presentation guard.
static func _public_board_fields(state:Dictionary)->bool:
    return state.get("terrain") is Array and not state["terrain"].is_empty() and state.get("units") is Array and state.get("faction") is int and state["faction"] in [0,1]

static func can_control(board: Control) -> bool:
    if not is_instance_valid(board):
        return false
    var state: Variant = board.get("state")
    if not state is Dictionary or not _public_board_fields(state) or not Rules.valid_terrain(state["terrain"]):
        return false
    if not state.get("winner",-1) is int or state.get("winner",-1)!=-1:
        return false
    # The overlay must respect the same UI locks as a 2D map tap and
    # never turn a comparison/campaign exercise into a real command.
    if board.get("require_order_confirmation")!=true or bool(board.get("campaign_locked")) or bool(board.get("_ai_running")) or bool(board.get("compare_mode")):
        return false
    # What is on screen is still the turn of the computer: it is seen, or
    # skipped with a touch on the map, before anybody gives an order.
    if board.has_method("telling") and board.telling():
        return false
    # Hotseat players may issue orders for the active side; AI stays locked.
    return Commands.at_the_controls(state,bool(board.get("ai_enabled")))

static func visible_friends(state: Dictionary, cell: Vector2i) -> Array[Dictionary]:
    var options: Array[Dictionary] = []
    if not _public_board_fields(state) or not Rules.inside(cell,state["terrain"]):
        return options
    var visible: Dictionary = Visibility.visible_cells(state,int(state.get("faction",-1))) if Visibility.enabled(state) else {}
    if Visibility.enabled(state) and not visible.has(cell):
        return options
    for unit in state.get("units",[]):
        if not unit is Dictionary or int(unit.get("hp",0)) <= 0:
            continue
        if int(unit.get("faction",-1)) == int(state.get("faction",-1)) and unit.get("pos") == cell:
            options.append({"id":str(unit.get("id","")),"layer":Domains.layer(unit),
                "acted":bool(unit.get("acted",false))})
    options.sort_custom(func(a,b):
        if a["layer"] != b["layer"]:
            return a["layer"] == "surface"
        return str(a["id"]) < str(b["id"])
    )
    return options

static func next_friendly(state: Dictionary, cell: Vector2i, current: String) -> String:
    var options: Array[Dictionary] = visible_friends(state,cell)
    if options.is_empty():
        return ""
    for i in range(options.size()):
        if str(options[i]["id"]) == current:
            return str(options[(i+1)%options.size()]["id"])
    return str(options[0]["id"])

# Exact-ID requests never fall back to a different enemy or to movement.
# The optional argument preserves the original cell-tap contract.
static func legal_intent(state: Dictionary, unit_id: String,
        cell: Vector2i, target_id:String="") -> Dictionary:
    if unit_id.is_empty() or not _public_board_fields(state) or not state.get("winner",-1) is int or state.get("winner",-1)!=-1:
        return {}
    if not Rules.inside(cell,state["terrain"]):
        return {}
    var selected: Dictionary = {}
    for unit in state.get("units",[]):
        if unit is Dictionary and str(unit.get("id","")) == unit_id:
            selected = unit
            break
    if selected.is_empty() or int(selected.get("faction",-1)) != int(state.get("faction",-1)) or int(selected.get("hp",0)) <= 0:
        return {}
    var visible: Dictionary = Visibility.visible_cells(state,int(state.get("faction",-1))) if Visibility.enabled(state) else {}
    if Visibility.enabled(state) and not visible.has(cell):
        # F1: a hidden cell can be a movement destination from the public
        # projection, never an attack (no blind fire, no target identity).
        if not target_id.is_empty():
            return {}
        var public_moves: Dictionary = Hints.for_unit(state,unit_id)["moves"]
        if public_moves.has(cell):
            return {"kind":"move","unit_id":unit_id,"cell":cell,
                "target_id":"","cost":int(public_moves[cell])}
        return {}
    if not target_id.is_empty():
        var detail:Dictionary=Hints.attack_options(state,unit_id,cell).get(target_id,{})
        if detail.is_empty():
            return {}
        return {"kind":"attack","unit_id":unit_id,"cell":cell,"target_id":target_id,"details":detail}
    # Tapping a friendly unit in the selected unit's own layer usually
    # switches selection. On a visible, occupied cell with no hostile
    # target there is no legal move or attack to compute.
    var layer := Domains.layer(selected)
    var friendly_blocker := false
    var has_target := false
    for unit in state["units"]:
        if not unit is Dictionary or unit.get("pos") != cell or int(unit.get("hp", 0)) <= 0:
            continue
        if unit.get("faction") != state["faction"]:
            if Visibility.submerged(state,int(state["faction"]),unit):
                continue # Not known to be there.
            has_target = true
            break
        if Domains.layer(unit) == layer:
            friendly_blocker = true
    if friendly_blocker and not has_target:
        return {}
    var hints: Dictionary = Hints.for_unit(state,unit_id)
    # Attack takes priority even when friendly surface/air units share the
    # same coordinate as the hostile target of the selected weapon.
    if hints["attacks"].has(cell):
        var enemy_id: String = str(hints["attacks"][cell].get("id",""))
        if not enemy_id.is_empty():
            return {"kind":"attack","unit_id":unit_id,"cell":cell,
                "target_id":enemy_id,"details":hints["attacks"][cell]}
    if hints["moves"].has(cell):
        return {"kind":"move","unit_id":unit_id,"cell":cell,
            "target_id":"","cost":int(hints["moves"][cell])}
    return {}

static func select(board: Control, unit_id: String) -> bool:
    if not can_control(board) or unit_id.is_empty():
        return false
    var state: Dictionary = board.get("state")
    var found := false
    for unit in state.get("units",[]):
        if unit is Dictionary and str(unit.get("id","")) == unit_id and \
                int(unit.get("faction",-1)) == int(state.get("faction",-1)) and int(unit.get("hp",0)) > 0:
            found = true
            break
    if not found:
        return false
    # Changing the selected unit invalidates any older 2D/3D preview,
    # matching TouchBoard._tap's normal selection lifecycle.
    var pending: Dictionary = board.get("pending_order")
    _retire_preview(board)
    pending.clear()
    # UI selection is not a serialized battle action.
    board.set("selected_id",unit_id)
    board.set("inspected_enemy_id","")
    board.set("message","Unidad %s seleccionada en mapa 3D." % unit_id)
    board.queue_redraw()
    return true

static func request_preview(board: Control, intent: Dictionary) -> Dictionary:
    if not can_control(board):
        return {}
    var state: Dictionary = board.get("state")
    var unit_id: String = str(intent.get("unit_id",""))
    var cell: Variant = intent.get("cell",null)
    if not cell is Vector2i or str(board.get("selected_id")) != unit_id:
        return {}
    var requested_kind: String=str(intent.get("kind",""))
    var structure_order: bool=requested_kind in ["deploy_camp","attack_camp"]
    var safe:Dictionary={}
    if structure_order:
        safe=Hints.camp_intent(state,unit_id,cell)
    elif requested_kind=="attack":
        var target_id:String=str(intent.get("target_id",""))
        if target_id.is_empty():
            return {}
        safe=legal_intent(state,unit_id,cell,target_id)
    else:
        safe=legal_intent(state,unit_id,cell)
    if safe.is_empty() or safe.get("kind") != intent.get("kind") or \
            safe.get("target_id") != intent.get("target_id"):
        return {}
    var before: Dictionary = state.duplicate(true)
    # TouchBoard's double tap would otherwise EXECUTE a matching preview.
    # Explicit Confirm is the only authorizing action in the 3D overlay.
    var pending: Dictionary = board.get("pending_order")
    _retire_preview(board)
    pending.clear()
    var target: Dictionary = {}
    if safe["kind"] == "attack":
        for enemy in state.get("units",[]):
            if enemy is Dictionary and str(enemy.get("id","")) == safe["target_id"] and \
                    int(enemy.get("faction",-1)) != int(state.get("faction",-1)) and enemy.get("pos") == cell:
                target = enemy
                break
        if target.is_empty():
            return {}
    if structure_order:
        if not bool(board.call("prepare_camp_order",cell)):
            return {}
    else:
        board.call("_request_order",cell,target)
    var expected: Dictionary = {
        "kind":safe["kind"],"unit_id":unit_id,"cell":cell,
        "target_id":safe["target_id"]}
    var quoted: Dictionary = board.get("pending_order")
    if quoted != expected or board.get("state") != before:
        # Failed/stale preview is never kept as a queued order.
        if quoted == expected:
            quoted.clear()
        return {}
    var ticket:=RefCounted.new()
    board.set_meta(PREVIEW_META,{"ticket":ticket,"pending":quoted})
    board.queue_redraw()
    return {"valid":true,"order":expected,"state":before,
        "message":str(board.get("message")),"ticket":ticket}

# Only a preview owned by this exact live view can expose alternatives.
# A replacement order created by another view, stale state, or changed
# selection cannot be adopted or cancelled by this helper.
static func attack_choices(board:Control,quote:Dictionary)->Dictionary:
    if not can_control(board) or not owns_preview(board,quote):
        return {}
    var order:Variant=quote.get("order")
    if not order is Dictionary or order.get("kind")!="attack":
        return {}
    if board.get("pending_order")!=order or board.get("state")!=quote.get("state") or board.get("selected_id")!=order.get("unit_id"):
        return {}
    if not order.get("cell") is Vector2i:
        return {}
    return board.call("attack_target_choices")

# Replace only the owned quote; a second button press still stages a
# preview and cannot authorize an action. Confirmation must use the new
# exact-ID quote, never the obsolete one.
static func cycle_attack_preview(board:Control,quote:Dictionary)->Dictionary:
    var choices:Dictionary=attack_choices(board,quote)
    if choices.is_empty():
        return {}
    var old:Dictionary=quote["order"]
    var ids:Array=choices.keys()
    var next_id:String=ids[(ids.find(old["target_id"])+1)%ids.size()]
    var intent:Dictionary=legal_intent(board.get("state"),old["unit_id"],old["cell"],next_id)
    if intent.is_empty():
        return {}
    return request_preview(board,intent)

static func cancel_preview(board: Control, quote: Dictionary) -> void:
    if not owns_preview(board,quote):
        return
    var pending:Dictionary=board.get("pending_order")
    _retire_preview(board)
    pending.clear()
    board.queue_redraw()

static func confirm(board: Control, quote: Dictionary) -> bool:
    if not can_control(board) or not owns_preview(board,quote):
        return false
    var expected:Dictionary=quote["order"]
    if str(board.get("selected_id")) != str(expected.get("unit_id","")) or \
            board.get("state") != quote.get("state",{}):
        cancel_preview(board,quote)
        return false
    # Board.confirm_pending_order() rechecks fresh TacticalHints and commits
    # through BattleSession, updates VFX and autosave exactly as the 2D HUD.
    # Retire before the synchronous action signal: a listener may prepare
    # another quote during that signal and must keep its own ticket.
    _retire_preview(board)
    return bool(board.call("confirm_pending_order"))

# Synchronous receipt for structural visual playback. The real board is
# still the sole committer: never execute Session a second time to obtain
# damage or deployment facts. A missing/ambiguous receipt suppresses only
# the animation, not a successfully committed gameplay order.
static func confirm_camp_receipt(board:Control,quote:Dictionary)->Dictionary:
    var answer:Dictionary={"committed":false,"result":{}}
    var expected:Variant=quote.get("order",{})
    if not expected is Dictionary or expected.get("kind") not in ["deploy_camp","attack_camp"]:
        return answer
    if not is_instance_valid(board):
        return answer
    if not board.has_signal("tactical_action_committed"):
        answer["committed"]=confirm(board,quote)
        return answer
    var events:Array[Dictionary]=[]
    var state_refs:Array=[]
    var listener:Callable=func(facts:Dictionary):
        events.append(facts.duplicate(true))
        var facts_result:Variant=facts.get("result")
        state_refs.append(facts_result.get("state") if facts_result is Dictionary else null)
    if board.connect("tactical_action_committed",listener)!=OK:
        answer["committed"]=confirm(board,quote)
        return answer
    var committed:bool=confirm(board,quote)
    if is_instance_valid(board) and board.is_connected("tactical_action_committed",listener):
        board.disconnect("tactical_action_committed",listener)
    answer["committed"]=committed
    if not committed or events.size()!=1 or state_refs.size()!=1 or not is_instance_valid(board):
        return answer
    var event:Dictionary=events[0]
    if event.get("kind")!=expected.get("kind") or event.get("unit_id")!=expected.get("unit_id"):
        return answer
    var result:Variant=event.get("result")
    if not result is Dictionary or result.get("valid",false)!=true or not result.get("state") is Dictionary:
        return answer
    if result.get("camp_pos")!=expected.get("cell") or result.get("camp_kind")!=expected.get("target_id") or result["state"]!=board.get("state"):
        return answer
    if not is_same(state_refs[0],board.get("state")):
        return answer
    answer["result"]=result
    answer["state_ref"]=state_refs[0]
    return answer
