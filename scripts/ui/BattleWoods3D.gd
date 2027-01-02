extends RefCounted
class_name TarvokaBattleWoods3D

# Woods of the nine biomes. A forest tile is a ring of plants: the tall ones at
# the back, the low ones in front and the middle free, so whoever stands there
# is seen. One shared mesh and one instanced draw per species; no scene per tree.
const Rock := preload("res://scripts/ui/BattleStudioMountain3D.gd")
const Sampler := preload("res://scripts/ui/TerrainSurfaceSampler3D.gd")
const Sight := preload("res://scripts/ui/BattleSight3D.gd")
const LEAVES := preload("res://assets/shaders/foliage.gdshader")
const CELL := 2.4
# Scene metadata, see plant().
const PLANTS := "woods"
# A board is drawn by pieces of this many tiles, so what is off the screen costs
# nothing.
const REGION := Vector2i(12,9)
# How much of each plant is drawn: from near, from further away and with the
# whole of a big board on the screen; and the pixels of a tile where one ends.
enum {NEAR,AFAR,TINY}
const SHARP := [112.0,60.0]
# Numbers of a plant in the buffer: 12 of place, 4 of colour, 4 of tile mark.
const FLOATS := 20
# Where a plant stands in its tile.
enum {MIDDLE = 1,SIDES = 2,EASTERN = 4,BACK = 8}
# Who fits between two trees; everybody else needs the sides of the tile too.
const SMALL := ["line","scout","bulwark","piercer","assault","engineer","infantry_commando","infantry_sniper","infantry_logistic","infantry_medic"]
# Where the plants of a tile stand, in world units from its centre. The last
# ones fill the middle and leave it when a unit arrives.
const PLACES := [
	{"at":Vector2(-0.80,-0.82),"role":"tall"},{"at":Vector2(0.02,-0.95),"role":"tall"},{"at":Vector2(0.82,-0.78),"role":"tall"},
	{"at":Vector2(-0.98,-0.02),"role":"middle"},{"at":Vector2(0.97,0.06),"role":"middle"},
	{"at":Vector2(-0.70,0.82),"role":"low"},{"at":Vector2(0.10,0.98),"role":"low"},{"at":Vector2(0.80,0.80),"role":"low"},
	{"at":Vector2(-0.34,-0.16),"role":"middle"},{"at":Vector2(0.36,0.02),"role":"tall"},{"at":Vector2(-0.10,0.44),"role":"middle"}]
# A park of the city is planted in order.
const PARK := [
	{"at":Vector2(-0.80,-0.80),"role":"tall"},{"at":Vector2(0.0,-0.86),"role":"low"},{"at":Vector2(0.80,-0.80),"role":"tall"},
	{"at":Vector2(-0.86,0.04),"role":"middle"},{"at":Vector2(0.86,0.04),"role":"middle"},
	{"at":Vector2(-0.80,0.84),"role":"tall"},{"at":Vector2(0.0,0.90),"role":"low"},{"at":Vector2(0.80,0.84),"role":"tall"},
	{"at":Vector2(0.0,0.02),"role":"tall"}]
# How high each species grows, to know what hides a unit behind it.
const LOW_ONES := ["bush","sage","hedge","broad_leaf","reeds"]
const GROWTH := {
	"temperate":{"tall":["fir","oak","fir"],"middle":["oak","fir","bush"],"low":["bush"]},
	"winter":{"tall":["fir"],"middle":["fir","bush"],"low":["bush"]},
	"canyon":{"tall":["juniper"],"middle":["juniper","sage"],"low":["sage"]},
	"coastal":{"tall":["stone_pine","oak","stone_pine"],"middle":["oak","bush"],"low":["bush"]},
	"desert":{"tall":["date_palm"],"middle":["date_palm","cactus"],"low":["sage"]},
	"urban":{"tall":["city_tree"],"middle":["hedge"],"low":["hedge"]},
	"tropical":{"tall":["jungle_tree","palm","jungle_tree"],"middle":["palm","broad_leaf"],"low":["broad_leaf"]},
	"wetland":{"tall":["cypress","reeds","cypress"],"middle":["reeds"],"low":["reeds"]},
	"archipelago":{"tall":["palm"],"middle":["palm","broad_leaf"],"low":["broad_leaf"]}}
# Dark and light leaf of each species. The renderer shows level colours 1.6
# times brighter (docs/RELEVO_ANDROID.md), so these are darker than they look.
const TINTS := {
	"fir":[Color("#14281f"),Color("#34583f")],
	"oak":[Color("#1d3119"),Color("#4d6d37")],
	"bush":[Color("#21361d"),Color("#527340")],
	"juniper":[Color("#212d1b"),Color("#516340")],
	"sage":[Color("#4b4a33"),Color("#878463")],
	"stone_pine":[Color("#183021"),Color("#3f6a45")],
	"date_palm":[Color("#2f3a1b"),Color("#67763a")],
	"cactus":[Color("#26401f"),Color("#527040")],
	"city_tree":[Color("#22401f"),Color("#4c7a3b")],
	"hedge":[Color("#1f3a1e"),Color("#447038")],
	"jungle_tree":[Color("#0f2a17"),Color("#2f6134")],
	"palm":[Color("#1c3d1d"),Color("#4d7f36")],
	"broad_leaf":[Color("#16361b"),Color("#457f3b")],
	"cypress":[Color("#232f1c"),Color("#53683d")],
	"reeds":[Color("#3b3d1e"),Color("#8a8449")]}
const BARK := {"fir":Color("#3a2e24"),"oak":Color("#453729"),"juniper":Color("#4c3c2e"),"stone_pine":Color("#5a4230"),
	"date_palm":Color("#59452e"),"city_tree":Color("#4d4034"),"jungle_tree":Color("#463b2d"),"palm":Color("#665239"),"cypress":Color("#4b4336")}

