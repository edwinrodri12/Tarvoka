extends SceneTree

const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const View = preload("res://scripts/ui/Battle3DMapView.gd")
const Weather = preload("res://scripts/core/Weather.gd")
const Biomes = preload("res://scripts/ui/WinterBattleBiome.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Climate = preload("res://scripts/ui/BattleWeather3D.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var main: Control = load("res://scenes/Main.tscn").instantiate()
    root.add_child(main)
    await process_frame
    var board: Control = main.board
    board.ai_enabled=false
    board.autosave_enabled=false
    for biome in [Biomes.DESERT,Biomes.URBAN]:
        board.new_game(1,true,true,false,true,false,false,0,0,
            Vector2i(10,8),{},Weather.RAIN,true,biome)
        var original: Dictionary = board.state.duplicate(true)
        assert(Codec.decode(Codec.encode(original))==original)
        main._continue_from_home()
        main._open_battle_3d()
        var view: Control = main.battle_3d_view
        assert(view!=null and view.visible and view._live_board==board)
        assert(view.immersive_hud.radar._projected_viewport.size()==4)
        var fx = view._climate
        assert(fx.mode==Weather.RAIN and fx.rain==1.0)
        var public_count: int = 0
        for tile in view._cells.values():
            if bool(tile.get("details",false)):
                public_count += 1
        assert(fx._origins.size()<=public_count)
        assert(fx._rain.multimesh.instance_count<=Climate.MAX_PARTICLES)
        fx.advance(0.2,false)
        assert(fx._rain.multimesh.visible_instance_count>0)
        assert(fx._surface.visible)
        assert(fx._surface_mat.albedo_color.a>0.0)
        var rain_first: Transform3D=fx._rain.multimesh.get_instance_transform(0)
        fx.advance(0.2,false)
        assert(not fx._rain.multimesh.get_instance_transform(0).is_equal_approx(rain_first))
        fx.advance(0.2,true)
        assert(fx._rain.multimesh.visible_instance_count==0)
        assert(not fx._sun.shadow_enabled)
        assert(board.state==original)
        # Public weather changes through the authoritative turn engine.
        for i in range(Weather.CYCLE_INTERVAL):
            var next: Dictionary = Session.end_turn(board.state)
            assert(next["valid"])
            board.state = next["state"]
        assert(Weather.from_state(board.state)==Weather.SNOW)
        var after_turns: Dictionary = board.state.duplicate(true)
        view._refresh_from_board()
        fx = view._climate
        assert(view.immersive_hud.radar._projected_viewport.size()==4)
        assert(fx.mode==Weather.SNOW and fx.rain==1.0 and fx.snow==0.0)
        fx.advance(0.6,false)
        assert(is_equal_approx(fx.rain,0.5) and is_equal_approx(fx.snow,0.5))
        fx.advance(0.6,false)
        assert(fx.rain==0.0 and fx.snow==1.0)
        assert(fx._snow.multimesh.visible_instance_count>0)
        assert(fx._sun.shadow_enabled)
        fx.advance(0.0,true)
        assert(fx._snow.multimesh.visible_instance_count==0)
        fx.advance(0.0,false)
        assert(fx._snow.multimesh.visible_instance_count>0)
        assert(fx._surface_mat.albedo_color.a>=0.5)
        assert(board.state==after_turns)
        assert(Codec.decode(Codec.encode(after_turns))==after_turns)
        assert(view._scene.get_meta("visual_biome")==biome)
        if DisplayServer.get_name()!="headless":
            DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://artifacts"))
            for i in range(8):
                await process_frame
            var image: Image = view.preview.get_texture().get_image()
            assert(image!=null and not image.is_empty())
            assert(image.save_png("res://artifacts/tarvoka_biomes_v21_%s_snow.png" % biome)==OK)
        view.close_view()
        await process_frame
    main.queue_free()
    print("PASS TARVOKA_WEATHER_3D_V21: precipitation, surface, fog, transition, battery, saved biomes")
    quit(0)
