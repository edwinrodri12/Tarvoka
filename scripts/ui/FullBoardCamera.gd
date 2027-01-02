extends RefCounted

# Full-screen map (Edwin, 20/21-dic): the board itself covers the screen from
# edge to edge. The long map axis runs along the long screen axis, and the
# camera tilts just enough for the depth of THIS board to match the height of
# THIS screen, so nothing is cropped and no background is left around it.
# On a 4:3 tablet that would be a flat top view: the tilt stops at 60 degrees
# and the ends of the board are reached by dragging.
# Shared by the skirmish view and the story missions.
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const NativeFramebuffer = preload("res://scripts/ui/NativeFramebuffer3D.gd")
const MIN_TILT := PI*25.0/180.0
const MAX_TILT := PI*60.0/180.0
# The outer half percent of the border tiles hides the edge of the terrain.
const BLEED := 0.99
const CLOSEST := 7.0
# Rows that may be pulled in from the top and bottom edges, as a part of the
# screen height: enough to clear the corner buttons.
const CORNER_REACH := 0.13
# Same colour as unexplored fog: height steps never show a grey background.
const VOID := Color("#0c1520")
# Heights around the ground, seen from this low angle (see flatten).
const RELIEF := 0.6
const GROUND_Y := 0.16

# Tiles across the screen, tiles in depth (both in world units) and aspect.
static func span(dims: Vector2i, extent: Vector2) -> Vector3:
	var aspect: float = extent.x/extent.y if NativeFramebuffer.valid_logical_extent(extent) else 16.0/9.0
	var across_x: bool = (dims.x >= dims.y) == (aspect >= 1.0)
	return Vector3(float(dims.x if across_x else dims.y)*Terrain.CELL,
		float(dims.y if across_x else dims.x)*Terrain.CELL,aspect)

static func tilt(dims: Vector2i, extent: Vector2) -> float:
	var reach: Vector3 = span(dims,extent)
	return clampf(asin(clampf(reach.x/reach.z/reach.y,0.0,1.0)),MIN_TILT,MAX_TILT)

static func size(dims: Vector2i, extent: Vector2) -> float:
	var reach: Vector3 = span(dims,extent)
	return maxf(CLOSEST,minf(reach.x/reach.z,reach.y*sin(tilt(dims,extent)))*BLEED)

# The smallest picture with every tile in it, with some background around.
static func whole(dims: Vector2i, extent: Vector2) -> float:
	var reach: Vector3 = span(dims,extent)
	return maxf(size(dims,extent),maxf(reach.x/reach.z,reach.y*sin(tilt(dims,extent))))

# Where a battle is first looked at. On screens that cannot show the whole
# width (tablets, open foldables) it leans to the side of the player.
static func opening(dims: Vector2i, extent: Vector2, units: Variant, side: int) -> Vector3:
	var from := centre(dims)
	if not crops(dims,extent,size(dims,extent)):
		return from
	var own: Array = (units if units is Array else []).filter(func(unit):
		return unit is Dictionary and unit.get("faction") == side and unit.get("hp") is int and unit["hp"] > 0 and unit.get("pos") is Vector2i)
	if own.is_empty():
		return from
	var sum := Vector3.ZERO
	for unit in own:
		sum += Terrain.world_at(unit["pos"])
	sum /= own.size()
	# Only along the long axis of the map, which is the one that is cut.
	return Vector3(sum.x,from.y,from.z) if dims.x >= dims.y else Vector3(from.x,from.y,sum.z)

# Whether part of the board is out of the screen at this zoom.
static func crops(dims: Vector2i, extent: Vector2, wanted: float) -> bool:
	var reach: Vector3 = span(dims,extent)
	return wanted < maxf(reach.x/reach.z,reach.y*sin(tilt(dims,extent)))*BLEED*0.98

static func yaw(dims: Vector2i, extent: Vector2) -> float:
	return 0.0 if (dims.x >= dims.y) == (span(dims,extent).z >= 1.0) else PI*0.5

static func centre(dims: Vector2i) -> Vector3:
	return Terrain.world_at(dims-Vector2i.ONE)*0.5+Vector3.UP*GROUND_Y

# Nearest point to `look` that keeps the map covering the screen. `always`
# lets the rows under the corner buttons be pulled in even at full size.
static func hold(dims: Vector2i, extent: Vector2, look: Vector3, wanted: float, always := false) -> Vector3:
	var whole: float = size(dims,extent)
	var lean: float = sin(tilt(dims,extent))
	var across := Vector2(wanted*span(dims,extent).z*0.5,wanted*0.5/lean)
	var upright: bool = is_zero_approx(yaw(dims,extent))
	if not upright:
		across = Vector2(across.y,across.x)
	var reach: float = CORNER_REACH if always else minf(CORNER_REACH,(whole/wanted-1.0)*0.5)
	reach *= wanted/lean
	var spare := Vector2(0.0,reach) if upright else Vector2(reach,0.0)
	var low := across-Vector2.ONE*Terrain.CELL*0.5-spare
	var high := Vector2(dims)*Terrain.CELL-Vector2.ONE*Terrain.CELL*0.5+spare-across
	var middle := (low+high)*0.5
	return Vector3(clampf(look.x,low.x,high.x) if low.x <= high.x else middle.x,look.y,
		clampf(look.z,low.y,high.y) if low.y <= high.y else middle.y)

# The low angle made heights grow over the rows behind: aircraft floated two
# tiles away from their own and units hid each other. Lowering every height
# around the ground gives the picture of a steeper view while the board still
# fills the screen. One transform on the scene; no unit or rule changes.
# Buildings keep most of their own height: at the height of the ground they
# lost the fronts that tell them apart (Edwin, 24-dic). Units stay lowered.
const BUILDING_RELIEF := 0.85

static func apply(scene: Node3D, full: bool) -> void:
	scene.transform = flatten(RELIEF if full else 1.0)
	for site in scene.get_children():
		if site is Node3D and site.has_meta("kind") and site.has_meta("battle_cell"):
			site.scale.y = site.scale.x*(BUILDING_RELIEF/RELIEF if full else 1.0)

static func flatten(amount: float) -> Transform3D:
	return Transform3D(Basis.from_scale(Vector3(1.0,amount,1.0)),Vector3.UP*GROUND_Y*(1.0-amount))