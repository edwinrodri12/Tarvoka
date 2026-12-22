extends "res://scripts/ui/TouchBoard.gd"

# Practice-only adapter. Fixed-position support uses the real C21 authority,
# not the ordinary move/attack actions of this otherwise reusable board.
var fixed_support_id := ""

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
    message = "Práctica de posición fija. Selecciona G15 y utiliza la acción de apoyo; no necesitas mover unidades."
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
    return "G15 · Especialista de apoyo electrónico. Utiliza la acción indicada." if selected_id==fixed_support_id else ""
