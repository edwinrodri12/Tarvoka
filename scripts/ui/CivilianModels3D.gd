extends RefCounted

# The lorry and the people that the story asks to protect. They belong to no
# army: no weapons, no emblem and the colours of no nation. Each rigid part is
# a single mesh with its colours in the vertices, made once.
# Their front looks to -Z, and they stand on y = 0.
const SIDES := 12
const HIP := 0.82
const WHEEL := 0.22 # Radius on the map.
const LORRY := 0.48 # From its own metres to the map.

static var _meshes := {}
static var _paint: StandardMaterial3D

# Gathers rounded pieces into one mesh.
class Clay:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()

	func dot(point: Vector3, normal: Vector3, color: Color) -> int:
		points.append(point)
		normals.append(normal)
		colors.append(color)
		return points.size()-1

	# Whatever the order of its corners, a face looks where its normals say.
	func face(a: int, b: int, c: int) -> void:
		var out: Vector3 = normals[a]+normals[b]+normals[c]
		var flat: Vector3 = (points[c]-points[a]).cross(points[b]-points[a])
		if flat.length_squared() < 1e-12:
			return
		indices.append_array([a,b,c] if flat.dot(out) >= 0.0 else [a,c,b])

	func quad(a: int, b: int, c: int, d: int) -> void:
		face(a,b,c)
		face(a,c,d)

	# A box with its edges rounded off, or sharp if it has no bevel.
	func box(center: Vector3, size: Vector3, color: Color, bevel: float = 0.0, turn: Basis = Basis.IDENTITY) -> void:
		var half: Vector3 = size*0.5
		var round: float = minf(bevel,minf(half.x,minf(half.y,half.z))*0.9)
		# Each corner has a point on each of its three faces.
		var first: int = points.size()
		for axis in 3:
			for corner in 8:
				var at := Vector3.ZERO
				var normal := Vector3.ZERO
				for k in 3:
					var side: float = 1.0 if corner & (1 << k) else -1.0
					at[k] = side*(half[k] if k == axis else half[k]-round)
					if k == axis:
						normal[k] = side
				dot(center+turn*at,turn*normal,color)
		for axis in 3:
			var one: int = (axis+1)%3
			var two: int = (axis+2)%3
			var here: int = 1 << axis
			for side in 2:
				var at: int = first+axis*8+side*here
				quad(at,at+(1 << one),at+(1 << one)+(1 << two),at+(1 << two))
			# The four edges along this axis, between the other two faces.
			for edge in 4 if round > 0.0 else 0:
				var corner: int = (edge & 1) << one | (edge >> 1) << two
				quad(first+one*8+corner,first+one*8+corner+here,first+two*8+corner+here,first+two*8+corner)
		for corner in 8 if round > 0.0 else 0:
			face(first+corner,first+8+corner,first+16+corner)

	# A skin over rings [height, half width, half depth, colour], standing on
	# `foot` and turned as `turn` says. Where the rings go up its outside looks
	# away from the middle; where they go down, towards it, like a dish.
	func skin(foot: Vector3, rings: Array, turn: Basis = Basis.IDENTITY, sides: int = SIDES) -> void:
		var first: int = points.size()
		for i in rings.size():
			var ring: Array = rings[i]
			var before: Array = rings[maxi(i-1,0)]
			var after: Array = rings[mini(i+1,rings.size()-1)]
			for j in sides:
				var angle: float = TAU*j/sides
				var out := Vector3(cos(angle),0,sin(angle))
				# Square to the ring and to the way from one to the next.
				var along := Vector3(-out.z*maxf(ring[1],0.001),0,out.x*maxf(ring[2],0.001))
				var up := Vector3(out.x*(after[1]-before[1]),after[0]-before[0],out.z*(after[2]-before[2]))
				var normal: Vector3 = up.cross(along)
				normal = normal.normalized() if normal.length_squared() > 1e-14 else (Vector3.DOWN if i == 0 else Vector3.UP)
				dot(foot+turn*Vector3(out.x*ring[1],ring[0],out.z*ring[2]),turn*normal,ring[3])
		for i in rings.size()-1:
			for j in sides:
				var next: int = (j+1)%sides
				quad(first+i*sides+j,first+(i+1)*sides+j,first+(i+1)*sides+next,first+i*sides+next)

	func ball(center: Vector3, radii: Vector3, color: Color, turn: Basis = Basis.IDENTITY, sides: int = SIDES) -> void:
		var rings := []
		var steps: int = sides/2
		for i in steps+1:
			var angle: float = PI*(float(i)/steps-0.5)
			rings.append([sin(angle)*radii.y,cos(angle)*radii.x,cos(angle)*radii.z,color])
		skin(center,rings,turn,sides)

	# From one joint to the next, round at both ends.
	func limb(from: Vector3, to: Vector3, thick: float, thin: float, color: Color, end: Color = color, sides: int = SIDES) -> void:
		var way: Vector3 = to-from
		var length: float = way.length()
		var up: Vector3 = way/length
		var side: Vector3 = up.cross(Vector3.BACK if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
		var rings := []
		for i in 4:
			var angle: float = PI*0.5*(i/3.0-1.0)
			rings.append([sin(angle)*thick,cos(angle)*thick,cos(angle)*thick,color])
		for i in 4:
			var angle: float = PI*0.5*i/3.0
			rings.append([length+sin(angle)*thin,cos(angle)*thin,cos(angle)*thin,end])
		skin(from,rings,Basis(side,up,side.cross(up)),sides)

	# Turned on a lathe that lies along an axis, X if not told otherwise: rows of
	# [how far along it, radius, colour].
	func lathe(center: Vector3, rows: Array, turn: Basis = Basis(Vector3.DOWN,Vector3.RIGHT,Vector3.BACK), sides: int = 16) -> void:
		skin(center,rows.map(func(row): return [row[0],row[1],row[1],row[2]]),turn,sides)

	# A curved plate over a wheel, from one angle to another.
	func guard(center: Vector3, radius: float, from: float, to: float, width: float, color: Color, steps: int = 9) -> void:
		for i in steps:
			var middle: float = lerpf(from,to,(i+0.5)/steps)
			var length: float = radius*(to-from)/steps*1.12
			box(center+Vector3(0,sin(middle),-cos(middle))*radius,Vector3(width,0.045,length),color,0.015,Basis(Vector3.RIGHT,middle-PI*0.5))

	func mesh() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = indices
		var made := ArrayMesh.new()
		made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		return made

static func paint() -> StandardMaterial3D:
	if _paint == null:
		_paint = StandardMaterial3D.new()
		_paint.vertex_color_use_as_albedo = true
		_paint.roughness = 0.82
	return _paint

static func _piece(parent: Node3D, name: String, key: String, make: Callable, at: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	if not _meshes.has(key):
		var clay := Clay.new()
		make.call(clay)
		_meshes[key] = clay.mesh()
	var piece := MeshInstance3D.new()
	piece.name = name
	piece.mesh = _meshes[key]
	piece.material_override = paint()
	piece.position = at
	parent.add_child(piece)
	return piece

# --- The lorry ---------------------------------------------------------------

const AXLES := [-1.52,0.98,1.98]

static func lorry() -> Node3D:
	var model := Node3D.new()
	model.name = "CamionCivil"
	model.scale = Vector3.ONE*LORRY
	_piece(model,"Carroceria","lorry",_lorry_body)
	for i in AXLES.size():
		for side in [-1,1]:
			_piece(model,"Rueda%d_%d" % [i,side],"wheel",_wheel,Vector3(side*0.82,WHEEL/LORRY,AXLES[i])).rotation.y = 0.0 if side > 0 else PI
	return model

static func _wheel(clay: Clay) -> void:
	var rubber := Color("#1b1c1d")
	var wall := Color("#26282a")
	var rim := Color("#8a8472")
	var r: float = WHEEL/LORRY
	clay.lathe(Vector3.ZERO,[[-0.15,0.0,wall],[-0.15,r*0.62,wall],[-0.16,r*0.84,wall],[-0.13,r*0.96,rubber],[-0.08,r,rubber],
		[0.08,r,rubber],[0.13,r*0.96,rubber],[0.16,r*0.84,wall],[0.15,r*0.64,wall]])
	clay.lathe(Vector3.ZERO,[[0.15,r*0.64,rim],[0.10,r*0.56,rim],[0.05,r*0.34,rim.darkened(0.35)],[0.05,r*0.26,rim],[0.15,r*0.22,rim],[0.17,r*0.12,rim.darkened(0.2)],[0.17,0.0,rim]])
	# The tread, and the nuts that let the eye follow the turn.
	for i in 16:
		var angle: float = TAU*i/16.0
		clay.box(Vector3(0,cos(angle),sin(angle))*r,Vector3(0.27,0.03,0.075),rubber.darkened(0.25),0.0,Basis(Vector3.RIGHT,angle))
	for i in 6:
		var angle: float = TAU*i/6.0
		clay.box(Vector3(0.085,cos(angle)*r*0.43,sin(angle)*r*0.43),Vector3(0.05,0.065,0.065),rim.darkened(0.55),0.0,Basis(Vector3.RIGHT,angle))

static func _lorry_body(clay: Clay) -> void:
	var cab := Color("#7d745f")
	var trim := Color("#8d856f")
	var dark := Color("#2b2f31")
	var iron := Color("#3d4244")
	var wood := Color("#6d4d32")
	var glass := Color("#23404c")
	var shine := Color("#3f6675")
	# Frame, axles, bumper and steps.
	for side in [-1,1]:
		clay.box(Vector3(side*0.40,0.66,0.30),Vector3(0.13,0.18,4.7),dark,0.02)
		clay.box(Vector3(side*0.93,0.66,-0.86),Vector3(0.22,0.08,0.62),iron,0.02)
		clay.box(Vector3(side*0.93,0.94,-0.86),Vector3(0.10,0.05,0.56),iron,0.02)
	for axle in AXLES:
		clay.limb(Vector3(-0.72,WHEEL/LORRY,axle),Vector3(0.72,WHEEL/LORRY,axle),0.09,0.09,iron,iron,8)
	clay.box(Vector3(0,0.62,-2.46),Vector3(2.02,0.24,0.17),iron,0.05)
	for side in [-1,1]:
		clay.box(Vector3(side*0.52,0.63,-2.56),Vector3(0.10,0.17,0.07),trim,0.02)
	# Bonnet, grille, lamps.
	clay.box(Vector3(0,1.17,-1.88),Vector3(1.22,0.72,1.10),cab,0.13)
	clay.box(Vector3(0,1.53,-1.88),Vector3(0.36,0.05,0.98),trim,0.02)
	clay.box(Vector3(0,1.12,-2.42),Vector3(0.98,0.54,0.07),dark,0.03)
	for i in 6:
		clay.box(Vector3(-0.375+0.15*i,1.12,-2.46),Vector3(0.05,0.46,0.05),trim)
	for side in [-1,1]:
		clay.lathe(Vector3(side*0.80,1.12,-2.28),[[0.0,0.0,trim],[0.0,0.17,trim],[0.12,0.175,trim],[0.13,0.15,trim],[0.10,0.14,Color("#c7b277")],[0.14,0.07,Color("#c7b277")],[0.15,0.0,Color("#c7b277")]],Basis(Vector3.RIGHT,Vector3.FORWARD,Vector3.UP),14)
		clay.guard(Vector3(side*0.84,WHEEL/LORRY,AXLES[0]),0.62,0.12,PI-0.10,0.40,cab.darkened(0.12))
		clay.box(Vector3(side*0.80,1.33,-2.30),Vector3(0.12,0.07,0.12),Color("#a8622a"),0.02)
		for i in 3:
			clay.box(Vector3(side*0.612,1.20,-2.10+0.20*i),Vector3(0.03,0.30,0.07),dark)
	# Cab: the box below, the glass above it and the roof.
	clay.box(Vector3(0,1.32,-0.93),Vector3(1.86,0.98,1.06),cab,0.10)
	clay.box(Vector3(0,2.02,-0.93),Vector3(1.70,0.62,0.98),cab,0.10)
	clay.box(Vector3(0,2.40,-0.93),Vector3(1.80,0.20,1.10),trim,0.09)
	clay.box(Vector3(0,2.36,-1.55),Vector3(1.62,0.05,0.26),dark,0.02,Basis(Vector3.RIGHT,0.22))
	for side in [-1,1]:
		clay.box(Vector3(side*0.41,2.03,-1.425),Vector3(0.70,0.46,0.05),glass,0.02)
		clay.box(Vector3(side*0.41-0.12,2.12,-1.452),Vector3(0.30,0.16,0.012),shine,0.004,Basis(Vector3.BACK,0.5))
		clay.box(Vector3(side*0.855,2.03,-0.96),Vector3(0.05,0.44,0.62),glass,0.02)
		# Door, handle, mirror.
		clay.box(Vector3(side*0.935,1.36,-0.96),Vector3(0.02,0.76,0.70),cab.lightened(0.06),0.008)
		clay.box(Vector3(side*0.955,1.50,-0.70),Vector3(0.03,0.05,0.16),dark)
		clay.limb(Vector3(side*0.92,2.02,-1.40),Vector3(side*1.12,2.06,-1.50),0.022,0.022,dark,dark,6)
		clay.box(Vector3(side*1.13,2.00,-1.51),Vector3(0.17,0.34,0.06),dark,0.02)
	clay.box(Vector3(0,2.05,-0.425),Vector3(0.80,0.30,0.05),glass,0.02)
	# Exhaust, tank, battery box and spare wheel.
	clay.limb(Vector3(0.80,0.95,-0.345),Vector3(0.80,2.72,-0.345),0.065,0.065,iron,iron,8)
	clay.limb(Vector3(0.80,1.30,-0.345),Vector3(0.80,1.95,-0.345),0.10,0.10,trim.darkened(0.25),trim.darkened(0.25),10)
	var tank: Color = iron.lightened(0.12)
	clay.lathe(Vector3(-0.82,0.70,-0.42),[[0.0,0.0,tank],[0.0,0.20,tank],[0.03,0.235,tank],[0.42,0.235,tank],[0.43,0.25,dark],[0.47,0.25,dark],[0.48,0.235,tank],[0.87,0.235,tank],[0.90,0.20,tank],[0.90,0.0,tank]],Basis(Vector3.RIGHT,Vector3.BACK,Vector3.DOWN),14)
	clay.box(Vector3(0.84,0.70,0.10),Vector3(0.40,0.42,0.62),iron,0.04)
	# Bed: floor, boards with their gaps, posts and tail.
	clay.box(Vector3(0,1.03,1.33),Vector3(2.04,0.13,3.04),wood.darkened(0.25),0.02)
	for side in [-1,1]:
		for i in 3:
			clay.box(Vector3(side*1.02,1.19+0.175*i,1.33),Vector3(0.06,0.155,3.04),wood.lightened(0.05*i))
		for i in 5:
			clay.box(Vector3(side*1.055,1.34,-0.10+0.715*i),Vector3(0.05,0.58,0.09),iron)
		clay.guard(Vector3(side*0.84,WHEEL/LORRY,AXLES[1]),0.505,0.30,PI-1.05,0.34,dark,6)
		clay.guard(Vector3(side*0.84,WHEEL/LORRY,AXLES[2]),0.505,1.05,PI-0.30,0.34,dark,6)
		clay.box(Vector3(side*0.84,0.58,2.72),Vector3(0.34,0.46,0.03),Color("#1d1f20"))
		clay.box(Vector3(side*0.78,0.90,2.88),Vector3(0.20,0.10,0.05),Color("#8e2f27"),0.015)
	for i in 3:
		clay.box(Vector3(0,1.19+0.175*i,2.87),Vector3(1.98,0.155,0.06),wood.lightened(0.05*i))
		clay.box(Vector3(0,1.19+0.175*i,-0.21),Vector3(1.98,0.155,0.06),wood.lightened(0.05*i))
	_canvas(clay)
	# What it carries, seen where the canvas is rolled up.
	for crate in [[Vector3(-0.52,1.42,2.52),Vector3(0.72,0.62,0.52),0.05],[Vector3(0.38,1.36,2.48),Vector3(0.86,0.50,0.60),-0.06],[Vector3(0.30,1.80,2.44),Vector3(0.56,0.38,0.50),0.18]]:
		var turn := Basis(Vector3.UP,crate[2])
		clay.box(crate[0],crate[1],Color("#8b6a43"),0.03,turn)
		for side in [-0.32,0.32]:
			clay.box(crate[0]+turn*Vector3(crate[1].x*side,0,0.0),Vector3(0.07,crate[1].y+0.02,crate[1].z+0.03),Color("#6c4f30"),0.0,turn)

# The awning over its five hoops: it sinks a little between them.
static func _canvas(clay: Clay) -> void:
	var cloth := Color("#7f745a")
	var profile := [Vector2(1.05,1.62),Vector2(1.06,1.98),Vector2(1.03,2.28),Vector2(0.92,2.53),Vector2(0.72,2.70),Vector2(0.40,2.80),Vector2(0.0,2.83)]
	for i in range(5,-1,-1):
		profile.append(Vector2(-profile[i].x,profile[i].y))
	var rows := 25
	var width: int = profile.size()
	var first: int = clay.points.size()
	for row in rows:
		var along: float = float(row)/(rows-1)
		var slack: float = sin(PI*fmod(along*4.0,1.0)) if row < rows-1 else 0.0
		for i in width:
			var spot: Vector2 = profile[i]
			var flat: Vector2 = (profile[mini(i+1,width-1)]-profile[maxi(i-1,0)]).normalized()
			var out := Vector2(-flat.y,flat.x)
			if out.dot(spot-Vector2(0,2.0)) < 0.0:
				out = -out
			spot -= out*0.055*slack
			var lean: float = -cos(PI*fmod(along*4.0,1.0))*0.22 if slack > 0.0 else 0.0
			var normal := Vector3(out.x,out.y,-lean).normalized()
			# The hoops push from below: worn there, darker in the folds.
			var color: Color = cloth.lightened(0.10*(1.0-slack)).darkened(0.07*slack)
			clay.dot(Vector3(spot.x,spot.y,lerpf(-0.24,2.62,along)),normal,color)
	# Whoever looks in from behind sees the inside of its last stretch.
	var inside: int = clay.points.size()-first
	for i in range(first,first+inside):
		clay.dot(clay.points[i],-clay.normals[i],clay.colors[i].darkened(0.55))
	for row in rows-1:
		for i in width-1:
			var at: int = first+row*width+i
			clay.quad(at,at+width,at+width+1,at+1)
			if row > rows-7:
				clay.quad(at+inside,at+inside+width,at+inside+width+1,at+inside+1)
	# Its front wall, the dark inside and the flap rolled over the way in.
	for wall in [[-0.24,Vector3.FORWARD,cloth.darkened(0.12),1.0],[2.02,Vector3.BACK,Color("#191816"),0.94]]:
		var centre: int = clay.dot(Vector3(0,2.0,wall[0]),wall[1],wall[2])
		var ring := []
		for spot: Vector2 in profile:
			ring.append(clay.dot(Vector3(spot.x*wall[3],2.0+(spot.y-2.0)*wall[3],wall[0]),wall[1],wall[2]))
		for i in width-1:
			clay.face(centre,ring[i],ring[i+1])
		clay.face(centre,ring[width-1],ring[0])
	clay.limb(Vector3(-0.74,2.62,2.68),Vector3(0.74,2.62,2.68),0.085,0.085,cloth.darkened(0.15),cloth.darkened(0.15),10)
	# The ropes that hold it down.
	for side in [-1,1]:
		for i in 5:
			var z: float = -0.24+0.715*i
			clay.limb(Vector3(side*1.075,1.98,z),Vector3(side*1.085,1.42,z),0.018,0.018,Color("#4a3f2d"),Color("#4a3f2d"),5)

# --- The people --------------------------------------------------------------

# One behind another, each a little to its side: seen from any side of the
# map, nobody hides the rest.
const PEOPLE := [
	{"name":"Hombre","at":Vector3(0.28,0,-0.66),"tall":1.0,"hip":0.125,"swing":0.43},
	{"name":"Mujer","at":Vector3(0.12,0,0.64),"tall":0.97,"hip":0.10,"swing":0.34},
	{"name":"Nina","at":Vector3(-0.30,0,0.02),"tall":0.70,"hip":0.12,"swing":0.43},
]
# Two groups are never the same people: coat, what they wear on the head or
# round the neck, skin, hair, trousers and shoes of each one.
const LOOKS := [
	[["#4c5a4e","#6b5a44","#93684a","#2a211b","#3a4350","#4a3526"],["#7a4b3c","#8d7f63","#a87c5f","#4a2f1f","#57483a","#33291f"],["#927235","#4d6672","#a87c5f","#3b2618","#4f6170","#7a3f33"]],
	[["#5f4a38","#3f4c57","#a87c5f","#6e6a64","#434a3f","#2e2a28"],["#3c5560","#9a6a45","#7a5138","#1f1815","#4a3b40","#4a2f22"],["#7d4250","#8a7a4a","#7a5138","#1f1815","#57503f","#43362c"]],
]

static func people(group: int = 0) -> Node3D:
	var model := Node3D.new()
	model.name = "Evacuados"
	for i in PEOPLE.size():
		var one: Dictionary = PEOPLE[i]
		var look: Array = LOOKS[group%LOOKS.size()][i].map(func(tone): return Color(tone))
		var person := Node3D.new()
		person.name = one["name"]
		person.position = one["at"]
		person.scale = Vector3.ONE*one["tall"]
		model.add_child(person)
		var key: String = "%s %d" % [one["name"],group%LOOKS.size()]
		_piece(person,"Cuerpo",key,[_man,_woman,_girl][i].bind(look[0],look[1],look[2],look[3]))
		for side in [-1,1]:
			_piece(person,"Pierna%d" % side,key+" legs",_trousers.bind(look[4],look[5],one["hip"]),Vector3(side*one["hip"]*0.92,HIP,0))
	return model

# A leg hangs from the hip, for it to swing.
static func _trousers(clay: Clay, cloth: Color, shoe: Color, hip: float) -> void:
	clay.limb(Vector3.ZERO,Vector3(0,-0.38,-0.02),hip,0.10,cloth)
	clay.limb(Vector3(0,-0.38,-0.02),Vector3(0,-0.70,0.01),0.10,0.08,cloth,cloth.darkened(0.12))
	clay.box(Vector3(0,-0.745,-0.05),Vector3(0.165,0.15,0.31),shoe,0.06)
	clay.box(Vector3(0,-0.803,-0.05),Vector3(0.155,0.034,0.30),shoe.darkened(0.45),0.012)

static func _head(clay: Clay, skin: Color, hair: Color) -> void:
	clay.limb(Vector3(0,1.36,0.01),Vector3(0,1.50,0),0.075,0.075,skin.darkened(0.12))
	clay.ball(Vector3(0,1.63,0),Vector3(0.175,0.20,0.185),skin,Basis.IDENTITY,16)
	clay.ball(Vector3(0,1.53,-0.045),Vector3(0.12,0.10,0.12),skin)
	clay.ball(Vector3(0,1.60,-0.19),Vector3(0.026,0.034,0.035),skin.darkened(0.06),Basis.IDENTITY,8)
	for side in [-1,1]:
		clay.ball(Vector3(side*0.175,1.62,0.01),Vector3(0.025,0.05,0.035),skin.darkened(0.08),Basis.IDENTITY,8)
		clay.ball(Vector3(side*0.068,1.65,-0.165),Vector3(0.024,0.030,0.018),Color("#1e1a18"),Basis.IDENTITY,8)
		clay.box(Vector3(side*0.068,1.705,-0.172),Vector3(0.07,0.018,0.02),hair.darkened(0.2),0.006,Basis(Vector3.BACK,-side*0.12))

static func _arm(clay: Clay, side: int, elbow: Vector3, hand: Vector3, cloth: Color, skin: Color) -> void:
	var shoulder := Vector3(side*0.235,1.27,0.0)
	clay.limb(shoulder,elbow,0.095,0.078,cloth)
	clay.limb(elbow,hand,0.078,0.062,cloth)
	clay.ball(hand+(hand-elbow).normalized()*0.07,Vector3(0.055,0.065,0.055),skin,Basis.IDENTITY,8)

static func _man(clay: Clay, coat: Color, cap: Color, skin: Color, hair: Color) -> void:
	clay.skin(Vector3.ZERO,[[0.70,0.0,0.0,coat.darkened(0.3)],[0.70,0.225,0.165,coat.darkened(0.3)],[0.76,0.235,0.175,coat],[0.95,0.215,0.16,coat],[1.14,0.24,0.175,coat],
		[1.28,0.245,0.165,coat],[1.36,0.18,0.13,coat],[1.41,0.10,0.095,coat.lightened(0.12)],[1.44,0.095,0.09,coat.lightened(0.12)]],Basis.IDENTITY,16)
	clay.box(Vector3(0,1.03,-0.168),Vector3(0.03,0.52,0.02),coat.darkened(0.35),0.008)
	for side in [-1,1]:
		clay.box(Vector3(side*0.12,0.88,-0.165),Vector3(0.12,0.09,0.025),coat.darkened(0.16),0.01)
	_head(clay,skin,hair)
	# Flat cap over short hair.
	clay.ball(Vector3(0,1.655,0.045),Vector3(0.182,0.165,0.175),hair)
	clay.ball(Vector3(0,1.775,0.0),Vector3(0.215,0.085,0.225),cap,Basis(Vector3.RIGHT,0.10),16)
	clay.box(Vector3(0,1.745,-0.225),Vector3(0.24,0.025,0.13),cap.darkened(0.2),0.012,Basis(Vector3.RIGHT,-0.18))
	_arm(clay,-1,Vector3(-0.31,1.03,0.05),Vector3(-0.27,0.83,-0.10),coat,skin)
	_arm(clay,1,Vector3(0.31,1.05,0.0),Vector3(0.20,1.12,-0.19),coat,skin)
	# Rucksack with a rolled blanket on top; one hand holds its strap.
	var bag := Color("#7a5a35")
	clay.box(Vector3(0,1.08,0.27),Vector3(0.38,0.46,0.24),bag,0.07)
	clay.box(Vector3(0,1.20,0.375),Vector3(0.34,0.20,0.05),bag.lightened(0.10),0.02)
	clay.box(Vector3(0,0.96,0.40),Vector3(0.24,0.16,0.08),bag.darkened(0.12),0.03)
	clay.limb(Vector3(-0.21,1.375,0.27),Vector3(0.21,1.375,0.27),0.085,0.085,Color("#5d6d7a"))
	for side in [-1,1]:
		clay.limb(Vector3(side*0.135,1.375,0.08),Vector3(side*0.145,1.24,-0.165),0.026,0.026,bag.darkened(0.3),bag.darkened(0.3),6)
		clay.limb(Vector3(side*0.145,1.24,-0.165),Vector3(side*0.185,0.98,-0.08),0.026,0.026,bag.darkened(0.3),bag.darkened(0.3),6)
		clay.box(Vector3(side*0.12,1.375,0.27),Vector3(0.035,0.185,0.185),bag.darkened(0.3),0.02)

static func _woman(clay: Clay, coat: Color, wool: Color, skin: Color, hair: Color) -> void:
	# A long coat, open towards its hem.
	clay.skin(Vector3.ZERO,[[0.44,0.0,0.0,coat.darkened(0.4)],[0.44,0.27,0.215,coat.darkened(0.2)],[0.48,0.275,0.22,coat],[0.72,0.235,0.18,coat],[0.96,0.185,0.135,coat],[1.02,0.18,0.13,coat.darkened(0.3)],[1.06,0.185,0.135,coat],
		[1.20,0.215,0.155,coat],[1.29,0.215,0.145,coat],[1.36,0.15,0.115,coat],[1.42,0.09,0.085,coat]],Basis.IDENTITY,18)
	clay.box(Vector3(0,1.02,-0.135),Vector3(0.07,0.065,0.03),Color("#a08a5c"),0.01)
	for i in 3:
		clay.ball(Vector3(0.05,1.24-0.10*i,-0.157+0.008*i),Vector3(0.018,0.018,0.012),Color("#2f2019"),Basis.IDENTITY,6)
	_head(clay,skin,hair)
	clay.ball(Vector3(0,1.675,0.04),Vector3(0.195,0.185,0.185),hair,Basis.IDENTITY,16)
	clay.ball(Vector3(0,1.735,0.215),Vector3(0.095,0.095,0.085),hair.lightened(0.05))
	clay.ball(Vector3(-0.055,1.755,-0.095),Vector3(0.125,0.05,0.085),hair,Basis(Vector3.BACK,0.30))
	# Scarf with an end over her shoulder.
	clay.skin(Vector3(0,1.40,0),[[-0.05,0.10,0.09,wool.darkened(0.2)],[-0.045,0.155,0.14,wool],[0.0,0.17,0.155,wool],[0.045,0.15,0.135,wool],[0.06,0.10,0.09,wool.darkened(0.2)]],Basis.IDENTITY,16)
	clay.box(Vector3(0.10,1.23,-0.165),Vector3(0.10,0.30,0.035),wool.darkened(0.06),0.015,Basis(Vector3.RIGHT,0.10))
	_arm(clay,-1,Vector3(-0.29,1.03,0.03),Vector3(-0.275,0.80,-0.03),coat,skin)
	_arm(clay,1,Vector3(0.29,1.05,0.02),Vector3(0.33,0.88,-0.02),coat,skin)
	# Suitcase.
	var case := Color("#5a3d28")
	clay.box(Vector3(-0.29,0.46,-0.03),Vector3(0.15,0.36,0.50),case,0.035)
	for side in [-0.15,0.15]:
		clay.box(Vector3(-0.29,0.46,-0.03+side),Vector3(0.165,0.37,0.045),Color("#8d7143"),0.012)
	clay.limb(Vector3(-0.29,0.66,-0.11),Vector3(-0.29,0.66,0.05),0.02,0.02,case.darkened(0.4),case.darkened(0.4),6)

static func _girl(clay: Clay, coat: Color, wool: Color, skin: Color, hair: Color) -> void:
	clay.skin(Vector3.ZERO,[[0.62,0.0,0.0,coat.darkened(0.4)],[0.62,0.275,0.22,coat.darkened(0.2)],[0.67,0.28,0.225,coat],[0.90,0.235,0.18,coat],[1.10,0.225,0.17,coat],
		[1.27,0.225,0.155,coat],[1.36,0.16,0.12,coat],[1.42,0.10,0.09,coat.lightened(0.1)]],Basis.IDENTITY,16)
	clay.box(Vector3(0,0.98,-0.178),Vector3(0.028,0.56,0.02),coat.darkened(0.35),0.008)
	_head(clay,skin,hair)
	# Woollen hat with its bobble, and two plaits.
	clay.ball(Vector3(0,1.655,0.04),Vector3(0.19,0.17,0.18),hair,Basis.IDENTITY,16)
	clay.skin(Vector3(0,1.72,0.015),[[-0.03,0.19,0.20,wool.lightened(0.25)],[-0.02,0.215,0.22,wool.lightened(0.25)],[0.035,0.212,0.217,wool.lightened(0.25)],[0.045,0.20,0.205,wool],[0.11,0.165,0.17,wool],[0.16,0.095,0.10,wool],[0.18,0.0,0.0,wool]],Basis.IDENTITY,16)
	clay.ball(Vector3(0,1.925,0.015),Vector3(0.062,0.062,0.062),wool.lightened(0.35),Basis.IDENTITY,10)
	for side in [-1,1]:
		clay.limb(Vector3(side*0.15,1.55,0.05),Vector3(side*0.185,1.30,-0.04),0.05,0.032,hair,hair,8)
		clay.ball(Vector3(side*0.185,1.29,-0.045),Vector3(0.04,0.03,0.04),Color("#a1503d"),Basis.IDENTITY,8)
	_arm(clay,-1,Vector3(-0.29,1.05,0.04),Vector3(-0.27,0.86,-0.07),coat,skin)
	_arm(clay,1,Vector3(0.28,1.06,-0.06),Vector3(0.13,1.05,-0.22),coat,skin)
	# A cloth rabbit held against her coat.
	var cloth := Color("#a39a8b")
	clay.ball(Vector3(0.05,1.02,-0.24),Vector3(0.075,0.095,0.06),cloth,Basis.IDENTITY,10)
	clay.ball(Vector3(0.05,1.15,-0.25),Vector3(0.062,0.058,0.055),cloth,Basis.IDENTITY,10)
	for side in [-1,1]:
		clay.limb(Vector3(0.05+side*0.028,1.19,-0.25),Vector3(0.05+side*0.06,1.30,-0.245),0.02,0.017,cloth.darkened(0.08),cloth.darkened(0.08),6)
		clay.limb(Vector3(0.05+side*0.04,0.95,-0.25),Vector3(0.05+side*0.055,0.87,-0.27),0.028,0.026,cloth,cloth,6)

# --- On the move -------------------------------------------------------------

# Where everything is after covering `done` of a way; `pace` goes from 0, still,
# to 1, on the march.
static func pose(model: Node3D, done: float, pace: float) -> void:
	if model.name == "CamionCivil":
		for wheel in model.get_children():
			if wheel.name.begins_with("Rueda"):
				# The ones on the left are turned round: they roll the other way.
				var side: float = signf(wheel.position.x)
				wheel.basis = Basis(Vector3.UP,0.0 if side > 0.0 else PI)*Basis(Vector3.RIGHT,-side*done/WHEEL)
		model.get_node("Carroceria").position.y = sin(done*11.0)*0.012*pace
		return
	for i in PEOPLE.size():
		var tall: float = PEOPLE[i]["tall"]
		var person: Node3D = model.get_node(PEOPLE[i]["name"])
		# One foot stays where it was put down while the other goes past it, off
		# the ground: the shorter the legs, the quicker the steps.
		var reach: float = HIP*sin(PEOPLE[i]["swing"])
		var cycle: float = done/(4.0*reach*tall)+i*0.3
		for side in [-1,1]:
			var part: float = fposmod(cycle+(0.5 if side > 0 else 0.0),1.0)*2.0
			var leg: Node3D = person.get_node("Pierna%d" % side)
			var ahead: float = reach*pace*(1.0-2.0*part if part < 1.0 else -cos(PI*part-PI))
			leg.rotation.x = asin(ahead/HIP)
			leg.position.y = HIP
			if part < 1.0:
				person.position.y = -HIP*(1.0-cos(leg.rotation.x))*tall
			else:
				leg.position.y += sin(PI*part-PI)*0.07*pace
		person.get_node("Cuerpo").rotation = Vector3(-0.06*pace,0,sin(TAU*cycle)*0.03*pace)