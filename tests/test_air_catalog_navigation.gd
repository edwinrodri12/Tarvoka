extends SceneTree

const Profile = preload("res://tests/helpers/ExternalQaProfile.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Slots = preload("res://scripts/ui/SavedMatchesMenu.gd")

func _initialize() -> void:
    call_deferred("_run")

func _find_site(state: Dictionary, kind: String, side: int) -> Vector2i:
    for site in state.economy.sites:
        if site.kind == kind and site.owner == side:
            return site.pos
    return Vector2i(-1, -1)

func _run() -> void:
    if not Profile.begin([Slots.AUTO_PATH, Slots.MANUAL_PATH, "user://tarvoka_display_preferences_v1.cfg"]):
        quit(2)
        return
    root.content_scale_size = Vector2i(960, 540)
    root.size = Vector2i(960, 540)
    assert(change_scene_to_file("res://scenes/Main.tscn") == OK)
    for frame in range(5):
        await process_frame
    var app = current_scene
    var board = app.board
    var menu = app.command_menu
    app.home_menu.hide()
    board.ai_enabled = false
    board.autosave_enabled = false
    for side in [0, 1]:
        board.new_game(0, true, true, false, true, true, true, side)
        var airbase := _find_site(board.state, "airbase", side)
        var drones := _find_site(board.state, "drone_center", side)
        assert(airbase.x >= 0 and drones.x >= 0)
        var before: Dictionary = board.state.duplicate(true)
        # From a building only that building sells (Edwin, 23-dic): there is
        # no link and no visible picker to jump to another one.
        app._open_site_production(airbase)
        assert(menu.site_mode and menu.visible and menu.tabs.current_tab == 2)
        assert(menu.production_list_rows.has("fighter") and not menu.production_list_rows.has("uav_recon"))
        assert(menu.production_air_link == null and not menu.production_site_picker.is_visible_in_tree())
        menu.production_list_rows["fighter"].pressed.emit()
        var to_fighter: Button = menu.production_purchase_buttons["fighter"]
        menu.hide()
        app._open_site_production(drones)
        assert(menu.site_mode and menu.production_air_link == null and board.selected_factory_pos == drones)
        assert(menu.production_list_rows.has("uav_recon") and not menu.production_list_rows.has("fighter"))
        menu.production_list_rows["uav_recon"].pressed.emit()
        assert(menu.shop_sheet.role == "uav_recon" and menu.shop_sheet.strong_roles.is_empty())
        for domain in menu.shop_sheet.domain_tiles:
            assert(not menu.shop_sheet.domain_tiles[domain].allowed)
        to_fighter.pressed.emit()
        assert(menu.pending_production_role.is_empty() and board.state == before)
        menu.hide()
        # The command center still offers the whole network and its links.
        board.cancel_selection()
        board.selected_factory_pos = airbase
        menu.open_for(board, "Producción")
        var to_drones: Button = menu.production_air_link
        assert(to_drones.is_visible_in_tree() and to_drones.custom_minimum_size.y >= 44)
        to_drones.pressed.emit()
        assert(board.selected_factory_pos == drones and board.state == before)
        to_drones.pressed.emit()
        var to_airbase: Button = menu.production_air_link
        board.pending_order = {"kind":"attack", "test":true}
        to_airbase.pressed.emit()
        assert(board.selected_factory_pos == drones and board.pending_order.has("test"))
        menu.refresh()
        assert(menu.production_air_link.disabled)
        board.pending_order.clear()
        menu.refresh()
        menu.production_air_link.pressed.emit()
        assert(board.selected_factory_pos == airbase and board.state == before)
        menu.production_air_link.pressed.emit()
        menu.production_list_rows["uav_recon"].pressed.emit()
        var price: int = Economy.cost("uav_recon")
        menu.production_purchase_buttons["uav_recon"].pressed.emit()
        assert(menu.production_confirm_dialog.visible and menu.pending_production_role == "uav_recon")
        assert(menu.production_confirm_dialog.dialog_text.contains("Saldo después de producir · %d" % (before.economy.credits[side] - price)))
        menu.production_confirm_dialog.get_cancel_button().pressed.emit()
        assert(board.state == before and menu.pending_production_role.is_empty())
        menu.production_purchase_buttons["uav_recon"].pressed.emit()
        menu.production_confirm_dialog.get_ok_button().pressed.emit()
        assert(board.state.economy.credits[side] == before.economy.credits[side] - price)
        assert(Economy.site_at(board.state.economy, drones).produced_turn == board.state.economy.turn)
        assert(Economy.site_at(board.state.economy, airbase).produced_turn != board.state.economy.turn)
        Economy.site_at(board.state.economy, airbase).owner = 1 - side
        menu.refresh()
        assert(menu.production_air_link == null and airbase not in menu.production_site_positions)
        menu.hide()
    app.queue_free()
    await process_frame
    assert(Profile.finish())
    print("PASS air catalog navigation: both sides, owned-site links, stale controls, pending order, cancel, debit, and separate production")
    quit()
