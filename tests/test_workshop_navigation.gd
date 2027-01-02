extends SceneTree
# Native end-to-end menu/editor/board integration. Only run with an isolated
# user data directory (the workflow creates a fresh XDG directory).
const MainScene = preload("res://scenes/Main.tscn")
const Maps = preload("res://scripts/community/CommunityMapV1.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Saves = preload("res://scripts/core/SaveStore.gd")
const ID := "00000000-0000-0000-0000-000000000003"

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    if OS.get_environment("TARVOKA_WORKSHOP_NAV_QA")!="1":
        push_error("Isolated Workshop navigation QA environment required")
        quit(2)
        return
    var main = MainScene.instantiate()
    root.add_child(main)
    await process_frame
    await process_frame
    main.board.ai_enabled=false
    var original: Dictionary=main.board.state.duplicate(true)
    var prior := Codec.encode(original)
    assert(not prior.is_empty())
    assert(Saves.save(original,main.board.autosave_path))
    assert(Saves.save(original,Saves.DEFAULT_PATH))
    var manual := FileAccess.get_file_as_string(Saves.DEFAULT_PATH)
    var previous_auto := FileAccess.get_file_as_string(main.board.autosave_path)
    main._show_home_menu()
    assert(main.home_menu.visible)
    # Stage the pilot explicitly. Only the offline editor ships on Android.
    assert(not main.home_menu.primary_buttons["Online"].disabled)
    main.home_menu.primary_buttons["Escaramuza"].pressed.emit()
    var host = load("res://scenes/WorkshopNavigation.tscn").instantiate()
    main.skirmish_setup.mount_map_tool(host)
    await process_frame
    assert(is_instance_valid(host) and host.visible and not main.home_menu.visible)
    assert(not main.main_layout.visible)
    assert(Codec.encode(main.board.state)==prior)
    assert(FileAccess.get_file_as_string(main.board.autosave_path)==previous_auto)
    assert(not host._session.has_session())
    var map := Maps.blank(Vector2i(24,18))
    map["title"]="Workshop navegación QA"
    var raw := Maps.encode(map)
    var digest := raw.sha256_text()
    assert(host._session._downloads.import_download(ID,{"ok":true,"id":ID,"map_id":digest,"document":raw})==digest)
    var screen=host._workshop
    screen._tabs.current_tab=2
    await process_frame
    assert(screen._list.item_count==1)
    screen._select(0)
    screen._copy.pressed.emit()
    await process_frame
    assert(is_instance_valid(host._editor) and host._editor.visible and not screen.visible)
    var editor=host._editor
    assert(editor._editor.document()==map and editor._size_choice.selected==1)
    editor._rename("Copia editada QA")
    editor._ask("back")
    assert(editor._pending=="back")
    editor._confirm.canceled.emit()
    editor._confirm.hide()
    assert(is_instance_valid(host._editor) and editor._pending.is_empty())
    editor._save()
    assert(editor._library.list_documents().size()==2)
    editor._ask("back")
    await process_frame
    await process_frame
    assert(not is_instance_valid(host._editor) and screen.visible)
    assert(host._session.offline_map(digest)==map)
    assert(screen._draft_choice.item_count==2)

    # Regression: switching from a populated offline cache with a filter
    # must never render local records using the own-submission schema.
    screen._search.text="navegación"
    screen._search.text_changed.emit("navegación")
    assert(screen._list.item_count==1)
    screen._tabs.current_tab=1
    await process_frame
    assert(screen._search.text.is_empty() and screen._list.item_count==0)
    assert(screen._rows.is_empty() and screen._selected.is_empty())
    screen._tabs.current_tab=2
    await process_frame
    assert(screen._list.item_count==1 and screen._rows.size()==1)

    # A downloaded map must not replace the active battle before explicit
    # confirmation, even when the requested starting side is different.
    screen._select(0)
    screen._starter.select(1)
    screen._play.pressed.emit()
    assert(not main._pending_local_map.is_empty())
    assert(Codec.encode(main.board.state)==prior)
    assert(FileAccess.get_file_as_string(main.board.autosave_path)==previous_auto)
    main.new_game_dialog.hide()
    main.new_game_dialog.canceled.emit()
    assert(main._pending_local_map.is_empty())
    main._confirm_local_map()
    assert(Codec.encode(main.board.state)==prior)
    screen._play.pressed.emit()
    main.new_game_dialog.hide()
    main._confirm_local_map()
    await process_frame
    assert(not is_instance_valid(host) and main.main_layout.visible)
    assert(main.board.map_dimensions()==Vector2i(24,18))
    assert(int(main.board.state["faction"])==1)
    assert(main.board.state["terrain"]==map["terrain"])
    assert(main.board.state["units"].size()==map["units"].size())
    assert(FileAccess.get_file_as_string(Saves.DEFAULT_PATH)==manual)
    assert(not FileAccess.file_exists(main.board.autosave_path+".bak"))
    assert(Saves.load(main.board.autosave_path)==main.board.state)
    main.board.finish_turn()
    assert(int(main.board.state["faction"])==0)
    assert(Saves.load(main.board.autosave_path)==main.board.state)
    var before_invalid := Codec.encode(main.board.state)
    assert(not main.board.begin_custom_map({}))
    assert(Codec.encode(main.board.state)==before_invalid)

    # Local-only player can create and launch an authored map with no
    # network account or downloaded file.
    main._show_home_menu()
    main.home_menu.primary_buttons["Escaramuza"].pressed.emit()
    main.skirmish_setup.editor_button.pressed.emit()
    await process_frame
    editor=main.skirmish_setup.map_editor
    assert(is_instance_valid(editor))
    editor.start_random(Vector2i(16,12),"temperate")
    editor._play()
    assert(not main._pending_local_map.is_empty())
    main._confirm_local_map()
    await process_frame
    assert(main.board.map_dimensions()==Vector2i(16,12) and main.main_layout.visible)
    assert(FileAccess.get_file_as_string(Saves.DEFAULT_PATH)==manual)
    assert(Saves.load(main.board.autosave_path)==main.board.state)
    main.queue_free()
    await process_frame
    print("PASS Workshop navigation: real menu, editor copies, cancellation, playable board and save isolation")
    quit(0)
