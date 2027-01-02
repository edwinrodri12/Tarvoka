extends SceneTree

# Draws the five relief maps behind the story route (assets/ui/story/actN.webp).
# Everything comes from the noise and the figures below: no outside artwork.
#   godot --headless --script res://tools/art/story_maps.gd
const Route = preload("res://scripts/ui/StoryCampaignMap.gd")
const W := 1280
const H := 720
# Land colours from the shore to the summits, sea, river course, open sea.
const ACTS := [
	{"seed":11,"low":"3d6a4a","mid":"5d8250","high":"8b8a68","top":"c3bfa6","sea":"123a55","wood":0.55,
		"river":[Vector2(0.66,-0.02),Vector2(0.70,0.12),Vector2(0.685,0.33),Vector2(0.70,0.52),Vector2(0.72,0.72),Vector2(0.88,0.9),Vector2(0.95,1.02)],
		"water":[Vector3(1.02,0.95,0.20),Vector3(0.98,0.02,0.16),Vector3(0.02,0.02,0.12)]},
	{"seed":27,"low":"6d8791","mid":"93a7ad","high":"bccbd0","top":"eef4f6","sea":"143a57","wood":0.25,
		"river":[Vector2(-0.02,0.55),Vector2(0.10,0.58),Vector2(0.24,0.56),Vector2(0.36,0.62),Vector2(0.45,0.86),Vector2(0.50,1.02)],
		"water":[Vector3(1.0,0.75,0.26),Vector3(0.90,1.02,0.22),Vector3(0.40,0.02,0.10),Vector3(0.0,1.0,0.16)]},
	{"seed":43,"low":"9a8156","mid":"b3925c","high":"b87f51","top":"dcb788","sea":"1a4a5c","wood":0.0,
		"river":[Vector2(0.42,-0.02),Vector2(0.46,0.14),Vector2(0.50,0.36),Vector2(0.50,0.56),Vector2(0.44,0.80),Vector2(0.40,1.02)],
		"water":[Vector3(1.03,1.0,0.17),Vector3(0.0,0.0,0.12)]},
	{"seed":58,"low":"3f7360","mid":"64895f","high":"8f916f","top":"c9c3a5","sea":"0f4460","wood":0.35,
		"river":[],
		"water":[Vector3(0.45,0.98,0.20),Vector3(0.95,0.72,0.22),Vector3(0.96,0.02,0.18),Vector3(0.44,0.05,0.14),Vector3(0.0,0.10,0.20),Vector3(0.03,1.0,0.14),Vector3(0.66,0.36,0.06)]},
	{"seed":71,"low":"5a6240","mid":"80744c","high":"8d6c55","top":"cdb39a","sea":"1b3452","wood":0.40,
		"river":[Vector2(-0.02,0.86),Vector2(0.14,0.88),Vector2(0.30,0.82),Vector2(0.42,0.60),Vector2(0.52,0.42),Vector2(0.68,0.34),Vector2(0.88,0.36),Vector2(1.02,0.30)],
		"water":[Vector3(0.96,0.92,0.20),Vector3(0.05,0.05,0.16)]},
]

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/ui/story"))
	for act in range(ACTS.size()):
		_map(act)
	quit()

static func _to_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p,a,b))

func _noise(seed: int, frequency: float, octaves: int) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.seed = seed
	noise.frequency = frequency
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = octaves
	noise.fractal_gain = 0.42
	return noise

