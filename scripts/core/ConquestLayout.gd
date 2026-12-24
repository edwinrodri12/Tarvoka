extends RefCounted

# Where the buildings stand (Edwin, 23-dic): every side starts with one city
# of its own, all its buildings together around the capital as in the classic
# turn-based games, with neutral towns nearby to conquer and more of them the
# bigger the map is. Pure and deterministic: the same terrain always gives the
# same sites, mirrored left-right so neither side starts with an advantage.
# The four fixed 10x8 maps keep the balanced layout of ConquestOpening.
const Rules = preload("res://scripts/core/Rules.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const World = preload("res://scripts/core/RandomWorld.gd")

# Per side. "own" are the buildings of the home city besides its capital and
# "towns" the centres of the neutral ones in the left half of the map: the
# first are clearly nearer to one side, the last look at the front line.
const PLANS := {
	Vector2i(10,8): {"own":["factory"], "towns":[Vector2i(3,1),Vector2i(3,6)],
		"cities":6, "infantry":2, "credits":400, "plants":["artillery_depot","armor_plant"]},
	Vector2i(24,18): {"own":["factory","armor_plant","artillery_depot","city","city"],
		"towns":[Vector2i(6,3),Vector2i(6,14),Vector2i(9,8)],
		"cities":14, "infantry":3, "credits":600, "plants":["drone_center","airbase"]},
	Vector2i(16,12): {"own":["factory","armor_plant","city"],
		"towns":[Vector2i(5,2),Vector2i(5,9)],
		"cities":9, "infantry":3, "credits":500, "plants":["artillery_depot","airbase"]},
	Vector2i(32,24): {"own":["factory","armor_plant","artillery_depot","city","city"],
		"towns":[Vector2i(6,4),Vector2i(6,19),Vector2i(10,11),Vector2i(13,5),Vector2i(13,18)],
		"cities":20, "infantry":4, "credits":700, "plants":["drone_center","airbase","factory","armor_plant"]},
	Vector2i(48,36): {"own":["factory","armor_plant","artillery_depot","airbase","city","city","city","city"],
		"towns":[Vector2i(8,7),Vector2i(8,28),Vector2i(13,17),Vector2i(19,5),Vector2i(19,30),Vector2i(20,13),Vector2i(20,22),Vector2i(14,11)],
		"cities":32, "infantry":5, "credits":900,
		"plants":["drone_center","airbase","factory","armor_plant","artillery_depot","factory"]},
	Vector2i(40,30): {"own":["factory","armor_plant","artillery_depot","airbase","city","city","city"],
		"towns":[Vector2i(7,6),Vector2i(7,23),Vector2i(11,14),Vector2i(16,4),Vector2i(16,25),Vector2i(17,12)],
		"cities":26, "infantry":4, "credits":800,
		"plants":["drone_center","airbase","factory","armor_plant","artillery_depot"]}
}
# With several commands on a side each one gets a smaller home city of its
# own, spread along that edge. A command alone against several starts with a
# bigger city, army and treasury.
const SHARED := {
	Vector2i(32,24): {"own":["factory","armor_plant","artillery_depot","city"], "infantry":3, "credits":650},
	Vector2i(48,36): {"own":["factory","armor_plant","artillery_depot","city","city"], "infantry":3, "credits":750},
	Vector2i(24,18): {"own":["factory","armor_plant","artillery_depot","city"], "infantry":3, "credits":600},
	Vector2i(40,30): {"own":["factory","armor_plant","artillery_depot","city","city"], "infantry":3, "credits":700}
}
const ALONE := {
	Vector2i(32,24): {"own":["factory","armor_plant","artillery_depot","airbase","city","city","city"], "infantry":5, "credits":1150},
	Vector2i(48,36): {"own":["factory","armor_plant","artillery_depot","airbase","drone_center","city","city","city","city"], "infantry":6, "credits":1500},
	Vector2i(24,18): {"own":["factory","armor_plant","artillery_depot","airbase","city","city","city"], "infantry":5, "credits":1000},
	Vector2i(40,30): {"own":["factory","armor_plant","artillery_depot","airbase","drone_center","city","city","city","city"], "infantry":5, "credits":1300}
}
const HOMES_PER_SIDE := {Vector2i(24,18):2, Vector2i(32,24):3, Vector2i(40,30):4, Vector2i(48,36):4}
const PLANTS := ["factory","armor_plant","artillery_depot","drone_center","airbase"]

# The home city: two rows of buildings and a street between them where the
# army forms up. Production looks at the front, the homes stay behind.
const HOME_LOTS := {
	"factory":[Vector2i(2,0)],
	"armor_plant":[Vector2i(2,-1)],
	"artillery_depot":[Vector2i(2,1)],
	"airbase":[Vector2i(2,2)],
	"drone_center":[Vector2i(2,-2)],
	"city":[Vector2i(0,-1),Vector2i(0,1),Vector2i(0,-2),Vector2i(0,2)]
}
const STREET := [Vector2i(1,0),Vector2i(1,-1),Vector2i(1,1),Vector2i(1,-2),Vector2i(1,2)]
# How a neutral town fills up around its centre: next to each other, never
# twice the same shape in a row.
const TOWNS := [
	[Vector2i(1,0), Vector2i(0,1), Vector2i(1,-1), Vector2i(-1,1), Vector2i(-1,-1)],
	[Vector2i(0,-1), Vector2i(-1,0), Vector2i(1,1), Vector2i(1,-1), Vector2i(0,2)],
	[Vector2i(0,1), Vector2i(1,0), Vector2i(-1,-1), Vector2i(1,-1), Vector2i(-1,1)]
]
const MIN_HARBOR := 12

# With a seed ("Todo al azar") the towns, what they make and how many cities
# there are change too; what each command starts with does not.
static func plan(dims: Vector2i, seed: int = 0) -> Dictionary:
	if seed == 0 or not PLANS.has(dims):
		return PLANS.get(dims,{})
	var rng := RandomNumberGenerator.new()
	rng.seed = seed*31+dims.x
	var result: Dictionary = PLANS[dims].duplicate()
	var usual: int = result["towns"].size()
	var many: int = maxi(1,usual-1)+int(rng.randi()%(int(usual/2)+2))
	var first: int = mini(int(dims.x/2)-2,World.home_strip(dims)+1)
	var spread: int = 3 if dims.x < 24 else 5
	var towns: Array = []
	for i in range(60):
		var spot := Vector2i(first+int(rng.randi()%(int(dims.x/2)-first)),1+int(rng.randi()%(dims.y-2)))
		if towns.size() < many and towns.all(func(town): return absi(town.x-spot.x)+absi(town.y-spot.y) >= spread):
			towns.append(spot)
	var plants: Array = []
	for i in range(mini(towns.size(),1+int(rng.randi()%(result["plants"].size()+1)))):
		var kind: String = PLANTS[rng.randi()%PLANTS.size()]
		plants.append(kind if plants.count(kind) == 0 else PLANTS[rng.randi()%PLANTS.size()])
	result["towns"] = towns
	result["plants"] = plants
	result["cities"] = maxi(4,int(result["cities"]*(75+int(rng.randi()%46))/100))
	# Where the homes stand: how far from the edge and, for one, on which row.
	result["inset"] = int(rng.randi()%maxi(1,World.home_strip(dims)-2))
	result["row"] = 3+int(rng.randi()%maxi(1,dims.y-6))
	return result

# What each command of a side starts with, given how many there are on both.
static func start_plan(dims: Vector2i, allies: int, rivals: int) -> Dictionary:
	if allies == 1 and rivals == 1:
		return plan(dims)
	if allies == 1:
		return ALONE.get(dims,{})
	var result: Dictionary = SHARED.get(dims,{})
	if allies < rivals and not result.is_empty():
		# Fewer but better supplied.
		result = {"own":result["own"]+["airbase"], "infantry":result["infantry"]+1, "credits":int(result["credits"]*3/2)}
	return result

static func fits(dims: Vector2i, homes: Array) -> bool:
	return PLANS.has(dims) and homes.max() <= int(HOMES_PER_SIDE.get(dims,1))

static func home(terrain: Array, index: int = 0, total: int = 1, rules: Dictionary = {}) -> Vector2i:
	var dims: Vector2i = Rules.map_size(terrain)
	var column: int = 1+int(rules.get("inset",0))
	if total > 1:
		var row: int = int(round((float(index)+0.5)*float(dims.y)/float(total)-0.5))
		return Vector2i(column,row)
	if rules.has("row"):
		return Vector2i(column,int(rules["row"]))
	var middle := Vector2i(1,int(dims.y/2)-1)
	# The generated geography always keeps this column passable.
	return middle if _land(terrain,middle) else Vector2i(1,Scenarios.scale_y(2,dims))

# Starting infantry of the left side: on the street of its home city.
static func infantry(terrain: Array) -> Array[Vector2i]:
	var dims: Vector2i = Rules.map_size(terrain)
	if not PLANS.has(dims):
		return []
	return deployment(terrain)["armies"][0][0]

static func _muster(terrain: Array, ground: Dictionary, used: Dictionary, start: Vector2i, count: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for i in range(count):
		# The street first; a bigger army goes on forming up before the city.
		var lot: Vector2i = STREET[i] if i < STREET.size() else Vector2i(3+int((i-STREET.size())/5),(i-STREET.size())%5-2)
		var cell: Vector2i = _nearest(terrain,ground,used,start+lot)
		if cell.x < 0:
			break
		used[cell] = true
		result.append(cell)
	return result

# Sites of the left home city; the capital is always the first one.
static func _home_city(terrain: Array, ground: Dictionary, used: Dictionary, start: Vector2i, own: Array) -> Array:
	var list: Array = []
	_place(list,used,start,"city",0)
	list[0]["capital"] = true # Shown as a headquarters; same income and rules.
	var taken: Dictionary = {}
	for kind in own:
		var lots: Array = HOME_LOTS[kind]
		var lot: Vector2i = lots[mini(int(taken.get(kind,0)),lots.size()-1)]
		taken[kind] = int(taken.get(kind,0))+1
		_place(list,used,_nearest(terrain,ground,used,start+lot),str(kind),0)
	return list

static func sites(terrain: Array) -> Array:
	return deployment(terrain)["sites"]

# "homes" are the commands on the left and on the right side. Returns the
# sites (those of a home city with its "seat": which one of that side) and
# armies[side][seat], a list of cells.
static func deployment(terrain: Array, homes: Array = [1,1], seed: int = 0) -> Dictionary:
	var dims: Vector2i = Rules.map_size(terrain)
	var none := {"sites":[],"armies":[[[]],[[]]]}
	if not Rules.valid_terrain(terrain) or not fits(dims,homes):
		return none
	var rules: Dictionary = plan(dims,seed)
	var upside: bool = turned(terrain)
	var start: Vector2i = home(terrain,0,1,rules)
	var ground: Dictionary = Scenarios._geo_reachable_land(terrain,start)
	# The land is mirrored, so both edges are planned as if they were the left
	# one. Neutral buildings then avoid what either side has built.
	var used: Dictionary = {}
	var cities_of: Array = [[],[]]
	var armies: Array = [[],[]]
	for side in [0,1]:
		var taken: Dictionary = {}
		var needs: Dictionary = start_plan(dims,homes[side],homes[1-side])
		for seat in range(homes[side]):
			var center: Vector2i = home(terrain,seat,homes[side],rules)
			var city: Array = _home_city(terrain,ground,taken,center,needs["own"])
			var army: Array[Vector2i] = _muster(terrain,ground,taken,center,int(needs["infantry"]))
			if city.size() != needs["own"].size()+1 or army.size() != int(needs["infantry"]):
				return none
			for site in city:
				if homes != [1,1]:
					site["seat"] = seat
			cities_of[side].append_array(city)
			armies[side].append(army)
		used.merge(taken)
	var left: Array = []
	var cities: int = maxi(_count_cities(cities_of[0]),_count_cities(cities_of[1]))
	var towns: Array = rules["towns"]
	var plants: Array = rules["plants"]
	# The first towns grow around a plant, the others around a city.
	var lots: Array = []
	for i in range(towns.size()):
		var streets: Array = TOWNS[i%TOWNS.size()].duplicate()
		if i < plants.size():
			_place(left,used,_nearest(terrain,ground,used,towns[i]),str(plants[i]),-1)
		else:
			streets.push_front(Vector2i.ZERO)
		lots.append(streets)
	var turn := 0
	while cities < int(rules["cities"]) and turn < towns.size()*TOWNS[0].size():
		var town: int = turn%towns.size()
		var cell: Vector2i = _nearest(terrain,ground,used,towns[town]+lots[town][int(turn/towns.size())])
		turn += 1
		if cell.x < 0:
			break
		_place(left,used,cell,"city",-1)
		cities += 1
	var harbor: Vector2i = _harbor(terrain,ground,used,start)
	if harbor.x >= 0:
		_place(left,used,harbor,"shipyard",-1)
	for side in armies[1]:
		for i in range(side.size()):
			side[i] = _across(side[i],dims,upside)
	var result: Array = []
	if homes == [1,1]:
		result = _mirrored(cities_of[0],dims,upside)
	else:
		result = cities_of[0]
		for site in cities_of[1]:
			site["pos"] = _across(site["pos"],dims,upside)
			site["owner"] = 1
			result.append(site)
	return {"sites":result+_mirrored(left,dims,upside),"armies":armies}

# The right half is the mirror image of the left one or, on some of the maps
# of RandomWorld, the same turned upside down.
static func turned(terrain: Array) -> bool:
	var last: int = Rules.map_size(terrain).x-1
	for row in terrain:
		for x in range(int((last+1)/2)):
			if row[x] != row[last-x]:
				return true
	return false

static func _across(cell: Vector2i, dims: Vector2i, upside: bool) -> Vector2i:
	return Vector2i(dims.x-1-cell.x,dims.y-1-cell.y if upside else cell.y)

static func _count_cities(list: Array) -> int:
	return list.filter(func(site): return site["kind"] == "city").size()

static func _mirrored(left: Array, dims: Vector2i, upside: bool) -> Array:
	var result: Array = []
	for site in left:
		result.append(site)
		var twin: Dictionary = site.duplicate()
		twin["pos"] = _across(site["pos"],dims,upside)
		twin["owner"] = 1 if site["owner"] == 0 else -1
		result.append(twin)
	return result

# Standard skirmish on the medium and large maps: the same installations as
# always (nothing added or removed), but each side has them together in its
# home city instead of lined up along the edge, with its army in front.
static func gather(terrain: Array, economy: Dictionary, units: Array) -> bool:
	var dims: Vector2i = Rules.map_size(terrain)
	if dims == Vector2i(10,8) or not PLANS.has(dims):
		return false
	var upside: bool = turned(terrain)
	var ground: Dictionary = Scenarios._geo_reachable_land(terrain,home(terrain))
	var own: Array = []
	var stay: Array = []
	var used: Dictionary = {}
	var capital := false
	for site in economy["sites"]:
		if site["owner"] == 0 and HOME_LOTS.has(site["kind"]):
			if site["kind"] == "city" and not capital:
				capital = true
			else:
				own.append(site["kind"])
		elif site["owner"] != 1 or site["kind"] == "shipyard":
			stay.append(site)
			used[site["pos"]] = true
			used[_across(site["pos"],dims,upside)] = true
	if not capital:
		return false
	var city: Array = _home_city(terrain,ground,used,home(terrain),own)
	if city.size() != own.size()+1:
		return false
	var army: Array = units.filter(func(unit): return unit["faction"] == 0 and str(unit.get("domain","ground")) != "naval")
	var posts: Array[Vector2i] = _muster(terrain,ground,used,home(terrain),army.size())
	if posts.size() != army.size():
		return false
	var twins: Dictionary = {}
	for i in range(army.size()):
		twins[army[i]["pos"]] = posts[i]
	for unit in units:
		var side: Vector2i = unit["pos"]
		if unit["faction"] == 1:
			side.x = dims.x-1-side.x
		if not twins.has(side):
			return false
	for unit in units:
		var post: Vector2i = unit["pos"]
		if unit["faction"] == 1:
			post = twins[Vector2i(dims.x-1-post.x,post.y)]
			unit["pos"] = _across(post,dims,upside)
		else:
			unit["pos"] = twins[post]
	economy["sites"] = _mirrored(city,dims,upside)+stay
	return true

static func _place(list: Array, used: Dictionary, cell: Vector2i, kind: String, owner: int) -> void:
	if cell.x < 0:
		return
	used[cell] = true
	var site := {"kind":kind,"pos":cell,"owner":owner}
	if kind != "city":
		site["produced_turn"] = -1
	list.append(site)

static func _land(terrain: Array, cell: Vector2i) -> bool:
	return Rules.inside(cell,terrain) and str(terrain[cell.y][cell.x]) in ["plain","road","forest"]

# Closest free ground to the wished cell, in the left half and connected to
# the capital. Open ground wins over a forest at the same distance.
static func _nearest(terrain: Array, ground: Dictionary, used: Dictionary, wish: Vector2i) -> Vector2i:
	var half: int = int(Rules.map_size(terrain).x/2)
	var best := Vector2i(-1,-1)
	var best_score := 1 << 30
	for cell in ground:
		if cell.x >= half or used.has(cell) or not _land(terrain,cell):
			continue
		var score: int = (absi(cell.x-wish.x)+absi(cell.y-wish.y))*10
		if str(terrain[cell.y][cell.x]) == "forest":
			score += 5 # Only breaks ties: a clearing is opened for buildings.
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
