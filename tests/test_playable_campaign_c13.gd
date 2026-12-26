extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Access = preload("res://scripts/core/CampaignAccess.gd")
const Refine = preload("res://scripts/core/CampaignRefineryMission.gd")
const Valley = preload("res://scripts/core/CampaignValleyMission.gd")
const Store = preload("res://scripts/core/CampaignRefineryStore.gd")
const Ledger = preload("res://scripts/core/CampaignNarrativeLedger.gd")
const Scene = preload("res://scenes/CampaignChapter13.tscn")

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    call_deferred("_run")

static func _earn_c12() -> void:
    var state: Dictionary = Valley.begin(true)
    for order in ["move:V:4:5","end","attack:V:S","end","attack:V:S","attack:G1:N","end",
            "attack:G1:N","end","attack:G2:P","end","end"]:
        var result: Dictionary = Valley.act(state,order)
        assert(result["valid"],order)
        state = result["state"]
    assert(Access.remember_c12(state))

func _open(parent: Node) -> Control:
    var screen := Scene.instantiate()
    parent.add_child(screen)
    await process_frame
    await process_frame
    return screen

func _tap(screen: Control, cell: Vector2i) -> void:
    var click := InputEventMouseButton.new()
    click.button_index = MOUSE_BUTTON_LEFT
    click.pressed = true
    click.position = screen.board._center(cell)
    screen.board._gui_input(click)

func _run() -> void:
    var viewport := SubViewport.new()
    viewport.size = Vector2i(960,540)
    viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
    root.add_child(viewport)
    var screen := await _open(viewport)
    assert(screen.begin.disabled)
    screen.queue_free()
    await process_frame
    _earn_c12()
    screen = await _open(viewport)
    assert(not screen.begin.disabled)
    screen.begin.pressed.emit()
    _tap(screen,Vector2i(2,3))
    screen.special_button.pressed.emit()
    _tap(screen,Refine.WORKSHOP)
    assert(screen.confirm.visible and screen.confirm.text == "FABRICAR TANQUE")
    screen.confirm.pressed.emit()
    _tap(screen,Refine.CONSOLE)
    screen.confirm.pressed.emit()
    screen.special_button.pressed.emit()
    _tap(screen,Refine.CONSOLE)
    assert(screen.confirm.visible and screen.confirm.text == "ACTIVAR DEFENSA")
    screen.confirm.pressed.emit()
    assert(screen.mission["air_defense"])
    for order in ["move:G:5:4","end","move:N1:6:4","attack:N1:N","end","move:N1:7:3",
            "attack:N1:N","move:G:6:4","end","end"]:
        screen._apply(order)
    assert(screen.status_label.text.contains("TANQUE") and Store.load(Access.C13_ARCHIVE) == screen.mission)
    assert(Access.progress_snapshot()["earned_profiles"] == ["G08","G09"])
    assert(Ledger.snapshot()["chapters"][13]["decision"] == {"field_supply":false})
    await process_frame
    await process_frame
    var directory := OS.get_environment("TARVOKA_C13_RENDER_DIR")
    if not directory.is_empty():
        var image: Image = viewport.get_texture().get_image()
        assert(image != null and image.get_size() == viewport.size)
        assert(image.save_png(directory.path_join("960x540_refinery.png")) == OK)
    viewport.queue_free()
    await process_frame
    print("PASS C13 playable: C12 gate, factory and defense controls, air raid, refinery and G09 profile")
    quit()
