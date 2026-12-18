extends SceneTree

const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const Finish = preload("res://scripts/ui/TerrainSurfaceFinish3D.gd")

func _initialize() -> void:
    call_deferred("_run")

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
    assert(foam.surface_get_array_len(0) == 18)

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
    assert(Terrain._make_mountain_ridges(snow,cells,"winter",true)==2)
    assert(is_equal_approx(Terrain.height_at(cells,ridge),original_height))
    assert(Terrain.model_surface_y(cells,ridge)>original_height)
    assert(not cells[secret].has("ridge_center"))
    var report: Dictionary = public.get_meta("studio_mountains_v18b")
    assert(report["triangles"]==576 and report["draw_batches"]==2)
    assert(report["foothill_triangles"]==48)
    var dry: Array = public.get_node("MacizosErosionadosContinuosV7").mesh.surface_get_arrays(0)
    var obscured: Array = masked.get_node("MacizosErosionadosContinuosV7").mesh.surface_get_arrays(0)
    var winter_mesh: Array = snow.get_node("MacizosErosionadosContinuosV7").mesh.surface_get_arrays(0)
    assert(dry[Mesh.ARRAY_VERTEX]==obscured[Mesh.ARRAY_VERTEX])
    assert(dry[Mesh.ARRAY_COLOR]==obscured[Mesh.ARRAY_COLOR])
    assert(dry[Mesh.ARRAY_COLOR]!=winter_mesh[Mesh.ARRAY_COLOR])
    var x_edge: float = Terrain.world_at(ridge).x+Terrain.CELL*0.5
    var edges: Dictionary = {}
    for v: Vector3 in dry[Mesh.ARRAY_VERTEX]:
        if is_equal_approx(v.x,x_edge):
            var z: int = roundi(v.z*10000.0)
            if edges.has(z):
                assert(absf(float(edges[z])-v.y)<0.0001)
            edges[z] = v.y
    assert(edges.size()==13)
    public.free()
    masked.free()
    snow.free()
    print("PASS studio biome finish: cached soil, public shores and connected V18b/V19 relief")
    quit(0)
