extends RefCounted
class_name TarvokaBattleRoads3D

# Roads and bridges of a battle: triangles for the mesh of their sector, with
# no nodes or materials of their own. A tile draws its own part and reads only
# its eight neighbours, so all the parts meet at the edges of the tiles.
# Sides and corners of a tile are bits: north, east, south and west, and the
# corner that comes after each one, clockwise.
const Sampler = preload("res://scripts/ui/TerrainSurfaceSampler3D.gd")
const Biomes = preload("res://scripts/ui/WinterBattleBiome.gd")
const Sight = preload("res://scripts/ui/BattleSight3D.gd")
const SIDES := ["north","east","south","west"]
const OUT := [Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]
const TURNS := {3:0,6:1,12:2,9:3} # Two sides that touch: which one is first.
const HALF := 1.20 # Half a tile of the board.
const WIDTH := 0.70
const SHOULDER := 0.10
const END := 0.24 # Round of the corners where a road ends.
const YARD := 0.90 # And of those of a square of asphalt.
const LIFT := 0.065
const PAINT := Color("#d8cda8")
const DASH := 0.21 # Half its length: three to a tile.
const DECK := 0.90
const DECK_LIFT := 0.040
const DECK_DEPTH := 0.17

static func _kind(cells: Dictionary, cell: Vector2i) -> String:
	return str(cells.get(cell,{}).get("kind","unknown"))

static func arms(tile: Dictionary) -> int:
	var found := 0
	for k in range(4):
		if tile["roads"][SIDES[k]]:
			found |= 1 << k
	return found

# Four tiles of road together are one square of asphalt, not a ring around a hole.
static func squares(cells: Dictionary, cell: Vector2i, open: int) -> int:
	var found := 0
	for k in range(4):
		if open & 1 << k and open & 1 << (k+1)%4 and _kind(cells,cell+OUT[k]+OUT[(k+1)%4]) == "road":
			found |= 1 << k
	return found

# A road with water on both sides crosses it. 0, from north to south; 1, from
# west to east; -1, it is not a bridge. What is not known is not water, and
# under a building there is ground.
static func bridge(cells: Dictionary, cell: Vector2i) -> int:
	var tile: Dictionary = cells.get(cell,{})
	if tile.get("kind","") != "road" or not Sight.explored(tile) or tile.has("building"):
		return -1
	for axis in range(2):
		if (tile["roads"][SIDES[axis]] or tile["roads"][SIDES[axis+2]]) and _kind(cells,cell+OUT[axis+1]) == "water" and _kind(cells,cell+OUT[(axis+3)%4]) == "water":
			return axis
	return -1

static func is_sea(cells: Dictionary, cell: Vector2i) -> bool:
	return cells.get(cell,{}).get("kind","") == "water" or bridge(cells,cell) >= 0