# Points, radii and sides of the trunks that carry a crown.
const TRUNKS := {
	"oak":[[Vector3(0,-0.12,0),Vector3(0.02,0.35,0),Vector3(0.0,0.75,0.0)],[0.10,0.07,0.05],5],
	"juniper":[[Vector3(0,-0.12,0),Vector3(0.03,0.30,0)],[0.09,0.06],5],
	"stone_pine":[[Vector3(0,-0.12,0),Vector3(0.05,0.55,0.0),Vector3(0.02,1.15,0.0)],[0.085,0.06,0.05],5],
	"city_tree":[[Vector3(0,-0.12,0),Vector3(0,0.62,0)],[0.055,0.045],5],
	"jungle_tree":[[Vector3(0,-0.12,0),Vector3(-0.03,0.45,0),Vector3(0.0,1.0,0.0)],[0.12,0.065,0.055],5],
	"cypress":[[Vector3(0,-0.12,0),Vector3(0,0.12,0),Vector3(0.0,0.6,0.0),Vector3(0,1.3,0)],[0.19,0.09,0.06,0.03],6]}

class Shape:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var tints := PackedColorArray()
	var leaves := PackedVector2Array()
	var faces := PackedInt32Array()

	func add(point: Vector3, normal: Vector3, tint: Color, leaf: float, sway: float) -> int:
		points.append(point)
		normals.append(normal.normalized())
		tints.append(tint)
		leaves.append(Vector2(leaf,sway))
		return points.size()-1

	# Clockwise seen from outside, whatever the order they come in.
	func face(a: int, b: int, c: int, outside: Vector3) -> void:
		var turned: bool = (points[c]-points[a]).cross(points[b]-points[a]).dot(outside) < 0.0
		faces.append_array(PackedInt32Array([a,c,b] if turned else [a,b,c]))

	func mesh() -> ArrayMesh:
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = tints
		arrays[Mesh.ARRAY_TEX_UV] = leaves
		arrays[Mesh.ARRAY_INDEX] = faces
		var made := ArrayMesh.new()
		made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		return made

static var _meshes: Dictionary = {}
static var _materials: Dictionary = {}
# The leaves of a board with fog.
static var _foggy: Shader
static var _balls: Dictionary = {}
static var _sky := Color(0,0,0,0)
static var _snowfall := 0.0
# Still until the weather of a battle moves them.
static var _wind := 0.0

static func _chance(a: int, b: int, c: int, d: int = 0) -> float:
	return float(hash(Vector4i(a,b,c,d)) & 0xffff)/65535.0

# Points and faces of a ball: an icosahedron, its edges halved `cuts` times.
static func _ball(cuts: int) -> Array:
	if _balls.has(cuts):
		return _balls[cuts]
	var points := PackedVector3Array()
	var faces := PackedInt32Array()
	if cuts == 0:
		var t: float = (1.0+sqrt(5.0))*0.5
		for point: Vector3 in [Vector3(-1,t,0),Vector3(1,t,0),Vector3(-1,-t,0),Vector3(1,-t,0),Vector3(0,-1,t),Vector3(0,1,t),Vector3(0,-1,-t),Vector3(0,1,-t),Vector3(t,0,-1),Vector3(t,0,1),Vector3(-t,0,-1),Vector3(-t,0,1)]:
			points.append(point.normalized())
		faces = PackedInt32Array([0,11,5,0,5,1,0,1,7,0,7,10,0,10,11,1,5,9,5,11,4,11,10,2,10,7,6,7,1,8,3,9,4,3,4,2,3,2,6,3,6,8,3,8,9,4,9,5,2,4,11,6,2,10,8,6,7,9,8,1])
	else:
		var rough: Array = _ball(cuts-1)
		points = rough[0].duplicate()
		var middles: Dictionary = {}
		for i in range(0,rough[1].size(),3):
			var corner: Array[int] = [rough[1][i],rough[1][i+1],rough[1][i+2]]
			var half: Array[int] = []
			for k in range(3):
				var edge := Vector2i(mini(corner[k],corner[(k+1)%3]),maxi(corner[k],corner[(k+1)%3]))
				if not middles.has(edge):
					middles[edge] = points.size()
					points.append((points[edge.x]+points[edge.y]).normalized())
				half.append(middles[edge])
			faces.append_array(PackedInt32Array([corner[0],half[0],half[2],corner[1],half[1],half[0],corner[2],half[2],half[1],half[0],half[1],half[2]]))
	_balls[cuts] = [points,faces]
	return _balls[cuts]

# A crown made of several uneven balls covered with leaves. Where two of them
# meet it is dark, and what lies inside another ball is not drawn.
# Each ball: [centre, radius, cuts]. `leaf`: [length, how many on a ball of
# radius 0.3, how much they rise from the crown].
static func _crown(shape: Shape, balls: Array, tint: Array, seed: int, leaf: Array, uneven: float = 0.26) -> void:
	var bare: bool = leaf[1] == 0
	if bare:
		# From very far: the largest balls, as wide and as bright as with their
		# leaves on.
		balls = balls.slice(0,3).map(func(ball: Array) -> Array: return [ball[0],ball[1]*1.14,0])
	var low := INF
	var high := -INF
	var middle := Vector3.ZERO
	for ball: Array in balls:
		low = minf(low,ball[0].y-ball[1].y)
		high = maxf(high,ball[0].y+ball[1].y)
		middle += ball[0]/balls.size()
	for b in range(balls.size()):
		var center: Vector3 = balls[b][0]
		var radius: Vector3 = balls[b][1]
		var round_ball: Array = _ball(balls[b][2])
		var from: int = shape.points.size()
		var depths := PackedFloat32Array()
		for k in range(round_ball[0].size()):
			var out: Vector3 = round_ball[0][k]
			var point: Vector3 = center+out*radius*(1.0+(_chance(seed,b,k)-0.5)*uneven)
			var depth: float = _buried(point,balls,b)
			depths.append(depth)
			var paint: Color = _crown_tint(tint,point,out,depth,low,high)
			var normal: Vector3 = (out/radius).normalized()*0.62+(point-middle).normalized()*0.5+Vector3.UP*(0.38 if bare else 0.12)
			shape.add(point,normal,_bright(paint,1.06 if bare else lerpf(1.14,1.0,clampf(float(leaf[1])/30.0,0.0,1.0))),1.0,0.012+0.03*maxf(point.y,0.0))
		for i in range(0,round_ball[1].size(),3):
			var a: int = round_ball[1][i]
			var c: int = round_ball[1][i+1]
			var d: int = round_ball[1][i+2]
			if minf(depths[a],minf(depths[c],depths[d])) > 0.16:
				continue
			var outside: Vector3 = round_ball[0][a]+round_ball[0][c]+round_ball[0][d]
			if outside.normalized().y < -0.75:
				continue # No camera of the game looks up.
			shape.face(from+a,from+c,from+d,outside)
		var count: int = int(leaf[1]*(radius.x*radius.x+radius.y*radius.z)/0.18)
		for k in range(count):
			# Evenly spread over the ball, from its top to a little under its waist.
			var up: float = 1.0-1.45*(float(k)+0.5)/float(count)
			var turn: float = 2.39996*float(k)+float(seed+b)
			var flat: float = sqrt(maxf(0.0,1.0-up*up))
			var out := Vector3(cos(turn)*flat,up,sin(turn)*flat)
			var root: Vector3 = center+out*radius*0.88
			var depth: float = _buried(root,balls,b)
			if depth > 0.10:
				continue
			var normal: Vector3 = ((out/radius).normalized()*0.62+(root-middle).normalized()*0.5+Vector3.UP*0.12).normalized()
			var spin: float = _chance(seed,b,k,11)*TAU
			var across: Vector3 = normal.cross(Vector3(cos(spin),0.4,sin(spin))).normalized()
			var way: Vector3 = (across.cross(normal)+normal*leaf[2]*(0.6+0.8*_chance(seed,b,k,12))).normalized()
			var long: float = leaf[0]*(0.75+0.5*_chance(seed,b,k,13))
			var paint: Color = _bright(_crown_tint(tint,root+way*long,out,depth,low,high),0.90+0.45*_chance(seed,b,k,14))
			var sway: float = 0.018+0.035*maxf(root.y,0.0)
			normal = (normal+Vector3.UP*0.55).normalized() # They catch the light of the sky.
			var foot: int = shape.add(root-way*long*0.35,normal,paint.darkened(0.30),0.4,sway)
			var left: int = shape.add(root+way*long*0.25-across*long*0.36,normal-across*0.35,paint,0.4,sway)
			var right: int = shape.add(root+way*long*0.25+across*long*0.36,normal+across*0.35,paint,0.4,sway)
			var tip: int = shape.add(root+way*long,normal,_bright(paint,1.12),0.4,sway*1.3)
			shape.face(foot,left,tip,normal)
			shape.face(foot,tip,right,normal)

