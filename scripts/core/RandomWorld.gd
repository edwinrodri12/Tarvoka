extends RefCounted

# "Todo al azar" (Edwin, 23-dic): the seed decides the relief, the kind of
# water, the roads, the crossings and the symmetry; the biome only says which
# of them are likely. Integers only, so every phone draws the same map, and
# frozen once released: saved battles rebuild their terrain from the seed.
#
# Only the left half is drawn. The right one is its mirror image or, on half
# of the maps, the same turned upside down, so both edges are equally good.
const Rules = preload("res://scripts/core/Rules.gd")
# Percentages of forest and mountain, and how often each kind of water comes.
static var BIOMES := {
	"temperate": {"forest":[12,38], "mountain":[4,18], "water":{"dry":3,"river":3,"stream":3,"lakes":3,"coast":2,"gulf":1}},
	"winter": {"forest":[15,40], "mountain":[10,30], "water":{"dry":3,"river":2,"stream":2,"lakes":4,"coast":2}},
	"canyon": {"forest":[3,14], "mountain":[20,38], "water":{"dry":5,"river":3,"stream":3}},
	"coastal": {"forest":[14,35], "mountain":[3,14], "water":{"coast":5,"gulf":3,"river":1,"isles":2}},
	"desert": {"forest":[2,12], "mountain":[8,28], "water":{"dry":6,"lakes":3,"river":1,"stream":1}},
	"tropical": {"forest":[30,52], "mountain":[4,18], "water":{"dry":1,"river":3,"stream":3,"lakes":2,"coast":3}},
	"wetland": {"forest":[14,32], "mountain":[0,8], "water":{"marsh":6,"lakes":3,"stream":2,"river":1}},
	"urban": {"forest":[5,18], "mountain":[0,6], "water":{"dry":4,"river":3,"stream":2,"coast":2}},
	"archipelago": {"forest":[14,34], "mountain":[3,14], "water":{"isles":6,"gulf":2,"coast":1}}
}
const ATTEMPTS := 10
const MIN_LAND := 42 # Percentage of the map that can be walked.
const LONGEST_LINK := 8 # Cells of road drawn to join a loose piece.
static var _last: Dictionary = {}

# "anchors" are the cells of the standard deployment: always dry land. Since
# edition 3 no road is wider than one cell, and since 4 none leads nowhere.
static func build(seed: int, dims: Vector2i, biome: String, anchors: Array, edition := 2) -> Array:
	var key: Array = [seed,dims,biome,edition]
	if _last.get("key") != key:
		_last = {"key":key, "map":_first_playable(seed,dims,biome,anchors,edition)}
	return _last["map"].duplicate(true)

static func _first_playable(seed: int, dims: Vector2i, biome: String, anchors: Array, edition: int) -> Array:
	var map: Array = []
	for attempt in range(ATTEMPTS+1):
		# The last one is always dry, so there is always a map.
		map = _draw(seed,attempt,dims,biome,anchors,attempt == ATTEMPTS,edition)
		if not map.is_empty():
			break
	return map

# Width of the strip on each edge kept for the home cities.
static func home_strip(dims: Vector2i) -> int:
	return 2 if dims.x < 16 else (3 if dims.x < 24 else (5 if dims.x < 32 else 6))

static func _between(rng: RandomNumberGenerator, low: int, high: int) -> int:
	return low if high <= low else low+int(rng.randi()%(high-low+1))

# Smooth noise 0..99 over the left half: random corners every "grain" cells.
static func _noise(rng: RandomNumberGenerator, half: int, height: int, grain: int) -> Array:
	var corners: Array = []
	for gy in range(int(height/grain)+2):
		var line: Array = []
		for gx in range(int(half/grain)+2):
			line.append(int(rng.randi()%100))
		corners.append(line)
	var field: Array = []
	for y in range(height):
		var gy: int = int(y/grain)
		var fy: int = y%grain
		var row: Array = []
		for x in range(half):
			var gx: int = int(x/grain)
			var fx: int = x%grain
			var top: int = corners[gy][gx]*(grain-fx)+corners[gy][gx+1]*fx
			var low: int = corners[gy+1][gx]*(grain-fx)+corners[gy+1][gx+1]*fx
			row.append(int((top*(grain-fy)+low*fy)/(grain*grain)))
		field.append(row)
	return field