# Edge of the road, clockwise from above. Turns are one curve, junctions have
# round corners, a road that ends is cut straight, and a square of asphalt has
# the shape of a yard. There is always a point on each diagonal of the tile:
# the ground folds there.
static func outline(open: int, square: int, width: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var turn: int = TURNS.get(open,-1)
	var bend: float = (YARD if turn >= 0 else END)+width-WIDTH
	if turn >= 0 and square == 0:
		bend = 0.0
	if open == 0: # A tile of road on its own is a small yard.
		width += 0.14
	for k in range(4):
		var out := Vector2(OUT[k])
		var next := Vector2(OUT[(k+1)%4])
		var here: bool = open & 1 << k
		var there: bool = open & 1 << (k+1)%4
		if here:
			points.append(out*HALF-next*width)
			points.append(out*HALF+next*width)
		if square & 1 << k:
			points.append((out+next)*HALF)
		elif here and there:
			for i in range(1,4):
				points.append((out+next)*HALF-(next*cos(i*PI/8.0)+out*sin(i*PI/8.0))*(HALF-width))
		elif turn >= 0 and square == 0:
			if k == (turn+2)%4:
				points.append_array(_far_side(Vector2(OUT[turn]),Vector2(OUT[(turn+1)%4]),HALF+width))
		elif here or there:
			points.append((out+next)*width)
		else:
			for i in range(5):
				points.append((out+next)*(width-bend)+(out*cos(i*PI/8.0)+next*sin(i*PI/8.0))*bend)
	return points

static func _far_side(out: Vector2, next: Vector2, radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var fold: float = sqrt((radius*radius-2.0*HALF*HALF)*0.5)
	var first: float = atan2(HALF-fold,HALF+fold)
	for angle in [first,(first+PI*0.25)*0.5,PI*0.25,PI*0.5-(first+PI*0.25)*0.5,PI*0.5-first]:
		points.append((out+next)*HALF-(out*cos(angle)+next*sin(angle))*radius)
	return points

# Lines on straights and turns: from where to where. None at junctions, nor on
# a square of asphalt. A dash never crosses the centre, where the ground folds.
static func dashes(open: int, square: int) -> Array:
	var lines: Array = []
	var turn: int = TURNS.get(open,-1)
	if square != 0 or open in [7,11,13,14,15]:
		return lines
	if turn >= 0:
		var out := Vector2(OUT[turn])
		var next := Vector2(OUT[(turn+1)%4])
		for middle in [PI*0.125,PI*0.375]:
			var spots: Array = []
			for angle in [middle-DASH/HALF,middle,middle+DASH/HALF]:
				spots.append((out+next)*HALF-(out*cos(angle)+next*sin(angle))*HALF)
			lines.append([spots[0],spots[1]])
			lines.append([spots[1],spots[2]])
		return lines
	for k in range(4):
		if open & 1 << k:
			var out := Vector2(OUT[k])
			lines.append([out*(HALF*2.0/3.0-DASH),out*(HALF*2.0/3.0+DASH)])
			lines.append([Vector2.ZERO,out*DASH])
			if not open & 1 << (k+2)%4:
				lines.append([-out*DASH,Vector2.ZERO])
	return lines

# What is painted on a wide place, where there are no lanes to follow: a line
# along its edge and, between two rows of tiles, the dashes of an avenue. Half
# of each dash belongs to each row.
static func yard(open: int, square: int) -> Array:
	var lines: Array = []
	if square == 0:
		return lines
	var edge := outline(open,square,WIDTH-0.11)
	for i in range(edge.size()):
		var a: Vector2 = edge[i]
		var b: Vector2 = edge[(i+1)%edge.size()]
		var border := false # It lies on the limit of the tile: the place goes on.
		for k in range(4):
			var out := Vector2(OUT[k])
			border = border or a.dot(out) > HALF-0.001 and b.dot(out) > HALF-0.001
		if not border and a.distance_to(b) > 0.01:
			lines.append([a,b,0.03])
	for k in range(4):
		if square & 1 << k and square & 1 << (k+3)%4:
			var out := Vector2(OUT[k])
			var next := Vector2(OUT[(k+1)%4])
			for middle in [-HALF*2.0/3.0,0.0,HALF*2.0/3.0]:
				lines.append([out*(HALF-0.02)+next*(middle-DASH),out*(HALF-0.02)+next*(middle+DASH),0.02])
	return lines

# The shapes of a road are few and always the same: each one is worked out once
# and kept, with how much each corner of the ground lifts each of its points.
static var _kept := {}

static func _fan(points: PackedVector2Array) -> Array:
	var lifts: Array[Vector4] = []
	for point in points:
		var lift := Vector4.ZERO
		for corner in range(4):
			var ground := PackedFloat32Array([0.0,0.0,0.0,0.0])
			ground[corner] = 1.0
			lift[corner] = Sampler.height(0.0,ground,point.x,point.y,HALF)
		lifts.append(lift)
	return [points,lifts]

static func _around(edge: PackedVector2Array) -> Array:
	var points := PackedVector2Array([Vector2.ZERO])
	points.append_array(edge)
	points.append(edge[0])
	return _fan(points)

static func _shapes(open: int, square: int) -> Dictionary:
	var key: int = open | square << 4
	if not _kept.has(key):
		var lines: Array = []
		for line in dashes(open,square)+yard(open,square):
			var side: Vector2 = (line[1]-line[0]).normalized().orthogonal()*(0.04 if line.size() < 3 else line[2])
			lines.append(_fan(PackedVector2Array([line[0]+side,line[1]+side,line[1]-side,line[0]-side])))
		_kept[key] = {"shoulder":_around(outline(open,square,WIDTH+SHOULDER)),
			"asphalt":_around(outline(open,square,WIDTH)),"deck":_around(outline(open,square,DECK)),"lines":lines}
	return _kept[key]

static func _lay(tool: SurfaceTool, at: Vector3, surface: Dictionary, fan: Array, color: Color, lift: float) -> void:
	var places: PackedVector2Array = fan[0]
	var top: float = surface["top"]
	var corners: PackedFloat32Array = surface["corners"]
	var slope := Vector4(corners[0]-top,corners[1]-top,corners[2]-top,corners[3]-top)
	var points := PackedVector3Array()
	var grain := PackedVector2Array()
	var colors := PackedColorArray()
	var normals := PackedVector3Array()
	points.resize(places.size())
	grain.resize(places.size())
	colors.resize(places.size())
	normals.resize(places.size())
	colors.fill(color)
	normals.fill(Vector3.UP)
	for i in range(places.size()):
		var place: Vector2 = places[i]
		points[i] = Vector3(at.x+place.x,at.y+top+lift+slope.dot(fan[1][i]),at.z+place.y)
		grain[i] = Vector2(at.x+place.x,at.z+place.y)*0.5
	tool.add_triangle_fan(points,grain,colors,PackedVector2Array(),normals)

static func shoulder(biome: String) -> Color:
	match biome:
		Biomes.WINTER:
			return Color("#abbac0")
		Biomes.CANYON:
			return Color("#a58a68")
		Biomes.DESERT:
			return Color("#b59a6d")
		Biomes.URBAN:
			return Color("#a9a89c")
	return Color("#938c78")

static func road(tool: SurfaceTool, cells: Dictionary, tile: Dictionary, at: Vector3, surface: Dictionary, asphalt: Color, biome: String) -> void:
	var axis := bridge(cells,tile["cell"])
	# A bridge goes on to its two ends, also where the road dies on the shore.
	var open: int = arms(tile) if axis < 0 else 5 << axis
	var shapes := _shapes(open,squares(cells,tile["cell"],open) if axis < 0 else 0)
	if axis < 0:
		_lay(tool,at,surface,shapes["shoulder"],shoulder(biome),LIFT-0.022)
	else:
		var stone := Color("#b9c4c9") if biome == Biomes.WINTER else Color("#a8a294")
		_lay(tool,at,surface,shapes["deck"],stone,DECK_LIFT)
		_deck(tool,cells,tile["cell"],at,surface,axis,stone)
	_lay(tool,at,surface,shapes["asphalt"],asphalt,LIFT)
	for line in shapes["lines"]:
		_lay(tool,at,surface,line,PAINT,LIFT+0.012)

static func _point(at: Vector3, surface: Dictionary, place: Vector2, lift: float) -> Vector3:
	return at+Vector3(place.x,Sampler.height(float(surface["top"]),surface["corners"],place.x,place.y,HALF)+lift,place.y)

# Whatever the order of the points, the face looks along its normal.
static func _tri(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, normal: Vector3, color: Color) -> void:
	for point in ([a,b,c] if (b-a).cross(c-a).dot(normal) <= 0.0 else [a,c,b]):
		tool.set_normal(normal)
		tool.set_color(color)
		tool.set_uv(Vector2(point.x+point.y,point.z)*0.5)
		tool.add_vertex(point)

static func _quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3, color: Color) -> void:
	_tri(tool,a,b,c,normal,color)
	_tri(tool,a,c,d,normal,color)

# Sides of the slab, parapets with their posts, a pillar at each end and a pier
# that shows on both sides. The road stays at the height of the ground.
static func _deck(tool: SurfaceTool, cells: Dictionary, cell: Vector2i, at: Vector3, surface: Dictionary, axis: int, stone: Color) -> void:
	var along := Vector2(OUT[axis])
	var across := along.orthogonal()
	var forward := Vector3(along.x,0,along.y)
	for side in [-1.0,1.0]:
		var out: Vector2 = across*side
		var normal := Vector3(out.x,0,out.y)
		var spots: Array[Vector3] = []
		for place in [-HALF,-DECK,DECK,HALF]: # The ground folds at the diagonals.
			spots.append(_point(at,surface,along*place+out*DECK,DECK_LIFT))
		for i in range(3):
			var from: Vector3 = spots[i]
			var to: Vector3 = spots[i+1]
			var rise := Vector3.UP*0.15
			var thick := normal*0.07
			_quad(tool,from+rise,to+rise,to+Vector3.DOWN*DECK_DEPTH,from+Vector3.DOWN*DECK_DEPTH,normal,stone.darkened(0.12))
			_quad(tool,from+rise,to+rise,to+rise-thick,from+rise-thick,Vector3.UP,stone.lightened(0.16))
			_quad(tool,from+rise-thick,to+rise-thick,to-thick,from-thick,-normal,stone.darkened(0.12))
		for place in [-HALF*0.5,HALF*0.5]:
			_box(tool,_point(at,surface,along*place+out*(DECK-0.035),DECK_LIFT),forward*0.06,normal*0.06,0.22,stone.lightened(0.16))
		for end in [-1.0,1.0]:
			if bridge(cells,cell+Vector2i(along*end)) != axis:
				_box(tool,_point(at,surface,along*end*(HALF-0.10)+out*(DECK-0.02),DECK_LIFT-DECK_DEPTH),forward*0.10,normal*0.10,DECK_DEPTH+0.32,stone.lightened(0.08))
	for end in [-1.0,1.0]:
		if _kind(cells,cell+Vector2i(along*end)) != "road": # It dies on the shore.
			var left := _point(at,surface,along*end*HALF-across*DECK,LIFT)
			var right := _point(at,surface,along*end*HALF+across*DECK,LIFT)
			_quad(tool,left,right,right+Vector3.DOWN*DECK_DEPTH,left+Vector3.DOWN*DECK_DEPTH,forward*end,stone.darkened(0.12))
	var bed: Vector3 = at+Vector3.DOWN*0.30
	_box(tool,bed,forward*0.17,Vector3(across.x,0,across.y)*(DECK+0.16),0.30+float(surface["top"])+DECK_LIFT-DECK_DEPTH+0.02,stone.darkened(0.06))

static func _box(tool: SurfaceTool, base: Vector3, a: Vector3, b: Vector3, height: float, color: Color) -> void:
	var up := Vector3.UP*height
	_quad(tool,base+up-a-b,base+up+a-b,base+up+a+b,base+up-a+b,Vector3.UP,color)
	for side in [[a,b],[-a,b],[b,a],[-b,a]]:
		var face: Vector3 = base+side[0]
		_quad(tool,face-side[1],face+side[1],face+side[1]+up,face-side[1]+up,side[0].normalized(),color.darkened(0.10))