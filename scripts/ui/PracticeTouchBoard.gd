extends "res://scripts/ui/TouchBoard.gd"

# Practice-only adapter. Fixed-position support uses the real C21 authority,
# not the ordinary move/attack actions of this otherwise reusable board.
var fixed_support_id := ""

# The lesson is played on the same 3D ground as a mission (24-dic). This board
# keeps the state and the orders; the ground only shows them and is tapped.
signal ground_tapped
const NativeBoard = preload("res://scripts/ui/CampaignNativeBoard3D.gd")
const ViewMode = preload("res://scripts/ui/BattleViewMode.gd")
const Sight = preload("res://scripts/core/Visibility.gd")
var use_native_3d := ViewMode.always_3d()
var ground: NativeBoard
var marker_text := ""

func _ready() -> void:
    super._ready()
    quick_show = true
    ground = NativeBoard.new()
    ground.name_everyone = true
    ground.every_tile = true
    add_child(ground)
    ground.cues = self
    ground.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    ground.cell_pressed.connect(func(cell: Vector2i):
        tap_tactical_cell(cell)
        ground_tapped.emit())

# Another lesson begins: nothing of the last one is seen on it.
func clear_show() -> void:
    super.clear_show()
    ground.forget()

func sync_ground() -> void:
    if ground == null or not use_native_3d or state.is_empty():
        return
    covered = true
    var hints: Dictionary = legal_action_hints()
    var aim: Vector2i = pending_order.get("cell",selected_factory_pos)
    var labels := {}
    for cell in campaign_markers:
        labels[cell] = marker_text
    var sight: Dictionary = {}
    if Sight.enabled(state):
        var seen: Dictionary = Sight.sight_snapshot(state,0)
        sight = {"visible":seen["visible"],"explored":seen["explored"]}
    ground.sync_board(state,selected_id,aim,hints.get("moves",{}),hints.get("attacks",{}),labels,not campaign_locked,0,sight)

func tap_tactical_cell(cell: Vector2i) -> void:
    if fixed_support_id.is_empty():
        super.tap_tactical_cell(cell)
        return
    if campaign_locked:
        return
    for unit in state.get("units",[]):
        if unit.get("id")==fixed_support_id and unit.get("pos")==cell and int(unit.get("hp",0))>0:
            super.tap_tactical_cell(cell)
            return
    message = "Práctica de posición fija. Selecciona el vehículo de interferencia y utiliza la acción de apoyo; no necesitas mover unidades."
    queue_redraw()

func _commit_order(order: Dictionary) -> bool:
    if not fixed_support_id.is_empty():
        pending_order.clear()
        message = "Las órdenes de movimiento y ataque no se usan en esta práctica."
        queue_redraw()
        return false
    return super._commit_order(order)

func legal_action_hints() -> Dictionary:
    return {"moves":{},"attacks":{}} if not fixed_support_id.is_empty() else super.legal_action_hints()

func selected_weapon_coverage() -> Dictionary:
    return {} if not fixed_support_id.is_empty() else super.selected_weapon_coverage()

func selected_unit_summary() -> String:
    if fixed_support_id.is_empty():
        return super.selected_unit_summary()
    return "Vehículo de interferencia · Apoyo electrónico. Utiliza la acción indicada." if selected_id==fixed_support_id else ""
