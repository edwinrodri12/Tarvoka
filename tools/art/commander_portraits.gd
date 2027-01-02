extends SceneTree

# Enlarges the eight approved portraits (assets/factions/official_*_atlas.webp)
# to assets/commanders/<key>.png and <key>_icon.png. Nothing is redrawn: each one is cut inside its
# own frame, where the atlas also shows a strip of its neighbour, cleaned of
# compression noise and enlarged with its edges kept thin.
#   godot --headless --script res://tools/art/commander_portraits.gd
const Style = preload("res://scripts/ui/VisualStyle.gd")
const SIZE := Vector2i(640,452)
# Inside the frame: left, top, width, height in the 160x113 pictures.
const INSIDE := [
	Rect2i(9,0,148,105),Rect2i(20,1,140,99),Rect2i(22,3,138,98),Rect2i(8,0,152,107),
	Rect2i(4,0,149,105),Rect2i(7,3,146,103),Rect2i(8,3,143,101),Rect2i(8,0,146,103)]

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/commanders"))
	for index in range(8):
		var sheet := Image.load_from_file(ProjectSettings.globalize_path(Style.FIRST_FOUR_ATLAS if index < 4 else Style.LAST_FOUR_ATLAS))
		var cut: Rect2i = INSIDE[index]
		cut.position += Vector2i(index%4*160,160)
		var picture := sheet.get_region(cut)
		picture.convert(Image.FORMAT_RGBF)
		picture = _clean(picture)
		for step in range(2):
			picture.resize(picture.get_width()*2,picture.get_height()*2,Image.INTERPOLATE_LANCZOS)
			picture = _thin(picture,1.2 if step == 0 else 3.5)
		picture.resize(SIZE.x,SIZE.y,Image.INTERPOLATE_CUBIC)
		picture = _thin(picture,3.0)
		picture.convert(Image.FORMAT_RGB8)
		var path: String = Style.commander_path(index)
		picture.save_png(path)
		# Icons: shrinking the large one on screen would leave jagged lines.
		picture.resize(256,181,Image.INTERPOLATE_LANCZOS)
		picture.save_png(path.replace(".png","_icon.png"))
		print("PORTRAIT ",path," ",FileAccess.get_file_as_bytes(path).size()/1024," KB")
	quit()

# Averages only neighbours of nearly the same colour.
func _clean(source: Image) -> Image:
	var out := source.duplicate() as Image
	for y in range(source.get_height()):
		for x in range(source.get_width()):
			var here := source.get_pixel(x,y)
			var sum := Vector3.ZERO
			var weight := 0.0
			for dy in range(-1,2):
				for dx in range(-1,2):
					var other := source.get_pixel(clampi(x+dx,0,source.get_width()-1),clampi(y+dy,0,source.get_height()-1))
					var gap := Vector3(here.r-other.r,here.g-other.g,here.b-other.b).length()
					var w := exp(-gap*gap/0.0016)
					sum += Vector3(other.r,other.g,other.b)*w
					weight += w
			sum /= weight
			out.set_pixel(x,y,Color(sum.x,sum.y,sum.z))
	return out

# Each pixel takes its colour from slightly further from the nearest edge, so
# the blurred band left by the enlargement narrows without halos.
func _thin(source: Image, depth: float) -> Image:
	var w := source.get_width()
	var h := source.get_height()
	var light := PackedFloat32Array(); light.resize(w*h)
	for y in range(h):
		for x in range(w):
			light[y*w+x] = source.get_pixel(x,y).get_luminance()
	var edge := PackedFloat32Array(); edge.resize(w*h)
	for y in range(h):
		var up := maxi(y-1,0)*w
		var down := mini(y+1,h-1)*w
		for x in range(w):
			var a := maxi(x-1,0)
			var b := mini(x+1,w-1)
			var gx := light[up+b]+2.0*light[y*w+b]+light[down+b]-light[up+a]-2.0*light[y*w+a]-light[down+a]
			var gy := light[down+a]+2.0*light[down+x]+light[down+b]-light[up+a]-2.0*light[up+x]-light[up+b]
			edge[y*w+x] = minf(sqrt(gx*gx+gy*gy),1.0)
	for pass_index in range(2):
		edge = _soften(edge,w,h)
	var out := Image.create(w,h,false,Image.FORMAT_RGBF)
	for y in range(h):
		for x in range(w):
			var toward := Vector2(edge[y*w+mini(x+1,w-1)]-edge[y*w+maxi(x-1,0)],edge[mini(y+1,h-1)*w+x]-edge[maxi(y-1,0)*w+x])
			var at := (Vector2(x,y)-(toward*depth).limit_length(1.6)).clamp(Vector2.ZERO,Vector2(w-1,h-1))
			var x0 := int(at.x); var y0 := int(at.y)
			var x1 := mini(x0+1,w-1); var y1 := mini(y0+1,h-1)
			out.set_pixel(x,y,source.get_pixel(x0,y0).lerp(source.get_pixel(x1,y0),at.x-x0).lerp(source.get_pixel(x0,y1).lerp(source.get_pixel(x1,y1),at.x-x0),at.y-y0))
	return out

func _soften(values: PackedFloat32Array, w: int, h: int) -> PackedFloat32Array:
	var out := PackedFloat32Array(); out.resize(w*h)
	for y in range(h):
		for x in range(w):
			var sum := 0.0
			for dy in range(-1,2):
				var row := clampi(y+dy,0,h-1)*w
				sum += values[row+maxi(x-1,0)]+values[row+x]+values[row+mini(x+1,w-1)]
			out[y*w+x] = sum/9.0
	return out