# How deep a point lies inside another ball of the crown: 0 outside.
static func _buried(point: Vector3, balls: Array, own: int) -> float:
	var depth := 0.0
	for other in range(balls.size()):
		if other != own:
			depth = maxf(depth,1.0-((point-balls[other][0])/balls[other][1]).length())
	return depth

# Lighter without turning grey, as lightened does.
static func _bright(tint: Color, times: float) -> Color:
	return Color(tint.r*times,tint.g*times,tint.b*times)

static func _crown_tint(tint: Array, point: Vector3, out: Vector3, depth: float, low: float, high: float) -> Color:
	var rise: float = clampf((point.y-low)/(high-low),0.0,1.0)
	return tint[0].lerp(tint[1],smoothstep(0.10,0.95,rise*0.6+(out.y*0.5+0.5)*0.4)).darkened(clampf(depth*1.8,0.0,0.5))

# A trunk or a branch between points, each with its radius.
static func _stem(shape: Shape, path: Array, radii: Array, sides: int, tint: Color, sway: float = 0.0) -> void:
	var from: int = shape.points.size()
	for i in range(path.size()):
		var along: Vector3 = (path[mini(i+1,path.size()-1)]-path[maxi(i-1,0)]).normalized()
		var across: Vector3 = along.cross(Vector3(0.31,0.0,0.95)).normalized()
		var other: Vector3 = across.cross(along)
		for k in range(sides):
			var angle: float = TAU*float(k)/float(sides)
			var out: Vector3 = across*cos(angle)+other*sin(angle)
			shape.add(path[i]+out*radii[i],out+Vector3.UP*0.15,tint.lightened(0.10*float(i)/path.size()).darkened(0.12*float(k%2)),0.0,sway*maxf(path[i].y,0.0))
	for i in range(path.size()-1):
		for k in range(sides):
			var a: int = from+i*sides+k
			var b: int = from+i*sides+(k+1)%sides
			var outside: Vector3 = shape.normals[a]+shape.normals[b]
			shape.face(a,b,a+sides,outside)
			shape.face(b,b+sides,a+sides,outside)

# Skirts of branches one over another, each a star with its tips hanging.
static func _fir(shape: Shape, tint: Array, height: float, radius: float, skirts: int, tips: int, seed: int) -> void:
	if skirts > 3:
		_stem(shape,[Vector3(0,-0.12,0),Vector3(0,height*0.35,0)],[0.075,0.055],5,BARK["fir"])
	for skirt in range(skirts):
		var t: float = float(skirt)/float(skirts-1)
		var base: float = height*lerpf(0.17,0.72,t)
		var tip: float = minf(height,base+height*lerpf(0.36,0.28,t))
		var reach: float = radius*lerpf(1.0,0.30,pow(t,0.9))
		var turn: float = _chance(seed,skirt,1)*TAU
		var sway: float = 0.012+0.035*base
		var top: int = shape.add(Vector3(0,tip,0),Vector3.UP,tint[0].lerp(tint[1],0.35+0.65*t),1.0,sway+0.01)
		var ring: Array[int] = []
		for k in range(tips*2):
			var outer: bool = k%2 == 0
			var angle: float = turn+TAU*(float(k)+(_chance(seed,skirt,k,2)-0.5)*0.5)/float(tips*2)
			var far: float = reach*(0.90+_chance(seed,skirt,k,3)*0.22 if outer else 0.60)
			var y: float = base-(height*0.050 if outer else -height*0.035)
			var out := Vector3(cos(angle),0,sin(angle))
			ring.append(shape.add(out*far+Vector3.UP*y,out+Vector3.UP*(0.75 if outer else 0.55),
				tint[0].lerp(tint[1],0.55+0.30*t) if outer else tint[0].lerp(tint[1],0.10+0.2*t),1.0,sway))
		for k in range(ring.size()):
			var next: int = (k+1)%ring.size()
			shape.face(top,ring[k],ring[next],shape.normals[ring[k]]+shape.normals[ring[next]])

