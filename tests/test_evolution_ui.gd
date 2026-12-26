extends SceneTree
const Profile = preload("res://tests/helpers/ExternalQaProfile.gd")
const Slots = preload("res://scripts/ui/SavedMatchesMenu.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")

func _initialize()->void:
    call_deferred("_run")

func _button(menu:Node,needle:String)->Button:
    for child in menu.find_children("*","Button",true,false):
        if child.is_visible_in_tree() and child.text.begins_with(needle) and not child.disabled:
            return child
    return null

func _run()->void:
    if not Profile.begin([Slots.AUTO_PATH,Slots.MANUAL_PATH,"user://tarvoka_display_preferences_v1.cfg"]):
        quit(2)
        return
    assert(change_scene_to_file("res://scenes/Main.tscn")==OK)
    for i in range(6):
        await process_frame
    var app=current_scene
    var audio=app.get_node("AudioBridge").director
    var setup=app.skirmish_setup
    var board=app.board
    var menu=app.command_menu
    app.home_menu.primary_buttons["Escaramuza"].pressed.emit()
    setup.apply_defaults()
    setup.set_factions({"0":"confederacion_solar","1":"union_verde"})
    # On by default in every kind of match (24-dic); the player can still take it off.
    assert(setup.evolution_toggle.visible and setup.options().evolution)
    setup.select_army(setup.Conquest.ROSTER_ID)
    setup._changed(true)
    assert(setup.evolution_toggle.visible and setup.options().evolution)
    setup.select_format("2v2")
    setup._changed(true)
    assert(setup.options().evolution and setup.power_preview.text.count("  —  ")==4)
    setup.select_format("")
    setup.apply_defaults()
    setup.set_factions({"0":"confederacion_solar","1":"union_verde"})
    setup.evolution_toggle.button_pressed=false
    assert(not setup.options().has("evolution"))
    setup.evolution_toggle.button_pressed=true
    assert(setup.power_preview.text.contains("Tesoro del alba") and setup.options().evolution)
    setup.start_button.pressed.emit()
    app.new_game_dialog.hide()
    app.new_game_dialog.confirmed.emit()
    await process_frame
    assert(board.state.economy.facility_progression)
    board.state.economy.turn=4
    board.state.erase("opening")
    app._open_command_menu()
    _button(menu,"✦  EVOLUCIÓN").pressed.emit()
    await process_frame
    assert(menu.tabs.current_tab==4)
    var before:Dictionary=board.state.duplicate(true)
    var first:Button=_button(menu,"Mejorar a II")
    first.pressed.emit()
    _button(menu,"Cancelar").pressed.emit()
    assert(before==board.state)
    first.pressed.emit()
    var stale:Button=_button(menu,"Confirmar")
    menu.tabs.current_tab=0
    menu.tabs.current_tab=4
    stale.pressed.emit()
    assert(before==board.state)
    first.pressed.emit()
    stale.pressed.emit()
    var money:int=board.state.economy.credits[0]
    assert(money<before.economy.credits[0])
    stale.pressed.emit()
    assert(money==board.state.economy.credits[0])
    for dims in [Vector2i(960,540),Vector2i(1280,720)]:
        root.content_scale_size=dims
        root.size=dims
        await process_frame
        await process_frame
        var scroll:ScrollContainer=menu.tabs.get_current_tab_control()
        scroll.scroll_vertical=0
        assert(menu.evolution_body.size.x<=scroll.size.x)
        if DisplayServer.get_name()!="headless" and OS.has_environment("TARVOKA_EVOLUTION_CAPTURE"):
            await create_timer(0.3).timeout
            assert(root.get_texture().get_image().save_png(OS.get_environment("TARVOKA_EVOLUTION_CAPTURE").path_join("evolution-%d.png"%dims.x))==OK)
    _button(menu,"ACTIVAR").pressed.emit()
    _button(menu,"Confirmar").pressed.emit()
    await process_frame
    assert(not menu.visible and board.get_node_or_null("CommanderFlash")!=null)
    await process_frame
    assert(audio.active_track=="poder_confederacion_solar")
    audio.finish_power()
    assert(audio.active_track=="confederacion_solar")
    assert(board.state.economy.credits[0]>=money+300)
    assert(Codec.decode(FileAccess.get_file_as_string(Slots.AUTO_PATH))==board.state)
    board.new_game()
    app._open_command_menu()
    assert(menu.tabs.get_tab_count()==4 and not is_instance_valid(menu.evolution_body))
    app.queue_free()
    await process_frame
    assert(Profile.finish())
    print("PASS evolution UI: on by default, optional, both powers preview, cancel, stale/double tap, two widths, activation, power music and return, autosave, legacy")
    quit()
