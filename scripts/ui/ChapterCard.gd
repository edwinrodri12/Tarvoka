extends Control
const Language = preload("res://scripts/lang/Language.gd")

# The title of a chapter, on the curtain that covers it while it opens
# (StoryCurtain.gd), and what is to be done unless its passage tells it. On the
# way back, the same colours without a title.
const Chrome = preload("res://scripts/ui/GameUiTheme.gd")
const Style = preload("res://scripts/ui/VisualStyle.gd")
const Menu = preload("res://scripts/ui/StoryChapterMenu.gd")
const Cards = preload("res://scripts/core/CampaignCards.gd")
const Interlude = preload("res://scripts/ui/CampaignInterlude.gd")
const GROUND := preload("res://assets/shaders/title_ground.gdshader")
# The curtain writes how far it is in the lower band.
const FOOT := 78.0

var _crest: TextureRect
var _bands: Array[ColorRect] = []
var _over: Label
var _title: Label
var _text: Label

func _init(number: int, with_orders: bool, leaving: bool = false) -> void:
	name = "PresentacionDeCapitulo"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var faction: int = maxi(0,Menu.FACTION_BY_CHAPTER[number-1])
	var ground := _plate(Color.WHITE)
	ground.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ground.material = ShaderMaterial.new()
	ground.material.shader = GROUND
	ground.material.set_shader_parameter("side",Style.faction_color(faction).darkened(0.5))
	_crest = TextureRect.new()
	_crest.texture = Style.emblem_texture(faction)
	_crest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_crest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_crest.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crest.material = Interlude.glow()
	_crest.modulate.a = 0.17
	add_child(_crest)
	# The dark bands of a film, as in the passage that comes next.
	_bands = [_plate(Color.BLACK),_plate(Color.BLACK)]
	_over = _label(18,Chrome.GOLD)
	_over.text = "CAPÍTULO %02d  ·  %s" % [number,str(Style.FACTIONS[faction]["name"]).to_upper()] if not leaving else "MODO HISTORIA"
	_title = _label(44,Chrome.TEXT)
	_title.text = Menu.CHAPTERS[number-1] if not leaving else "Mapa de campaña"
	_text = _label(18,Chrome.MUTED)
	if with_orders:
		_text.text = Interlude._spoken(Cards.card(number)["objective"])
	resized.connect(_layout)

func _plate(tint: Color) -> ColorRect:
	var plate := ColorRect.new()
	plate.color = tint
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(plate)
	return plate

func _label(points: int, tint: Color) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size",points)
	label.add_theme_color_override("font_color",tint)
	label.add_theme_color_override("font_shadow_color",Color(0,0,0,0.6))
	add_child(label)
	return label

func _layout() -> void:
	var bar: float = roundf(size.y*Interlude.BAR)
	_bands[0].size = Vector2(size.x,bar)
	_bands[1].position = Vector2(0,size.y-maxf(bar,FOOT))
	_bands[1].size = Vector2(size.x,maxf(bar,FOOT))
	_crest.size = Vector2.ONE*roundf(size.y*0.86)
	_crest.position = ((size-_crest.size)*0.5).round()
	_crest.material.set_shader_parameter("box",_crest.size)
	var wide: float = roundf(minf(980.0,size.x-120.0))
	var left: float = roundf((size.x-wide)*0.5)
	var top: float = roundf(size.y*0.34)
	var long: bool = _title.get_theme_font("font").get_string_size(Language.say(_title.text),HORIZONTAL_ALIGNMENT_LEFT,-1,44).x > wide
	# A line that does not fit whole in its label is not drawn at all.
	_over.position = Vector2(left,top)
	_over.size = Vector2(wide,34)
	_title.position = Vector2(left,top+30.0)
	_title.size = Vector2(wide,140)
	_text.position = Vector2(left,top+(158.0 if long else 102.0))
	_text.size = Vector2(wide,140)
