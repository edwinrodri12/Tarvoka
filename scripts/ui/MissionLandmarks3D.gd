extends RefCounted

# What stands on the places that a mission names: a mast where it says radio, a
# small hospital where it says hospital... Until now they were an empty tile
# with a sign. Each one stands at the back of its tile, so whoever is there is
# seen in front of it, and is a single mesh with its colours in the vertices.
# Presentation only: nothing of it is saved, blocks the way or can be attacked.
# Their front looks to +Z, where the player is, and they stand on y = 0.
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")
const Civil = preload("res://scripts/ui/CivilianModels3D.gd")
const BACK := 0.46 # From the middle of the tile, away from the player.
const ASIDE := 0.66 # A flag leaves the middle free.
const SIZE := 2.0 # From the measures below to the map.
const MAST := 1.25
# The words of the missions, always in the language of the game's own text.
static var KINDS := {
	"mast":["BALIZA","REPETIDOR","ENLACE","RED","RADIO","TORRE","ESTACIÓN"],
	"hospital":["HOSPITAL"],
	"power":["SUBESTACIÓN","GENERADOR","PLANTA","PANEL"],
	"office":["ARCHIVO","OFICINA","SERVIDOR","CUARTEL","BASE","HANGAR"],
	"house":["ESCUELA","PUEBLO"],
	"depot":["DEPÓSITO","MEDICINAS","SEMILLAS","COPIA","APOYO"],
	"farm":["GRANJA","AGUA"],
	"control":["CONTROL","ADUANA","CRUCE","ACCESO","RETAGUARDIA"],
	"camp":["MESA"],
	"way_out":["SALIDA","EVACUACIÓN","EXTRACCIÓN","RESCATE","DESTINO"],
	"mines":["MINAS"]}
# Who travels with its sign has a model that moves (CampaignPublicProps3D).
static var TRAVELLERS := {"CONVOY":"convoy","CARGA":"convoy","EQUIPOS":"convoy",
	"CIVILES":"civilians","CUADRILLA":"civilians","FAMILIAS":"civilians","TESTIGOS":"civilians"}
# Rubble has its own model too; the others are a unit, or a whole district.
static var NOTHING := ["ESCOMBROS","OBSTRUCCIÓN","PISTA","TÉCNICO","GRUPO","CIVIL","NEUTRO"]
const SUNLIT := 0.74 # Under the sun of the map, light paint went past white.
const WALL := Color("#d9d4c6")
const ROOF := Color("#5b6a74")
const STEEL := Color("#8b979d")
const DARK := Color("#39434a")
const WOOD := Color("#8a6a45")
const GOLD := Color("#ffd44a")
static var _meshes := {}
static var _tower: ArrayMesh
# The light of the mast for each colour. Kept: a mast may be taken away in the
# same frame it was put up, and the renderer still asks for its paint.
static var _lights := {}

static func _word(label: String) -> String:
	return label.get_slice("·",0).strip_edges().get_slice(" ",0)

# The lorries and the people that only had a sign, as the props of the map.
# Where a unit stands the sign is about that unit.
static func travellers(labels: Dictionary, field: Dictionary, props: Array) -> Array:
	var found: Array = []
	var taken: Array = props.map(func(item): return item.get("cell"))
	for unit in field.get("units",[]):
		if int(unit.get("hp",0)) > 0:
			taken.append(unit["pos"])
	var terrain: Array = field["terrain"]
	var outs: Array = labels.keys().filter(func(cell): return _word(str(labels[cell])) == "SALIDA")
	for cell: Vector2i in labels:
		var word: String = _word(str(labels[cell]))
		if not TRAVELLERS.has(word) or cell in taken or cell.y >= terrain.size() or cell.x >= terrain[cell.y].size() or terrain[cell.y][cell.x] == "water":
			continue
		found.append({"kind":TRAVELLERS[word],"cell":cell,"id":"letrero_"+word,"toward":cell if outs.is_empty() else outs[0]})
	return found

# What a label asks for: "" when nothing has to be built.
static func kind_of(label: String, ground: String) -> String:
	var word: String = _word(label)
	if word.length() < 2 or word in NOTHING or TRAVELLERS.has(word) or ground in ["unknown","mountain"]:
		return ""
	if ground == "water":
		return "buoy"
	if ground == "forest": # Among trees there is only room for a flag.
		return "post"
	for kind in KINDS:
		if word in KINDS[kind]:
			return kind
	return "post"

