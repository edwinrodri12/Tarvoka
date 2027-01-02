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
const CLEARING := 4 # How far from its place a home looks for room.
const RING_EDGE := 3 # Rows between the top of the map and a home there.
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
# What a match may leave out (Edwin, 23-dic). Cities and factories always stay:
# without them nobody earns or recruits.
const OPTIONAL := ["armor_plant","artillery_depot","drone_center","airbase","shipyard"]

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
	if total > 2 and rules.get("ring",false):
		return _ring(dims,index,total,column)
	if total > 1:
		var row: int = int(round((float(index)+0.5)*float(dims.y)/float(total)-0.5))
		return Vector2i(column,row)
	if rules.has("row"):
		return Vector2i(column,int(rules["row"]))
	var middle := Vector2i(1,int(dims.y/2)-1)
	# The generated geography always keeps this column passable.
	return middle if _land(terrain,middle) else Vector2i(1,Scenarios.scale_y(2,dims))

# Everybody against everybody with six or eight: along the edges those in the
# middle had a rival above and another below, nine cells away, and ended with
# half of what the corners had. In a ring (this is its left half, three or four
# homes from top to bottom) each one has two neighbours, all equally far.
static func _ring(dims: Vector2i, index: int, total: int, column: int) -> Vector2i:
	var wide: int = dims.x-1
	var tall: int = dims.y-1
	var at: Vector2i
	if total == 3:
		if index == 1:
			return Vector2i(column,int(tall/2))
		at = Vector2i(roundi((wide+column-tall/2.0+RING_EDGE)/3.0),RING_EDGE)
	else:
		var away: float = ((wide+tall)/2.0-column-RING_EDGE)/2.0
		at = Vector2i(roundi((wide-away)/2.0),RING_EDGE) if index in [0,3] else Vector2i(column,roundi((tall-away)/2.0))
	return at if index*2 < total else Vector2i(at.x,tall-at.y)

# Away from the edges the land may be anything: the spot near the wished one
# with most room for the home city and its army in one piece.
static func _clearing(terrain: Array, ground: Dictionary, used: Dictionary, wish: Vector2i) -> Vector2i:
	var half: int = int(Rules.map_size(terrain).x/2)
	var best: Vector2i = wish
	var best_score := FAR
	for y in range(-CLEARING,CLEARING+1):
		for x in range(-CLEARING,CLEARING+1):
			var cell: Vector2i = wish+Vector2i(x,y)
			if cell.x < 1 or cell.x >= half or not ground.has(cell) or used.has(cell) or not _land(terrain,cell):
				continue
			var score: int = (absi(x)+absi(y))*3
			for row in range(-2,3):
				for column in range(4):
					var lot: Vector2i = cell+Vector2i(column,row)
					if lot.x >= half or not ground.has(lot) or used.has(lot) or not _land(terrain,lot):
						score += 2
			if score < best_score:
				best_score = score
				best = cell
	return best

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
# armies[side][seat], a list of cells. "ring" is for everybody against everybody.
static func deployment(terrain: Array, homes: Array = [1,1], seed: int = 0, without: Array = [], ring: bool = false) -> Dictionary:
	var dims: Vector2i = Rules.map_size(terrain)
	var none := {"sites":[],"armies":[[[]],[[]]]}
	if not Rules.valid_terrain(terrain) or not fits(dims,homes):
		return none
	var rules: Dictionary = plan(dims,seed)
	if ring:
		rules = rules.duplicate()
		rules["ring"] = true
	var upside: bool = turned(terrain)
	var start: Vector2i = _ashore(terrain,home(terrain,0,1,rules))
	var ground: Dictionary = Scenarios._geo_reachable_land(terrain,start)
	# The land is mirrored, so both edges are planned as if they were the left
	# one. Neutral buildings then avoid what either side has built.
	var used: Dictionary = {}
	var cities_of: Array = [[],[]]
	var armies: Array = [[],[]]
	for side in [0,1]:
		var taken: Dictionary = {}
		var needs: Dictionary = start_plan(dims,homes[side],homes[1-side])
		var own: Array = needs["own"].filter(func(kind): return kind not in without)
		for seat in range(homes[side]):
			var center: Vector2i = home(terrain,seat,homes[side],rules)
			if ring:
				center = _clearing(terrain,ground,taken,center)
			if not ground.has(center) or not _land(terrain,center):
				center = _nearest(terrain,ground,taken,center) # Never on an islet.
			var city: Array = _home_city(terrain,ground,taken,center,own)
			var army: Array[Vector2i] = _muster(terrain,ground,taken,center,int(needs["infantry"]))
			if city.size() != own.size()+1 or army.size() != int(needs["infantry"]):
				return none
			for site in city:
				if homes != [1,1]:
					site["seat"] = seat
			cities_of[side].append_array(city)
			armies[side].append(army)
		used.merge(taken)
	var left: Array = []
	if homes != [1,1]:
		left = _lanes(terrain,ground,used,rules,homes.max(),without)
		for side in armies[1]:
			for i in range(side.size()):
				side[i] = _across(side[i],dims,upside)
		for site in cities_of[1]:
			site["pos"] = _across(site["pos"],dims,upside)
			site["owner"] = 1
		return {"sites":cities_of[0]+cities_of[1]+_mirrored(left,dims,upside),"armies":armies}
	var cities: int = maxi(_count_cities(cities_of[0]),_count_cities(cities_of[1]))
	var towns: Array = rules["towns"]
	# A town without its plant grows around a city instead.
	var plants: Array = rules["plants"].filter(func(kind): return kind not in without)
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
	if "shipyard" not in without:
		for harbor in _harbors(terrain,ground,used,start):
			_place(left,used,harbor,"shipyard",-1)
	for side in armies[1]:
		for i in range(side.size()):
			side[i] = _across(side[i],dims,upside)
	return {"sites":_mirrored(cities_of[0],dims,upside)+_mirrored(left,dims,upside),"armies":armies}

