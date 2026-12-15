extends SceneTree

const Map = preload("res://scripts/ui/StoryCampaignMap.gd")
const Menu = preload("res://scripts/ui/StoryChapterMenu.gd")
const Catalog = preload("res://scripts/core/CampaignScenarioCatalog.gd")
const Chrome = preload("res://scripts/ui/GameUiTheme.gd")
var failures := 0

func _initialize() -> void:
    call_deferred("_run")

func _check(valid: bool, message: String) -> void:
    if not valid:
        push_error(message)
        failures += 1

func _run() -> void:
    var map := Map.new()
    map.theme = Chrome.create_theme()
    var taps := []
    map.chapter_selected.connect(taps.append)
    root.add_child(map)
    var statuses := {}
    for chapter in range(1,51):
        statuses[chapter] = ["completed","available","locked","planned"][(chapter-1)%4]
    for dimensions in [Vector2(360,240),Vector2(599,329),Vector2(600,330),Vector2(690,460)]:
        map.size = dimensions
        await process_frame
        for act in 5:
            map.configure(act,act*10+1,statuses)
            var seen := []
            for slot in range(map._buttons.size()):
                var node: Button = map._buttons[slot]
                var chapter: int = act*10+slot+1
                var mark: String = Map.STATUS_MARK[statuses[chapter]]
                _check(node.text=="%02d\n%s" % [chapter,mark],"explicit status mark")
                _check(not node.disabled and not node.tooltip_text.is_empty(),"locked dossier still readable")
                var rect := node.get_global_rect()
                _check(map.get_global_rect().encloses(rect) and rect.size.x>=48 and rect.size.y>=48,"map bounds")
                for prior in seen:
                    _check(not rect.grow(2).intersects(prior.grow(2)),"overlap at "+str(dimensions))
                seen.append(rect)
                for down in [true,false]:
                    var event := InputEventMouseButton.new()
                    event.position = rect.get_center()
                    event.button_index = MOUSE_BUTTON_LEFT
                    event.pressed = down
                    root.push_input(event,true)
            _check(taps==range(10*act+1,10*act+11),"incorrect dossier")
            taps.clear()
    map.free()
    var menu := Menu.new()
    root.add_child(menu)
    menu.show()
    for frame in 5:
        await process_frame
    for number in [1,14,30,50]:
        menu._dossier.scroll_vertical = 999
        menu.focus_chapter(number)
        for frame in 4:
            await process_frame
        _check(menu._dossier.scroll_vertical==0,"stale dossier position")
        _check(not menu._objective.text.is_empty() and menu._dossier.get_global_rect().encloses(menu._objective.get_global_rect()) and menu._objective.get_index()==1,"objective not first")
    # The locked dossier is still informative; inspect every chapter without
    # modifying saves or bypassing its launch gate.
    for number in range(1,51):
        menu.focus_chapter(number)
        await process_frame
        _check(not menu._objective.text.strip_edges().is_empty(),"missing objective C%02d" % number)
        _check(not menu._briefing.text.strip_edges().is_empty(),"missing briefing C%02d" % number)
        _check(menu._previous.disabled==(number==1) and menu._following.disabled==(number==50),"chapter navigation bounds C%02d" % number)
        _check(not menu._objective.text.contains("estará disponible"),"placeholder C%02d" % number)
        if number >= 14:
            var scenario: Dictionary = Catalog.entry(number)
            _check(menu._objective.text.begins_with(str(scenario.get("objective",""))),"catalog objective C%02d" % number)
        if number >= 30:
            var definition: Dictionary = Catalog.OPERATIONS[number].definition()
            var limit: int = int(definition["limit"])
            _check(limit > 0 and menu._objective.text.contains("Plazo máximo: %d rondas." % limit),"deadline C%02d" % number)
    menu.free()
    await process_frame
    if failures==0:
        print("PASS story map: 200 pointer taps, four layouts, five acts, fresh objective after scrolling")
    quit(int(failures>0))
