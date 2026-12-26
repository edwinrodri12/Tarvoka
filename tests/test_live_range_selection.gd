extends SceneTree

const Profile = preload("res://tests/helpers/ExternalQaProfile.gd")
const Slots = preload("res://scripts/ui/SavedMatchesMenu.gd")
const Store = preload("res://scripts/core/SaveStore.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Hints = preload("res://scripts/core/TacticalHints.gd")
const Fog = preload("res://scripts/core/Visibility.gd")

func _initialize() -> void:
    call_deferred("_run")

func _fixture(grid: Vector2i, count: int, fog: bool) -> Dictionary:
    var terrain := Scenarios.terrain(0, grid)
    var units: Array = []
    for side in [0, 1]:
        for i in range(count / 2):
            var x := 1 + i / (grid.y - 2)
            var y := 1 + i % (grid.y - 2)
            var pos := Vector2i(x if side == 0 else grid.x - 1 - x, y)
            var role: String = ["tank", "scout", "line", "mobile_aa"][i % 4]
            units.append(Roles.make_unit("%d_%d" % [side, i], side, pos, role))
    return Session.start(units, terrain, 0, fog, false, true, true)

func _summary(values: Array[int]) -> Array:
    values.sort()
    return [values[values.size() / 2], values[ceili(values.size() * 0.95) - 1]]

func _check_combined(state: Dictionary) -> void:
    var visible := Fog.visible_cells(state, 0)
    for i in range(mini(8, state.units.size() / 2)):
        var id: String = state.units[i].id
        var before := state.duplicate(true)
        var split := Hints.for_unit(state, id)
        var combined := Hints.friendly_ranges(state, id)
        assert(combined.moves == split.moves and combined.attacks == split.attacks)
        assert(combined.coverage == Hints.friendly_weapon_coverage(state, id))
        for cell in combined.coverage:
            assert(visible.has(cell))
        assert(state == before)

func _run() -> void:
    if not Profile.begin([Slots.AUTO_PATH, Slots.MANUAL_PATH, "user://tarvoka_display_preferences_v1.cfg"]):
        quit(2)
        return
    root.content_scale_size = Vector2i(960, 540)
    root.size = Vector2i(960, 540)
    assert(change_scene_to_file("res://scenes/Main.tscn") == OK)
    for i in range(4):
        await process_frame
    var app = current_scene
    var board = app.board
    app.home_menu.hide()
    board.ai_enabled = false
    board.autosave_enabled = false
    var options := OS.get_cmdline_user_args()
    var with_autosave := "--measure-autosave" in options
    var fog := not "--open-vision" in options
    var specification := {Vector2i(10,8):8, Vector2i(24,18):32, Vector2i(40,30):64}
    for grid in specification:
        var count: int = specification[grid]
        board.new_game()
        board.state = _fixture(grid, count, fog)
        _check_combined(board.state)
        var before: Dictionary = board.state.duplicate(true)
        app._open_battle_3d()
        var view = app.battle_3d_view
        assert(view._live_board == board)
        # Nobody has been chosen yet: no blue tiles and no ring.
        assert(board.selected_id.is_empty() and view._selected_hint_unit_id.is_empty() and not view._cursor.visible)
        assert(view._ranges_node.get_meta("unit_id") == "" and view._ranges_node.get_child_count() == 0)
        await process_frame
        await RenderingServer.frame_post_draw
        var old_scene: Node3D = view._scene
        var cold: Array[int] = []
        var warm: Array[int] = []
        var nodes: Dictionary = {}
        var cursor: Node3D = null
        for pass_index in range(5):
            for i in range(3):
                var unit: Dictionary = before.units[i]
                var start := Time.get_ticks_usec()
                assert(view.tap_battle_cell(unit.pos))
                var elapsed := Time.get_ticks_usec() - start
                assert(board.selected_id == unit.id and view._scene == old_scene)
                if cursor == null:
                    cursor = view._cursor
                assert(view._cursor == cursor and cursor.visible)
                if pass_index == 0:
                    cold.append(elapsed)
                    nodes[unit.id] = view._ranges_node
                else:
                    warm.append(elapsed)
                    assert(view._ranges_node == nodes[unit.id])
                for id in nodes:
                    assert(nodes[id].visible == (id == unit.id))
        assert(board.state == before)
        var previous: Node3D = view._ranges_node
        view._toggle_ranges()
        assert(view._ranges_node == null and not previous.visible)
        view._toggle_ranges()
        assert(view._ranges_node == previous and previous.visible)
        if count >= 32:
            for i in range(3, 8):
                assert(view.tap_battle_cell(before.units[i].pos))
                assert(view._recent_ranges.size() <= view.RECENT_RANGE_LIMIT)
            await process_frame
            assert(not is_instance_valid(previous))
        # Select the tank again and confirm a real visible movement order.
        assert(view.tap_battle_cell(before.units[0].pos))
        var legal: Dictionary = view._ranges_node.get_meta("hints")
        assert(not legal.moves.is_empty())
        var tile: Vector2i = legal.moves.keys()[0]
        assert(view.tap_battle_cell(tile) and not view._order_quote.is_empty())
        assert(board.state == before)
        # The normal app writes synchronously. Test this separately so
        # renderer timing can be compared without the disk transaction.
        board.autosave_enabled = with_autosave
        if with_autosave:
            assert(board._write_autosave(false))
        var start_move := Time.get_ticks_usec()
        view._confirm_3d_order()
        var move_elapsed := Time.get_ticks_usec() - start_move
        assert(board.state.units[0].pos == tile and board.pending_order.is_empty())
        assert(view._selected_hint_unit_id == board.selected_id)
        if with_autosave:
            assert(Store.load(board.autosave_path) == board.state)
        board.autosave_enabled = false
        assert(not is_instance_valid(old_scene) and not is_instance_valid(previous))
        for guide in view._recent_ranges.values():
            assert(guide.get_parent() == view._scene)
        var statistics: Dictionary = view._scene.get_meta("render_stats")
        var phases: Dictionary = statistics["build_timings_us"]
        assert(fog or statistics["units"]["visible"] == count)
        print("LIVE_RANGES ", JSON.stringify({"board":str(grid), "units":count, "cold_select_us":_summary(cold),
            "cached_select_us":_summary(warm), "confirm_order_us":move_elapsed, "phases_us":phases, "autosave":with_autosave,
            "fog":fog, "visible_units":statistics["units"]["visible"],
            "reused_models":statistics["units"]["reused_models"],
            "roles_us":statistics["units"]["role_build_us"]}))
        view.close_view(false)
        await process_frame
    app.queue_free()
    await process_frame
    assert(Profile.finish())
    print("PASS live range selection: 8/32/64 units, real taps and move, bounded cache, toggle, replacement and parity")
    quit()
