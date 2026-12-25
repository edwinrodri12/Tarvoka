extends SceneTree

const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const Finish = preload("res://scripts/ui/TerrainSurfaceFinish3D.gd")

func _initialize() -> void:
    call_deferred("_run")

# Every biome has its own rock, made once for the whole match and dark enough
# for the light of the battle, which takes a colour up to 1.45 times.
func _check_rocks(temperate: ShaderMaterial) -> void:
    var Studio = load("res://scripts/ui/BattleStudioMountain3D.gd")
    var Biomes = load("res://scripts/ui/WinterBattleBiome.gd")
    var stone: ImageTexture = temperate.get_shader_parameter("stone")
    var picture: Image = stone.get_image()
    assert(picture.get_width()==Studio.STONE_SIDE and picture.has_mipmaps())
    var deepest := 1.0
    var highest := 0.0
    for y in range(0,Studio.STONE_SIDE,2):
        for x in range(0,Studio.STONE_SIDE,2):
            var depth: float = picture.get_pixel(x,y).b
            deepest = minf(deepest,depth)
            highest = maxf(highest,depth)
    assert(deepest<0.1 and highest>0.9)
    var looks: Dictionary = {}
    for choice in Biomes.CHOICES:
        var biome: String = str(choice["id"]) if choice is Dictionary else str(choice)
        assert(Studio.PALETTES.has(biome),"no rock for "+biome)
        var rock: ShaderMaterial = Studio._material(biome,false)
        var rim: ShaderMaterial = Studio._material(biome,true)
        assert(rock==Studio._material(biome,false) and rim==Studio._material(biome,true) and rock!=rim)
        assert(rock.get_shader_parameter("stone")==stone and rim.get_shader_parameter("stone")==stone)
        var look := ""
        for paint in ["cliff","rock","summit","growth"]:
            var tint: Vector3 = rock.get_shader_parameter(paint)
            assert(tint==rim.get_shader_parameter(paint))
            assert(maxf(tint.x,maxf(tint.y,tint.z))*1.45<1.2,"%s burns in %s" % [paint,biome])
            look += str(tint)
        var dark: Vector3 = rock.get_shader_parameter("cliff")
        var light: Vector3 = rock.get_shader_parameter("rock")
        assert(light.length()>dark.length()*1.2,"no cracks in "+biome)
        looks[look] = true
    assert(looks.size()==Studio.PALETTES.size() and looks.size()==9)

