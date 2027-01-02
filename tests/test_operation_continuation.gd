extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Catalog = preload("res://scripts/core/CampaignScenarioCatalog.gd")
const Store = preload("res://scripts/core/CampaignScenarioStore.gd")
const Profile = preload("res://tests/helpers/ExternalQaProfile.gd")
const Routes = preload("res://tests/campaign_operation_routes.gd")

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    call_deferred("_run")

func _settle() -> void:
    for frame in 5:
        await process_frame

func _run() -> void:
    var slots := []
    for number in range(30,51):
        var storage := Store.new(number)
        slots.append_array([storage.current_path(),storage.archive_path()])
    if not Profile.begin(slots):
        push_error("Requires an isolated external QA profile")
        quit(1)
        return
    root.content_scale_size = Vector2i(960,540)
    root.size = Vector2i(960,540)
    var records := {}
    # Use authored routes and codecs. Only four chapter slots are needed.
    for number in range(30,51):
        var rules := Catalog.mission(number)
        var state: Dictionary = rules.begin(records)
        if number == 31:
            assert(Store.new(31).save(state))
        for order in Routes.ROUTES[number]:
            state = rules.act(state,order)["state"]
        assert(rules.completed(state))
        records[number] = rules.narrative_record(state)
        if number in [30,49,50]:
            assert(Store.new(number).save(state))
    var first := Store.new(30)
    var next := Store.new(31)
    var prior_next := FileAccess.get_file_as_bytes(next.current_path())
    var prior_win := first.load()
    var obstruction := ProjectSettings.globalize_path(first.archive_path()+".tmp")
    assert(DirAccess.make_dir_absolute(obstruction)==OK)
    assert(change_scene_to_file(Catalog.entry(30).scene)==OK)
    await _settle()
    var screen := current_scene
    assert(screen.chapter == 30 and not screen.next_chapter.visible)
    screen.begin.pressed.emit()
    assert(screen.mission==prior_win and first.load(first.archive_path()).is_empty())
    assert(screen.next_chapter.text=="REINTENTAR ARCHIVO")
    screen.next_chapter.pressed.emit()
    await _settle()
    assert(current_scene==screen and first.load()==prior_win and not screen.notice.text.is_empty())
    assert(DirAccess.remove_absolute(obstruction)==OK)
    screen.next_chapter.pressed.emit()
    screen.next_chapter.pressed.emit()
    await _settle()
    assert(current_scene==screen and first.load(first.archive_path())==prior_win)
    assert(screen.next_chapter.text.contains("31") and screen.notice.text.is_empty())
    var target: Rect2 = screen.next_chapter.get_global_rect()
    assert(target.size.y>=48 and screen.get_global_rect().encloses(target))
    assert(not target.intersects(screen.restart.get_global_rect()))
    screen.restart.pressed.emit()
    await _settle()
    assert(screen.restart_dialog.visible)
    screen.next_chapter.pressed.emit()
    assert(not screen._departing)
    screen.restart_dialog.get_cancel_button().pressed.emit()
    await _settle()
    assert(current_scene==screen and first.load()==prior_win)
    # A stale button cannot cross a lost archive even if the next slot exists.
    assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(first.archive_path()))==OK)
    screen.next_chapter.pressed.emit()
    await _settle()
    assert(current_scene==screen and screen.next_chapter.text=="REINTENTAR ARCHIVO")
    screen.next_chapter.pressed.emit()
    await _settle()
    for down in [true,false]:
        var click := InputEventMouseButton.new()
        click.button_index = MOUSE_BUTTON_LEFT
        click.position = screen.next_chapter.get_global_rect().get_center()
        click.pressed = down
        root.push_input(click,true)
    assert(screen._departing)
    screen.next_chapter.pressed.emit()
    screen.return_button.pressed.emit()
    screen.restart_dialog.confirmed.emit()
    await _settle()
    screen = current_scene
    # Coming from the previous chapter, the saved mission goes on by itself.
    assert(screen.chapter==31 and screen.mission.get("status")=="active")
    assert(first.load()==prior_win and first.load(first.archive_path())==prior_win)
    assert(FileAccess.get_file_as_bytes(next.current_path())==prior_next)
    assert(not screen.next_chapter.visible and screen.mission.status=="active")
    for turn in range(screen.mission_rules.spec.limit+1):
        if screen.mission.status!="active":
            break
        screen._apply("end")
    assert(screen.mission.status=="lost" and not screen.next_chapter.visible)
    screen.next_chapter.pressed.emit()
    await _settle()
    assert(current_scene==screen and not screen._departing)
    assert(change_scene_to_file(Catalog.entry(49).scene)==OK)
    await _settle()
    screen = current_scene
    screen.begin.pressed.emit()
    assert(screen.next_chapter.text.contains("50"))
    screen.next_chapter.pressed.emit()
    await _settle()
    screen = current_scene
    assert(screen.chapter==50 and screen.mission.get("status")=="won" and not screen.next_chapter.visible)
    # Won some other day, the end of the story is offered and not imposed.
    assert(screen.finale_button.visible and screen.shell.interlude==null and screen._last_look.is_stopped())
    assert(screen.return_button.visible and screen.restart.visible and screen.radio.visible)
    screen.next_chapter.pressed.emit()
    await _settle()
    assert(current_scene==screen and not screen._departing)
    assert(Profile.finish())
    print("PASS C30–50 continuation: blocked archive, retry, dialog, stale click, duplicate navigation, intact resume, loss and epilogue")
    quit(0)
