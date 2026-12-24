extends RefCounted

# Edwin (24-dic): every story chapter has a map of its own, as large as a
# skirmish one. The missions keep the places of their first edition (10 x 8);
# the new maps contain that ground with country around it, so each place moves
# by ORIGIN. A state says by its size which edition it was started on: games
# and results saved before this keep their old map and rules forever.
const Rules = preload("res://scripts/core/Rules.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Atlas = preload("res://scripts/core/CampaignAtlas.gd")
const SIZE := Vector2i(16,12)
const ORIGIN := Vector2i(3,2)
const FIRST := 1
const LATEST := 2
const TILES := {"f":"forest","=":"road","^":"mountain","~":"water"}
# Buildings that only dress the ground; the tile under them is a plain one.
const SCENERY := {"c":"city","b":"factory","w":"armor_plant","t":"artillery_depot","d":"drone_center","a":"airbase","p":"shipyard"}

# The edition of the missions that start from now on.
static var edition := LATEST

static func _field(state: Dictionary) -> Dictionary:
	return state.get("field",state.get("battle",state))

static func edition_of(state: Dictionary) -> int:
	return LATEST if Rules.map_size(_field(state).get("terrain",[])) == SIZE else FIRST

static func origin(state: Dictionary) -> Vector2i:
	return ORIGIN if edition_of(state) == LATEST else Vector2i.ZERO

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
	return ground(chapter) if edition_of(state) == LATEST and drawn(chapter) else first

static func scenery(chapter: String, state: Dictionary) -> Array:
	var sites: Array = []
	if edition_of(state) != LATEST or not drawn(chapter):
		return sites
	var rows: Array = Atlas.ROWS[chapter]
	for y in range(SIZE.y):
		for x in range(SIZE.x):
			if SCENERY.has(rows[y][x]):
				sites.append({"kind":SCENERY[rows[y][x]],"pos":Vector2i(x,y),"owner":-1})
	return sites

# The opening of a mission, moved to the map of the wanted edition.
static func expand(chapter: String, opening: Dictionary, wanted: int) -> Dictionary:
	if wanted != LATEST or opening.is_empty() or not drawn(chapter):
		return opening
	var state: Dictionary = _moved(opening,ORIGIN)
	var field: Dictionary = _field(state)
	field["terrain"] = ground(chapter)
	if field.get("fog_enabled",false):
		field.erase("explored")
		field.erase("contacts")
		field.merge(Visibility.update_exploration_owned(field),true)
	return state