# One leaf that rises, bends and hangs, creased along the middle and with a
# saw edge. `width` at its widest.
static func _frond(shape: Shape, root: Vector3, way: Vector3, reach: float, lift: float, drop: float, width: float, parts: int, tint: Array, sway: float) -> void:
	var side := Vector3(-way.z,0,way.x)
	var spine: Array[int] = []
	var left: Array[int] = []
	var right: Array[int] = []
	for i in range(parts+1):
		var t: float = float(i)/float(parts)
		var y: float = lift*sin(t*PI*0.62)*1.05-drop*t*t
		var at: Vector3 = root+way*reach*t+Vector3.UP*y
		var wide: float = width*sin(PI*clampf(t*0.92+0.08,0.0,1.0))*(1.0 if i%2 == 0 else 1.25)
		var paint: Color = tint[0].lerp(tint[1],0.35+0.65*t)
		var bend: float = sway*(0.4+0.6*t)
		spine.append(shape.add(at+Vector3.UP*wide*0.30,Vector3.UP+way*0.25*(t*2.0-0.6),paint.lightened(0.06),0.55,bend))
		left.append(shape.add(at-side*wide-Vector3.UP*wide*0.25,Vector3.UP-side*0.75,paint.darkened(0.10),0.55,bend))
		right.append(shape.add(at+side*wide-Vector3.UP*wide*0.25,Vector3.UP+side*0.75,paint.darkened(0.10),0.55,bend))
	for i in range(parts):
		for edge: Array[int] in [left,right]:
			shape.face(spine[i],edge[i],edge[i+1],Vector3.UP)
			shape.face(spine[i],edge[i+1],spine[i+1],Vector3.UP)

static func _palm(shape: Shape, kind: String, tint: Array, height: float, lean: float, leaves: int, reach: float, level: int, seed: int) -> void:
	var path: Array = []
	var radii: Array = []
	var knots: int = [4,2,1][level]
	for i in range(knots+1):
		var t: float = float(i)/knots
		path.append(Vector3(lean*t*t,-0.12+(height+0.12)*t,0))
		radii.append(lerpf(0.095,0.055,sqrt(t)))
	_stem(shape,path,radii,[6,4,3][level],BARK[kind],0.02)
	var head: Vector3 = path[-1]
	var sway: float = 0.03+0.03*height
	for i in range(leaves):
		var angle: float = TAU*(float(i)+(_chance(seed,i,5)-0.5)*0.5)/float(leaves)
		var way := Vector3(cos(angle),0,sin(angle))
		_frond(shape,head,way,reach*(0.88+0.24*_chance(seed,i,6)),0.34,0.42+0.2*_chance(seed,i,7),0.105,[5,3,2][level],tint,sway)
	for i in range(leaves/2 if level < TINY else 0):
		var angle: float = TAU*(float(i)+0.4)/float(leaves/2)
		_frond(shape,head+Vector3.UP*0.03,Vector3(cos(angle),0,sin(angle)),reach*0.62,0.44,0.10,0.085,[4,2,1][level],tint,sway)

static func _reeds(shape: Shape, tint: Array, blades: int, seed: int) -> void:
	for i in range(blades):
		var angle: float = TAU*_chance(seed,i,1)
		var out := Vector3(cos(angle),0,sin(angle))
		var side := Vector3(-out.z,0,out.x)*0.034
		var base: Vector3 = out*0.24*sqrt(_chance(seed,i,2))
		var tall: float = 0.55+0.34*_chance(seed,i,3)
		var bend: Vector3 = out*(0.08+0.16*_chance(seed,i,4))
		var tone: float = _chance(seed,i,5)
		var dark: Color = tint[0].lerp(tint[1],tone*0.3)
		var light: Color = tint[0].lerp(tint[1],0.55+tone*0.45)
		var a: int = shape.add(base-side-Vector3.UP*0.08,out+Vector3.UP*0.6,dark,0.3,0.0)
		var b: int = shape.add(base+side-Vector3.UP*0.08,out+Vector3.UP*0.6,dark,0.3,0.0)
		var c: int = shape.add(base+bend*0.35-side*0.85+Vector3.UP*tall*0.6,out*0.6+Vector3.UP,dark.lerp(light,0.6),0.3,0.03)
		var d: int = shape.add(base+bend*0.35+side*0.85+Vector3.UP*tall*0.6,out*0.6+Vector3.UP,dark.lerp(light,0.6),0.3,0.03)
		var tip: int = shape.add(base+bend+Vector3.UP*tall,Vector3.UP,light,0.3,0.07)
		shape.face(a,b,c,out)
		shape.face(b,d,c,out)
		shape.face(c,d,tip,out)
		if i%4 == 0 and blades > 8:
			var head: Vector3 = base+bend*0.55+Vector3.UP*(tall*0.98)
			_stem(shape,[head-Vector3.UP*0.09,head+Vector3.UP*0.09],[0.032,0.026],4,Color("#5a3f24"),0.05)

# A tuft of narrow leaves that open from the ground: dry shrubs and agaves.
static func _tuft(shape: Shape, tint: Array, leaves: int, reach: float, tall: float, width: float, seed: int) -> void:
	for i in range(leaves):
		var angle: float = TAU*(float(i)*0.381966+0.08*_chance(seed,i,1))
		var out := Vector3(cos(angle),0,sin(angle))
		var side := Vector3(-out.z,0,out.x)*width
		var open: float = lerpf(0.25,1.0,sqrt((float(i)+0.5)/float(leaves)))
		var tip: Vector3 = out*reach*open+Vector3.UP*tall*(1.15-0.75*open*open)*(0.8+0.4*_chance(seed,i,2))
		var bend: Vector3 = out*reach*open*0.42+Vector3.UP*tip.y*0.62
		var paint: Color = tint[0].lerp(tint[1],0.45+0.55*_chance(seed,i,3))
		var normal: Vector3 = Vector3.UP+out*0.55*open
		var foot: int = shape.add(out*0.03-Vector3.UP*0.04,normal,tint[0].darkened(0.2),0.25,0.0)
		var left: int = shape.add(bend-side,normal-side.normalized()*0.4,paint.darkened(0.08),0.25,0.02)
		var right: int = shape.add(bend+side,normal+side.normalized()*0.4,paint.darkened(0.08),0.25,0.02)
		var end: int = shape.add(tip,normal,paint.lightened(0.10),0.25,0.05)
		shape.face(foot,left,end,normal)
		shape.face(foot,end,right,normal)

