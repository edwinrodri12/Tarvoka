extends RefCounted

# Conquest on every map (Edwin, 23-dic): buildings grouped in towns across
# the whole field instead of lined up on both edges, and more of them the
# bigger the map is. Pure and deterministic: the same terrain always gives the
# same sites, mirrored left-right so neither side starts with an advantage.
# The four fixed 10x8 maps keep the balanced layout of ConquestOpening.
const Rules = preload("res://scripts/core/Rules.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")

# Per side. "towns" are columns x rows of districts in one half of the map.
const PLANS := {
	Vector2i(10,8): {"home":1, "towns":Vector2i(1,2), "cities":6, "infantry":2, "credits":400,
		"plants":["artillery_depot","armor_plant"]},
	Vector2i(24,18): {"home":2, "towns":Vector2i(2,3), "cities":14, "infantry":3, "credits":600,
		"plants":["armor_plant","artillery_depot","drone_center","airbase"]},
	Vector2i(40,30): {"home":3, "towns":Vector2i(3,4), "cities":26, "infantry":4, "credits":800,
		"plants":["armor_plant","artillery_depot","factory","drone_center","airbase","armor_plant","artillery_depot"]}
}
# How a town fills up around its centre. Neighbouring towns use different
# streets, so the field does not read as a grid.
const TOWNS := [
	[Vector2i(1,1), Vector2i(-1,0), Vector2i(1,-1), Vector2i(-1,2), Vector2i(0,-2)],
	[Vector2i(0,-1), Vector2i(1,1), Vector2i(2,-1), Vector2i(-1,1), Vector2i(-1,-1)],
	[Vector2i(-1,-1), Vector2i(-1,1), Vector2i(1,0), Vector2i(0,2), Vector2i(1,-2)],
	[Vector2i(0,1), Vector2i(2,0), Vector2i(-1,-1), Vector2i(1,-1), Vector2i(-1,2)]
]
const SLOTS := 5
const MIN_HARBOR := 12

static func plan(dims: Vector2i) -> Dictionary:
	return PLANS.get(dims,{})

static func home(terrain: Array) -> Vector2i:
	var dims: Vector2i = Rules.map_size(terrain)
	var middle := Vector2i(1,int(dims.y/2)-1)
	# The generated geography always keeps this column passable.
	return middle if _land(terrain,middle) else Vector2i(1,Scenarios.scale_y(2,dims))

# Starting infantry of the left side: around its capital, on free ground.
static func infantry(terrain: Array) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var dims: Vector2i = Rules.map_size(terrain)
	if not PLANS.has(dims):
		return result
	var start: Vector2i = home(terrain)
	var ground: Dictionary = Scenarios._geo_reachable_land(terrain,start)
	var used := {start:true, Vector2i(0,start.y):true}
	for offset in [Vector2i(0,-1),Vector2i(0,1),Vector2i(1,-1),Vector2i(1,1)]:
		if result.size() < int(PLANS[dims]["infantry"]):
			var cell: Vector2i = _nearest(terrain,ground,used,start+offset,false)
			if cell.x >= 0:
				used[cell] = true
				result.append(cell)
	return result

static func sites(terrain: Array) -> Array:
	var dims: Vector2i = Rules.map_size(terrain)
	if not PLANS.has(dims) or not Rules.valid_terrain(terrain):
		return []
	var rules: Dictionary = PLANS[dims]
	var start: Vector2i = home(terrain)
	var ground: Dictionary = Scenarios._geo_reachable_land(terrain,start)
	var used: Dictionary = {}
	var left: Array = []
	_place(left,used,start,"city",0)
	_place(left,used,_nearest(terrain,ground,used,Vector2i(0,start.y),false),"factory",0)
	for cell in infantry(terrain):
		used[cell] = true
	var cities := 1
	# The capital district: its other cities already belong to the side.
	for i in range(1,int(rules["home"])):
		_place(left,used,_nearest(terrain,ground,used,start+Vector2i(1,-2 if i == 1 else 2),true),"city",0)
		cities += 1
	var towns: Array[Vector2i] = _towns(dims,rules["towns"],start)
	# One plant per town, nearest towns first; big maps start a second round.
	var plants: Array = rules["plants"]
	for i in range(plants.size()):
		_place(left,used,_nearest(terrain,ground,used,towns[i%towns.size()]+Vector2i(0,0 if i < towns.size() else -2),true),str(plants[i]),-1)
	var turn := 0
	while cities < int(rules["cities"]) and turn < towns.size()*SLOTS:
		var slot: Vector2i = TOWNS[(turn%towns.size())%TOWNS.size()][int(turn/towns.size())]
		var cell: Vector2i = _nearest(terrain,ground,used,towns[turn%towns.size()]+slot,true)
		turn += 1
		if cell.x < 0:
			break
		_place(left,used,cell,"city",-1)
		cities += 1
	var harbor: Vector2i = _harbor(terrain,ground,used,start)
	if harbor.x >= 0:
		_place(left,used,harbor,"shipyard",-1)
	var result: Array = []
	for site in left:
		result.append(site)
		var twin: Dictionary = site.duplicate()
		twin["pos"] = Vector2i(dims.x-1-site["pos"].x,site["pos"].y)
		twin["owner"] = 1 if site["owner"] == 0 else -1
		result.append(twin)
	return result