# The value that leaves about "percent" of the cells above it.
static func _cut(field: Array, percent: int) -> int:
	var all: Array = []
	for row in field:
		all.append_array(row)
	all.sort()
	return 1000 if percent <= 0 else int(all[clampi(all.size()-int(all.size()*percent/100),0,all.size()-1)])

static func _choose(rng: RandomNumberGenerator, weights: Dictionary) -> String:
	var total := 0
	for name in weights:
		total += int(weights[name])
	var ticket: int = int(rng.randi()%total)
	for name in weights:
		ticket -= int(weights[name])
		if ticket < 0:
			return name
	return "dry"

static func _draw(seed: int, attempt: int, dims: Vector2i, biome: String, anchors: Array, dry: bool, edition: int, asphalt := false) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed*1000003+attempt*7919+dims.x*131+BIOMES.keys().find(biome)*17
	var look: Dictionary = BIOMES[biome]
	var half: int = int(dims.x/2)
	var height: int = dims.y
	var turned: bool = rng.randi()%2 == 1
	var strip: int = home_strip(dims)
	var coarse: int = maxi(2,mini(6,int(height/4)))
	# Relief.
	var woods: Array = _noise(rng,half,height,_between(rng,2,coarse))
	var hills: Array = _noise(rng,half,height,_between(rng,2,coarse))
	if rng.randi()%3 == 0:
		# Long ridges instead of round massifs.
		for row in hills:
			for x in range(half):
				row[x] = 50-absi(row[x]-50)
	var woods_cut: int = _cut(woods,_between(rng,look["forest"][0],look["forest"][1]))
	var hills_cut: int = _cut(hills,_between(rng,look["mountain"][0],look["mountain"][1]))
	var land: Array = []
	for y in range(height):
		var row: Array = []
		for x in range(half):
			row.append("mountain" if hills[y][x] >= hills_cut and x > strip else ("forest" if woods[y][x] >= woods_cut else "plain"))
		land.append(row)
	if biome == "urban":
		_streets(rng,land,half,height)
	var kind: String = "dry" if dry else _choose(rng,look["water"])
	_flood(rng,land,kind,half,height,strip,turned)
	for y in range(1,height-1):
		for x in range(strip+1):
			if land[y][x] == "water":
				land[y][x] = "plain"
	var ground: Array = land.duplicate(true)
	# Roads: how many ways lead across, where, and how much they wind.
	var ways: Array = []
	var wanted: int = _between(rng,1,2+int(height/14))
	if turned:
		wanted = maxi(1,int((wanted+1)/2))
	for i in range(wanted):
		var row: int = _between(rng,1,height-2)
		for other in ([row,height-1-row] if turned else [row]):
			if ways.all(func(way): return absi(way-other) >= 2):
				ways.append(other)
	# Turned maps need both ends of a way: a lone middle row meets itself.
	if turned:
		for row in ways.duplicate():
			if height-1-row not in ways:
				ways.append(height-1-row)
	var paved: bool = biome == "urban" or rng.randi()%4 != 0 or asphalt
	var winding: Array = _noise(rng,half,height,3)
	var spine: int = _between(rng,1,maxi(1,strip-2))
	var rows: Array = []
	for way in ways:
		rows.append_array(_road(land,way,_between(rng,1,height-2),spine,half,height,winding,paved))
	for y in range(rows.min(),rows.max()+1):
		_pave(land,Vector2i(spine,y),paved)
	# The posts of the standard deployment, joined to the nearest road.
	for anchor: Vector2i in anchors:
		for cell in [anchor,Vector2i(anchor.x,height-1-anchor.y)]:
			if cell.x >= half or cell.y < 1 or cell.y > height-2 or (cell != anchor and not turned):
				continue
			if land[cell.y][cell.x] == "mountain":
				land[cell.y][cell.x] = "plain"
			if land[cell.y][cell.x] != "water":
				continue
			land[cell.y][cell.x] = "plain"
			for reach in range(1,height):
				var up: int = cell.y-reach
				var down: int = cell.y+reach
				var found: int = up if up >= 1 and land[up][cell.x] == "road" else (down if down <= height-2 and land[down][cell.x] == "road" else -1)
				if found >= 0:
					for y in range(mini(found,cell.y),maxi(found,cell.y)+1):
						if land[y][cell.x] == "water":
							land[y][cell.x] = "road"
					break
	var map: Array = []
	for y in range(height):
		var row: Array = land[y].duplicate()
		for x in range(half,dims.x):
			row.append(land[height-1-y if turned else y][dims.x-1-x])
		map.append(row)
	var home := Vector2i(spine,rows[0])
	var usable := false
	# Edition 3 kept the wide roads when the water that came back drowned a post
	# or cut the map. Since 4 the posts stay dry and, if that is not enough, so
	# does every cell the road leaves.
	for dry_land in ([false] if edition == 3 else ([false,true] if edition > 3 else [])):
		var thin: Array = map.duplicate(true)
		_narrow(thin,ground,dims,turned,home,anchors if edition > 3 else [],dry_land)
		usable = _settle(thin,spine,rows[0],dims,turned) and anchors.all(func(cell): return thin[cell.y][cell.x] != "water" and thin[cell.y][cell.x] != "mountain")
		if usable:
			map = thin
			break
	if not usable and not _settle(map,spine,rows[0],dims,turned):
		return []
	if edition > 3 and not _loose(map,home,dims,turned).is_empty():
		# The bridges of a track looked like a broken road: pave all of it.
		if not paved:
			var whole: Array = _draw(seed,attempt,dims,biome,anchors,dry,edition,true)
			if not whole.is_empty():
				return whole
		_join(map,home,dims,turned)
		_narrow(map,ground,dims,turned,home,[],true)
	return map