# Neutral buildings of the left half when several commands share it (Edwin,
# 24-dic: "distribuirlo un poco más equitativo para todos"). The towns of a
# duel left some commands with none within reach. Now every command has a lane:
# one town on its way and one by the front, both at the same march from every
# home, with the same buildings, and its own way to the sea if there is one.
static func _lanes(terrain: Array, ground: Dictionary, used: Dictionary, rules: Dictionary, lanes: int, without: Array) -> Array:
	var dims: Vector2i = Rules.map_size(terrain)
	var half: int = int(dims.x/2)
	var centers: Array[Vector2i] = []
	var marches: Array = []
	for lane in range(lanes):
		var center: Vector2i = home(terrain,lane,lanes,rules)
		if rules.get("ring",false):
			center = _clearing(terrain,ground,{},center)
		if not ground.has(center) or not _land(terrain,center):
			center = _nearest(terrain,ground,{},center)
		centers.append(center)
		marches.append(march(terrain,center))
	# Cells of each lane: those its command reaches before the others.
	var region: Array = []
	for lane in range(lanes):
		region.append({})
	for cell: Vector2i in ground:
		if cell.x >= half or used.has(cell) or not _land(terrain,cell):
			continue
		var first := 0
		for lane in range(1,lanes):
			if int(marches[lane].get(cell,FAR)) < int(marches[first].get(cell,FAR)):
				first = lane
		region[first][cell] = int(marches[first].get(cell,FAR))
	# As far as the lane that reaches least, so the march is the same for all.
	var reach: int = half+2
	for lane in range(lanes):
		var far := 0
		for cell in region[lane]:
			far = maxi(far,region[lane][cell])
		reach = mini(reach,far)
	reach = maxi(reach,7)
	var kinds: Array = rules["plants"].filter(func(kind): return kind not in without)
	var each: int = maxi(3,int((int(rules["cities"])-lanes*(1+SHARED[dims]["own"].count("city")))/lanes))
	var left: Array = []
	var taken: Dictionary = {}
	for stop in range(2):
		var goal: int = maxi(5,int(reach*(45 if stop == 0 else 95)/100))
		var plant: String = str(kinds[stop]) if stop < kinds.size() else ""
		var houses: int = each-int(each/2) if stop == 0 else int(each/2)
		for lane in range(lanes):
			var town: Vector2i = _stop(region[lane],marches,lane,taken,goal,terrain,used)
			# In a ring a house that falls far is made up for by the next one.
			var owed := 0
			for i in range(houses+(1 if not plant.is_empty() else 0)):
				var cell: Vector2i = _beside(region[lane],marches[lane],town,goal-owed,used,terrain,ground)
				if cell.x < 0:
					break
				if rules.get("ring",false):
					owed = clampi(owed+int(marches[lane].get(cell,goal))-goal,-6,6)
				taken[cell] = true
				_place(left,used,cell,plant if i == 0 and not plant.is_empty() else "city",-1)
	if "shipyard" not in without:
		var seas_used: Dictionary = {}
		for harbor in _harbors(terrain,ground,used,centers[int(lanes/2)]):
			for sea in seas(terrain):
				if sea.has(harbor):
					seas_used[harbor] = sea
		var docks: Array[Vector2i] = []
		if seas_used.size() > 1:
			docks.append_array(seas_used.keys())
			for harbor in docks:
				_place(left,used,harbor,"shipyard",-1)
		elif seas_used.size() == 1:
			for lane in range(lanes):
				var harbor: Vector2i = _harbor(terrain,seas_used.values()[0],ground,used,centers[lane])
				_place(left,used,harbor,"shipyard",-1)
	return left