static func _place(list: Array, used: Dictionary, cell: Vector2i, kind: String, owner: int) -> void:
	if cell.x < 0:
		return
	used[cell] = true
	var site := {"kind":kind,"pos":cell,"owner":owner}
	if kind != "city":
		site["produced_turn"] = -1
	list.append(site)

# Town centres of the left half, alternate rows shifted, nearest first.
static func _towns(dims: Vector2i, grid: Vector2i, start: Vector2i) -> Array[Vector2i]:
	var half: int = int(dims.x/2)
	var result: Array[Vector2i] = []
	for row in range(grid.y):
		for column in range(grid.x):
			var x: int = int(round(3.0+(float(column)+0.5)*float(half-4)/float(grid.x)))
			var y: int = int(round((float(row)+0.5)*float(dims.y)/float(grid.y)-0.5))
			if row%2 == 1:
				x -= 1
			x += Scenarios._geo_hash(5,column,row,2)%3-1
			y += Scenarios._geo_hash(5,column,row,3)%3-1
			result.append(Vector2i(clampi(x,2,half-1),clampi(y,1,dims.y-2)))
	result.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var da: int = absi(a.x-start.x)+absi(a.y-start.y)
		var db: int = absi(b.x-start.x)+absi(b.y-start.y)
		return da < db or (da == db and (a.y < b.y or (a.y == b.y and a.x < b.x))))
	return result

static func _land(terrain: Array, cell: Vector2i) -> bool:
	return Rules.inside(cell,terrain) and str(terrain[cell.y][cell.x]) in ["plain","road","forest"]

# Closest free ground to the wished cell, in the left half and connected to
# the capital. Open ground wins over a forest at the same distance; "spaced"
# avoids building right next to another site when there is room.
static func _nearest(terrain: Array, ground: Dictionary, used: Dictionary, wish: Vector2i, spaced: bool) -> Vector2i:
	var half: int = int(Rules.map_size(terrain).x/2)
	var best := Vector2i(-1,-1)
	var best_score := 1 << 30
	for cell in ground:
		if cell.x >= half or used.has(cell) or not _land(terrain,cell):
			continue
		var score: int = (absi(cell.x-wish.x)+absi(cell.y-wish.y))*10
		if str(terrain[cell.y][cell.x]) == "forest":
			score += 12
		if spaced:
			for direction in Rules.DIRECTIONS:
				if used.has(cell+direction):
					score += 3
		score = score*4096+cell.y*64+cell.x
		if score < best_score:
			best_score = score
			best = cell
	return best

# A shipyard needs a sea worth sailing and a shore an infantry can stand on.
static func _harbor(terrain: Array, ground: Dictionary, used: Dictionary, start: Vector2i) -> Vector2i:
	var dims: Vector2i = Rules.map_size(terrain)
	var half: int = int(dims.x/2)
	var seen: Dictionary = {}
	var best := Vector2i(-1,-1)
	var best_score := 1 << 30
	for y in range(dims.y):
		for x in range(half):
			var origin := Vector2i(x,y)
			if seen.has(origin) or str(terrain[y][x]) != "water":
				continue
			var sea: Array[Vector2i] = [origin]
			seen[origin] = true
			var cursor := 0
			while cursor < sea.size():
				for direction in Rules.DIRECTIONS:
					var next: Vector2i = sea[cursor]+direction
					if Rules.inside(next,terrain) and not seen.has(next) and str(terrain[next.y][next.x]) == "water":
						seen[next] = true
						sea.append(next)
				cursor += 1
			if sea.size() < MIN_HARBOR:
				continue
			for cell in sea:
				if cell.x >= half:
					continue
				var shores := 0
				for direction in Rules.DIRECTIONS:
					if ground.has(cell+direction) and not used.has(cell+direction):
						shores += 1
				if shores == 0:
					continue
				var score: int = (absi(cell.x-start.x)+absi(cell.y-start.y))*4096+cell.y*64+cell.x
				if score < best_score:
					best_score = score
					best = cell
	return best