# Pieces of road that do not belong to the network of either home.
static func _loose(map: Array, home: Vector2i, dims: Vector2i, turned: bool) -> Array:
	var seen: Dictionary = {}
	var pieces: Array = []
	for start in [home,_twin(home,dims,turned)]:
		if map[start.y][start.x] == "road" and not seen.has(start):
			_piece(map,start,dims,seen)
	for y in range(dims.y):
		for x in range(dims.x):
			if map[y][x] == "road" and not seen.has(Vector2i(x,y)):
				pieces.append(_piece(map,Vector2i(x,y),dims,seen))
	return pieces

static func _twin(cell: Vector2i, dims: Vector2i, turned: bool) -> Vector2i:
	return Vector2i(dims.x-1-cell.x,dims.y-1-cell.y if turned else cell.y)

static func _piece(map: Array, start: Vector2i, dims: Vector2i, seen: Dictionary) -> Array[Vector2i]:
	var cells: Array[Vector2i] = [start]
	seen[start] = true
	var cursor := 0
	while cursor < cells.size():
		for direction in Rules.DIRECTIONS:
			var next: Vector2i = cells[cursor]+direction
			if _is_road(map,next.x,next.y,dims) and not seen.has(next):
				seen[next] = true
				cells.append(next)
		cursor += 1
	return cells

# A loose piece gets a short road to the nearest other one. Without a way over
# open ground it goes back to being ground, which can still be walked. Always
# both of a pair, so the map stays even.
static func _join(map: Array, home: Vector2i, dims: Vector2i, turned: bool) -> void:
	for turn in range(dims.x*dims.y):
		var pieces: Array = _loose(map,home,dims,turned)
		if pieces.is_empty():
			return
		var link: Array[Vector2i] = _link(map,pieces[0],dims)
		for cell: Vector2i in (link if not link.is_empty() else pieces[0]):
			var twin: Vector2i = _twin(cell,dims,turned)
			map[cell.y][cell.x] = "plain" if link.is_empty() else "road"
			map[twin.y][twin.x] = map[cell.y][cell.x]

# The cells between a piece of road and the nearest road that is not part of it.
static func _link(map: Array, piece: Array[Vector2i], dims: Vector2i) -> Array[Vector2i]:
	var from: Dictionary = {}
	for cell in piece:
		from[cell] = cell
	var queue: Array[Vector2i] = piece.duplicate()
	var far: Dictionary = {}
	var cursor := 0
	while cursor < queue.size():
		var cell: Vector2i = queue[cursor]
		cursor += 1
		for direction in Rules.DIRECTIONS:
			var next: Vector2i = cell+direction
			if next.x < 0 or next.y < 0 or next.x >= dims.x or next.y >= dims.y or from.has(next):
				continue
			if map[next.y][next.x] == "road":
				var link: Array[Vector2i] = []
				while from[cell] != cell:
					link.append(cell)
					cell = from[cell]
				return link
			if map[next.y][next.x] in ["plain","forest"] and int(far.get(cell,0)) < LONGEST_LINK:
				from[next] = cell
				far[next] = int(far.get(cell,0))+1
				queue.append(next)
	return []