static func _cactus(shape: Shape, tint: Array, level: int) -> void:
	var sides: int = [9,6,4][level]
	var dark: Color = tint[0].lerp(tint[1],0.45)
	if level == TINY:
		_stem(shape,[Vector3(0,-0.1,0),Vector3(0,0.98,0),Vector3(0,1.12,0)],[0.11,0.11,0.0],sides,dark)
		_stem(shape,[Vector3(0.05,0.42,0),Vector3(0.31,0.56,0.02),Vector3(0.31,0.88,0.02)],[0.07,0.07,0.0],sides,dark)
		_stem(shape,[Vector3(-0.05,0.55,0),Vector3(-0.27,0.68,-0.03),Vector3(-0.27,0.98,-0.03)],[0.06,0.06,0.0],sides,dark)
		return
	_stem(shape,[Vector3(0,-0.1,0),Vector3(0,0.55,0),Vector3(0,0.98,0),Vector3(0,1.08,0),Vector3(0,1.12,0)],[0.10,0.115,0.10,0.065,0.0],sides,dark)
	_stem(shape,[Vector3(0.05,0.42,0),Vector3(0.24,0.45,0.02),Vector3(0.31,0.56,0.02),Vector3(0.31,0.82,0.02),Vector3(0.31,0.88,0.02)],[0.06,0.066,0.068,0.058,0.0],sides-1,dark)
	_stem(shape,[Vector3(-0.05,0.55,0),Vector3(-0.20,0.58,-0.03),Vector3(-0.27,0.68,-0.03),Vector3(-0.27,0.93,-0.03),Vector3(-0.27,0.98,-0.03)],[0.055,0.060,0.062,0.052,0.0],sides-1,dark)

static func _hedge(shape: Shape, tint: Array, level: int, seed: int) -> void:
	var cuts: int = 1 if level == NEAR else 0
	_crown(shape,[[Vector3(-0.24,0.17,0),Vector3(0.21,0.22,0.17),cuts],[Vector3(0.0,0.19,0),Vector3(0.22,0.23,0.18),cuts],[Vector3(0.24,0.17,0),Vector3(0.21,0.22,0.17),cuts]],tint,seed,[0.10,[40,12,0][level],0.5],0.12)

# The mesh of a species at a level of detail. Each is made once.
static func mesh(kind: String, level: int) -> ArrayMesh:
	var key: String = "%s/%d" % [kind,level]
	if _meshes.has(key):
		return _meshes[key]
	var shape := Shape.new()
	var tint: Array = TINTS[kind]
	var ball: int = 0
	if TRUNKS.has(kind):
		var trunk: Array = TRUNKS[kind]
		if level == TINY:
			_stem(shape,[trunk[0][0],trunk[0][-1]],[trunk[1][0]*0.8,trunk[1][-1]],3,BARK[kind])
		else:
			_stem(shape,trunk[0],trunk[1],trunk[2],BARK[kind])
	match kind:
		"fir":
			_fir(shape,tint,1.62,0.56,[6,4,3][level],[9,6,4][level],11)
		"oak":
			_crown(shape,[[Vector3(0.02,0.92,0.0),Vector3(0.42,0.36,0.42),ball],[Vector3(-0.32,0.74,0.10),Vector3(0.28,0.24,0.28),ball],[Vector3(0.34,0.78,0.12),Vector3(0.27,0.24,0.27),ball],[Vector3(0.03,0.70,0.34),Vector3(0.27,0.22,0.25),ball],[Vector3(0.02,0.80,-0.32),Vector3(0.29,0.25,0.27),ball]],tint,23,[0.155,[36,9,0][level],0.55])
		"bush":
			_crown(shape,[[Vector3(0.0,0.17,0.0),Vector3(0.25,0.23,0.24),ball],[Vector3(0.23,0.11,0.06),Vector3(0.17,0.15,0.17),ball],[Vector3(-0.19,0.11,0.10),Vector3(0.18,0.16,0.17),ball]],tint,37,[0.12,[44,12,0][level],0.75])
		"juniper":
			_crown(shape,[[Vector3(0.0,0.42,0.0),Vector3(0.36,0.28,0.35),ball],[Vector3(-0.22,0.30,0.14),Vector3(0.22,0.18,0.22),ball],[Vector3(0.24,0.34,0.10),Vector3(0.22,0.19,0.21),ball],[Vector3(0.05,0.72,-0.04),Vector3(0.23,0.24,0.23),ball]],tint,41,[0.12,[42,11,0][level],1.1],0.34)
		"sage":
			_tuft(shape,tint,[26,13,8][level],0.30,0.34,0.034,43)
		"stone_pine":
			_crown(shape,[[Vector3(0.0,1.28,0.0),Vector3(0.46,0.19,0.44),ball],[Vector3(-0.36,1.17,0.06),Vector3(0.28,0.14,0.26),ball],[Vector3(0.36,1.20,0.08),Vector3(0.28,0.14,0.26),ball],[Vector3(0.04,1.17,0.32),Vector3(0.30,0.13,0.24),ball]],tint,47,[0.13,[44,10,0][level],0.8],0.22)
		"date_palm":
			_palm(shape,kind,tint,1.12,0.05,[10,7,6][level],0.66,level,53)
		"palm":
			_palm(shape,kind,tint,1.28,0.30,[9,7,6][level],0.72,level,59)
		"cactus":
			_cactus(shape,tint,level)
		"city_tree":
			_crown(shape,[[Vector3(0,0.92,0),Vector3(0.38,0.40,0.38),1]],tint,61,[0.12,[46,14,0][level],0.40],0.08)
		"hedge":
			_hedge(shape,tint,level,67)
		"jungle_tree":
			_crown(shape,[[Vector3(0.0,1.20,0.0),Vector3(0.47,0.26,0.45),ball],[Vector3(-0.40,1.02,0.10),Vector3(0.31,0.19,0.29),ball],[Vector3(0.40,1.06,0.10),Vector3(0.31,0.19,0.29),ball],[Vector3(0.0,0.98,0.38),Vector3(0.31,0.18,0.25),ball]],tint,71,[0.19,[28,8,0][level],0.5])
		"broad_leaf":
			var leaves: int = [8,6,4][level]
			for i in range(leaves):
				var angle: float = TAU*(float(i)+0.4*_chance(73,i,1))/float(leaves)
				_frond(shape,Vector3(0,0.02,0),Vector3(cos(angle),0,sin(angle)),0.42+0.12*_chance(73,i,2),0.42,0.20,[0.12,0.12,0.15][level],[3,2,2][level],tint,0.03)
		"cypress":
			_crown(shape,[[Vector3(0.0,0.72,0.0),Vector3(0.42,0.16,0.40),ball],[Vector3(0.06,1.02,-0.02),Vector3(0.32,0.16,0.30),ball],[Vector3(0.0,1.32,0.0),Vector3(0.20,0.19,0.19),ball]],tint,79,[0.15,[40,11,0][level],0.35],0.40)
		"reeds":
			_reeds(shape,tint,[22,12,8][level],83)
	_meshes[key] = shape.mesh()
	return _meshes[key]

