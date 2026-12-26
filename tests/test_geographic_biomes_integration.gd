extends SceneTree

const Geo = preload("res://scripts/core/Scenarios.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Biomes = preload("res://scripts/ui/WinterBattleBiome.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const MapCode = preload("res://scripts/ui/SkirmishMapCode.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    assert(Biomes.CHOICES.slice(0,6)==["temperate","winter","canyon","coastal","desert","urban"])
    assert(Biomes.CHOICES.size()==9)
    assert(MapCode.encode(4,2,5,235789)=="TV1-425-235789-B392A11A")
    var variants := 0
    for biome in Biomes.CHOICES:
        for dims: Vector2i in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
            for seed in [1,7341,999999]:
                var map: Array = Geo.geographic_terrain(seed,dims,biome)
                assert(Rules.valid_terrain(map) and Rules.map_size(map)==dims)
                assert(map==Geo.geographic_terrain(seed,dims,biome))
                for y in range(dims.y):
                    for x in range(dims.x/2):
                        assert(map[y][x]==map[y][dims.x-1-x])
                var reach: Dictionary=Geo._geo_reachable_land(map,Vector2i(1,Geo.scale_y(2,dims)))
                for y in range(dims.y):
                    for x in range(dims.x):
                        assert((map[y][x]!="water")==reach.has(Vector2i(x,y)))
                for cell: Vector2i in Geo._large_anchor_cells(dims):
                    assert(map[cell.y][cell.x]!="water")
                variants+=1
    assert(variants==81)

    var main: Control = load("res://scenes/Main.tscn").instantiate()
    root.add_child(main)
    await process_frame
    var board: Control=main.board
    board.ai_enabled=false
    board.autosave_enabled=false
    var initial: Dictionary=board.state.duplicate(true)
    main.home_menu.primary_buttons["Escaramuza"].pressed.emit()
    var setup: Control=main.skirmish_setup
    setup.apply_defaults()
    setup.objective_picker.select(1)
    setup._changed(true)
    setup.scenario_picker.select(Geo.GEOGRAPHIC_SCENARIO_ID)
    setup.biome_picker.select(Biomes.CHOICES.find(Biomes.ARCHIPELAGO))
    setup._select_size(2)
    setup.seed_picker.value=7341
    setup._changed(true)
    var preview: Array=setup.map_preview.preview_map.duplicate(true)
    assert(preview==Geo.geographic_terrain(7341,Vector2i(40,30),Biomes.ARCHIPELAGO))
    assert(setup.seed_picker.editable and board.state==initial)
    setup.start_button.pressed.emit()
    assert(board.state==initial)
    main.new_game_dialog.confirmed.emit()
    assert(board.state["terrain"]==preview and board.state["map_seed"]==7341)
    assert(board.state[Geo.GEOGRAPHY_FIELD]==1)
    assert(board.state[Biomes.FIELD]==Biomes.ARCHIPELAGO)
    assert(Geo.scenario_for_state(board.state)==Geo.GEOGRAPHIC_SCENARIO_ID)
    var saved: String=Codec.encode(board.state)
    assert(not saved.is_empty() and Codec.decode(saved)==board.state)
    var bogus: Dictionary=board.state.duplicate(true)
    bogus[Geo.GEOGRAPHY_FIELD]=2
    assert(Codec.encode(bogus).is_empty())
    bogus=board.state.duplicate(true)
    bogus.erase(Geo.GEOGRAPHY_FIELD)
    assert(Codec.encode(bogus).is_empty())
    bogus=board.state.duplicate(true)
    bogus["terrain"][0][1]="mountain" if bogus["terrain"][0][1]!="mountain" else "plain"
    assert(Codec.encode(bogus).is_empty())
    if DisplayServer.get_name()!="headless":
        for biome in [Biomes.TROPICAL,Biomes.WETLAND,Biomes.ARCHIPELAGO]:
            board.new_game(Geo.GEOGRAPHIC_SCENARIO_ID,true,false,false,true,true,false,0,7341,
                Vector2i(24,18),{},"clear",false,biome)
            var unchanged: Dictionary=board.state.duplicate(true)
            var map3d: Node3D=Terrain.build(board.state,"",0,false,false,false,false,false,true)
            assert(map3d.get_meta("visual_biome")==biome and map3d.get_meta("board_size")==Vector2i(24,18))
            var plants:=map3d.get_node_or_null("BosqueInstanciado3D") as MultiMeshInstance3D
            assert(plants!=null and plants.get_meta("biome_vegetation")==biome)
            assert(plants.multimesh.instance_count>0)
            assert(board.state==unchanged and Codec.decode(Codec.encode(unchanged))==unchanged)
            map3d.free()
    main.free()
    print("PASS geographic biomes: 81 deterministic maps, connected mirror anchors, TV1 legacy, real preview/start and save parity")
    quit(0)
