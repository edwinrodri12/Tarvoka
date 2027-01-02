extends ColorRect
class_name TarvokaReliefMap

# A picture of the real terrain of a battle for the menus: what was a board of
# flat squares. Drawn by assets/shaders/relief_map.gdshader from one pixel for
# each tile, so another map is shown at once and no model is loaded.
const Winter = preload("res://scripts/ui/WinterBattleBiome.gd")
const Weather = preload("res://scripts/core/Weather.gd")
const LOOK = preload("res://assets/shaders/relief_map.gdshader")
static var KINDS := {"plain":0,"forest":1,"mountain":2,"water":3,"road":4}
# meadow, higher meadow, trees, rock, peaks, sea, shallow water, beach, road.
static var PALETTES := {
	Winter.TEMPERATE:["#6f9a4e","#8fb061","#2c5c36","#7d817c","#d9dcd8","#1f628c","#4f9fbb","#d3c38e","#cbb683"],
	Winter.WINTER:["#cfdbe2","#eaf1f5","#5d7f78","#7f8f99","#ffffff","#3f7390","#8fb9c9","#b9c9d3","#8d949a"],
	Winter.CANYON:["#c98f58","#dba871","#6c7a3e","#9c5636","#dd9a68","#2f7386","#63a3a6","#e0bd8a","#8c6a52"],
	Winter.COASTAL:["#84a75a","#a5bd6e","#35704a","#86877b","#dedccb","#1a6f9e","#4fb0c8","#eadba6","#c9b384"],
	Winter.DESERT:["#dcbc82","#eed3a0","#7f9350","#ad8457","#e6c592","#2f7d96","#6db4b8","#f0dcae","#8f826d"],
	Winter.TROPICAL:["#5f9a48","#80b354","#1f5c34","#5f7359","#a9b493","#1d7480","#4fb2a8","#e2d49c","#a98a5e"],
	Winter.WETLAND:["#87905a","#9fa369","#485f36","#6c6c5c","#a6a38a","#47665a","#7a9578","#a59a70","#8a7a60"],
	Winter.URBAN:["#a6aaa6","#babdb5","#4f7a4c","#777d82","#bfc2c0","#3a6a82","#6c9bab","#8f9490","#4a5257"],
	Winter.ARCHIPELAGO:["#dccf9c","#ebdfb2","#397a50","#8a8272","#c9c0a4","#167a9c","#45b4c2","#f4ebc8","#a8967a"]}
static var NAMES := ["meadow","meadow_high","tree","rock","peak","sea","shallow","beach","road"]

var _shown: Array = []
var _raster: Texture2D

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var look := ShaderMaterial.new()
	look.shader = LOOK
	material = look
	hide()

func chart(terrain: Array, biome: String = Winter.TEMPERATE) -> void:
	if _shown == [terrain,biome]:
		return
	_shown = [terrain.duplicate(true),biome]
	visible = not terrain.is_empty()
	if visible:
		_paint(tiles(terrain),biome,Weather.CLEAR)

# What a side knows of a battle (BattleMinimap.safe_snapshot), under the marks
# of the control that owns it. `raster` is that one's own picture of the same
# tiles: while it does not change, neither does this.
func chart_known(data: Dictionary, raster: Texture2D, bounds: Rect2) -> void:
	position = bounds.position
	size = bounds.size
	visible = raster != null
	if raster == _raster:
		return
	_raster = raster
	if raster == null:
		return
	var image := Image.create(data["size"].x,data["size"].y,false,Image.FORMAT_R8)
	for tile in data["tiles"]:
		var value: int = KINDS.get(str(tile["kind"]),0)+(0 if tile["visible"] else 8) if tile["explored"] else 16
		image.set_pixelv(tile["pos"],Color8(value,0,0))
	_paint(image,str(data.get("biome",Winter.TEMPERATE)),str(data.get("weather",Weather.CLEAR)))

func _paint(image: Image, biome: String, weather: String) -> void:
	var look: ShaderMaterial = material
	look.set_shader_parameter("ground",ImageTexture.create_from_image(image))
	look.set_shader_parameter("tiles",Vector2(image.get_size()))
	var palette: Array = PALETTES.get(biome,PALETTES[Winter.TEMPERATE])
	for i in NAMES.size():
		look.set_shader_parameter(NAMES[i],Weather.terrain_tint(Color(str(palette[i])),weather))

static func tiles(terrain: Array) -> Image:
	var image := Image.create(terrain[0].size(),terrain.size(),false,Image.FORMAT_R8)
	for y in terrain.size():
		for x in terrain[y].size():
			image.set_pixel(x,y,Color8(KINDS.get(str(terrain[y][x]),0),0,0))
	return image