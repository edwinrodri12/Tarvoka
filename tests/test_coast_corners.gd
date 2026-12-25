extends SceneTree
# Land with open water around ends in a curve. Seen from above, land and sea
# together must still cover every tile exactly once.
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const Roads = preload("res://scripts/ui/BattleRoads3D.gd")
var checks := 0
var failures := 0

func _check(value: bool, what: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error("FAIL "+what)

func _initialize() -> void:
	call_deferred("_run")

func _cells(rows: Array, details: bool = true) -> Dictionary:
	var cells := {}
	for y in range(rows.size()):
		for x in range(rows[y].length()):
			var kind: String = {"~":"water",".":"plain","^":"mountain","=":"road","?":"unknown"}[rows[y][x]]
			var shore := {}
			for side in [["north",0,-1],["east",1,0],["south",0,1],["west",-1,0]]:
				var ny: int = y+side[2]
				var nx: int = x+side[1]
				shore[side[0]] = ny >= 0 and ny < rows.size() and nx >= 0 and nx < rows[y].length() and rows[ny][nx] == "~"
			cells[Vector2i(x,y)] = {"cell":Vector2i(x,y),"kind":kind,"details":details and kind != "unknown","visible":details,"seen":true,
				"roads":{"north":false,"south":false,"west":true,"east":true},"shore":shore}
	return cells

func _curves(cells: Dictionary, cell: Vector2i) -> int:
	return Terrain.COAST_CORNERS.filter(func(out): return Terrain._open_corner(cells,cell,out)).size()

# Area on the ground plan of the whole piece, and whether it faces one way.
func _area(chunk: Node, name: String) -> float:
	var piece := chunk.get_node_or_null(name) as MeshInstance3D
	if piece == null:
		return 0.0
	var faces: PackedVector3Array = piece.mesh.get_faces()
	var total := 0.0
	for i in range(0,faces.size(),3):
		total += absf((faces[i+1].x-faces[i].x)*(faces[i+2].z-faces[i].z)-(faces[i+2].x-faces[i].x)*(faces[i+1].z-faces[i].z))*0.5
	return total

func _run() -> void:
	var islet := _cells(["~~~","~^~","~~~"])
	_check(_curves(islet,Vector2i(1,1)) == 4,"an islet is round")
	_check(_curves(_cells(["~~~","~=~","~~~"]),Vector2i(1,1)) == 0,"a road keeps its ends for a bridge")
	_check(_curves(_cells(["???","?.~","?~~"]),Vector2i(1,1)) == 1,"only the known corner")
	_check(_curves(_cells([".~.","~.~",".~."]),Vector2i(1,1)) == 0,"touching corners stay together")
	_check(_curves(_cells(["~~~~","~..~","~~~~"]),Vector2i(1,1)) == 2,"two sides of a long islet")
	_check(_curves(_cells(["~~~","...","..."]),Vector2i(1,1)) == 0,"a straight coast is straight")
	for biome in ["temperate","archipelago","winter","desert"]:
		for seen in [true,false]:
			for rows in [["~~~","~^~","~~~"],["~~~~~","~..^~","~.~~~","~~~=~","~~~~~"],["~.~~~","~~..~","~...~","~~~~~","~~~.~"]]:
				var cells := _cells(rows,seen)
				var side := Vector2(rows[0].length(),rows.size())
				var parent := Node3D.new()
				var count: Dictionary = Terrain._build_chunk(parent,{"origin":Vector2i.ZERO,"tile_count":cells.size(),"cells":cells.values()},cells,{},biome,true)
				var chunk := parent.get_child(0)
				var land := _area(chunk,"SueloVisible")
				var sea := _area(chunk,"AguaVisible")
				# Banks stand upright and foam lies on the sea: only foam adds.
				var foam := 0.0
				if seen and biome == "archipelago":
					for cell in cells:
						var tool := SurfaceTool.new()
						tool.begin(Mesh.PRIMITIVE_TRIANGLES)
						var arcs := {}
						if Roads.is_sea(cells,cell):
							Terrain._append_coastal_foam(tool,cells,cell,biome)
						else:
							for corner in range(4):
								if Terrain._open_corner(cells,cell,Terrain.COAST_CORNERS[corner]):
									arcs[corner] = Terrain._coast_arc(Terrain.world_at(cell),{"top":0.0,"half":Terrain.CELL*0.5,"corners":PackedFloat32Array([0,0,0,0])},corner)
							Terrain._append_curve_foam(tool,cells,cell,arcs,biome)
						var laid := tool.commit()
						if laid.get_surface_count() > 0:
							var faces: PackedVector3Array = laid.get_faces()
							for i in range(0,faces.size(),3):
								foam += absf((faces[i+1].x-faces[i].x)*(faces[i+2].z-faces[i].z)-(faces[i+2].x-faces[i].x)*(faces[i+1].z-faces[i].z))*0.5
				var whole: float = side.x*side.y*Terrain.CELL*Terrain.CELL
				_check(absf(land+sea-foam-whole) < 0.01,"%s seen %s %s: %.3f of %.3f" % [biome,seen,rows,land+sea-foam,whole])
				_check(land < count["land"]*Terrain.CELL*Terrain.CELL-0.1,"the land gives way to the sea")
				parent.free()
	print("%s coast corners: %d checks, %d failures" % ["PASS" if failures == 0 else "FAILED",checks,failures])
	quit(1 if failures else 0)