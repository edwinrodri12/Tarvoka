extends RefCounted

# Edwin (24-dic): every story chapter has a map of its own, as large as a
# skirmish one. The missions keep the places of their first edition (10 x 8);
# the new maps contain that ground with country around it, so each place moves
# by ORIGIN. A state says by its size which edition it was started on: games
# and results saved before this keep their old map and rules forever.
const Rules = preload("res://scripts/core/Rules.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Atlas = preload("res://scripts/core/CampaignAtlas.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Turns = preload("res://scripts/core/Turns.gd")
const SIZE := Vector2i(16,12)
const ORIGIN := Vector2i(3,2)
const FIRST := 1
const COUNTRY := 2
const LATEST := 3
# Edwin (24-dic): too many chapters with nothing but infantry. Since the third
# edition a vehicle or an aircraft joins these early missions, and the rival
# brings its own where there is a fight. [id, side, place on the first map,
# role]. The ids are only used here: they tell the edition of a state.
const REINFORCEMENTS := {
	"C01":[["V1",0,Vector2i(0,2),"tank"],["W1",1,Vector2i(9,4),"ifv"]],
	"C02":[["V1",0,Vector2i(0,4),"uav_recon"]],
	"C03":[["V1",0,Vector2i(0,3),"transport_heli"]],
	"C04":[["V1",0,Vector2i(0,4),"ifv"]],
	"C05":[["V1",0,Vector2i(0,4),"apc"]],
	"C08":[["V1",0,Vector2i(2,4),"tank"],["W1",1,Vector2i(9,5),"ifv"]],
	"C09":[["V1",0,Vector2i(1,4),"ifv"],["W1",1,Vector2i(9,3),"ifv"]],
	"C10":[["V1",0,Vector2i(1,2),"attack_heli"],["W1",1,Vector2i(8,1),"mobile_aa"]],
	# These three could be won in their very first turn. What comes now also
	# changes what there is to do: their scripts ask for reinforced().
	"C11":[["V1",0,Vector2i(0,3),"artillery"],["V2",0,Vector2i(-3,3),"logistics"],["W1",1,Vector2i(12,5),"ifv"]],
	"C18":[["W1",1,Vector2i(12,8),"fpv"]],
	"C41":[["V1",0,Vector2i(-3,4),"apc"],["W1",1,Vector2i(5,-2),"line"]]
}
const REINFORCEMENT_IDS := ["V1","V2","W1"]
const TILES := {"f":"forest","=":"road","^":"mountain","~":"water"}
# Buildings that only dress the ground; the tile under them is a plain one.
const SCENERY := {"c":"city","b":"factory","w":"armor_plant","t":"artillery_depot","d":"drone_center","a":"airbase","p":"shipyard"}

# The edition of the missions that start from now on.
static var edition := LATEST

static func _field(state: Dictionary) -> Dictionary:
	return state.get("field",state.get("battle",state))

static func edition_of(state: Dictionary) -> int:
	if Rules.map_size(_field(state).get("terrain",[])) != SIZE:
		return FIRST
	return LATEST if reinforced(state) else COUNTRY

static func reinforced(state: Dictionary) -> bool:
	var units: Variant = _field(state).get("units")
	return units is Array and units.any(func(unit): return unit is Dictionary and unit.get("id") in REINFORCEMENT_IDS)

# The ids of a mission script that take part in this state.
static func present(state: Dictionary, ids: Variant) -> Array:
	var names: Array = ids.keys() if ids is Dictionary else ids
	if reinforced(state):
		return names
	return names.filter(func(id): return id not in REINFORCEMENT_IDS)

static func origin(state: Dictionary) -> Vector2i:
	return ORIGIN if Rules.map_size(_field(state).get("terrain",[])) == SIZE else Vector2i.ZERO

# A place of the mission script, or a list or table of them, on the map of
# this state.
static func at(state: Dictionary, place: Variant) -> Variant:
	var by: Vector2i = origin(state)
	return place if by == Vector2i.ZERO else _moved(place,by)

static func _moved(value: Variant, by: Vector2i) -> Variant:
	if value is Vector2i:
		return value+by
	if value is Array:
		var list: Array = value.duplicate()
		for i in range(list.size()):
			list[i] = _moved(list[i],by)
		return list
	if value is Dictionary:
		var table := {}
		for key in value:
			table[_moved(key,by)] = _moved(value[key],by)
		return table
	return value

static func drawn(chapter: String) -> bool:
	return Atlas.ROWS.has(chapter)

static func ground(chapter: String) -> Array:
	var terrain: Array = []
	for line in Atlas.ROWS[chapter]:
		var row: Array = []
		for tile in line:
			row.append(TILES.get(tile,"plain"))
		terrain.append(row)
	return terrain

# The ground a state of this chapter must have, given the first one.
static func expected(chapter: String, state: Dictionary, first: Array) -> Array:
	return ground(chapter) if edition_of(state) != FIRST and drawn(chapter) else first

static func scenery(chapter: String, state: Dictionary) -> Array:
	var sites: Array = []
	if edition_of(state) == FIRST or not drawn(chapter):
		return sites
	var rows: Array = Atlas.ROWS[chapter]
	for y in range(SIZE.y):
		for x in range(SIZE.x):
			if SCENERY.has(rows[y][x]):
				sites.append({"kind":SCENERY[rows[y][x]],"pos":Vector2i(x,y),"owner":-1})
	return sites

static func _reinforce(chapter: String, field: Dictionary) -> void:
	for entry in REINFORCEMENTS.get(chapter,[]):
		var unit: Dictionary = Roles.make_unit(entry[0],entry[1],entry[2]+ORIGIN,entry[3])
		# Some missions keep no count of ammunition and fuel.
		if field["units"][0].has("ammo"):
			Logistics.equip(unit)
		field["units"].append_array(Turns.begin_turn([unit],0))

# The opening of a mission, moved to the map of the wanted edition.
static func expand(chapter: String, opening: Dictionary, wanted: int) -> Dictionary:
	if wanted == FIRST or opening.is_empty() or not drawn(chapter):
		return opening
	var state: Dictionary = _moved(opening,ORIGIN)
	var field: Dictionary = _field(state)
	if wanted == LATEST:
		_reinforce(chapter,field)
	field["terrain"] = ground(chapter)
	if field.get("fog_enabled",false):
		field.erase("explored")
		field.erase("contacts")
		field.merge(Visibility.update_exploration_owned(field),true)
	return state