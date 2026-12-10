extends SceneTree

const Board = preload("res://scripts/ui/TouchBoard.gd")
const Minimap = preload("res://scripts/ui/BattleMinimap.gd")
const VFX = preload("res://scripts/ui/BattleVFX.gd")
const Iso = preload("res://scripts/ui/IsoProjection.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Alerts = preload("res://scripts/ui/TacticalAlertsData.gd")
const Review = preload("res://scripts/ui/BattleReviewVisibility.gd")
const ArtGallery = preload("res://scripts/ui/UnitArtGallery.gd")
const VisualStyle = preload("res://scripts/ui/VisualStyle.gd")
const Identity = preload("res://scripts/ui/FactionIdentity.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    _check_typed_public_markers()
    _check_terrain_texture_reuse()
    _check_unconfirmed_viewer_cache()
    _check_shared_board_projection()
    _check_shared_minimap_sight()
    # Eight screen headings, independently quantized from the actual grid.
    var headings := {}
    for delta in [Vector2.RIGHT,Vector2(1,1),Vector2.DOWN,Vector2(-1,1),
            Vector2.LEFT,Vector2(-1,-1),Vector2.UP,Vector2(1,-1)]:
        headings[VFX.direction_sector(delta)] = true
    assert(headings.size() == 8)
    assert(VFX.direction_sector(Vector2.ZERO) == -1)
    assert(VFX.projected_heading(Vector2i(2,2),Vector2i(3,2)) !=
        VFX.projected_heading(Vector2i(2,2),Vector2i(2,3)))
    assert(VFX.sprite_rotation("tank",Vector2.RIGHT) !=
        VFX.sprite_rotation("tank",Vector2.LEFT))
    assert(VFX.sprite_rotation("fighter",Vector2.DOWN) !=
        VFX.sprite_rotation("fighter",Vector2.UP))
    assert(VFX.sprite_rotation("invalid",Vector2.RIGHT) == 0.0)
    assert(VFX.family_for_role("fighter") == "air")
    assert(VFX.family_for_role("destroyer") == "naval")
    assert(VFX.impact_color("fighter") != VFX.impact_color("tank"))
    assert(VFX.impact_color("frigate") != VFX.impact_color("tank"))

    # Larger maps already have a reversible projection and camera footprint,
    # before their separate movement/AI/serialization migration.
    for dimensions in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        for zoom in [0.7,1.0,2.0]:
            for cell in [Vector2i(0,0),
                    Vector2i(dimensions.x-1,dimensions.y-1),
                    Vector2i(int(dimensions.x/2),int(dimensions.y/2))]:
                var view := Vector2(1200,740)
                var pan := Vector2(-63,27)
                var screen: Vector2 = Iso.center(cell,view,zoom,pan,dimensions)
                assert(Iso.screen_to_cell(screen,view,zoom,pan,dimensions)==cell)
                assert(Iso.diamond(cell,view,zoom,pan,dimensions).size()==4)
    assert(Iso.half_width(Vector2(800,640),1.0,Vector2i.ZERO)==0.0)

    var board = Board.new()
    board.ai_enabled = false
    board.size = Vector2(800,640)
    root.add_child(board)
    board.new_game(0,true,true,true,true,true,true)
    board.set_isometric(true)
    var original: Dictionary = board.state.duplicate(true)
    var map = Minimap.new()
    map.size = Vector2(280,190)
    root.add_child(map)
    map.set_board(board)
    assert(Minimap.dimensions(board.state) == Vector2i(10,8))
    assert(Minimap.dimensions({}) == Vector2i.ZERO)
    var bounds: Rect2 = Minimap.local_bounds(map.size,Vector2i(10,8))
    assert(bounds.size.x > 0 and bounds.size.y > 0)
    assert(Minimap.point_to_cell(Vector2(-100,-100),map.size,Vector2i(10,8)) == Vector2i(-1,-1))
    var target := Vector2i(4,5)
    var touch: Vector2 = bounds.position+(Vector2(target)+Vector2(0.5,0.5)) * (bounds.size/Vector2(10,8))
    assert(Minimap.point_to_cell(touch,map.size,Vector2i(10,8)) == target)
    assert(Minimap.viewport_corners(map.size,board.state,board.size,1.0,Vector2.ZERO).size() == 5)
    var expanded_state := {"terrain":[]}
    for y in range(18):
        var row: Array = []
        for x in range(24):
            row.append("plain")
        expanded_state["terrain"].append(row)
    assert(Minimap.dimensions(expanded_state)==Vector2i(24,18))
    var expanded_corners: PackedVector2Array = Minimap.viewport_corners(map.size,
        expanded_state,board.size,1.6,Vector2(-100,70))
    assert(expanded_corners.size()==5)
    var expanded_bounds: Rect2 = Minimap.local_bounds(map.size,Vector2i(24,18))
    var expanded_point: Vector2 = expanded_bounds.position+Vector2(21.5,15.5)*(
        expanded_bounds.size/Vector2(24,18))
    assert(Minimap.point_to_cell(expanded_point,map.size,Vector2i(24,18))==Vector2i(21,15))
    # 3D camera footprints are convex ground projections in tile-edge space.
    # Clip rotated outlines, reject outside/zero-area contact and close the
    # polygon without changing the authoritative visibility snapshot.
    var quad := PackedVector2Array([Vector2(-3,4),Vector2(5,-3),
        Vector2(13,4),Vector2(5,11)])
    var projected: PackedVector2Array = Minimap.projected_viewport_corners(
        map.size,Vector2i(10,8),quad)
    assert(projected.size() >= 5 and projected[0] == projected[-1])
    for point in projected:
        assert(point.x >= bounds.position.x-0.001 and point.x <= bounds.end.x+0.001)
        assert(point.y >= bounds.position.y-0.001 and point.y <= bounds.end.y+0.001)
    var outside := PackedVector2Array([Vector2(-5,0),Vector2(-1,0),
        Vector2(-1,4),Vector2(-5,4)])
    assert(Minimap.projected_viewport_corners(map.size,Vector2i(10,8),outside).is_empty())
    var touching := PackedVector2Array([Vector2(-5,0),Vector2(0,0),
        Vector2(0,4),Vector2(-5,4)])
    assert(Minimap.projected_viewport_corners(map.size,Vector2i(10,8),touching).is_empty())
    var interior := PackedVector2Array([Vector2(2,2),Vector2(4,2),
        Vector2(4,4),Vector2(2,4)])
    var inner: PackedVector2Array = Minimap.projected_viewport_corners(
        map.size,Vector2i(10,8),interior)
    assert(inner.size() == 5)
    var inner_bounds := Rect2(inner[0],Vector2.ZERO)
    for point in inner:
        inner_bounds = inner_bounds.expand(point)
    assert(inner_bounds.position.distance_to(bounds.position+Vector2(2,2)*bounds.size/Vector2(10,8)) < 0.01)
    assert(inner_bounds.size.distance_to(Vector2(2,2)*bounds.size/Vector2(10,8)) < 0.01)
    var hidden_data: Dictionary = Minimap.safe_snapshot(board.state)
    assert(hidden_data["tiles"].size() == 80)
    assert(hidden_data["size"] == Vector2i(10,8))
    var fog_enabled: bool = Visibility.enabled(board.state)
    assert(fog_enabled)
    var visible: Dictionary = Visibility.visible_cells(board.state,0)
    var explored: Dictionary = Visibility.explored_cells(board.state,0)
    for unit in hidden_data["units"]:
        if int(unit["faction"]) != 0:
            assert(visible.has(unit["pos"]))
    for unit in board.state["units"]:
        if int(unit["faction"]) != 0 and not visible.has(unit["pos"]):
            var revealed := false
            for marker in hidden_data["units"]:
                if marker["pos"] == unit["pos"] and int(marker["faction"]) != 0:
                    revealed = true
            assert(not revealed)
    for tile in hidden_data["tiles"]:
        if not explored.has(tile["pos"]):
            assert(tile["kind"] == "unknown")
            assert(not bool(tile["visible"]))
    for site in hidden_data["sites"]:
        if not visible.has(site["pos"]) and int(site["owner"]) != 0:
            assert(int(site["owner"]) == -1)

    # All eight public visual factions must color minimap units and sites
    # consistently with the HUD. Recoloring must not reveal hidden markers.
    for first in range(VisualStyle.FACTIONS.size()):
        for second in range(VisualStyle.FACTIONS.size()):
            if first == second:
                continue
            var recolored: Dictionary = original.duplicate(true)
            recolored[Identity.STATE_FIELD] = {
                "0":str(VisualStyle.FACTIONS[first]["key"]),
                "1":str(VisualStyle.FACTIONS[second]["key"])}
            var safe: Dictionary = Minimap.safe_snapshot(recolored)
            assert(safe["side_colors"] == [
                VisualStyle.faction_color(first),VisualStyle.faction_color(second)])
            for field in ["tiles","units","sites","nodes","alerts"]:
                assert(safe[field] == hidden_data[field])
    var invalid_palette: Dictionary = original.duplicate(true)
    invalid_palette[Identity.STATE_FIELD] = {"0":"invalid","1":"invalid"}
    assert(Minimap.safe_snapshot(invalid_palette)["side_colors"] == [
        VisualStyle.faction_color(0),VisualStyle.faction_color(1)])
    assert(board.state == original)

    map._focus(touch)
    assert(board.state == original)
    assert(board.selected_id == "")
    assert(board.pending_order.is_empty())
    assert(board.screen_cell(board.size*0.5) == target)
    var centered_pan: Vector2 = board.iso_pan
    var down := InputEventScreenTouch.new()
    down.pressed = false
    down.position = bounds.position + (Vector2(2.5,2.5)*(bounds.size/Vector2(10,8)))
    map._gui_input(down)
    assert(board.iso_pan != centered_pan)
    assert(board.state == original)
    var previous_pan: Vector2 = board.iso_pan
    map._focus(Vector2(-999,-999))
    assert(board.iso_pan == previous_pan)
    assert(board.state == original)
    assert(not board.focus_iso_cell(Vector2i(-2,2)))
    assert(not board.focus_iso_cell(Vector2i(12,2)))

    # Classic radar navigation and outline must reflect the active camera,
    # not the stale isometric pan/zoom. No selection, order or fog changes.
    board.set_isometric(false)
    board.reset_view_camera()
    var classic_fit: PackedVector2Array = map.current_viewport_corners()
    assert(classic_fit.size() == 5)
    assert(classic_fit[0].distance_to(bounds.position) < 0.01)
    assert(classic_fit[2].distance_to(bounds.end) < 0.01)
    board.view_zoom = 2.0
    map._focus(touch)
    assert(board.screen_cell(board.size*0.5) == target)
    var classic_pan: Vector2 = board.view_pan
    var classic_zoomed: PackedVector2Array = map.current_viewport_corners()
    assert(classic_zoomed.size() == 5)
    assert(classic_zoomed[0].distance_to(classic_zoomed[4]) < 0.01)
    assert(classic_zoomed[0].x > bounds.position.x)
    assert(classic_zoomed[2].x < bounds.end.x)
    assert(absf((classic_zoomed[2].x-classic_zoomed[0].x)-bounds.size.x/2.0) < 0.01)
    board.iso_pan += Vector2(1000,1000)
    assert(map.current_viewport_corners() == classic_zoomed)
    map._focus(Vector2(-999,-999))
    assert(board.view_pan == classic_pan)
    assert(Minimap.classic_viewport_corners(map.size,board.state,board.size,2.0,
        Vector2(100000,100000)).is_empty())
    assert(Minimap.classic_viewport_corners(map.size,{},board.size,1.0,Vector2.ZERO).is_empty())
    assert(Minimap.classic_viewport_corners(map.size,board.state,board.size,0.0,Vector2.ZERO).is_empty())
    # A viewport exactly touching the map border has no visible area,
    # even with fractional fitted tile dimensions.
    assert(Minimap.classic_viewport_corners(map.size,expanded_state,
        Vector2(560,280),1.0,Vector2(-140,-280)).is_empty())
    assert(Minimap.classic_viewport_corners(map.size,expanded_state,
        Vector2(560,280),1.0,Vector2(0,280)).is_empty())
    assert(board.state == original)
    assert(board.selected_id.is_empty() and board.pending_order.is_empty())

    # Verify transient VFX never overwrite a real battle result and recognize
    # eliminations where the dead defender is removed from the units array.
    board.new_game()
    board.set_isometric(true)
    var before: Dictionary = board.state.duplicate(true)
    var attacker: Dictionary = {}
    var defender: Dictionary = {}
    for unit in before["units"]:
        if int(unit["faction"]) == 0 and attacker.is_empty():
            attacker = unit
        elif int(unit["faction"]) == 1 and defender.is_empty():
            defender = unit
    assert(not attacker.is_empty() and not defender.is_empty())
    var after: Dictionary = before.duplicate(true)
    for i in range(after["units"].size()-1,-1,-1):
        if str(after["units"][i]["id"]) == str(defender["id"]):
            after["units"].remove_at(i)
    board._record_attack_effect(before,{"state":after},str(attacker["id"]),str(defender["id"]))
    assert(board.combat_effects.size() == 1)
    assert(board.combat_effects[0]["destroyed"])
    assert(board.combat_effects[0].has("attacker_role"))
    assert(board.combat_effects[0].has("defender_role"))
    assert(board.state == before)
    board.combat_effects[0]["elapsed"] = 0.12
    board.queue_redraw()
    await process_frame
    board.combat_effects[0]["elapsed"] = 0.39
    board.queue_redraw()
    await process_frame
    assert(board.state == before)
    board._process(0.24)
    assert(board.state == before)
    map.queue_redraw()
    await process_frame

    # Preview all eight facings without changing any actual battle unit.
    var gallery = ArtGallery.new()
    root.add_child(gallery)
    var picker: OptionButton = gallery.get("heading_picker")
    assert(picker != null and picker.item_count == 9)
    gallery._select_heading(3) # East.
    gallery._select_pose(2) # Attack.
    gallery._select_faction(2) # Green faction.
    var entry_list: VBoxContainer = gallery.get("entries")
    assert(entry_list.get_child_count() == 32)
    var preview = (entry_list.get_child(0) as HBoxContainer).get_child(0)
    assert(preview.get("heading") == Vector2.RIGHT)
    assert(preview.get("pose") == "attack")
    assert(preview.get("faction_tint") == VisualStyle.faction_color(2))
    await process_frame
    gallery.queue_free()

    # The actual Android HUD toggles the minimap alongside isometric mode.
    var scene: PackedScene = load("res://scenes/Main.tscn")
    assert(scene != null)
    var screen: Control = scene.instantiate()
    root.add_child(screen)
    var mini: Control = screen.get("battle_minimap")
    var label: Label = screen.get("minimap_caption")
    var camera: Control = screen.get("board")
    assert(mini != null and label != null and camera != null)
    assert(not mini.visible)
    var screen_before: Dictionary = camera.state.duplicate(true)
    screen._toggle_isometric_view()
    assert(mini.visible and label.visible)
    assert(camera.state == screen_before)
    screen._toggle_isometric_view()
    assert(not mini.visible and not label.visible)
    assert(camera.state == screen_before)

    # Compact radar remains synchronized in both modes. Camera-only changes
    # reuse the cached terrain; authoritative changes rebuild its snapshot.
    screen._set_compact_hud(true)
    var compact_radar = screen.immersive_battle_hud.radar
    screen._process(0.0)
    await process_frame
    await process_frame
    assert(compact_radar.cache_rebuild_count > 0)
    var rebuilds: int = compact_radar.cache_rebuild_count
    var reuses: int = compact_radar.cache_reuse_count
    camera.change_view_zoom(1)
    screen._process(0.0)
    await process_frame
    await process_frame
    assert(compact_radar.cache_rebuild_count == rebuilds)
    assert(compact_radar.cache_reuse_count > reuses)
    assert(camera.state == screen_before)
    # Live 3D rebuilds repeatedly reattach the same authoritative board.
    # Rebinding must not discard unchanged terrain.
    reuses = compact_radar.cache_reuse_count
    var old_texture: Texture2D = compact_radar.terrain_texture
    compact_radar.set_board(camera)
    await process_frame
    await process_frame
    assert(compact_radar.cache_rebuild_count == rebuilds)
    assert(compact_radar.cache_reuse_count > reuses)
    assert(compact_radar.terrain_texture == old_texture)
    # Battery saver changes optional alert markers, not terrain or battle.
    reuses = compact_radar.cache_reuse_count
    camera.set_battery_saver(not camera.battery_saver)
    screen._process(0.0)
    await process_frame
    await process_frame
    assert(compact_radar.cache_rebuild_count == rebuilds)
    assert(compact_radar.cache_reuse_count > reuses)
    assert(camera.state == screen_before)
    camera.state["units"][0]["hp"] -= 1
    screen._process(0.0)
    await process_frame
    await process_frame
    assert(compact_radar.cache_rebuild_count > rebuilds)
    camera.state = screen_before.duplicate(true)
    screen._process(0.0)
    assert(camera.state == screen_before)
    screen.queue_free()
    map.queue_free()
    board.queue_free()
    print("PASS 8-way facing, three weapon impact families, destroyed enemy, fog-safe minimap and no tactical mutations")
    quit(0)

# Exact valid snapshots are already covered by postgame_fog_review. This
# matrix exercises only the malformed boundary of the minimap projection.
func _check_typed_public_markers() -> void:
    var base: Dictionary = Session.start([
        Roles.make_unit("A",0,Vector2i(1,1),"line"),
        Roles.make_unit("X",1,Vector2i(8,5),"line")
    ],Scenarios.terrain(0),0,false,true,true)
    var frozen_base: Dictionary = base.duplicate(true)
    var rejected_units: int = 0
    var rejected_owners: int = 0
    var rejected_positions: int = 0
    var rejected_maps: int = 0
    var hidden_cases: int = 0
    for viewer in [0,1]:
        var normal: Dictionary = Minimap.safe_snapshot(base,viewer)
        assert(normal["units"].size() == 2 and not normal["sites"].is_empty() and not normal["nodes"].is_empty())
        for field in ["id","faction","hp","pos"]:
            var values: Array = {"id":[null,"",3,false,{},[]],
                "faction":[null,str(viewer),float(viewer),bool(viewer),-1,{}],
                "hp":[null,"2",2.0,true,0,{}],
                "pos":[null,"1,1",Vector2(1,1),Vector2i(-1,1),Vector2i(99,1),{}]}[field]
            for value in values:
                var state: Dictionary = base.duplicate(true)
                state["units"][viewer][field] = value
                var frozen: Dictionary = state.duplicate(true)
                var projection: Dictionary = Minimap.safe_snapshot(state,viewer)
                assert(projection["units"] == [normal["units"][1-viewer]] and state == frozen)
                rejected_units += 1
        for collection in ["sites","nodes"]:
            var section: String = "economy" if collection == "sites" else "control"
            for value in [null,str(viewer),float(viewer),bool(viewer),-2,2,{},[]]:
                var state: Dictionary = base.duplicate(true)
                state[section][collection][0]["owner"] = value
                var frozen: Dictionary = state.duplicate(true)
                var expected: Array = normal[collection].duplicate(true)
                expected[0]["owner"] = -1
                assert(Minimap.safe_snapshot(state,viewer)[collection] == expected and state == frozen)
                rejected_owners += 1
            for value in [null,"1,1",Vector2(1,1),Vector2i(-1,1),Vector2i(99,1),{}]:
                var state: Dictionary = base.duplicate(true)
                state[section][collection][0]["pos"] = value
                var frozen: Dictionary = state.duplicate(true)
                var expected: Array = normal[collection].duplicate(true)
                expected.remove_at(0)
                assert(Minimap.safe_snapshot(state,viewer)[collection] == expected and state == frozen)
                rejected_positions += 1
        for mode in range(5):
            var state: Dictionary = base.duplicate(true)
            match mode:
                0: state["terrain"] = "invalid"
                1: state["terrain"] = []
                2: state["terrain"][0].pop_back()
                3: state["terrain"][0][0] = null
                4: state["terrain"][0][0] = "invalid"
            var frozen: Dictionary = state.duplicate(true)
            var projection: Dictionary = Minimap.safe_snapshot(state,viewer)
            assert(projection["size"] == Vector2i.ZERO and projection["tiles"].is_empty())
            assert(projection["units"].is_empty() and projection["sites"].is_empty() and projection["nodes"].is_empty() and state == frozen)
            rejected_maps += 1
        var fog: Dictionary = base.duplicate(true)
        fog["fog_enabled"] = true
        fog["units"][viewer]["vision"] = 1
        var hidden_pos: Vector2i = fog["units"][1-viewer]["pos"]
        assert(not Visibility.visible_cells(fog,viewer).has(hidden_pos))
        var baseline: Dictionary = Minimap.safe_snapshot(fog,viewer)
        for value in [str(viewer),float(viewer),bool(viewer),null]:
            var state: Dictionary = fog.duplicate(true)
            state["units"][1-viewer]["faction"] = value
            var frozen: Dictionary = state.duplicate(true)
            assert(Minimap.safe_snapshot(state,viewer)["units"] == baseline["units"] and state == frozen)
            hidden_cases += 1
        assert(Minimap.safe_snapshot(base,viewer) == normal)
    assert(rejected_units == 48 and rejected_owners == 32 and rejected_positions == 24 and rejected_maps == 10 and hidden_cases == 8)
    assert(base == frozen_base)
    print("PASS minimap public authority: 48 malformed units, 32 invalid owners, 24 invalid positions, 10 invalid maps, 8 fog adversaries")

# Actual texture identities and exact public projections: allocation counts
# alone must not mask a stale terrain or marker snapshot.
func _check_terrain_texture_reuse() -> void:
    var radar = Minimap.new()
    var state: Dictionary = Session.start([
        Roles.make_unit("A",0,Vector2i(1,1),"line"),
        Roles.make_unit("X",1,Vector2i(8,5),"line")
    ],Scenarios.terrain(0),0,false,true,true)
    var frozen: Dictionary = state.duplicate(true)
    var first: Dictionary = radar._snapshot_for_state(state)
    var texture: Texture2D = radar.terrain_texture
    assert(texture != null and radar.terrain_raster_count == 1)
    assert(first == Minimap.safe_snapshot(state,0))
    for i in range(24):
        assert(radar._snapshot_for_state(state) == first)
    assert(radar.cache_rebuild_count == 1 and radar.cache_reuse_count == 24)
    for mode in range(6):
        var next: Dictionary = state.duplicate(true)
        match mode:
            0: next["units"][0]["hp"] -= 1
            1: next["units"][0]["acted"] = true
            2: next["economy"]["credits"][0] += 1
            3: next["economy"]["sites"][0]["owner"] = 1
            4: next["control"]["nodes"][0]["owner"] = 0
            5: next[Identity.STATE_FIELD] = {"0":str(VisualStyle.FACTIONS[2]["key"]),"1":str(VisualStyle.FACTIONS[3]["key"])}
        var before: Dictionary = next.duplicate(true)
        var actual: Dictionary = radar._snapshot_for_state(next)
        assert(actual == Minimap.safe_snapshot(next,0) and next == before)
        assert(radar.terrain_texture == texture and radar.terrain_raster_count == 1)
    assert(radar.terrain_raster_reuse_count == 6 and radar.cache_rebuild_count == 7)
    var climate: Dictionary = state.duplicate(true)
    climate["weather"] = "rain"
    assert(radar._snapshot_for_state(climate) == Minimap.safe_snapshot(climate,0))
    assert(radar.terrain_texture != texture and radar.terrain_raster_count == 2)
    texture = radar.terrain_texture
    climate["visual_biome"] = "winter"
    assert(radar._snapshot_for_state(climate) == Minimap.safe_snapshot(climate,0))
    assert(radar.terrain_texture != texture and radar.terrain_raster_count == 3)
    texture = radar.terrain_texture
    var fog: Dictionary = state.duplicate(true)
    fog["fog_enabled"] = true
    fog["units"][0]["vision"] = 1
    var hidden: Dictionary = radar._snapshot_for_state(fog)
    assert(hidden == Minimap.safe_snapshot(fog,0))
    assert(hidden["tiles"].any(func(item): return not item["visible"]))
    assert(radar.terrain_texture != texture and radar.terrain_raster_count == 4)
    texture = radar.terrain_texture
    fog["winner"] = 0
    var revealed: Dictionary = radar._snapshot_for_state(fog)
    assert(revealed == Minimap.safe_snapshot(fog,0))
    assert(revealed["tiles"].all(func(item): return item["visible"]))
    assert(radar.terrain_texture != texture and radar.terrain_raster_count == 5)
    texture = radar.terrain_texture
    fog["winner"] = -1
    assert(radar._snapshot_for_state(fog) == hidden)
    assert(radar.terrain_texture != texture and radar.terrain_raster_count == 6)
    var invalid: Dictionary = state.duplicate(true)
    invalid["terrain"] = []
    assert(radar._snapshot_for_state(invalid)["tiles"].is_empty())
    assert(radar.terrain_texture == null and radar.terrain_raster_count == 6)
    assert(radar._snapshot_for_state(state) == first and radar.terrain_texture != null)
    assert(radar.terrain_raster_count == 7 and state == frozen)
    radar.free()
    print("PASS minimap terrain texture reuse: 24 stable snapshots, 6 marker-only reuses, 5 raster invalidations, invalid clear and recovery")

func _check_unconfirmed_viewer_cache() -> void:
    var radar = Minimap.new()
    var state: Dictionary = Session.start([
        Roles.make_unit("A",0,Vector2i(1,1),"line"),
        Roles.make_unit("X",1,Vector2i(8,5),"line")
    ],Scenarios.terrain(0),0,true,true,true)
    var invalid_cases: int = 0
    for viewer in [0,1]:
        state["faction"] = viewer
        var canonical: Dictionary = radar._snapshot_for_state(state)
        assert(canonical == Minimap.safe_snapshot(state,viewer))
        assert(radar.terrain_texture != null)
        for mode in range(8):
            var next: Dictionary = state.duplicate(true)
            if mode == 7:
                next.erase("faction")
            else:
                next["faction"] = [null,str(viewer),float(viewer),bool(viewer),-1,2,{}][mode]
            var frozen: Dictionary = next.duplicate(true)
            var blank: Dictionary = radar._snapshot_for_state(next)
            assert(blank["size"] == Vector2i.ZERO and blank["units"].is_empty() and blank["tiles"].is_empty())
            assert(blank["sites"].is_empty() and blank["nodes"].is_empty() and blank["alerts"].is_empty())
            assert(radar.terrain_texture == null)
            var rebuild: int = radar.cache_rebuild_count
            var reuse: int = radar.cache_reuse_count
            for frame in range(12):
                assert(radar._snapshot_for_state(next) == blank)
            assert(radar.cache_rebuild_count == rebuild and radar.cache_reuse_count == reuse+12)
            assert(next == frozen)
            assert(radar._snapshot_for_state(state) == canonical and radar.terrain_texture != null)
            invalid_cases += 1
    assert(invalid_cases == 16)
    radar.free()
    print("PASS minimap viewer authority: 16 unconfirmed hotseat sides, 192 cached blank snapshots, 16 exact recoveries")

# Two real minimap controls attached to one live board share only their
# public snapshot/texture, not camera footprints or tactical state.
func _check_shared_board_projection() -> void:
    var board = Board.new()
    board.ai_enabled = false
    board.state = Session.start([
        Roles.make_unit("A",0,Vector2i(1,1),"line"),
        Roles.make_unit("X",1,Vector2i(8,5),"line")
    ],Scenarios.terrain(0),0,true,true,true)
    var original: Dictionary = board.state.duplicate(true)
    var left = Minimap.new()
    var right = Minimap.new()
    left.set_board(board)
    right.set_board(board)
    var canonical: Dictionary = left._snapshot_for_state(board.state)
    var texture: Texture2D = left.terrain_texture
    assert(texture != null and left.projection_compute_count == 1 and left.terrain_raster_count == 1)
    assert(right._snapshot_for_state(board.state) == canonical)
    assert(right.terrain_texture == texture and right.projection_compute_count == 0 and right.shared_projection_reuse_count == 1)
    for frame in range(24):
        assert(left._snapshot_for_state(board.state) == canonical)
        assert(right._snapshot_for_state(board.state) == canonical)
    assert(left.cache_reuse_count == 24 and right.cache_reuse_count == 24)
    # Reverse producer order; the first actual calculation publishes the
    # new marker projection, keeping the previous shared terrain texture.
    board.state["units"][0]["hp"] -= 1
    var updated: Dictionary = right._snapshot_for_state(board.state)
    assert(updated == Minimap.safe_snapshot(board.state,0))
    assert(left._snapshot_for_state(board.state) == updated and left.terrain_texture == texture and right.terrain_texture == texture)
    assert(right.projection_compute_count == 1 and right.terrain_raster_count == 0 and left.shared_projection_reuse_count == 1)
    board.state["weather"] = "rain"
    var rainy: Dictionary = left._snapshot_for_state(board.state)
    assert(rainy == Minimap.safe_snapshot(board.state,0))
    assert(left.terrain_texture != texture and left.terrain_raster_count == 2)
    assert(right._snapshot_for_state(board.state) == rainy and right.terrain_texture == left.terrain_texture)
    # Fog perspective must invalidate shared data, even when integer/float
    # values compare equal in a generic dictionary equality.
    board.state["faction"] = 1
    var rival: Dictionary = right._snapshot_for_state(board.state)
    assert(rival == Minimap.safe_snapshot(board.state,1))
    assert(left._snapshot_for_state(board.state) == rival and left.terrain_texture == right.terrain_texture)
    board.state["faction"] = 1.0
    var blank: Dictionary = left._snapshot_for_state(board.state)
    assert(blank["size"] == Vector2i.ZERO and left.terrain_texture == null)
    assert(right._snapshot_for_state(board.state) == blank and right.terrain_texture == null)
    assert(right.shared_projection_reuse_count == 3)
    board.state = original.duplicate(true)
    assert(left._snapshot_for_state(board.state) == canonical)
    assert(right._snapshot_for_state(board.state) == canonical and left.terrain_texture == right.terrain_texture)
    # The second match has identical input but must not adopt resources
    # from the first board. Rebinding must not invalidate the first cache.
    var second = Board.new()
    second.ai_enabled = false
    second.state = original.duplicate(true)
    var first_texture: Texture2D = left.terrain_texture
    var previous: int = right.projection_compute_count
    right.set_board(second)
    assert(right._snapshot_for_state(second.state) == canonical)
    assert(right.terrain_texture != first_texture and right.projection_compute_count == previous+1)
    right.set_board(board)
    assert(right._snapshot_for_state(board.state) == canonical and right.terrain_texture == first_texture)
    assert(right.projection_compute_count == previous+1)
    assert(board.state == original and second.state == original)
    left.free()
    right.free()
    second.free()
    board.free()
    print("PASS shared minimap projection: two native controls, 48 local hits, shared marker/weather/fog updates, typed blank recovery and isolated board lifetime")

# Compare the composed snapshot against independently derived visibility
# and alerts on all supported map sizes, both sides, and terminal review.
func _check_shared_minimap_sight() -> void:
    var checks: int = 0
    var adversaries: int = 0
    for dims in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        for viewer in [0,1]:
            for fog in [false,true]:
                var own: Dictionary = Roles.make_unit("A",viewer,Vector2i(1,1),"line")
                var other: Dictionary = Roles.make_unit("B",viewer,Vector2i(1,2),"line")
                own["vision"] = 1
                other["vision"] = 1
                var enemy_cell: Vector2i = dims-Vector2i(2,3)
                var base: Dictionary = Session.start([own,other,Roles.make_unit("X",1-viewer,enemy_cell,"line")],
                    Scenarios.terrain(0,dims),viewer,fog,true,true,true)
                base["units"][0]["hp"] = 2
                base["units"][1]["hp"] = 3
                for mode in range(3):
                    var state: Dictionary = base.duplicate(true)
                    if mode == 1:
                        state["winner"] = viewer
                    elif mode == 2:
                        state["faction"] = 1-viewer
                    var frozen: Dictionary = state.duplicate(true)
                    var vs_ai: bool = mode == 2
                    var fogged: bool = Review.fog_active(state)
                    var sight: Dictionary = Visibility.sight_snapshot(state,viewer) if fogged else {}
                    var context: Dictionary = Alerts.build_minimap_context(state,viewer,vs_ai)
                    var map: Dictionary = Minimap.safe_snapshot(state,viewer,vs_ai)
                    assert(context["fog"] == fogged)
                    assert(context["visible"] == sight.get("visible",{}) and context["explored"] == sight.get("explored",{}))
                    assert(map["alerts"] == Alerts.build(state,viewer,vs_ai)["markers"] and context["markers"] == map["alerts"])
                    var expected: Array = []
                    for unit in state["units"]:
                        if unit["faction"] == viewer or not fogged or sight["visible"].has(unit["pos"]):
                            expected.append({"pos":unit["pos"],"faction":unit["faction"]})
                    assert(context["units"] == expected and map["units"] == expected)
                    for tile in map["tiles"]:
                        assert(tile["visible"] == (not fogged or sight["visible"].has(tile["pos"])))
                        assert(tile["explored"] == (not fogged or sight["explored"].has(tile["pos"])))
                    assert(state == frozen)
                    checks += 1
                if dims != Vector2i(10,8):
                    continue
                # Conflicting IDs must not create ghost dots or warnings,
                # even when the competing record is dead or hostile.
                for mode in range(4):
                    var state: Dictionary = base.duplicate(true)
                    match mode:
                        0: state["units"][2]["id"] = "A"
                        1:
                            state["units"][2]["id"] = "A"
                            state["units"][2]["hp"] = 0
                        2: state["units"].append(state["units"][0].duplicate(true))
                        3:
                            var invalid: Dictionary = state["units"][0].duplicate(true)
                            invalid["faction"] = str(viewer)
                            state["units"].append(invalid)
                    var frozen: Dictionary = state.duplicate(true)
                    var context: Dictionary = Alerts.build_minimap_context(state,viewer,false)
                    var map: Dictionary = Minimap.safe_snapshot(state,viewer)
                    var expected: Array = [{"pos":Vector2i(1,2),"faction":viewer}]
                    if mode in [2,3] and (not fog or context["visible"].has(enemy_cell)):
                        expected.append({"pos":enemy_cell,"faction":1-viewer})
                    assert(context["units"] == expected and map["units"] == expected)
                    assert(map["alerts"] == Alerts.build(state,viewer,false)["markers"])
                    for marker in map["alerts"]:
                        assert(marker["kind"] != "unit" or marker["id"] == "B")
                    assert(state == frozen)
                    adversaries += 1
    assert(checks == 36 and adversaries == 16)
    print("PASS minimap shared sight: 36 exact fog/alert projections across three map sizes, 16 ambiguous identities denied, active and terminal privacy")