# Whose it is, as its label says: 0 of the player, 1 of the rival, -1 of nobody.
static func owner_of(label: String) -> int:
	return ["ALIADO","RIVAL"].find(label.get_slice("·",1).strip_edges())

static func build(parent: Node3D, cells: Dictionary, marked: Dictionary, occupied: Array, colors: Array) -> int:
	var count := 0
	for cell: Vector2i in marked:
		var tile: Dictionary = cells.get(cell,{})
		if tile.is_empty() or tile.has("building") or cell in occupied or not (tile.get("seen",false) or tile.get("visible",false)):
			continue
		var kind: String = kind_of(marked[cell],tile["kind"])
		if kind.is_empty():
			continue
		var side: int = owner_of(marked[cell])
		var tint: Color = colors[side] if side >= 0 else GOLD
		var piece: MeshInstance3D
		if kind == "mast":
			if _tower == null:
				_tower = Terrain._build_relay_mesh(true)
			piece = Terrain.build_relay_visual(tint,true,_tower)
			if _lights.has(tint):
				piece.set_surface_override_material(2,_lights[tint])
			else:
				_lights[tint] = piece.get_surface_override_material(2)
			piece.scale = Vector3.ONE*MAST
		else:
			piece = MeshInstance3D.new()
			piece.mesh = mesh(kind,tint)
			piece.scale = Vector3.ONE*(1.0 if kind in ["way_out","mines"] else 0.85)*SIZE
			piece.material_override = Civil.paint()
		piece.name = "Lugar%d" % count
		piece.set_meta("landmark",kind)
		piece.set_meta("cell",cell)
		parent.add_child(piece)
		count += 1
	return count

# At the back, as the player looks at the map.
static func place(parent: Node3D, cells: Dictionary, heading: float) -> void:
	for piece: Node3D in parent.get_children():
		var cell: Vector2i = piece.get_meta("cell")
		var aside: bool = piece.get_meta("landmark") == "post"
		var out: Vector3 = Vector3(-ASIDE if aside else 0.0,0,-ASIDE if aside else -BACK).rotated(Vector3.UP,heading)
		var level: float = Terrain.height_at(cells,cell,out.x,out.z) if cells[cell]["kind"] != "water" else Terrain.model_surface_y(cells,cell)
		piece.position = Terrain.world_at(cell)+out+Vector3.UP*level
		piece.rotation.y = heading

static func mesh(kind: String, tint: Color = GOLD) -> ArrayMesh:
	var key: String = kind+(tint.to_html() if kind in ["post","buoy"] else "")
	if not _meshes.has(key):
		var clay := Civil.Clay.new()
		match kind:
			"hospital": _hospital(clay)
			"power": _power(clay)
			"office": _office(clay)
			"house": _house(clay)
			"depot": _depot(clay)
			"farm": _farm(clay)
			"control": _control(clay)
			"camp": _camp(clay)
			"way_out": _way_out(clay)
			"mines": _mines(clay)
			"buoy": _buoy(clay,tint)
			_: _post(clay,tint)
		for i in clay.colors.size():
			clay.colors[i] = Color(clay.colors[i].r*SUNLIT,clay.colors[i].g*SUNLIT,clay.colors[i].b*SUNLIT)
		_meshes[key] = clay.mesh()
	return _meshes[key]

static func _slab(clay: Civil.Clay) -> void:
	clay.box(Vector3(0,0.03,0),Vector3(0.74,0.06,0.74),Color("#a9a698"),0.015)

static func _windows(clay: Civil.Clay, y: float, z: float, xs: Array, high: float = 0.10) -> void:
	for x: float in xs:
		clay.box(Vector3(x,y,z),Vector3(0.11,high,0.02),Color("#3f6f8c"))

# A cross of its own green: the red one belongs to the relief organisations.
static func _hospital(clay: Civil.Clay) -> void:
	var green := Color("#2f9e63")
	_slab(clay)
	clay.box(Vector3(-0.06,0.33,-0.06),Vector3(0.50,0.54,0.46),Color("#f0eee6"),0.02)
	clay.box(Vector3(0.20,0.19,0.10),Vector3(0.28,0.26,0.36),Color("#e3e0d6"),0.02)
	clay.box(Vector3(-0.06,0.62,-0.06),Vector3(0.54,0.05,0.50),Color("#c9c6ba"),0.01)
	for size in [Vector3(0.34,0.03,0.11),Vector3(0.11,0.03,0.34)]:
		clay.box(Vector3(-0.06,0.655,-0.06),size,green)
	_windows(clay,0.47,0.175,[-0.22,-0.06,0.10])
	_windows(clay,0.24,0.175,[-0.22])
	clay.box(Vector3(0.20,0.14,0.285),Vector3(0.12,0.18,0.02),DARK)
	clay.box(Vector3(0.20,0.30,0.32),Vector3(0.20,0.03,0.12),green)