const FAR := 1 << 20

# Cost of walking from a cell to every other one, as the infantry pays it.
static func march(terrain: Array, start: Vector2i) -> Dictionary:
	var best: Dictionary = {start:0}
	var rings: Dictionary = {0:[start]}
	var at := 0
	while not rings.is_empty():
		for cell: Vector2i in rings.get(at,[]):
			if best[cell] < at:
				continue
			for direction in Rules.DIRECTIONS:
				var next: Vector2i = cell+direction
				if not Rules.inside(next,terrain):
					continue
				var step: int = Rules.movement_cost(str(terrain[next.y][next.x]))
				if step > 0 and at+step < int(best.get(next,FAR)):
					best[next] = at+step
					if not rings.has(at+step):
						rings[at+step] = []
					rings[at+step].append(next)
		rings.erase(at)
		at += 1
	return best

# Centre of a town: at the wished march and as clearly of this lane as can be.
static func _stop(region: Dictionary, marches: Array, lane: int, taken: Dictionary, goal: int, terrain: Array, used: Dictionary) -> Vector2i:
	var best := Vector2i(-1,-1)
	var best_score := FAR*FAR
	for cell: Vector2i in region:
		if used.has(cell):
			continue
		var other: int = FAR
		for i in range(marches.size()):
			if i != lane:
				other = mini(other,int(marches[i].get(cell,FAR)))
		var score: int = absi(region[cell]-goal)*30-mini(6,other-int(region[cell]))*8
		for town: Vector2i in taken:
			if absi(town.x-cell.x)+absi(town.y-cell.y) < 3:
				score += 60
		for side in Rules.DIRECTIONS:
			score += 0 if region.has(cell+side) else 6 # Room for its houses.
		score = score*4096+cell.y*64+cell.x
		if score < best_score:
			best_score = score
			best = cell
	return best

# Next building of a town: beside its centre, in the lane, at the same march.
static func _beside(region: Dictionary, marched: Dictionary, town: Vector2i, goal: int, used: Dictionary, terrain: Array, ground: Dictionary) -> Vector2i:
	if town.x < 0:
		return town
	var best := Vector2i(-1,-1)
	var best_score := FAR
	for cell: Vector2i in region:
		if used.has(cell):
			continue
		var away: Vector2i = (cell-town).abs()
		var score: int = (away.x*away.x+away.y*away.y)*12+absi(int(marched[cell])-goal)*5+(3 if str(terrain[cell.y][cell.x]) == "forest" else 0)
		score += (cell.x*7+cell.y*13)%5 # Not always the same shape.
		if score < best_score:
			best_score = score
			best = cell
	return best if best.x >= 0 else _nearest(terrain,ground,used,town)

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

# The wished cell or the closest one of the left half where a city can stand.
static func _ashore(terrain: Array, wish: Vector2i) -> Vector2i:
	if _land(terrain,wish):
		return wish
	var dims: Vector2i = Rules.map_size(terrain)
	var every: Dictionary = {}
	for y in range(dims.y):
		for x in range(int(dims.x/2)):
			every[Vector2i(x,y)] = true
	var found: Vector2i = _nearest(terrain,every,{},wish)
	return found if found.x >= 0 else wish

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