static func _material(biome: String, fog: bool = false) -> ShaderMaterial:
	var key: String = ("frost" if biome == "winter" else "green")+("/fog" if fog else "")
	if not _materials.has(key):
		var made := ShaderMaterial.new()
		made.shader = LEAVES
		if fog:
			if _foggy == null:
				_foggy = Sight.awake(LEAVES)
			made.shader = _foggy
			Sight.follow(made)
		made.set_shader_parameter("stone",Rock.stone())
		made.set_shader_parameter("frost",0.92 if biome == "winter" else 0.0)
		_expose(made)
		_materials[key] = made
	return _materials[key]

static func _expose(material: ShaderMaterial) -> void:
	material.set_shader_parameter("sky",Vector4(_sky.r,_sky.g,_sky.b,_sky.a))
	material.set_shader_parameter("snowfall",_snowfall)
	material.set_shader_parameter("wind",_wind)

# The same layer of weather as the ground and the rock; no wind while the
# battery is being saved.
static func set_weather(layer: Color, snowfall: float, wind: float) -> void:
	if layer == _sky and snowfall == _snowfall and wind == _wind:
		return
	_sky = layer
	_snowfall = snowfall
	_wind = wind
	for material: ShaderMaterial in _materials.values():
		_expose(material)

# Plants of each tile as worked out last time: most orders change no tree.
static var _grown: Dictionary = {}
static var _grown_biome := ""

# Every plant of a board, without drawing it. `tiles`: cell -> {"center","top",
# "corners"} of every forest tile that is seen. For each draw, one species in
# one region, its "species", "boxes" and "buffers" (its plants, all grown); and
# "tiles": cell -> [its plants, for each of its species the draw and the first
# place there]. Nobody writes in it afterwards: later scenes use it again.
static func layout(tiles: Dictionary, biome: String) -> Dictionary:
	if biome != _grown_biome:
		_grown.clear()
		_grown_biome = biome
	var regions: Dictionary = {}
	var species: Array[String] = []
	var buffers: Array[PackedFloat32Array] = []
	var boxes: Array[AABB] = []
	var where: Dictionary = {}
	var total := 0
	for cell: Vector2i in tiles:
		var tile: Dictionary = tiles[cell]
		var sides: int = int(tiles.has(cell+Vector2i.LEFT))+2*int(tiles.has(cell+Vector2i.RIGHT))+4*int(tiles.has(cell+Vector2i.UP))+8*int(tiles.has(cell+Vector2i.DOWN))
		var signature: Array = [sides,tile["top"],tile["corners"]]
		var known: Array = _grown.get(cell,[null])
		if known[0] != signature:
			known = [signature]+_grow(cell,tile,sides,biome)
			_grown[cell] = known
		var region: Vector2i = cell/REGION
		if not regions.has(region):
			regions[region] = {}
		var here: Dictionary = regions[region]
		var center: Vector3 = tile["center"]+Vector3.UP*tile["top"]
		var room := AABB(center-Vector3(2.0,1.2,2.0),Vector3(4.0,3.6,4.0))
		var starts := PackedInt32Array()
		for i in range(known[1].size()):
			var kind: String = known[1][i]
			if not here.has(kind):
				here[kind] = species.size()
				species.append(kind)
				buffers.append(PackedFloat32Array())
				boxes.append(room)
			var group: int = here[kind]
			boxes[group] = boxes[group].merge(room)
			starts.append(group)
			starts.append(buffers[group].size()/FLOATS)
			buffers[group].append_array(known[2][i])
		where[cell] = [known[3],starts]
		total += known[3].size()
	return {"species":species,"buffers":buffers,"boxes":boxes,"tiles":where,"plants":total}

# Draws a layout and leaves in the scene what follows it: see Room and mark().
static func plant(parent: Node3D, laid: Dictionary, biome: String, high_quality: bool) -> int:
	var groups: Array[MultiMeshInstance3D] = []
	for i in range(laid["species"].size()):
		var kind: String = laid["species"][i]
		var group := MultiMesh.new()
		group.transform_format = MultiMesh.TRANSFORM_3D
		group.use_colors = true
		group.use_custom_data = true
		group.custom_aabb = laid["boxes"][i]
		group.mesh = mesh(kind,NEAR if high_quality else AFAR)
		group.instance_count = laid["buffers"][i].size()/FLOATS
		group.buffer = laid["buffers"][i]
		var draw := MultiMeshInstance3D.new()
		draw.name = "BosqueInstanciado3D" if i == 0 else "Bosque_%d_%s" % [i,kind]
		draw.multimesh = group
		draw.material_override = _material(biome,parent.has_meta(Sight.FOG))
		draw.set_meta("high_quality",high_quality)
		draw.set_meta("species",kind)
		draw.set_meta("biome_vegetation",biome)
		parent.add_child(draw)
		groups.append(draw)
	if not groups.is_empty():
		parent.set_meta(PLANTS,{"groups":groups,"buffers":laid["buffers"],"tiles":laid["tiles"],"sheets":[],"marked":{},"due":false})
	return laid["plants"]