# Ways that run side by side become a single one, and the cells left over get
# back the ground they had. Always both of a pair, so the map stays even.
static func _narrow(map: Array, ground: Array, dims: Vector2i, turned: bool, home: Vector2i, posts: Array = [], dry_land := false) -> void:
	var half: int = int(dims.x/2)
	var wide: Array[Vector2i] = []
	for y in range(dims.y):
		for x in range(half):
			if _is_block(map,Vector2i(x,y),dims):
				wide.append(Vector2i(x,y))
	var changed := true
	while changed:
		changed = false
		for cell in wide:
			if cell != home and _is_spare(map,cell,dims):
				var twin := Vector2i(dims.x-1-cell.x,dims.y-1-cell.y if turned else cell.y)
				map[cell.y][cell.x] = "plain"
				if _is_spare(map,twin,dims):
					map[twin.y][twin.x] = "plain"
					changed = true
				else:
					map[cell.y][cell.x] = "road"
	# The stubs left by the cells that went away.
	var stubs: Array[Vector2i] = wide.filter(func(cell): return cell != home and map[cell.y][cell.x] == "road" and _ways(map,cell,dims) == 1)
	for cell in stubs:
		map[cell.y][cell.x] = "plain"
	for cell in wide:
		if map[cell.y][cell.x] == "plain":
			var kind: String = ground[cell.y][cell.x]
			var twin := Vector2i(dims.x-1-cell.x,dims.y-1-cell.y if turned else cell.y)
			if kind == "road" or (kind in ["water","mountain"] and (dry_land or cell in posts or twin in posts)):
				kind = "plain"
			map[cell.y][cell.x] = kind
			map[twin.y][twin.x] = map[cell.y][cell.x]

static func _is_road(map: Array, x: int, y: int, dims: Vector2i) -> bool:
	return x >= 0 and y >= 0 and x < dims.x and y < dims.y and map[y][x] == "road"

static func _ways(map: Array, cell: Vector2i, dims: Vector2i) -> int:
	var found := 0
	for direction in Rules.DIRECTIONS:
		found += int(_is_road(map,cell.x+direction.x,cell.y+direction.y,dims))
	return found

# Part of a square of four road cells.
static func _is_block(map: Array, cell: Vector2i, dims: Vector2i) -> bool:
	for y in [cell.y-1,cell.y]:
		for x in [cell.x-1,cell.x]:
			if _is_road(map,x,y,dims) and _is_road(map,x+1,y,dims) and _is_road(map,x,y+1,dims) and _is_road(map,x+1,y+1,dims):
				return true
	return false

# On the side of a wide road, and its neighbours stay joined without it.
static func _is_spare(map: Array, cell: Vector2i, dims: Vector2i) -> bool:
	if not _is_block(map,cell,dims) or _ways(map,cell,dims) == 4:
		return false
	var around: Array[bool] = []
	for step in [Vector2i(0,-1),Vector2i(1,-1),Vector2i(1,0),Vector2i(1,1),Vector2i(0,1),Vector2i(-1,1),Vector2i(-1,0),Vector2i(-1,-1)]:
		around.append(_is_road(map,cell.x+step.x,cell.y+step.y,dims))
	# Groups of joined neighbours that touch a side of the cell.
	var groups := 0
	for side in [0,2,4,6]:
		if around[side] and not (around[(side+7)%8] and around[(side+6)%8]):
			groups += 1
	return groups == 1

static func _pave(land: Array, cell: Vector2i, paved: bool) -> void:
	var kind: String = land[cell.y][cell.x]
	# A track only builds its bridges and passes; a road is always paved.
	if paved or kind == "water":
		land[cell.y][cell.x] = "road"
	elif kind == "mountain":
		land[cell.y][cell.x] = "plain"

# From the home strip to the middle of the map. Returns the rows it starts on.
static func _road(land: Array, goal: int, start: int, spine: int, half: int, height: int, winding: Array, paved: bool) -> Array:
	var row: int = start
	for x in range(spine,half):
		var wish: int = goal
		if x < half-3:
			wish = clampi(start+int((goal-start)*(x-spine)/maxi(1,half-3-spine))+int((winding[start][x]-50)/16),1,height-2)
		for y in range(mini(row,wish),maxi(row,wish)+1):
			_pave(land,Vector2i(x,y),paved)
		row = wish
	return [start]

static func _streets(rng: RandomNumberGenerator, land: Array, half: int, height: int) -> void:
	var step := Vector2i(_between(rng,3,6),_between(rng,3,6))
	var shift := Vector2i(_between(rng,0,2),_between(rng,0,2))
	for y in range(height):
		for x in range(half):
			if (x+shift.x)%step.x == 0 or (y+shift.y)%step.y == 0:
				land[y][x] = "road"

