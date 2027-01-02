extends RefCounted

# Tools of the map editor, without any interface: brushes, shapes, fill,
# symmetry, buildings, armies, resizing, automatic ground and bases, undo.
# Everything between begin() and finish() is one step of undo.
const Map = preload("res://scripts/community/PlayerMap.gd")
const Layout = preload("res://scripts/core/ConquestLayout.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const LIMIT := 60

enum Mirror { NONE, SIDES, ENDS, TURN }

var data: Dictionary = {}
var mirror: int = Mirror.NONE
# What the last step could not do or had to remove, for the player.
var remark := ""
var _undo: Array = []
var _redo: Array = []
var _before: Dictionary = {}

func open(document: Dictionary) -> bool:
	if not Map.valid(document):
		return false
	data = document.duplicate(true)
	_undo.clear()
	_redo.clear()
	_before = {}
	remark = ""
	return true

func size() -> Vector2i:
	return Rules.map_size(data["terrain"])

func can_undo() -> bool:
	return not _undo.is_empty()

func can_redo() -> bool:
	return not _redo.is_empty()

func begin() -> void:
	if _before.is_empty():
		_before = data.duplicate(true)
		remark = ""

# True when the step changed something.
func finish() -> bool:
	if _before.is_empty():
		return false
	var old: Dictionary = _before
	_before = {}
	if data == old:
		return false
	if not Map.valid(data):
		data = old
		remark = "Ese cambio no cabe en el mapa."
		return false
	_undo.append(old)
	if _undo.size() > LIMIT:
		_undo.pop_front()
	_redo.clear()
	return true

func cancel() -> void:
	if not _before.is_empty():
		data = _before
		_before = {}

func undo() -> bool:
	cancel()
	if _undo.is_empty():
		return false
	_redo.append(data)
	data = _undo.pop_back()
	return true

func redo() -> bool:
	cancel()
	if _redo.is_empty():
		return false
	_undo.append(data)
	data = _redo.pop_back()
	return true

# --- shapes -----------------------------------------------------------------

func brush(center: Vector2i, wide: int) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var reach: int = int(wide/2)
	for y in range(center.y-reach,center.y+reach+1):
		for x in range(center.x-reach,center.x+reach+1):
			if Rules.inside(Vector2i(x,y),data["terrain"]):
				cells.append(Vector2i(x,y))
	return cells

# Without gaps at the corners, so a road drawn with it can be driven.
func line(from: Vector2i, to: Vector2i, wide: int = 1) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var at := from
	var span := (to-from).abs()
	var step := Vector2i(signi(to.x-from.x),signi(to.y-from.y))
	var drift: int = span.x-span.y
	while true:
		for cell in brush(at,wide):
			if cell not in cells:
				cells.append(cell)
		if at == to:
			return cells
		if at.y == to.y or (at.x != to.x and drift >= 0):
			at.x += step.x
			drift -= 2*span.y
		else:
			at.y += step.y
			drift += 2*span.x
	return cells

func rectangle(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for y in range(mini(from.y,to.y),maxi(from.y,to.y)+1):
		for x in range(mini(from.x,to.x),maxi(from.x,to.x)+1):
			if Rules.inside(Vector2i(x,y),data["terrain"]):
				cells.append(Vector2i(x,y))
	return cells

# All the ground of the same kind that touches this tile.
func area(start: Vector2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if not Rules.inside(start,data["terrain"]):
		return cells
	var kind: String = data["terrain"][start.y][start.x]
	var seen: Dictionary = {start:true}
	cells.append(start)
	var cursor := 0
	while cursor < cells.size():
		for direction in Rules.DIRECTIONS:
			var next: Vector2i = cells[cursor]+direction
			if not seen.has(next) and Rules.inside(next,data["terrain"]) and data["terrain"][next.y][next.x] == kind:
				seen[next] = true
				cells.append(next)
		cursor += 1
	return cells

func across(cell: Vector2i) -> Vector2i:
	var last: Vector2i = size()-Vector2i.ONE
	match mirror:
		Mirror.SIDES:
			return Vector2i(last.x-cell.x,cell.y)
		Mirror.ENDS:
			return Vector2i(cell.x,last.y-cell.y)
		Mirror.TURN:
			return last-cell
	return cell

# --- content ----------------------------------------------------------------

func paint(cells: Array, kind: String) -> void:
	if kind not in Map.KINDS:
		return
	var changed: Dictionary = {}
	for cell: Vector2i in cells:
		for target in [cell,across(cell)]:
			if Rules.inside(target,data["terrain"]) and data["terrain"][target.y][target.x] != kind:
				data["terrain"][target.y][target.x] = kind
				changed[target] = true
	_clear_misfits(changed)

# Whatever cannot stay on the new ground leaves the map.
func _clear_misfits(cells: Dictionary) -> void:
	var gone := 0
	for list in ["sites","units","signals"]:
		var stay: Array = []
		for item in data[list]:
			var cell: Vector2i = Map.cell_of(item)
			var tile: String = data["terrain"][cell.y][cell.x]
			if not cells.has(cell) or (Map.fits_unit(item["role"],tile) if list == "units" else Map.fits_site(item.get("kind","city"),tile)):
				stay.append(item)
		gone += data[list].size()-stay.size()
		data[list] = stay
	if gone > 0:
		remark = "Se retiró lo que no podía quedarse en ese terreno (%d)." % gone

func site_at(cell: Vector2i) -> Dictionary:
	for site in data["sites"]:
		if Map.cell_of(site) == cell:
			return site
	return {}

func units_at(cell: Vector2i) -> Array:
	return data["units"].filter(func(unit): return Map.cell_of(unit) == cell)

func signal_at(cell: Vector2i) -> bool:
	return data["signals"].any(func(mast): return Map.cell_of(mast) == cell)

func _twins(cell: Vector2i, owner: int) -> Array:
	var other: Vector2i = across(cell)
	return [[cell,owner]] if other == cell else [[cell,owner],[other,Map.partner(data,owner) if owner >= 0 else -1]]

func build(cell: Vector2i, kind: String, owner: int) -> void:
	if not Rules.inside(cell,data["terrain"]) or kind not in Map.SITES:
		return
	if kind == Map.HEADQUARTERS and owner < 0:
		remark = "El cuartel general necesita un mando."
		return
	for twin in _twins(cell,owner):
		var at: Vector2i = twin[0]
		if kind == Map.HEADQUARTERS and twin[1] < 0:
			continue
		if data["terrain"][at.y][at.x] == "mountain" and kind != "shipyard":
			data["terrain"][at.y][at.x] = "plain" # Builders level the ground.
		if not Map.fits_site(kind,data["terrain"][at.y][at.x]):
			remark = "El astillero va en el agua, junto a la costa." if kind == "shipyard" else "Ese edificio no puede ir en el agua."
			continue
		data["sites"] = data["sites"].filter(func(site): return Map.cell_of(site) != at and (kind != Map.HEADQUARTERS or site["kind"] != kind or site["owner"] != twin[1]))
		data["signals"] = data["signals"].filter(func(mast): return Map.cell_of(mast) != at)
		if data["sites"].size() >= Map.MAX_SITES:
			remark = "El mapa ya tiene el máximo de %d edificios." % Map.MAX_SITES
			return
		data["sites"].append({"kind":kind,"owner":twin[1],"x":at.x,"y":at.y})

func deploy(cell: Vector2i, role: String, command: int) -> void:
	if not Rules.inside(cell,data["terrain"]) or command < 0 or not Map.Roles.valid(role):
		return
	var flies: bool = Map.domain_of(role) == Domains.AIR
	for twin in _twins(cell,command):
		var at: Vector2i = twin[0]
		if twin[1] < 0:
			continue
		if not Map.fits_unit(role,data["terrain"][at.y][at.x]):
			remark = "Los barcos van en el agua." if Map.domain_of(role) == Domains.NAVAL else "Esa unidad no puede empezar ahí."
			continue
		data["units"] = data["units"].filter(func(unit): return Map.cell_of(unit) != at or (Map.domain_of(unit["role"]) == Domains.AIR) != flies)
		if data["units"].size() >= Map.MAX_UNITS:
			remark = "El mapa ya tiene el máximo de %d unidades." % Map.MAX_UNITS
			return
		data["units"].append({"command":twin[1],"role":role,"x":at.x,"y":at.y})

func raise_signal(cell: Vector2i) -> void:
	for at in ([cell] if across(cell) == cell else [cell,across(cell)]):
		if not Rules.inside(at,data["terrain"]) or signal_at(at):
			continue
		if not Map.fits_site("city",data["terrain"][at.y][at.x]) or not site_at(at).is_empty():
			remark = "La antena necesita un terreno libre."
		elif data["signals"].size() >= Map.Relays.MAX_NODES:
			remark = "Caben %d antenas como máximo." % Map.Relays.MAX_NODES
		else:
			data["signals"].append({"x":at.x,"y":at.y})

# Takes away the top thing on each tile: units first, then buildings.
func erase(cells: Array) -> void:
	var wanted: Dictionary = {}
	for cell: Vector2i in cells:
		wanted[cell] = true
		wanted[across(cell)] = true
	for cell: Vector2i in wanted:
		var here := func(item): return Map.cell_of(item) == cell
		if data["units"].any(here):
			data["units"] = data["units"].filter(func(item): return Map.cell_of(item) != cell)
		else:
			data["sites"] = data["sites"].filter(func(item): return Map.cell_of(item) != cell)
			data["signals"] = data["signals"].filter(func(item): return Map.cell_of(item) != cell)

# Carries what stands on a tile to another one, keeping its side.
func carry(from: Vector2i, to: Vector2i) -> void:
	if from == to or not Rules.inside(to,data["terrain"]):
		return
	var tile: String = data["terrain"][to.y][to.x]
	var moving: Array = units_at(from)
	if moving.is_empty():
		var site: Dictionary = site_at(from)
		if not site.is_empty() and site_at(to).is_empty() and not signal_at(to) and Map.fits_site(site["kind"],tile):
			site["x"] = to.x
			site["y"] = to.y
			return
	elif units_at(to).is_empty() and moving.all(func(unit): return Map.fits_unit(unit["role"],tile)):
		for unit in moving:
			unit["x"] = to.x
			unit["y"] = to.y
		return
	remark = "No se puede mover ahí."

# --- the whole map ----------------------------------------------------------

func change(key: String, value: Variant) -> bool:
	begin()
	data[key] = value
	return finish()

func set_match(format: String) -> bool:
	begin()
	data["match"] = format
	var total: int = Map.sides(data).size()
	while data["credits"].size() < total:
		data["credits"].append(data["credits"][0])
	data["credits"] = data["credits"].slice(0,total)
	var left: int = data["units"].size()
	data["units"] = data["units"].filter(func(unit): return unit["command"] < total)
	left -= data["units"].size()
	# A building without its command waits for whoever takes it.
	for site in data["sites"]:
		if site["owner"] >= total:
			site["owner"] = -1
			if site["kind"] == Map.HEADQUARTERS:
				site["kind"] = "city"
	if left > 0:
		remark = "Unidades retiradas de los mandos que ya no juegan: %d." % left
	return finish()

# Keeps the drawing: what no longer fits is cut, the rest is new plain.
func resize(wanted: Vector2i) -> bool:
	if not Rules.supported_size(wanted) or wanted == size():
		return false
	begin()
	var old: Vector2i = size()
	var shift: Vector2i = (wanted-old)/2
	var ground: Array = Map.blank(wanted)["terrain"]
	for y in range(wanted.y):
		for x in range(wanted.x):
			var from := Vector2i(x,y)-shift
			if from.x >= 0 and from.y >= 0 and from.x < old.x and from.y < old.y:
				ground[y][x] = data["terrain"][from.y][from.x]
	data["terrain"] = ground
	for list in ["sites","units","signals"]:
		var stay: Array = []
		for item in data[list]:
			item["x"] += shift.x
			item["y"] += shift.y
			if Rules.inside(Map.cell_of(item),ground):
				stay.append(item)
		data[list] = stay
	return finish()

func flood_with(kind: String) -> bool:
	begin()
	paint(rectangle(Vector2i.ZERO,size()-Vector2i.ONE),kind)
	return finish()

# One half is copied over the other, with its buildings and armies.
func copy_half(way: int) -> bool:
	begin()
	var usual: int = mirror
	mirror = way
	var dims: Vector2i = size()
	var keeps := func(cell: Vector2i) -> bool:
		var twin: Vector2i = across(cell)
		return cell.y < twin.y if way == Mirror.ENDS else (cell.x < twin.x or (cell.x == twin.x and cell.y <= twin.y))
	for y in range(dims.y):
		for x in range(dims.x):
			var cell := Vector2i(x,y)
			if keeps.call(cell):
				var twin: Vector2i = across(cell)
				data["terrain"][twin.y][twin.x] = data["terrain"][y][x]
	for list in ["sites","units","signals"]:
		var seat: String = "owner" if list == "sites" else "command"
		var half: Array = data[list].filter(func(item): return keeps.call(Map.cell_of(item)))
		for item in half.duplicate():
			var twin: Vector2i = across(Map.cell_of(item))
			if twin == Map.cell_of(item):
				continue
			var copy: Dictionary = item.duplicate()
			copy["x"] = twin.x
			copy["y"] = twin.y
			if copy.has(seat) and copy[seat] >= 0:
				copy[seat] = Map.partner(data,copy[seat])
				if copy[seat] < 0 and list == "units":
					continue
			if copy.get("kind","") == Map.HEADQUARTERS and (copy["owner"] < 0 or half.any(func(other): return other.get("kind","") == copy["kind"] and other["owner"] == copy["owner"])):
				copy["kind"] = "city"
			half.append(copy)
		data[list] = half
	mirror = usual
	return finish()

func random_ground(seed: int, biome: String) -> bool:
	begin()
	data["biome"] = biome
	data["terrain"] = Scenarios.selected_terrain(Scenarios.WORLD_SCENARIO_ID,size(),seed,biome).duplicate(true)
	var everything: Dictionary = {}
	for cell in rectangle(Vector2i.ZERO,size()-Vector2i.ONE):
		everything[cell] = true
	_clear_misfits(everything)
	return finish()

func has_room_for_bases() -> bool:
	var order: Array = Map.sides(data)
	return Layout.fits(size(),[order.count(0),order.count(1)])

# The same fair deployment as the skirmish, ready to be changed by hand.
func automatic_bases() -> bool:
	var order: Array = Map.sides(data)
	var homes: Array = [order.count(0),order.count(1)]
	if not Layout.fits(size(),homes):
		remark = "Este tamaño no tiene sitio para %d mandos: elige uno mayor." % order.size()
		return false
	if not Layout.turned(data["terrain"]):
		pass
	elif range(size().y).any(func(y): return range(size().x).any(func(x): return data["terrain"][y][x] != data["terrain"][size().y-1-y][size().x-1-x])):
		remark = "Las bases automáticas necesitan un mapa simétrico: usa antes «Copiar mitad»."
		return false
	var plan: Dictionary = Layout.deployment(data["terrain"],homes,0,[],Map.free_for_all(data))
	if plan["sites"].is_empty():
		remark = "No hay terreno suficiente para las bases."
		return false
	begin()
	var seats: Array = [[],[]]
	for command in range(order.size()):
		seats[order[command]].append(command)
	data["sites"] = []
	data["units"] = []
	data["signals"] = []
	for site in plan["sites"]:
		var owner: int = -1 if site["owner"] < 0 else seats[site["owner"]][site.get("seat",0)]
		data["sites"].append({"kind":Map.HEADQUARTERS if site.get("capital",false) and owner >= 0 else site["kind"],
			"owner":owner,"x":site["pos"].x,"y":site["pos"].y})
	for side in [0,1]:
		for seat in range(homes[side]):
			for cell in plan["armies"][side][seat]:
				data["units"].append({"command":seats[side][seat],"role":"line","x":cell.x,"y":cell.y})
	for command in range(order.size()):
		data["credits"][command] = int(Layout.start_plan(size(),homes[order[command]],homes[1-order[command]])["credits"])
	return finish()

func clear_content() -> bool:
	begin()
	for list in ["sites","units","signals"]:
		data[list] = []
	return finish()