# The plants of a tile: [its species, a buffer of each, its plants], with every
# plant as [species, place in that buffer, what has to give way (see Room)].
# `sides`: where the wood goes on, west 1, east 2, north 4 and south 8.
static func _grow(cell: Vector2i, tile: Dictionary, sides: int, biome: String) -> Array:
	var growth: Dictionary = GROWTH.get(biome,GROWTH["temperate"])
	var neat: bool = biome == "urban"
	var places: Array = PARK if neat else PLACES
	var center: Vector3 = tile["center"]
	var mirror: float = 1.0 if neat or _chance(cell.x,cell.y,1) < 0.5 else -1.0
	var species: Array[String] = []
	var buffers: Array[PackedFloat32Array] = []
	var plants: Array = []
	for i in range(places.size()):
		var at: Vector2 = places[i]["at"]*Vector2(mirror,1.0)
		var role: String = places[i]["role"]
		var turn := 0.0
		var size := 1.0
		if neat:
			turn = PI*0.5 if role == "middle" else 0.0
		else:
			# The wood ends unevenly where the next tile has none.
			var luck: float = _chance(cell.x,cell.y,9,i)
			if absf(at.x) > 0.6 and sides & (2 if at.x > 0.0 else 1) == 0:
				at.x *= 0.88
				if luck < 0.40:
					role = "middle" if role == "tall" else "low"
			elif at.y < -0.6 and sides & 4 == 0 and luck < 0.25:
				role = "middle"
			elif at.y > 0.6 and sides & 8 != 0 and luck < 0.55:
				role = "middle"
			at += Vector2(_chance(cell.x,cell.y,3,i)-0.5,_chance(cell.x,cell.y,4,i)-0.5)*Vector2(0.36,0.30)
			turn = _chance(cell.x,cell.y,5,i)*TAU
			size = 0.80+0.36*_chance(cell.x,cell.y,6,i)
		var kinds: Array = growth[role]
		var kind: String = kinds[mini(int(_chance(cell.x,cell.y,2,i)*kinds.size()),kinds.size()-1)]
		var y: float = Sampler.height(tile["top"],tile["corners"],at.x,at.y,CELL*0.5)
		var tone: float = 0.84+0.30*_chance(cell.x,cell.y,7,i)
		var warm: float = (_chance(cell.x,cell.y,8,i)-0.5)*0.11
		var place := 0
		if at.length() < 0.62 or (at.y > 0.3 and kind not in LOW_ONES):
			place = MIDDLE
		elif absf(at.y) < 0.55:
			place = SIDES|(EASTERN if at.x > 0.0 else 0)
		elif at.y < 0.0 and kind not in LOW_ONES:
			place = BACK
		var slot: int = species.find(kind)
		if slot < 0:
			slot = species.size()
			species.append(kind)
			buffers.append(PackedFloat32Array())
		plants.append([slot,buffers[slot].size()/FLOATS,place])
		var c: float = cos(turn)*size
		var s: float = sin(turn)*size
		buffers[slot].append_array(PackedFloat32Array([c,0.0,s,center.x+at.x,0.0,size,0.0,center.y+y,-s,0.0,c,center.z+at.y,
			tone*(1.0+warm),tone,tone*(1.0-warm),1.0,0.0,0.0,0.0,0.0]))
	return [species,buffers,plants]