static func _power(clay: Civil.Clay) -> void:
	_slab(clay)
	for x: float in [-0.19,0.17]:
		clay.box(Vector3(x,0.24,-0.02),Vector3(0.22,0.34,0.34),Color("#7f9183"),0.02)
		for i in 5:
			clay.box(Vector3(x,0.24,-0.16+i*0.07),Vector3(0.28,0.26,0.025),Color("#66786b"))
		for z: float in [-0.10,0.06]:
			clay.lathe(Vector3(x,0.41,z),[[0.0,0.030,WALL],[0.05,0.045,WALL],[0.08,0.025,WALL],[0.12,0.042,WALL],[0.16,0.020,WALL],[0.20,0.0,DARK]],Basis.IDENTITY,8)
	for side: float in [-1.0,1.0]:
		clay.limb(Vector3(side*0.32,0.05,-0.27),Vector3(side*0.32,0.86,-0.27),0.025,0.02,STEEL,STEEL,6)
	clay.limb(Vector3(-0.35,0.84,-0.27),Vector3(0.35,0.84,-0.27),0.02,0.02,STEEL,STEEL,6)
	# The sign of danger: a bolt on yellow.
	clay.box(Vector3(-0.01,0.20,0.30),Vector3(0.22,0.18,0.02),GOLD,0.005)
	clay.box(Vector3(0.0,0.225,0.315),Vector3(0.03,0.09,0.01),DARK,0.0,Basis(Vector3.BACK,-0.5))
	clay.box(Vector3(-0.02,0.175,0.315),Vector3(0.03,0.09,0.01),DARK,0.0,Basis(Vector3.BACK,-0.5))

static func _office(clay: Civil.Clay) -> void:
	_slab(clay)
	clay.box(Vector3(0,0.25,-0.03),Vector3(0.58,0.38,0.46),WALL,0.02)
	clay.box(Vector3(0,0.46,-0.03),Vector3(0.64,0.06,0.52),ROOF,0.015)
	clay.box(Vector3(-0.14,0.53,-0.10),Vector3(0.18,0.09,0.16),STEEL,0.01)
	clay.limb(Vector3(0.20,0.48,-0.16),Vector3(0.20,0.92,-0.16),0.014,0.008,DARK,DARK,6)
	clay.ball(Vector3(0.20,0.93,-0.16),Vector3.ONE*0.028,Color("#d9523c"),Basis.IDENTITY,8)
	_windows(clay,0.29,0.205,[-0.20,0.20],0.12)
	clay.box(Vector3(0,0.18,0.21),Vector3(0.13,0.24,0.02),Color("#2e5c7a"))

static func _gable(clay: Civil.Clay, center: Vector3, size: Vector3, color: Color, turn: Basis = Basis.IDENTITY) -> void:
	var lean: float = atan2(size.y,size.z*0.5)
	var long: float = Vector2(size.y,size.z*0.5).length()+0.04
	for side: float in [-1.0,1.0]:
		clay.box(center+turn*Vector3(0,size.y*0.5,side*size.z*0.25),Vector3(size.x,0.035,long),color if side < 0.0 else color.darkened(0.16),0.008,turn*Basis(Vector3.RIGHT,side*lean))

static func _house(clay: Civil.Clay) -> void:
	var tile := Color("#b4573b")
	_slab(clay)
	clay.box(Vector3(-0.05,0.20,-0.06),Vector3(0.50,0.28,0.38),Color("#ece3cd"),0.015)
	clay.box(Vector3(-0.05,0.39,-0.06),Vector3(0.48,0.14,0.16),Color("#ece3cd"))
	_gable(clay,Vector3(-0.05,0.33,-0.06),Vector3(0.58,0.20,0.48),tile)
	clay.box(Vector3(0.10,0.55,-0.14),Vector3(0.07,0.16,0.07),Color("#9c6b52"))
	_windows(clay,0.22,0.135,[-0.20,0.10])
	clay.box(Vector3(-0.05,0.15,0.135),Vector3(0.10,0.19,0.02),WOOD)
	for x: float in [-0.30,-0.10,0.10,0.30]:
		clay.box(Vector3(x,0.10,0.32),Vector3(0.03,0.12,0.02),WOOD)
	clay.box(Vector3(0,0.12,0.32),Vector3(0.66,0.02,0.015),WOOD)

