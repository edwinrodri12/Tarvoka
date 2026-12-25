extends "res://tests/test_coast_corners.gd"
# Where the land that is seen ends there is cut earth, not a hole: at the edge
# of the map and at the mist, on all its sides and nowhere else.

func _ground(cells: Dictionary, biome: String) -> PackedVector3Array:
	var parent := Node3D.new()
	Terrain._build_chunk(parent,{"origin":Vector2i.ZERO,"tile_count":cells.size(),"cells":cells.values()},cells,{},biome,true)
	var faces: PackedVector3Array = (parent.get_child(0).get_node("SueloVisible") as MeshInstance3D).mesh.get_faces()
	parent.free()
	return faces

# Sides of the tile closed down to the level of the mist, as "x,y,side".
func _closed(faces: PackedVector3Array) -> Dictionary:
	var width := {}
	for i in range(0,faces.size(),3):
		var low := [faces[i],faces[i+1],faces[i+2]].filter(func(at): return is_equal_approx(at.y,Terrain.FOG_LEVEL))
		if low.size() != 2:
			continue
		var middle: Vector3 = (low[0]+low[1])*0.5
		width["%.2f %.2f" % [middle.x/Terrain.CELL,middle.z/Terrain.CELL]] = low[0].distance_to(low[1])
	return width

func _run() -> void:
	for biome in ["temperate","winter","desert","urban"]:
		for seen in [true,false]:
			var alone: Dictionary = _closed(_ground(_cells(["???","?^?","???"],seen),biome))
			_check(alone.size() == 4 and ["1.00 0.50","1.50 1.00","1.00 1.50","0.50 1.00"].all(func(at): return alone.has(at) and is_equal_approx(alone[at],Terrain.CELL)),"%s: a tile alone in the mist is closed all around %s" % [biome,alone])
			var row: Dictionary = _closed(_ground(_cells(["..^"],seen),biome))
			_check(row.size() == 8 and not row.has("0.50 0.00") and not row.has("1.50 0.00"),"%s: the edge of the map, and nothing between two tiles %s" % [biome,row])
			_check(_closed(_ground(_cells(["~~~","~.~","~~~"],seen),biome)).is_empty(),"%s: the shore has its own bank" % biome)
	# The mist gives nothing away: a tile that is not known, or not even told.
	var hidden: Dictionary = _cells(["???","?.?","???"])
	var untold := {Vector2i(1,1):hidden[Vector2i(1,1)]}
	_check(_ground(hidden,"temperate") == _ground(untold,"temperate"),"the same earth whatever lies beyond")
	print("%s land edges: %d checks, %d failures" % ["PASS" if failures == 0 and checks >= 25 else "FAILED",checks,failures])
	quit(1 if failures else 0)