func _run() -> void:
    var temperate := Finish.biome_texture("temperate")
    var coastal := Finish.biome_texture("coastal")
    var winter := Finish.biome_texture("winter")
    assert(temperate == Finish.biome_texture("temperate"))
    assert(temperate.get_size() == Vector2(64,64))
    assert(Finish.biome_texture("temperate",true).get_size() == Vector2(256,256))
    assert(temperate.get_image().get_data() != coastal.get_image().get_data())
    assert(temperate.get_image().get_data() != winter.get_image().get_data())
    assert(coastal.get_image().get_data() != winter.get_image().get_data())

    var near := Vector2i(0,0)
    var land := Vector2i(1,0)
    var visible := {land:{"kind":"plain","details":true}}
    var hidden := {land:{"kind":"plain","details":false}}
    var tool := SurfaceTool.new()
    tool.begin(Mesh.PRIMITIVE_TRIANGLES)
    assert(Terrain._append_coastal_foam(tool,hidden,near,"coastal") == 0)
    assert(Terrain._append_coastal_foam(tool,visible,near,"temperate") == 0)
    assert(Terrain._append_coastal_foam(tool,visible,near,"coastal") == 1)
    var foam := tool.commit()
    assert(foam.surface_get_array_len(0) == Terrain.FOAM_STEPS*6)

    var ridge := Vector2i(2,2)
    var neighbor := ridge+Vector2i.RIGHT
    var secret := neighbor+Vector2i.RIGHT
    var land_tile := ridge+Vector2i.DOWN
    var cells := {
        ridge: {"kind":"mountain","details":true},
        neighbor: {"kind":"mountain","details":true},
        secret: {"kind":"unknown","details":false},
        land_tile: {"kind":"forest","details":true}}
    var public := Node3D.new()
    var masked := Node3D.new()
    var snow := Node3D.new()
    var masked_cells: Dictionary = cells.duplicate(true)
    # A hidden true mountain must never steer the visual result; the
    # adapter supplies unknown, and detail generation never reads it.
    masked_cells[secret]["private_kind"]="mountain"
    var original_height: float = Terrain.height_at(cells,ridge)
    assert(Terrain._make_mountain_ridges(public,cells,"temperate",true)==2)
    assert(Terrain._make_mountain_ridges(masked,masked_cells,"temperate",true)==2)
    assert(masked.get_meta("studio_ridge_cache_hit",false))
    assert(masked.get_node("MacizosErosionadosContinuosV7").mesh==
        public.get_node("MacizosErosionadosContinuosV7").mesh)
    assert(Terrain._make_mountain_ridges(snow,cells,"winter",true)==2)
    assert(not snow.get_meta("studio_ridge_cache_hit",false))
    assert(is_equal_approx(Terrain.height_at(cells,ridge),original_height))
    assert(Terrain.model_surface_y(cells,ridge)>original_height)
    assert(not cells[secret].has("ridge_center"))
    var report: Dictionary = public.get_meta("studio_mountains_v18b")
    # Opaque rock in the middle; everything towards the border dissolves.
    assert(report["triangles"]>40 and report["triangles"]<576 and report["draw_batches"]==2)
    # The mountain reaches the ground as one surface: its foot starts exactly
    # where the ridge ends, fades out before the far side and never enters a
    # tile the player cannot see or that keeps its own flat surface.
    assert(report["foothill_triangles"]>0)
    var foot := public.get_node("TaludesTransicionV11") as MeshInstance3D
    var rock := (public.get_node("MacizosErosionadosContinuosV7") as MeshInstance3D).material_override as ShaderMaterial
    var rim := foot.material_override as ShaderMaterial
    assert(rock!=null and not rock.shader.code.contains("\tALPHA ="))
    assert(rim!=null and rim.shader.code.contains("\tALPHA = COLOR.a;"))
    _check_rocks(rock)
    var foot_mesh: Array = foot.mesh.surface_get_arrays(0)
    var ridge_rim: Dictionary = {}
    var ridge_mesh: Array = public.get_node("MacizosErosionadosContinuosV7").mesh.surface_get_arrays(0)
    for index in range(ridge_mesh[Mesh.ARRAY_VERTEX].size()):
        var at: Vector3 = ridge_mesh[Mesh.ARRAY_VERTEX][index]
        ridge_rim[Vector2i(roundi(at.x*1000.0),roundi(at.z*1000.0))] = index
    var joined := 0
    var clear_rim := 0
    var half_tile: float = Terrain.CELL*0.5+0.001
    for index in range(foot_mesh[Mesh.ARRAY_VERTEX].size()):
        var at: Vector3 = foot_mesh[Mesh.ARRAY_VERTEX][index]
        assert(cells.keys().any(func(key: Vector2i) -> bool:
            var tile: Vector3 = Terrain.world_at(key)
            return str(cells[key]["kind"]) in ["mountain","plain","forest"] and absf(at.x-tile.x)<=half_tile and absf(at.z-tile.z)<=half_tile))
        clear_rim += int(foot_mesh[Mesh.ARRAY_COLOR][index].a<0.02)
        var same: Variant = ridge_rim.get(Vector2i(roundi(at.x*1000.0),roundi(at.z*1000.0)))
        if same!=null:
            joined += 1
            assert(at.is_equal_approx(ridge_mesh[Mesh.ARRAY_VERTEX][same]))
            assert(foot_mesh[Mesh.ARRAY_NORMAL][index].is_equal_approx(ridge_mesh[Mesh.ARRAY_NORMAL][same]))
            assert(foot_mesh[Mesh.ARRAY_COLOR][index].is_equal_approx(ridge_mesh[Mesh.ARRAY_COLOR][same]))
    assert(joined>=10 and clear_rim>0)
    # The four corners of a lone range show the real ground: no square.
    for v: Vector3 in ridge_mesh[Mesh.ARRAY_VERTEX]:
        assert(absf(v.z-Terrain.world_at(ridge).z)<Terrain.CELL*0.47)
    var dry: Array = public.get_node("MacizosErosionadosContinuosV7").mesh.surface_get_arrays(0)
    var obscured: Array = masked.get_node("MacizosErosionadosContinuosV7").mesh.surface_get_arrays(0)
    var winter_mesh: Array = snow.get_node("MacizosErosionadosContinuosV7").mesh.surface_get_arrays(0)
    assert(dry[Mesh.ARRAY_VERTEX]==obscured[Mesh.ARRAY_VERTEX])
    assert(dry[Mesh.ARRAY_COLOR]==obscured[Mesh.ARRAY_COLOR])
    assert(dry[Mesh.ARRAY_COLOR]!=winter_mesh[Mesh.ARRAY_COLOR])
    # Uncovering far ground reuses the sculpted tiles and changes nothing.
    var Studio = load("res://scripts/ui/BattleStudioMountain3D.gd")
    var known_pieces: int = Studio._pieces.size()
    Studio._mesh_cache.clear()
    var revealed: Dictionary = cells.duplicate(true)
    revealed[Vector2i(9,2)] = {"kind":"mountain","details":true}
    var later := Node3D.new()
    assert(Terrain._make_mountain_ridges(later,revealed,"temperate",true)==3)
    assert(Studio._pieces.size()==known_pieces+1) # Only the new tile.
    assert(is_equal_approx(revealed[ridge]["ridge_center"],masked_cells[ridge]["ridge_center"]))
    var after: Array = later.get_node("MacizosErosionadosContinuosV7").mesh.surface_get_arrays(0)
    var kept: Dictionary = {}
    for v: Vector3 in after[Mesh.ARRAY_VERTEX]:
        kept[v] = true
    for v: Vector3 in dry[Mesh.ARRAY_VERTEX]:
        assert(kept.has(v))
    later.free()
    var x_edge: float = Terrain.world_at(ridge).x+Terrain.CELL*0.5
    var edges: Dictionary = {}
    for v: Vector3 in dry[Mesh.ARRAY_VERTEX]:
        if is_equal_approx(v.x,x_edge):
            var z: int = roundi(v.z*10000.0)
            if edges.has(z):
                assert(absf(float(edges[z])-v.y)<0.0001)
            edges[z] = v.y
    assert(edges.size()>=3) # Unseen tiles on three sides: a narrow core.
    assert(Terrain._make_cone_trees(public,cells,"temperate",true)==2)
    var forest_center := Terrain.world_at(land_tile)
    var checked_trunks := 0
    for child in public.get_children():
        if not child is MultiMeshInstance3D or not child.has_meta("studio_forest_species"):
            continue
        for index in range(child.multimesh.instance_count):
            var trunk: Vector3 = child.multimesh.get_instance_transform(index).origin
            assert(is_equal_approx(trunk.y,Terrain.height_at(cells,land_tile,
                trunk.x-forest_center.x,trunk.z-forest_center.z)))
            checked_trunks += 1
    assert(checked_trunks==2)
    public.free()
    masked.free()
    snow.free()
    var banks := SurfaceTool.new()
    banks.begin(Mesh.PRIMITIVE_TRIANGLES)
    var top: Array[Vector3] = [Vector3(-1,.3,-1),Vector3(1,.3,-1),
        Vector3(1,.3,1),Vector3(-1,.3,1)]
    assert(Terrain._append_water_banks(banks,{Vector2i.UP:{"kind":"unknown"}},Vector2i.ZERO,top,Color.WHITE)==0)
    assert(Terrain._append_water_banks(banks,{Vector2i.UP:{"kind":"water"}},Vector2i.ZERO,top,Color.WHITE)==1)
    var wall: ArrayMesh = banks.commit()
    var wall_vertices: PackedVector3Array=wall.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
    assert(wall_vertices.size()==6)
    assert(is_equal_approx(wall.get_aabb().position.y,Terrain.WATER_LEVEL))

    var main: Control = load("res://scenes/Main.tscn").instantiate()
    get_root().add_child(main)
    await process_frame
    var board: Control = main.board
    board.ai_enabled = false
    board.autosave_enabled = false
    board.new_game(2,true,false,false,true,true,false,0,0,Vector2i(24,18),{},"clear",false,"coastal")
    main._continue_from_home()
    main._open_battle_3d()
    var view: Control = main.battle_3d_view
    var original: Dictionary = board.state.duplicate(true)
    var material: StandardMaterial3D = view._scene.get_meta("water_material_v40")
    var found: int = 0
    var walls: int = 0
    for chunk in view._scene.get_children():
        var water_piece := chunk.get_node_or_null("AguaVisible") as MeshInstance3D
        if water_piece!=null:
            assert(water_piece.material_override==material)
            found+=1
        walls+=int(chunk.get_meta("known_water_banks",0))
    assert(found>=2 and walls>0)
    view._advance_water(0.2)
    var phase: Vector3 = material.uv1_offset
    assert(phase.length()>0)
    board.battery_saver = true
    view._advance_water(0.4)
    assert(material.uv1_offset.is_equal_approx(phase))
    board.battery_saver = false
    view._refresh_from_board()
    var rebuilt: StandardMaterial3D = view._scene.get_meta("water_material_v40")
    assert(rebuilt!=material and rebuilt.uv1_offset.is_equal_approx(phase))
    view._advance_water(0.2)
    assert(not rebuilt.uv1_offset.is_equal_approx(phase))
    assert(material.uv1_offset.is_equal_approx(phase))
    assert(board.state==original)
    main.free()
    print("PASS studio biome finish: cached soil, public shores and connected V18b/V19 relief")
    quit(0)