static func _depot(clay: Civil.Clay) -> void:
	_slab(clay)
	for crate: Array in [[-0.17,0.19,-0.14,0.26,0],[0.13,0.19,-0.16,0.26,0.12],[-0.03,0.44,-0.15,0.24,-0.1],[-0.20,0.16,0.18,0.20,0.3]]:
		var turn := Basis(Vector3.UP,crate[4])
		clay.box(Vector3(crate[0],crate[1],crate[2]),Vector3.ONE*crate[3],Color("#a9824f"),0.012,turn)
		for y: float in [-0.35,0.35]:
			clay.box(Vector3(crate[0],crate[1]+y*crate[3],crate[2]),Vector3(crate[3]+0.02,0.03,crate[3]+0.02),WOOD,0.0,turn)
	for at: Vector3 in [Vector3(0.10,0.06,0.20),Vector3(0.27,0.06,0.14)]:
		clay.lathe(at,[[0.0,0.0,DARK],[0.0,0.075,Color("#3b6f8f")],[0.11,0.075,Color("#3b6f8f")],[0.12,0.082,STEEL],[0.14,0.075,Color("#3b6f8f")],[0.24,0.075,Color("#3b6f8f")],[0.24,0.0,STEEL]],Basis.IDENTITY,10)

static func _farm(clay: Civil.Clay) -> void:
	_slab(clay)
	clay.box(Vector3(-0.12,0.20,-0.04),Vector3(0.36,0.28,0.42),Color("#a2432f"),0.012)
	_gable(clay,Vector3(-0.12,0.33,-0.04),Vector3(0.42,0.18,0.52),Color("#6f7a80"))
	clay.box(Vector3(-0.12,0.16,0.175),Vector3(0.16,0.20,0.02),WALL)
	clay.lathe(Vector3(0.22,0.05,-0.10),[[0.0,0.13,STEEL],[0.52,0.13,Color("#c3cbcd")],[0.60,0.10,STEEL],[0.66,0.0,STEEL]],Basis.IDENTITY,12)

static func _control(clay: Civil.Clay) -> void:
	_slab(clay)
	clay.box(Vector3(-0.16,0.25,-0.08),Vector3(0.30,0.38,0.32),WALL,0.015)
	clay.box(Vector3(-0.16,0.34,-0.08),Vector3(0.315,0.12,0.335),Color("#3f6f8c"))
	clay.box(Vector3(-0.16,0.47,-0.08),Vector3(0.38,0.05,0.40),ROOF,0.01)
	clay.box(Vector3(-0.08,0.15,0.22),Vector3(0.08,0.20,0.08),DARK,0.01)
	# The bar is up: nobody has to stop.
	var lift := Basis(Vector3.BACK,0.62)
	for i in 5:
		clay.box(Vector3(-0.08,0.24,0.22)+lift*Vector3(0.05+i*0.10,0,0),Vector3(0.10,0.045,0.035),Color("#d9523c") if i%2 == 0 else Color("#f4f1e8"),0.0,lift)

static func _camp(clay: Civil.Clay) -> void:
	var canvas := Color("#c9b98d")
	clay.box(Vector3(-0.02,0.015,-0.04),Vector3(0.66,0.03,0.60),Color("#8d8467"))
	# Its mouth looks at the player, and the ridge goes away.
	var away := Basis(Vector3.UP,PI*0.5)
	_gable(clay,Vector3(-0.02,0.03,-0.07),Vector3(0.50,0.38,0.58),canvas,away)
	for z: float in [-0.24,0.10]:
		_gable(clay,Vector3(-0.02,0.045,z),Vector3(0.05,0.38,0.58),canvas.darkened(0.3),away)
	clay.limb(Vector3(-0.02,0.43,-0.34),Vector3(-0.02,0.43,0.20),0.018,0.018,WOOD,WOOD,6)
	clay.limb(Vector3(-0.02,0.0,0.19),Vector3(-0.02,0.43,0.19),0.014,0.014,WOOD,WOOD,6)
	for row in 3: # The dark of the inside, narrower the higher.
		clay.box(Vector3(-0.02,0.08+row*0.10,0.12),Vector3(0.42-row*0.14,0.10,0.02),DARK)
	clay.box(Vector3(0.24,0.09,0.27),Vector3(0.16,0.12,0.12),Color("#4f7f9c"),0.01)
	clay.box(Vector3(-0.25,0.08,0.26),Vector3(0.13,0.10,0.13),Color("#a9824f"),0.01)

