extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Access = preload("res://scripts/core/CampaignAccess.gd")
const Aid = preload("res://scripts/core/CampaignHumanitarianMission.gd")
const Convoy = preload("res://scripts/core/CampaignMissingConvoyMission.gd")
const Store = preload("res://scripts/core/CampaignScenarioStore.gd")
const Scene = preload("res://scenes/CampaignChapter27.tscn")

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    call_deferred("_run")

static func _earn_c26() -> void:
    var state := Aid.start()
    for order in ["contact:west","escort:G:3:4","end","move:R:5:3","contact:east","truce","move:G:3:5","escort:G:4:4",
            "end","move:G:4:3","escort:G:5:4","end","escort:R:6:4","end","move:G:6:3","escort:G:7:4","end",
            "move:G:7:3","escort:G:8:4","end","move:G:8:3","escort:G:9:4"]:
        var action := Aid.act(state,order)
        assert(action["valid"],order)
        state = action["state"]
    assert(Access.remember_scenario(26,state))

func _tap(screen: Control, cell: Vector2i) -> void:
    var click := InputEventMouseButton.new()
    click.button_index = MOUSE_BUTTON_LEFT
    click.pressed = true
    click.position = screen.board._center(cell)
    screen.board._gui_input(click)

func _support(screen: Control, origin: Vector2i, target: Vector2i, label: String) -> void:
    _tap(screen,origin)
    screen.special_button.pressed.emit()
    _tap(screen,target)
    assert(screen.confirm.visible and screen.confirm.text == label)
    screen.confirm.pressed.emit()

func _run() -> void:
    assert(not Access.can_start_scenario(27))
    _earn_c26()
    var viewport := SubViewport.new()
    viewport.size = Vector2i(960,540)
    viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
    root.add_child(viewport)
    var screen := Scene.instantiate()
    viewport.add_child(screen)
    await process_frame
    await process_frame
    assert(not screen.begin.disabled)
    screen.begin.pressed.emit()
    assert(not screen.board.markers.has(Convoy.DISTRESS))
    for order in ["move:P:5:5","move:C:6:12","move:R:5:11","end","move:P:6:4"]:
        screen._apply(order)
    assert(screen.board.markers.has(Convoy.TRACKS["west"]))
    _support(screen,Vector2i(6,4),Convoy.TRACKS["west"],"INSPECCIONAR")
    for order in ["move:C:9:13","move:R:6:13","end","move:P:10:4"]:
        screen._apply(order)
    _support(screen,Convoy.STATION,Convoy.STATION,"REABASTECER")
    assert(screen.mission["field"]["economy"]["credits"][0] == 0)
    for order in ["move:C:12:12","move:R:9:13","end","move:P:13:6","move:C:15:11","move:R:12:13","end",
            "move:P:14:10","scan:east","move:C:17:9","attack:C:E","move:R:15:13","end","move:R:18:13","end","move:R:19:12"]:
        screen._apply(order)
    assert(screen.board.markers.has(Convoy.DISTRESS))
    await process_frame
    await process_frame
    var directory := OS.get_environment("TARVOKA_C27_RENDER_DIR")
    if not directory.is_empty():
        var image: Image = viewport.get_texture().get_image()
        assert(image != null and image.get_size() == viewport.size)
        assert(image.save_png(directory.path_join("960x540_naval_fog.png")) == OK)
    _support(screen,Vector2i(19,12),Convoy.DISTRESS,"RESCATAR TRIPULACIÓN")
    screen._apply("end")
    screen._apply("move:R:21:13")
    _support(screen,Convoy.HARBOR,Convoy.HARBOR,"ENTREGAR A PUERTO")
    var storage := Store.new(27)
    var outcome: Dictionary = storage.load(storage.archive_path())
    assert(Convoy.completed(outcome) and outcome == screen.mission)
    assert(not "M09" in Access.progress_snapshot()["earned"])
    viewport.queue_free()
    await process_frame
    print("PASS C27 playable: C26 gate, fog markers, finite service, survivor rescue and campaign archive")
    quit()