# Water where ships are of any use (Edwin, 23-dic): wide enough to manoeuvre,
# long enough to go somewhere and leading from one side to the other. Ponds,
# small lakes and the ditch along the front get no shipyard.
static func seas(terrain: Array) -> Array[Dictionary]:
	var dims: Vector2i = Rules.map_size(terrain)
	var seen: Dictionary = {}
	var result: Array[Dictionary] = []
	for y in range(dims.y):
		for x in range(int(dims.x/2)):
			var origin := Vector2i(x,y)
			if seen.has(origin) or not _wet(terrain,origin):
				continue
			var sea: Dictionary = {origin:true}
			var queue: Array[Vector2i] = [origin]
			seen[origin] = true
			var cursor := 0
			var west: int = x
			var east: int = x
			var open := 0
			while cursor < queue.size():
				var cell: Vector2i = queue[cursor]
				cursor += 1
				west = mini(west,cell.x)
				east = maxi(east,cell.x)
				open += int(_roomy(terrain,cell))
				for direction in Rules.DIRECTIONS:
					var next: Vector2i = cell+direction
					if _wet(terrain,next) and not seen.has(next):
						seen[next] = true
						sea[next] = true
						queue.append(next)
			if sea.size() >= maxi(18,int(dims.x*dims.y/20)) and (east-west+1)*3 >= dims.x and open*2 >= sea.size() and east >= int(dims.x/2):
				result.append(sea)
	return result

static func _wet(terrain: Array, cell: Vector2i) -> bool:
	return Rules.inside(cell,terrain) and str(terrain[cell.y][cell.x]) == "water"

# Part of a 2x2 block of water.
static func _roomy(terrain: Array, cell: Vector2i) -> bool:
	for side in [Vector2i(1,1),Vector2i(-1,1),Vector2i(1,-1),Vector2i(-1,-1)]:
		if _wet(terrain,cell+side) and _wet(terrain,cell+Vector2i(side.x,0)) and _wet(terrain,cell+Vector2i(0,side.y)):
			return true
	return false

# Shipyards of the left half: the closest useful water with a shore where an
# infantry can stand. On a turned map with two seas there is one on each, or
# the ships of both sides would never meet.
static func _harbors(terrain: Array, ground: Dictionary, used: Dictionary, start: Vector2i) -> Array[Vector2i]:
	var dims: Vector2i = Rules.map_size(terrain)
	var waters: Array[Dictionary] = seas(terrain)
	var result: Array[Vector2i] = []
	var first := Vector2i(-1,-1)
	for sea in waters:
		var cell: Vector2i = _harbor(terrain,sea,ground,used,start)
		if cell.x >= 0 and (first.x < 0 or absi(cell.x-start.x)+absi(cell.y-start.y) < absi(first.x-start.x)+absi(first.y-start.y)):
			first = cell
	if first.x < 0:
		return result
	result.append(first)
	var twin: Vector2i = _across(first,dims,turned(terrain))
	for sea in waters:
		if sea.has(twin) and not sea.has(first):
			var second: Vector2i = _harbor(terrain,sea,ground,used,start)
			if second.x < 0:
				result.clear()
			else:
				result.append(second)
	return result

static func _harbor(terrain: Array, sea: Dictionary, ground: Dictionary, used: Dictionary, start: Vector2i) -> Vector2i:
	var half: int = int(Rules.map_size(terrain).x/2)
	var best := Vector2i(-1,-1)
	var best_score := 1 << 30
	for cell: Vector2i in sea:
		if cell.x >= half or used.has(cell) or not Rules.DIRECTIONS.any(func(side): return ground.has(cell+side) and not used.has(cell+side)):
			continue
		var score: int = (absi(cell.x-start.x)+absi(cell.y-start.y)+(0 if _roomy(terrain,cell) else 4))*4096+cell.y*64+cell.x
		if score < best_score:
			best_score = score
			best = cell
	return best

# Standard skirmish on a drawn map: the usual spots of the shipyards may be a
# pond, so they go to the useful water or nowhere.
static func settle_shipyards(terrain: Array, economy: Dictionary) -> void:
	var dims: Vector2i = Rules.map_size(terrain)
	var start: Vector2i = home(terrain)
	var used: Dictionary = {}
	economy["sites"] = economy["sites"].filter(func(site): return site["kind"] != "shipyard")
	for site in economy["sites"]:
		used[site["pos"]] = true
	for harbor in _harbors(terrain,Scenarios._geo_reachable_land(terrain,start),used,start):
		for side in [0,1]:
			economy["sites"].append({"kind":"shipyard","pos":harbor if side == 0 else _across(harbor,dims,turned(terrain)),"owner":side,"produced_turn":-1})