static func _way_out(clay: Civil.Clay) -> void:
	var green := Color("#2c8a57")
	for x: float in [-0.27,0.27]:
		clay.box(Vector3(x,0.03,0),Vector3(0.14,0.06,0.14),Color("#a9a698"),0.01)
		clay.limb(Vector3(x,0.04,0),Vector3(x,0.84,0),0.026,0.022,STEEL,STEEL,8)
	clay.box(Vector3(0,0.70,0.0),Vector3(0.68,0.30,0.04),Color("#f4f1e8"),0.01)
	clay.box(Vector3(0,0.70,0.016),Vector3(0.63,0.25,0.03),green,0.008)
	# An arrow that goes on.
	clay.box(Vector3(-0.04,0.70,0.036),Vector3(0.30,0.045,0.012),Color.WHITE)
	for side: float in [-1.0,1.0]:
		clay.box(Vector3(0.10,0.70+side*0.042,0.036),Vector3(0.14,0.045,0.012),Color.WHITE,0.0,Basis(Vector3.BACK,-side*0.75))

static func _mines(clay: Civil.Clay) -> void:
	for x: float in [-0.27,0.0,0.27]:
		clay.limb(Vector3(x,0.0,0),Vector3(x,0.42,0),0.016,0.014,WOOD,WOOD,6)
	for y: float in [0.18,0.30]:
		clay.limb(Vector3(-0.30,y,0),Vector3(0.30,y,0),0.008,0.008,STEEL,STEEL,6)
	# A triangle with its point up.
	clay.skin(Vector3(0,0.56,0.03),[[-0.012,0.0,0.0,Color("#d9523c")],[-0.012,0.21,0.21,Color("#d9523c")],[0.012,0.21,0.21,Color("#d9523c")],[0.012,0.0,0.0,Color("#d9523c")]],Basis(Vector3.RIGHT,PI*0.5)*Basis(Vector3.UP,PI*0.5),3)
	clay.skin(Vector3(0,0.56,0.045),[[-0.01,0.0,0.0,GOLD],[-0.01,0.14,0.14,GOLD],[0.01,0.14,0.14,GOLD],[0.01,0.0,0.0,GOLD]],Basis(Vector3.RIGHT,PI*0.5)*Basis(Vector3.UP,PI*0.5),3)

static func _flag(clay: Civil.Clay, foot: Vector3, high: float, tint: Color) -> void:
	clay.limb(foot,foot+Vector3.UP*high,0.022,0.016,Color("#e4e2da"),Color("#e4e2da"),8)
	clay.ball(foot+Vector3.UP*(high+0.02),Vector3.ONE*0.035,GOLD,Basis.IDENTITY,8)
	# It waves a little.
	for i in 5:
		var sway: float = sin(i*1.25)*0.05
		var next: float = sin((i+1)*1.25)*0.05
		clay.box(foot+Vector3(0.07+i*0.10,high-0.17-i*0.008,(sway+next)*0.5),Vector3(0.108,0.28,0.016),tint.darkened(0.10 if i%2 == 1 else 0.0),0.0,Basis(Vector3.UP,-atan2(next-sway,0.10)))

static func _post(clay: Civil.Clay, tint: Color) -> void:
	var sack := Color("#b39f74")
	for row in 2:
		for i in 4-row:
			var angle: float = PI*(0.12+(i+row*0.5)*0.25)
			clay.ball(Vector3(cos(angle)*0.27,0.055+row*0.085,sin(angle)*0.20),Vector3(0.115,0.055,0.065),sack.darkened(0.06*((i+row)%2)),Basis(Vector3.UP,PI*0.5-angle),8)
	_flag(clay,Vector3(-0.10,0.0,-0.05),1.05,tint)

static func _buoy(clay: Civil.Clay, tint: Color) -> void:
	clay.lathe(Vector3(0,-0.06,0),[[0.0,0.0,DARK],[0.0,0.16,DARK],[0.08,0.21,tint],[0.16,0.19,tint],[0.20,0.10,Color("#f4f1e8")],[0.46,0.055,Color("#f4f1e8")],[0.46,0.0,DARK]],Basis.IDENTITY,12)
	clay.ball(Vector3(0,0.45,0),Vector3.ONE*0.06,Color("#ff6b4a"),Basis.IDENTITY,8)