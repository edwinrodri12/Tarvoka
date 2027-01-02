extends SceneTree

const Profile = preload("res://tests/helpers/ExternalQaProfile.gd")
const Slots = preload("res://scripts/ui/SavedMatchesMenu.gd")
const Maps = preload("res://scripts/community/CommunityMapV1.gd")
const Victory = preload("res://scripts/community/CommunityMapVictory.gd")
const PlayerMap = preload("res://scripts/community/PlayerMap.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")

func _initialize() -> void:
    call_deferred("_run")

func _check(data: Dictionary, expected: String) -> void:
    for starter in [0,1]:
        var battle := Maps.start_battle(data,starter)
        assert(not battle.is_empty())
        var initial := Codec.encode(battle)
        var warning := Victory.warning(battle)
        assert(warning.is_empty() if expected.is_empty() else expected in warning)
        assert(initial == Codec.encode(battle))

func _run() -> void:
    var map := Maps.blank(Vector2i(10,8))
    _check(map,"")
    map.units[0].role = "logistics"
    map.units[1].role = "uav_recon"
    _check(map,"combate")
    map.units[0].role = "line"
    _check(map,"atacar")
    map.units[0].role = "mobile_aa"
    _check(map,"") # Only one side can eliminate all opponents.
    map.units[1].role = "line"
    map.units[0].role = "fpv"
    _check(map,"") # One-way action can remove its own platform.
    map.units[0].role = "line"
    for row in map.terrain:
        row[5] = "water"
    _check(map,"rutas")
    map.units[0].role = "artillery"
    _check(map,"") # Range two spans a one-cell river.
    map.units[0].role = "line"
    map.terrain[2][5] = "mountain"
    _check(map,"") # Only a narrow pass, still legal.
    map.terrain[2][5] = "water"
    map.units.append({"seat":0,"role":"attack_heli","x":0,"y":0})
    _check(map,"") # Shared cell, distinct traversal domains.
    map.units.pop_back()
    var river := map.duplicate(true)
    map = Maps.blank(Vector2i(10,8))
    for unit in map.units:
        unit.role = "patrol"
        map.terrain[unit.y][unit.x] = "water"
    _check(map,"rutas")
    for x in range(10):
        map.terrain[0][x] = "water"
    for y in range(8):
        map.terrain[y][9] = "water"
    _check(map,"")
    map = Maps.blank(Vector2i(10,8))
    for row in map.terrain:
        row.fill("water")
    map.terrain[0][0] = "plain"
    map.terrain[0][1] = "plain"
    map.units[1].x=1
    map.units[1].y=0
    for unit in map.units:
        unit.role="artillery"
    _check(map,"alcance") # Too close and nowhere to retreat.
    map = Maps.blank(Vector2i(40,30))
    for i in range(1,127):
        map.units.append({"seat":i%2,"role":"line","x":i%40,"y":int(i/40.0)})
    _check(map,"")
    print("PASS editor advisory: noncombat, domains, islands, bridge, minimum range, air stack, one-way actions and 128 units")

    if not Profile.begin([Slots.AUTO_PATH,Slots.MANUAL_PATH,"user://tarvoka_display_preferences_v1.cfg"]):
        quit(2)
        return
    var main = load("res://scenes/Main.tscn").instantiate()
    root.content_scale_size=Vector2i(960,540)
    root.size=Vector2i(960,540)
    root.add_child(main)
    await process_frame
    var prior := Codec.encode(main.board.state)
    var auto := FileAccess.get_file_as_bytes(Slots.AUTO_PATH)
    main.home_menu.primary_buttons["Escaramuza"].pressed.emit()
    main.skirmish_setup.editor_button.pressed.emit()
    var editor = main.skirmish_setup.map_editor
    assert(editor._begin_map(PlayerMap.from_classic(river),""))
    assert(PlayerMap.advice(editor.editor.data).any(func(text): return text.begins_with("Sin victoria posible")))
    editor.play_button.pressed.emit()
    assert(not main._pending_local_map.is_empty())
    assert("Sin victoria posible" in main.new_game_dialog.dialog_text)
    if DisplayServer.get_name() != "headless":
        await process_frame
        await process_frame
        var dialog: Window = main.new_game_dialog
        assert(dialog.visible and Rect2i(Vector2i.ZERO,root.size).encloses(Rect2i(dialog.position,dialog.size)))
        await RenderingServer.frame_post_draw
        var output := ProjectSettings.globalize_path("res://build/qa")
        DirAccess.make_dir_recursive_absolute(output)
        assert(root.get_texture().get_image().save_png(output.path_join("editor-victory-warning.png"))==OK)
    main.new_game_dialog.hide()
    main.new_game_dialog.canceled.emit()
    assert(main._pending_local_map.is_empty() and Codec.encode(main.board.state)==prior)
    assert(FileAccess.get_file_as_bytes(Slots.AUTO_PATH)==auto)
    editor.choose_tool(editor.Tool.GROUND)
    editor.ground = "road"
    editor._stroke_began(Vector2i(5,2))
    editor._stroke_ended()
    assert(editor.victory_warning().is_empty())
    editor.play_button.pressed.emit()
    assert(not main._pending_local_map.is_empty())
    assert(not "Sin victoria posible" in main.new_game_dialog.dialog_text)
    main.new_game_dialog.hide()
    main.new_game_dialog.canceled.emit()
    main.queue_free()
    await process_frame
    print("PASS local editor notice: visible in start confirmation, optional, canceled without save, cleared after terrain repair")
    quit(0 if Profile.finish() else 1)