static func _flood(rng: RandomNumberGenerator, land: Array, kind: String, half: int, height: int, strip: int, turned: bool) -> void:
	if kind == "dry":
		return
	var rough: Array = _noise(rng,half,height,3)
	match kind:
		"river":
			# Along the front, or one on each side of it.
			var width: int = _between(rng,1,1+int(half/12))
			var from: int = half-width-(_between(rng,0,int(half/3)) if rng.randi()%2 == 0 else 0)
			for y in range(height):
				var bank: int = maxi(strip+1,from+int((rough[y][half-1]-50)/25))
				for x in range(bank,mini(half,bank+width)):
					land[y][x] = "water"
		"stream":
			# Across the map, from one home to the other.
			var width: int = _between(rng,1,1+int(height/16))
			var middle: int = int(height/2) if turned else _between(rng,2,height-3)
			var end: int = _between(rng,1,height-2)
			for x in range(strip+1,half):
				var row: int = middle+int((end-middle)*(half-1-x)/maxi(1,half-strip-2))
				if x < half-2:
					row += int((rough[middle][x]-50)/25)
				for y in range(row,row+width):
					if y >= 0 and y < height:
						land[y][x] = "water"
				if turned and x == half-1:
					land[height-1-middle][x] = "water"
		"lakes":
			for i in range(_between(rng,1,1+int(half*height/110))):
				var center := Vector2i(_between(rng,strip+2,half-1),_between(rng,1,height-2))
				_pool(land,rough,center,Vector2i(_between(rng,1,maxi(1,int(half/5))),_between(rng,1,maxi(1,int(height/7)))),half,height)
		"gulf":
			_pool(land,rough,Vector2i(half-1,int(height/2)),Vector2i(_between(rng,2,maxi(2,int(half/2))),_between(rng,2,maxi(2,int(height/3)))),half,height)
		"coast":
			var depth: int = _between(rng,1,1+int(height/6))
			var shores: int = _between(rng,0,2) # Top, bottom or both.
			for y in range(height):
				for x in range(half):
					var top: int = depth*(rough[y][x]+40)
					if (shores != 1 and y*100 < top) or (shores != 0 and (height-1-y)*100 < top):
						land[y][x] = "water"
		_:
			# Ponds everywhere, or islands in an open sea.
			var isles: bool = kind == "isles"
			var field: Array = _noise(rng,half,height,_between(rng,2,3) if not isles else _between(rng,3,5))
			var cut: int = _cut(field,_between(rng,38,52) if isles else _between(rng,22,38))
			for y in range(height):
				for x in range(strip+1,half):
					if field[y][x] >= cut or (isles and x >= half-1):
						land[y][x] = "water"

static func _pool(land: Array, rough: Array, center: Vector2i, reach: Vector2i, half: int, height: int) -> void:
	for y in range(maxi(0,center.y-reach.y-1),mini(height,center.y+reach.y+2)):
		for x in range(maxi(0,center.x-reach.x-1),mini(half,center.x+reach.x+2)):
			var far: int = (x-center.x)*(x-center.x)*100/(reach.x*reach.x)+(y-center.y)*(y-center.y)*100/(reach.y*reach.y)
			if far <= 70+rough[y][x]:
				land[y][x] = "water"

# Land nobody can walk to goes under water. False when both homes are not
# joined or too little land is left.
static func _settle(map: Array, spine: int, row: int, dims: Vector2i, turned: bool) -> bool:
	var reached: Dictionary = {Vector2i(spine,row):true}
	var queue: Array[Vector2i] = [Vector2i(spine,row)]
	var cursor := 0
	while cursor < queue.size():
		for direction in Rules.DIRECTIONS:
			var next: Vector2i = queue[cursor]+direction
			if next.x >= 0 and next.y >= 0 and next.x < dims.x and next.y < dims.y and not reached.has(next) and map[next.y][next.x] != "water":
				reached[next] = true
				queue.append(next)
		cursor += 1
	if not reached.has(Vector2i(dims.x-1-spine,dims.y-1-row if turned else row)) or queue.size()*100 < dims.x*dims.y*MIN_LAND:
		return false
	for y in range(dims.y):
		for x in range(dims.x):
			if map[y][x] != "water" and not reached.has(Vector2i(x,y)):
				map[y][x] = "water"
	return true