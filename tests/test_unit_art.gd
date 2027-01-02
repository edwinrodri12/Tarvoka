extends SceneTree

const Art = preload("res://scripts/ui/UnitArt.gd")
const World = preload("res://scripts/ui/WorldArt.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Arsenal = preload("res://scripts/core/ModernArsenal.gd")
const Board = preload("res://scripts/ui/TouchBoard.gd")
const Gallery = preload("res://scripts/ui/UnitArtGallery.gd")
const Iso = preload("res://scripts/ui/IsoProjection.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var all_roles: Array = Roles.ORDER.duplicate()
    all_roles.append_array(Arsenal.ORDER)
    assert(all_roles.size() == 36)
    assert(Art.role_count() == 36)
    var fingerprints := {}
    for role in all_roles:
        var key: String = str(role)
        assert(Roles.valid(key))
        assert(Art.has_role(key))
        var spec: Array = Art.design(key)
        assert(spec.size() == 2)
        var token := "%s/%s" % [spec[0],spec[1]]
        assert(not fingerprints.has(token))
        fingerprints[token] = true
    assert(fingerprints.size() == 36)
    assert(not Art.has_role("unknown_design"))
    assert(Art.design("unknown_design").is_empty())
    assert(World.SITE_KINDS.size() == 7)
    for kind in ["city","factory","armor_plant","artillery_depot","drone_center","airbase","shipyard"]:
        assert(World.supports_site(kind))
    assert(not World.supports_site("future_building"))

    var gallery = Gallery.new()
    root.add_child(gallery)
    var entries: VBoxContainer = gallery.get("entries")
    assert(entries != null and entries.get_child_count() == Roles.catalog().size())
    for i in range(Roles.catalog().size()):
        var row: HBoxContainer = entries.get_child(i)
        var icon: Control = row.get_child(0)
        assert(str(icon.get("role")) == str(Roles.catalog()[i]))
        assert(icon.has_method("configure"))
        icon.size = Vector2(78,72)
        icon.queue_redraw()
    await process_frame # Actually executes the 32 vector silhouettes in Godot.
    gallery.queue_free()

    var board = Board.new()
    board.size = Vector2(800,640)
    board.ai_enabled = false
    root.add_child(board)
    board.new_game(0,true,true,true,true,true,true)
    board.set_isometric(true)
    var original: Dictionary = board.state.duplicate(true)
    board.queue_redraw()
    await process_frame # Actually renders environment, overlays and 6 modern units.
    assert(board.state == original)
    # Changing presentation does not mutate the save/turn state.
    board.change_iso_zoom(1)
    board._process(0.12)
    assert(board.state == original)

    # Interpolation follows actual units but never changes a position in rules.
    var blue_id: String = str(board.state["units"][0]["id"])
    var before: Dictionary = board.state.duplicate(true)
    var after: Dictionary = before.duplicate(true)
    after["units"][0]["pos"] = Vector2i(2,2)
    board._record_move_effect(before,after,blue_id)
    assert(board.motion_effects.size() == 1)
    assert(board.state == original)
    for _fx_step in range(7): board._process(0.047143) # R2: real <=50 ms frames, 0.33 s total
    assert(board.motion_effects.is_empty())
    assert(board.state == original)
    # Under fog, a hidden enemy move must not create a visual trail.
    var red: Dictionary = {}
    for unit in before["units"]:
        if int(unit["faction"]) == 1:
            red = unit
            break
    assert(not red.is_empty())
    var enemy_id: String = str(red["id"])
    var obscured_after: Dictionary = before.duplicate(true)
    for unit in obscured_after["units"]:
        if str(unit["id"]) == enemy_id:
            unit["pos"] = Vector2i(7,0)
    board._record_move_effect(before,obscured_after,enemy_id)
    assert(board.motion_effects.is_empty())

    # Verify the gallery is available in the real Android main scene.
    var scene: PackedScene = load("res://scenes/Main.tscn")
    assert(scene != null)
    var screen: Control = scene.instantiate()
    root.add_child(screen)
    var ui: Button = screen.get("unit_art_gallery_button")
    var popup: Control = screen.get("unit_art_gallery")
    assert(ui != null and popup != null)
    assert(ui.text.contains("todas las unidades"))
    # The real Android Arsenal is now a fully themed landscape Control,
    # not the retired gray AcceptDialog. Its catalog has every unit on offer.
    assert(popup is PanelContainer)
    assert(popup.has_signal("close_requested"))
    assert(popup.has_method("open_for"))
    assert(not popup.content_rail.vertical)
    var rows: GridContainer = popup.get("entries")
    assert(rows.columns == 2)
    assert(rows.get_child_count() == Roles.catalog().size()+7) # units on offer + 7 documented sites
    assert(popup.role_buttons.size() == Roles.catalog().size())
    assert(popup.site_buttons.size() == 7)
    assert(popup.category_buttons.size() == 4)
    assert(popup.category_index == 0)
    assert(popup.pose_picker.item_count == 4)
    assert(popup.faction_picker.item_count == 8)
    assert(popup.faction_emblem.texture != null)
    var battle_snapshot: Dictionary = screen.board.state.duplicate(true)
    popup._choose_category(1)
    assert(popup.category_index == 1 and popup.selected_role == "uav_recon")
    popup._choose_category(2)
    assert(popup.category_index == 2 and popup.selected_role == "patrol")
    popup._choose_category(3)
    assert(popup.category_index == 3 and popup.selected_site == "city")
    assert(popup.unit_preview.visible and popup.unit_preview.role == "city")
    assert(popup.unit_stats.text.contains("80 a 250 créditos"))
    popup._choose_category(0)
    popup._select_role("tank")
    assert(popup.unit_stats.text.contains("PV 14"))
    assert(popup.unit_stats.text.contains("COSTE 750"))
    assert(screen.board.state == battle_snapshot)
    screen.queue_free()
    board.queue_free()
    print("PASS 36 unique art silhouettes, seven structures, realtime rendering, fog-safe motion and Android gallery")
    quit(0)
