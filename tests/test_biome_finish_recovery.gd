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
    var hidden_east := {ridge+Vector2i.RIGHT:{"kind":"mountain","details":false}}
    var hidden_north := {ridge+Vector2i.UP:{"kind":"mountain","details":false}}
    assert(is_equal_approx(Terrain._ridge_angle({},ridge),Terrain._ridge_angle(hidden_east,ridge)))
    assert(is_equal_approx(Terrain._ridge_angle(hidden_east,ridge),Terrain._ridge_angle(hidden_north,ridge)))
    print("PASS biome finish: cached unique soil, public foam only, hidden relief cannot steer ridges")
    quit(0)
