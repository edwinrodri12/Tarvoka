extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

# Run in a fresh process over the disposable profile produced by
# test_playable_campaign_operations.gd. See tools/qa_campaign_continuous.py.
const Profile = preload("res://tests/helpers/ExternalQaProfile.gd")
const Access = preload("res://scripts/core/CampaignAccess.gd")
const Ledger = preload("res://scripts/core/CampaignNarrativeLedger.gd")
const Store = preload("res://scripts/core/CampaignScenarioStore.gd")
const Menu = preload("res://scripts/ui/StoryChapterMenu.gd")

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    call_deferred("_run")

func _run() -> void:
    if not Profile.begin([]):
        quit(2)
        return
    var progress := Access.progress_snapshot()
    assert(progress["completed"] == range(1,51))
    assert(progress["earned"].size() == 23 and progress["earned_profiles"].size() == 9)
    for number in [24,50]:
        var storage := Store.new(number)
        var state: Dictionary = storage.load(storage.archive_path())
        if number == 24:
            assert(state["status"] == "lost")
        else:
            assert(state["status"] == "won" and state["context"] == "armistice")

    var start := Time.get_ticks_usec()
    var history := Ledger.snapshot()
    var cold := Time.get_ticks_usec()-start
    assert(history["completed"] == range(1,51))
    for chapter in range(1,51):
        assert(history["chapters"][chapter]["source"] == "archive")
    var original: Dictionary = history.duplicate(true)
    history["chapters"][1]["flags"].clear()
    history["chapters"][50]["decision"].clear()
    start = Time.get_ticks_usec()
    var again := Ledger.snapshot()
    print("Ledger 50 chapters, cold/warm us ",cold,"/",Time.get_ticks_usec()-start)
    assert(again == original)
    assert(Ledger.snapshot(24)["completed"] == range(1,25))

    var menu := Menu.new()
    root.add_child(menu)
    menu.show()
    await process_frame
    assert(menu.selected_chapter == 50 and not menu._play.disabled)
    var requested := []
    menu.play_chapter_requested.connect(func(chapter: int): requested.append(chapter))
    for chapter in range(1,51):
        menu.focus_chapter(chapter)
        assert(not menu._play.disabled and menu._status.text.contains("COMPLETADO"))
        menu._play.pressed.emit()
        if chapter == 1:
            assert(requested.is_empty() and menu._mission_briefing.visible)
            menu._mission_briefing._deploy()
    assert(requested == range(1,51))
    menu.queue_free()
    await process_frame
    var explicit := Menu.new()
    root.add_child(explicit)
    explicit.focus_chapter(24)
    explicit.show()
    await process_frame
    assert(explicit.selected_chapter == 24)
    explicit.queue_free()
    await process_frame
    assert(Profile.finish())
    print("PASS campaign cold restart C01-C50, C24 loss, C50 armistice, 50 selector requests")
    quit()