# The middle of a wood is full of trees until somebody enters, and the trees in
# front of a unit bow down so it is always seen. Follows the models that are
# drawn, never the state: a hidden unit moves no branch.
class Room:
	extends Node
	const STEP := 0.05
	const SECONDS := 0.22
	const NOWHERE := Vector2i(-99,-99)
	# Who is there: on the tile itself, small or wide; something wide on the
	# tile to the east or to the west; anybody on the tile behind.
	enum {SMALL_ONE,WIDE_ONE,EAST,WEST,BEHIND}
	# What the last wood left open when its scene went away: the next one starts
	# from there, so no tree jumps when an order builds the scene again.
	static var _parting: Dictionary = {}
	# mesh(), which an inner class cannot call by its name.
	var shapes: Callable
	var _elapsed := 0.0
	var _level := -1
	# Units, camps and relays, and the tile where each was last.
	var _guests: Array[Node3D] = []
	var _cells: Array[Vector2i] = []
	# cell -> how far its plants give way to each of those, 0 to 1: now and
	# when everything has settled.
	var _open: Dictionary = {}
	var _goal: Dictionary = {}
	var _settled := false

	func _ready() -> void:
		gather()
		choose_detail()

	func _exit_tree() -> void:
		_parting = {"frame":Engine.get_process_frames(),"open":_open}

	# Looks who is in the scene. The trees are where the previous scene of the
	# same moment left them; without one, already out of the way.
	func gather() -> void:
		_guests.clear()
		for child in get_parent().get_children():
			if child is Node3D and ((str(child.name).begins_with("Unidad3D_") and child.get_meta("visual_layer","") != "air") or str(child.name).begins_with("CampamentoTactico_") or str(child.name).begins_with("Instalacion3D_relay_")):
				_guests.append(child)
		_cells.resize(_guests.size())
		_cells.fill(NOWHERE)
		var woods: Dictionary = get_parent().get_meta(PLANTS)
		if _parting.get("frame",-1) == Engine.get_process_frames():
			for cell: Vector2i in _parting["open"]:
				if woods["tiles"].has(cell):
					_open[cell] = _parting["open"][cell]
					_bend(woods,cell,_open[cell])
			_settled = false
		else:
			follow(INF)
		_parting = {}

	func _process(delta: float) -> void:
		_elapsed += delta
		if _elapsed >= STEP:
			# After the drivers have placed the models of this frame.
			follow.call_deferred(_elapsed)
			choose_detail()
			_elapsed = 0.0

	func follow(delta: float) -> void:
		var woods: Dictionary = get_parent().get_meta(PLANTS)
		var moved := false
		for i in range(_guests.size()):
			var cell := NOWHERE
			if is_instance_valid(_guests[i]) and _guests[i].visible:
				var guest: Node3D = _guests[i]
				cell = guest.get_meta("battle_cell",Vector2i(roundi(guest.position.x/CELL),roundi(guest.position.z/CELL)))
			if cell != _cells[i]:
				_cells[i] = cell
				moved = true
		if moved:
			_goal.clear()
			for i in range(_guests.size()):
				if _cells[i] == NOWHERE:
					continue
				var wide: bool = _guests[i].get_meta("tarvoka_logical_role","") not in SMALL
				_ask(woods,_cells[i],WIDE_ONE if wide else SMALL_ONE)
				_ask(woods,_cells[i]+Vector2i.DOWN,BEHIND)
				if wide:
					_ask(woods,_cells[i]+Vector2i.LEFT,EAST)
					_ask(woods,_cells[i]+Vector2i.RIGHT,WEST)
		elif _settled:
			return
		_settled = true
		for cell: Vector2i in _open.keys():
			var now: PackedFloat32Array = _open[cell]
			var goal: PackedFloat32Array = _goal.get(cell,PackedFloat32Array([0.0,0.0,0.0,0.0,0.0]))
			if now == goal:
				if not _goal.has(cell):
					_open.erase(cell)
				continue
			_settled = false
			for i in range(5):
				now[i] = move_toward(now[i],goal[i],delta/SECONDS)
			_open[cell] = now
			_bend(woods,cell,now)

	func _ask(woods: Dictionary, cell: Vector2i, who: int) -> void:
		if not woods["tiles"].has(cell):
			return
		if not _goal.has(cell):
			_goal[cell] = PackedFloat32Array([0.0,0.0,0.0,0.0,0.0])
		_goal[cell][who] = 1.0
		if not _open.has(cell):
			_open[cell] = PackedFloat32Array([0.0,0.0,0.0,0.0,0.0])

	func _bend(woods: Dictionary, cell: Vector2i, open: PackedFloat32Array) -> void:
		var starts: PackedInt32Array = woods["tiles"][cell][1]
		for plant: Array in woods["tiles"][cell][0]:
			var place: int = plant[2]
			var size := 1.0
			if place & MIDDLE:
				size = 1.0-maxf(open[SMALL_ONE],open[WIDE_ONE])
			elif place & SIDES:
				size = 1.0-maxf(open[WIDE_ONE],0.45*open[EAST if place & EASTERN else WEST])
			elif place & BACK:
				size = 1.0-maxf(0.30*open[WIDE_ONE],0.38*open[BEHIND])
			else:
				continue
			var group: int = starts[plant[0]*2]
			var index: int = starts[plant[0]*2+1]+plant[1]
			var from: int = index*FLOATS
			var known: PackedFloat32Array = woods["buffers"][group]
			var basis := Basis(Vector3(known[from],known[from+4],known[from+8]),Vector3(known[from+1],known[from+5],known[from+9]),Vector3(known[from+2],known[from+6],known[from+10]))
			woods["groups"][group].multimesh.set_instance_transform(index,Transform3D(basis.scaled(Vector3.ONE*maxf(size,0.001)),Vector3(known[from+3],known[from+7],known[from+11])))

	# Fewer triangles in each plant when the tiles are small on the screen.
	func choose_detail() -> void:
		var view: Viewport = get_viewport()
		var camera: Camera3D = view.get_camera_3d() if view != null else null
		if camera == null or camera.projection != Camera3D.PROJECTION_ORTHOGONAL:
			return
		var tile: float = CELL*float(view.get("size").y)/camera.size
		var level := NEAR
		for i in range(SHARP.size()):
			# Around the border it stays as it is.
			if tile < SHARP[i]*(1.08 if _level > i else 0.92):
				level = i+1
		if level == _level:
			return
		_level = level
		for draw: MultiMeshInstance3D in get_parent().get_meta(PLANTS)["groups"]:
			draw.multimesh.mesh = shapes.call(draw.get_meta("species"),level if draw.get_meta("high_quality") else maxi(level,AFAR))

# The tiles of an order lie on the ground, under the trees: the leaves take
# their colour too, for as long as `sheet`, the drawn tint, is seen.
static func mark(scene: Node3D, sheet: Node3D, cells: Array[Vector2i], tint: Color) -> void:
	if not scene.has_meta(PLANTS):
		return
	var woods: Dictionary = scene.get_meta(PLANTS)
	var wooded: Array[Vector2i] = cells.filter(func(cell: Vector2i) -> bool: return woods["tiles"].has(cell))
	if wooded.is_empty():
		return
	woods["sheets"].append([sheet,wooded,Color(tint.r*0.62,tint.g*0.62,tint.b*0.62,minf(0.20+tint.a*0.65,0.75))])
	var id: int = scene.get_instance_id()
	sheet.visibility_changed.connect(_marks_changed.bind(id))
	sheet.tree_exited.connect(_marks_changed.bind(id))
	_marks_changed(id)

# Several sheets come and go in one frame: paint once, at the end of it.
static func _marks_changed(id: int) -> void:
	var scene := instance_from_id(id) as Node3D if is_instance_id_valid(id) else null
	if scene == null or scene.is_queued_for_deletion() or scene.get_meta(PLANTS)["due"]:
		return
	scene.get_meta(PLANTS)["due"] = true
	_paint_marks.call_deferred(id)

static func _paint_marks(id: int) -> void:
	if not is_instance_id_valid(id):
		return
	var woods: Dictionary = instance_from_id(id).get_meta(PLANTS)
	woods["due"] = false
	var wanted: Dictionary = {}
	var kept: Array = []
	for entry: Array in woods["sheets"]:
		if not is_instance_valid(entry[0]) or not entry[0].is_inside_tree():
			continue
		kept.append(entry)
		if entry[0].is_visible_in_tree():
			for cell: Vector2i in entry[1]:
				wanted[cell] = entry[2]
	woods["sheets"] = kept
	var shown: Dictionary = woods["marked"]
	for cell: Vector2i in shown:
		if not wanted.has(cell):
			_tint_plants(woods,cell,Color(0,0,0,0))
	for cell: Vector2i in wanted:
		if shown.get(cell) != wanted[cell]:
			_tint_plants(woods,cell,wanted[cell])
	woods["marked"] = wanted

static func _tint_plants(woods: Dictionary, cell: Vector2i, tint: Color) -> void:
	var starts: PackedInt32Array = woods["tiles"][cell][1]
	for plant: Array in woods["tiles"][cell][0]:
		woods["groups"][starts[plant[0]*2]].multimesh.set_instance_custom_data(starts[plant[0]*2+1]+plant[1],tint)

static func make_room(scene: Node3D) -> void:
	if not scene.has_meta(PLANTS):
		return
	var room := Room.new()
	room.name = "HuecoEnBosques"
	room.shapes = mesh
	scene.add_child(room)