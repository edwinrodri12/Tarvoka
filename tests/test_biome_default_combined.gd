extends SceneTree

const Biomes = preload("res://scripts/ui/WinterBattleBiome.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var main: Control = load("res://scenes/Main.tscn").instantiate()
    root.add_child(main)
    await process_frame
    main.board.autosave_enabled = false
    main.board.ai_enabled = false
    main._default_live_3d = true # Same startup policy as exported Android.
    for scenario in [0, 3, Scenarios.RANDOM_SCENARIO_ID]:
        for biome in Biomes.CHOICES:
            var index: int = Biomes.CHOICES.find(biome)
            main.scenario_picker.select(scenario)
            main.biome_picker.select(index)
            main.map_seed_picker.value = 7341
            main._confirm_new_game()
            for i in range(3):
                await process_frame
            var viewer = main.battle_3d_view
            assert(is_instance_valid(viewer) and viewer.visible)
            assert(viewer._scene.get_meta("visual_biome")==biome)
            assert(not main.board.state.has(Scenarios.GEOGRAPHY_FIELD))
            viewer.close_view()

    # Water geometry may be shared, but animation must not leak between
    # simultaneous battles or pollute the packed immutable sector.
    main.scenario_picker.select(3)
    main.biome_picker.select(Biomes.CHOICES.find(Biomes.COASTAL))
    main._confirm_new_game()
    var state: Dictionary = main.board.state.duplicate(true)
    Terrain.clear_chunk_cache()
    var first: Node3D = Terrain.build(state,"",0,false,false,false,false,false,true)
    var second: Node3D = Terrain.build(state,"",0,false,false,false,false,false,true)
    var a: StandardMaterial3D = first.get_meta("water_material_v40")
    var b: StandardMaterial3D = second.get_meta("water_material_v40")
    assert(a!=b and Terrain.chunk_cache_hits>0)
    a.uv1_offset = Vector3(0.25,0.5,0)
    assert(b.uv1_offset==Vector3.ZERO)
    for board in [first,second]:
        var material: StandardMaterial3D = board.get_meta("water_material_v40")
        var water: Array[Node] = board.find_children("AguaVisible","MeshInstance3D",true,false)
        assert(not water.is_empty())
        for tile in water:
            assert(tile.material_override==material)
        board.free()
    assert(main.board.state==state)
    main.free()
    print("PASS default biomes: 27 ordinary Android starts; cached water remains private to each match")
    quit(0)