func _map(act: int) -> void:
	var look: Dictionary = ACTS[act]
	var land := _noise(look["seed"],0.0042,6)
	var ridge := _noise(look["seed"]+1,0.0052,5)
	ridge.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	var bend := _noise(look["seed"]+2,0.009,3)
	var speck := _noise(look["seed"]+3,0.16,2)
	var groves := _noise(look["seed"]+4,0.011,3)
	var ratio := float(W)/H
	var heights := PackedFloat32Array(); heights.resize(W*H)
	var rivers := PackedFloat32Array(); rivers.resize(W*H)
	var course: Array = look["river"]
	for y in range(H):
		for x in range(W):
			var shift := Vector2(bend.get_noise_2d(x,y),bend.get_noise_2d(x+700,y+300))
			var at := Vector2(x/float(W),y/float(H))+shift*Vector2(0.05,0.08)
			var height := 0.34+land.get_noise_2d(x,y)*0.42+maxf(0.0,ridge.get_noise_2d(x,y))*0.34
			for sea in look["water"]:
				var away: float = Vector2((at.x-sea.x)*ratio,at.y-sea.y).length()/(sea.z*1.35)
				height -= 0.85*exp(-away*away)
			# Every chapter stands on dry and rather flat land.
			var near := 0.0
			for node in Route.NODES:
				var gap := Vector2((x/float(W)-node.x)*ratio,y/float(H)-node.y).length()
				near = maxf(near,exp(-pow(gap/0.062,2.0)))
			height = lerpf(height,maxf(height,0.24),near)
			var stream := 1.0
			for i in range(course.size()-1):
				stream = minf(stream,_to_segment(at*Vector2(ratio,1),course[i]*Vector2(ratio,1),course[i+1]*Vector2(ratio,1)))
			rivers[y*W+x] = stream
			height -= 0.12*exp(-pow(stream/0.05,2.0))*float(height > 0.1)
			heights[y*W+x] = height
	var low := Color(look["low"]); var mid := Color(look["mid"]); var high := Color(look["high"]); var top := Color(look["top"]); var sea_color := Color(look["sea"])
	var image := Image.create(W,H,false,Image.FORMAT_RGB8)
	for y in range(H):
		for x in range(W):
			var i := y*W+x
			var h := heights[i]
			var east := heights[y*W+mini(x+1,W-1)]-heights[y*W+maxi(x-1,0)]
			var south := heights[mini(y+1,H-1)*W+x]-heights[maxi(y-1,0)*W+x]
			var color: Color
			if h <= 0.05:
				var depth := clampf((0.05-h)/0.5,0.0,1.0)
				color = sea_color.lightened(0.20).lerp(sea_color.darkened(0.45),pow(depth,0.55))
				# Rings that follow the shore, as on a nautical chart.
				var ring := absf(fposmod((0.05-h)*26.0,1.0)-0.5)
				color = color.lightened(0.10*smoothstep(0.42,0.5,ring)*(1.0-depth))
			else:
				var up := clampf((h-0.05)/0.85,0.0,1.0)
				color = low.lerp(mid,smoothstep(0.0,0.38,up)).lerp(high,smoothstep(0.34,0.62,up)).lerp(top,smoothstep(0.62,0.95,up))
				var grove := smoothstep(0.02,0.20,groves.get_noise_2d(x,y))*smoothstep(0.62,0.40,up)*float(look["wood"])
				if grove > 0.0:
					color = color.lerp(low.darkened(0.42),grove*(0.55+0.45*smoothstep(-0.15,0.25,speck.get_noise_2d(x,y))))
				color = color.darkened(0.05*speck.get_noise_2d(x*0.7,y*0.7)+0.03)
				var light := clampf(1.0-(east+south)*20.0,0.52,1.42)
				color = Color(color.r*light,color.g*light,color.b*light)
				var contour := absf(fposmod(h*15.0,1.0)-0.5)
				color = color.darkened(0.16*smoothstep(0.455,0.5,contour))
				color = color.lerp(Color("d9cda2"),0.55*smoothstep(0.075,0.055,h))
				if not course.is_empty():
					var wide := 0.0075+0.004*(y/float(H))
					color = color.lerp(sea_color.lightened(0.16),smoothstep(wide*1.35,wide*0.85,rivers[i]))
			# The interface sits on top: calm colours and darker edges.
			var grey := color.get_luminance()
			color = color.lerp(Color(grey,grey,grey),0.12).lerp(Color("0c2233"),0.20)
			var rim := Vector2(x/float(W)-0.5,y/float(H)-0.5).length()
			image.set_pixel(x,y,color.darkened(0.42*smoothstep(0.42,0.72,rim)).clamp())
	var path := "res://assets/ui/story/act%d.webp" % (act+1)
	image.save_webp(path,true,0.86)
	print("STORY MAP ",path," ",FileAccess.get_file_as_bytes(path).size()/1024," KB")
	image.save_png(OS.get_environment("SHEET_OUT")+"/map%d.png" % (act+1) if not OS.get_environment("SHEET_OUT").is_empty() else "user://map%d.png" % (act+1))