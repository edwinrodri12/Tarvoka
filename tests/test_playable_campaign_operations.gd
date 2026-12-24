extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Journey = preload("res://tests/campaign_journey.gd")
const Menu = preload("res://scripts/ui/StoryChapterMenu.gd")
const Ledger = preload("res://scripts/core/CampaignNarrativeLedger.gd")
const Catalog = preload("res://scripts/core/CampaignScenarioCatalog.gd")
const Routes = preload("res://tests/campaign_operation_routes.gd")
const Access = preload("res://scripts/core/CampaignAccess.gd")
const Store = preload("res://scripts/core/CampaignScenarioStore.gd")
const Figures = preload("res://scripts/core/CampaignEnemyFiguresMission.gd")
const Prior = preload("res://tests/test_campaign_enemy_figures.gd")

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    call_deferred("_run")

func _tap(screen: Control, cell: Vector2i) -> void:
    var click := InputEventMouseButton.new()
    click.button_index = MOUSE_BUTTON_LEFT
    click.pressed = true
    click.position = screen.board._center(cell)
    screen.board._gui_input(click)

func _issue(screen: Control, order: String) -> void:
    var rules: Object = screen.mission_rules
    var count: int = screen.mission["history"].size()
    if order.begins_with("task:"):
        var task: Dictionary = rules.spec["tasks"][order.get_slice(":",1)]
        var origin: Vector2i = rules.unit(screen.mission,task["actor"])["pos"]
        _tap(screen,origin)
        if screen.selected != task["actor"]:
            _tap(screen,origin)
        screen.special_button.pressed.emit()
        _tap(screen,task["cell"])
        assert(screen.pending_order == order and screen.confirm.visible,order)
        screen.confirm.pressed.emit()
    elif rules.choice_pending(screen.mission):
        var index: int = rules.spec["choices"].keys().find(order)
        assert(index >= 0 and screen.choices.visible)
        screen.choices.get_child(index).pressed.emit()
    elif order == "end":
        screen.pass_turn.pressed.emit()
    else:
        screen._apply(order)
    assert(screen.mission["history"].size() == count+1,order)

func _run() -> void:
    var terrain_board := preload("res://scripts/ui/CampaignFieldBoard.gd").new()
    terrain_board.view = {"field":{"terrain":[["road","road"]]},"explored":{Vector2i.ZERO:true}}
    assert(terrain_board._road_links(Vector2i.ZERO).is_empty())
    terrain_board.view["explored"][Vector2i.RIGHT] = true
    assert(terrain_board._road_links(Vector2i.ZERO) == [Vector2i.RIGHT])
    terrain_board.free()
    assert(not Access.can_start_scenario(30))
    Journey.through_orders()
    assert(Access.can_start_scenario(29))
    var previous := Figures.begin(true)
    for order in Prior.ROUTE:
        previous = Figures.act(previous,order)["state"]
    assert(Access.remember_scenario(29,previous))
    var viewport := SubViewport.new()
    viewport.size = Vector2i(960,540)
    viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
    root.add_child(viewport)
    for number in range(30,Catalog.LAST_CHAPTER+1):
        assert(Access.can_start_scenario(number))
        var scene: PackedScene = load(Catalog.entry(number)["scene"])
        var screen: Control = scene.instantiate()
        viewport.add_child(screen)
        await process_frame
        await process_frame
        assert(not screen.begin.disabled)
        screen.begin.pressed.emit()
        assert(screen.instructions.visible)
        if number == 49:
            assert(screen.board.biome == "coastal")
        var storage := Store.new(number)
        for order in Routes.ROUTES[number]:
            _issue(screen,order)
            if screen.mission["history"].size() == 2:
                var saved: Dictionary = screen.mission
                screen.queue_free()
                await process_frame
                screen = scene.instantiate()
                viewport.add_child(screen)
                await process_frame
                await process_frame
                screen.begin.pressed.emit()
                assert(screen.mission == saved)
        assert(screen.mission["status"] == "won" and screen.mission == storage.load(storage.archive_path()))
        await process_frame
        await process_frame
        assert(not screen.instructions.visible and screen.briefing_scroll.scroll_vertical == 0)
        assert(screen.status_label.visible and not screen.radio.text.is_empty())
        assert(screen.radio.get_global_rect().end.y <= screen.briefing_scroll.get_global_rect().end.y + 1.0)
        var directory := OS.get_environment("TARVOKA_OPERATION_RENDER_DIR")
        if not directory.is_empty():
            var image: Image = viewport.get_texture().get_image()
            assert(image != null and image.get_size() == viewport.size)
            assert(image.save_png(directory.path_join("c%02d.png" % number)) == OK)
        if number == Catalog.LAST_CHAPTER:
            var dialogue: String = screen.radio.text
            var before_radio: Dictionary = screen.mission.duplicate(true)
            assert(screen.radio_history.toggle.is_visible_in_tree())
            screen.radio_history.toggle.pressed.emit()
            await process_frame
            assert(screen.radio_history.transcript_label.is_visible_in_tree())
            assert(screen.radio_history.transcript_label.text.contains(dialogue))
            assert(screen.mission == before_radio and storage.load(storage.archive_path()) == before_radio)
            screen.radio_history.toggle.pressed.emit()
            print("PASS C50 radio history shows the delivered ending and preserves the archived mission")
        print("PASS scene C%d" % number)
        screen.queue_free()
        await process_frame
    var progress := Access.progress_snapshot()
    assert(progress["completed"] == range(1,51))
    assert(progress["earned"].size() == 23 and progress["earned_profiles"].size() == 9)
    assert(Ledger.snapshot()["completed"] == range(1,51))
    var menu := Menu.new()
    viewport.add_child(menu)
    await process_frame
    var requests := []
    menu.play_chapter_requested.connect(func(number: int): requests.append(number))
    var start := Time.get_ticks_msec()
    for number in [1,10,11,20,21,30,31,40,41,49,50]:
        menu.focus_chapter(number)
        assert(not menu._play.disabled and menu._status.text.contains("COMPLETADO"))
    assert(menu._finished_acts.size() == 5)
    menu._launch_selected()
    assert(requests == [50])
    print("PASS C01-C50 profile, 23 families, 9 profiles, selector sample ms ",Time.get_ticks_msec()-start)
    var final_store := Store.new(50)
    var archived := final_store.load(final_store.archive_path())
    assert(archived["context"] == "armistice")
    assert(Catalog.mission(50).spec["closing"].call(archived).begins_with("Armisticio"))
    assert(Access.scenario_scene(50) == "res://scenes/CampaignChapter50.tscn")
    viewport.queue_free()
    await process_frame
    print("PASS playable operations: consecutive gates, support input, resume and archives")
    quit()
