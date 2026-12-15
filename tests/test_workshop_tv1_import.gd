extends SceneTree
const TV1 = preload("res://scripts/online/WorkshopTV1ImportV1.gd")
const Code = preload("res://scripts/ui/SkirmishMapCode.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Preview = preload("res://scripts/ui/BattlefieldPreview.gd")
const Biome = preload("res://scripts/ui/WinterBattleBiome.gd")
const Maps = preload("res://scripts/online/CommunityMapV1.gd")
const Scene = preload("res://scenes/CommunityMapEditorPrototype.tscn")
const Store = preload("res://scripts/online/CommunityMapDraftStoreV1.gd")

func _initialize() -> void:
    create_timer(90.0).timeout.connect(func(): push_error("TV1 QA watchdog"); quit(2))
    call_deferred("_run")

func _run() -> void:
    var count:=0
    for size_id in range(Preview.SIZES.size()):
        var size: Vector2i=Preview.SIZES[size_id]
        for biome in range(Biome.CHOICES.size()):
            for scenario in range(Scenarios.RANDOM_SCENARIO_ID+1):
                var seeds: Array=[1,17,235789,500000,999998,999999] if scenario==Scenarios.RANDOM_SCENARIO_ID else [0]
                for seed in seeds:
                    var code:=Code.encode(scenario,size_id,biome,seed)
                    assert(not code.is_empty())
                    var draft:=TV1.make_draft(code)
                    assert(Maps.validate(draft))
                    var expected: Array=Scenarios.seeded_terrain(seed,size) if scenario==Scenarios.RANDOM_SCENARIO_ID else Scenarios.terrain(scenario,size)
                    assert(draft["terrain"]==expected)
                    assert(draft==TV1.make_draft(" "+code.to_lower()+" "))
                    assert(draft["units"].size()==2 and draft["fog"]==true)
                    assert(not Maps.start_battle(draft,0).is_empty() and not Maps.start_battle(draft,1).is_empty())
                    var last: String=code.right(1)
                    var bad: String=code.left(-1)+("0" if last!="0" else "1")
                    assert(TV1.make_draft(bad).is_empty())
                    count+=1
    assert(count==180)
    var random_code:="TV1-425-235789-B392A11A"
    var coast:="TV1-311-000000-CD14EC4F"
    assert(not TV1.make_draft(random_code).is_empty() and not TV1.make_draft(coast).is_empty())
    assert(TV1.make_draft("TV1-999-000000-00000000").is_empty())
    assert(TV1.make_draft("res://project.godot").is_empty())
    var folder: String="user://tv1_qa_"+str(OS.get_process_id())+"_"+str(Time.get_ticks_usec())
    var library=Store.new(folder)
    var screen=Scene.instantiate()
    assert(screen.bind_library(library))
    root.add_child(screen)
    await process_frame
    var before: Dictionary=screen._editor.document()
    screen._tv1_code.text="wrong"
    screen._ask_tv1()
    assert(screen._pending.is_empty() and screen._editor.document()==before)
    screen._tv1_code.text=random_code
    screen._ask_tv1()
    assert(screen._pending=="tv1" and screen._editor.document()==before)
    screen._confirm.canceled.emit()
    screen._confirm.hide()
    assert(screen._pending_import.is_empty() and screen._editor.document()==before)
    screen._tv1_code.text=random_code
    screen._ask_tv1()
    screen._tv1_code.text=coast
    screen._confirm.confirmed.emit()
    screen._confirm.hide()
    assert(screen._editor.document()==TV1.make_draft(random_code))
    assert(screen._size_choice.selected==2 and screen._last_saved.is_empty())
    assert(library.list_documents().is_empty())
    screen._save()
    assert(library.list_documents().size()==1)
    screen._tv1_code.text=coast
    screen._ask_tv1()
    screen._confirm.confirmed.emit()
    screen._confirm.hide()
    assert(screen._size_choice.selected==1 and screen._editor.document()==TV1.make_draft(coast))
    assert(library.list_documents().size()==1)
    var id: String=library.list_documents()[0]["id"]
    assert(library.load_document(id)==TV1.make_draft(random_code))
    screen.queue_free()
    await process_frame
    assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(folder.path_join(id+".json")))==OK)
    assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(folder))==OK)
    print("PASS Workshop TV1: 180 terrain round trips, both seats, tampering, confirmation and immutable draft")
    quit(0)
