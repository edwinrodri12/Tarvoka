extends Control
const Language = preload("res://scripts/lang/Language.gd")

# The passage into a chapter, played by the game itself over the mission that
# is already built behind it: the route on the map of Meridian, a flight over
# the real map while the commander tells why (CampaignFilm3D), and the task
# with the new unit turning in 3D. To save battery, or with no map to show, the
# commander speaks from a card. A tap goes on, SALTAR starts at once.
# Presentation only.
signal finished

const Chrome = preload("res://scripts/ui/GameUiTheme.gd")
const Style = preload("res://scripts/ui/VisualStyle.gd")
const Menu = preload("res://scripts/ui/StoryChapterMenu.gd")
const RouteMap = preload("res://scripts/ui/StoryCampaignMap.gd")
const Cards = preload("res://scripts/core/CampaignCards.gd")
const Preview = preload("res://scripts/ui/ArsenalPreview3D.gd")
const Arsenal = preload("res://scripts/core/ModernArsenal.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Loading = preload("res://scripts/ui/BattleLoadingCard.gd")
const Film = preload("res://scripts/ui/CampaignFilm3D.gd")
const ROMAN := ["I","II","III","IV","V"]
const ROUTE_SECONDS := 3.2
const LETTERS_PER_SECOND := 46.0
# Each sentence stays this long after its last letter.
const BREATH := 1.5
const LINE_LETTERS := 130
const Pace = preload("res://scripts/ui/FramePace.gd")
const SHORTEST_FLIGHT := 10.0
const BAR := 0.075 # Dark bands of a film, as a part of the height.
const GLOW := preload("res://assets/shaders/crest_glow.gdshader")

var chapter := 1
var shot := ""
var skip_button: Button
var start_button: Button
var _shots: Array[String] = []
var _clock := 0.0
var _faction := 0
var _tint := Color.WHITE
var _portrait: TextureRect
var _crest: TextureRect
var _over: Label
var _title: Label
var _text: Label
var _unit: Preview
var _unit_name: Label
var _unit_text: Label
var _board: Control
var _film: Film
var _flight := 0.0
# What is said during the flight: {"text", "at", "told", "done"}.
var _lines: Array[Dictionary] = []

func _init(number: int, board: Control = null) -> void:
	chapter = clampi(number,1,50)
	_board = board
	name = "EntradaDeCapitulo"
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _ready() -> void:
	theme = Chrome.create_theme()
	_faction = maxi(0,Menu.FACTION_BY_CHAPTER[chapter-1])
	_tint = Style.faction_color(_faction)
	_crest = _picture(Style.emblem_texture(_faction))
	_crest.modulate.a = 0.13
	_crest.material = glow()
	_portrait = _picture(Style.commander_texture(_faction,true))
	_over = _label(17,Chrome.GOLD)
	_title = _label(40,Chrome.TEXT)
	_text = _label(21,Chrome.TEXT)
	_unit = Preview.new()
	_unit.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_unit)
	_unit_name = _label(24,Chrome.GOLD)
	_unit_text = _label(16,Chrome.MUTED)
	for label in [_unit_name,_unit_text]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	skip_button = _button("SALTAR »","secondary",close)
	start_button = _button("COMENZAR LA MISIÓN","primary",close)
	_shots = ["field" if Film.possible(_board) else "command","task"]
	if chapter > 1:
		_shots.push_front("route")
	resized.connect(_layout)
	_next()

# Added light: the dark plate around the crest disappears.
static func glow() -> ShaderMaterial:
	var out := ShaderMaterial.new()
	out.shader = GLOW
	return out

func _picture(texture: Texture2D) -> TextureRect:
	var picture := TextureRect.new()
	picture.texture = texture
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(picture)
	return picture

func _label(size_px: int, tint: Color) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size",size_px)
	label.add_theme_color_override("font_color",tint)
	label.add_theme_color_override("font_shadow_color",Color(0,0,0,0.6))
	add_child(label)
	return label

func _button(text: String, variant: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.pressed.connect(action)
	add_child(button)
	Chrome.emphasize(button,variant)
	return button

# The map is seen and heard.
func filming() -> bool:
	return _film != null

func _cut_film() -> void:
	if _film != null:
		_film.stop()
		_film = null

func _exit_tree() -> void:
	_cut_film()

func close() -> void:
	if is_queued_for_deletion():
		return
	_cut_film()
	finished.emit()
	queue_free()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		advance()

# A tap completes the words on screen; the next one goes on.
func advance() -> void:
	if shot == "field" and _clock < _lines[-1]["told"]:
		for line in _lines:
			if _clock < line["told"]:
				_clock = line["told"]
				break
			if _clock < line["done"]:
				_clock = line["done"]
				break
		_animate()
	elif shot in ["command","task"] and _text.visible_ratio < 1.0:
		_clock = maxf(_clock,_reading()+0.4)
		_animate()
	elif not _shots.is_empty():
		_next()

func _reading() -> float:
	return _text.text.length()/LETTERS_PER_SECOND

# The briefing in the language of the player, a sentence or two at a time.
func _speech(text: String) -> void:
	var said := ""
	var at := 0.9
	var sentences := Language.say(text).replace("\n"," ").split(". ",false)
	for i in sentences.size():
		var sentence: String = sentences[i].strip_edges()
		if i < sentences.size()-1:
			sentence += "."
		if not said.is_empty() and said.length()+sentence.length() > LINE_LETTERS:
			at = _line(said,at)
			said = ""
		said += (" " if not said.is_empty() else "")+sentence
	_line(said,at)

func _line(text: String, at: float) -> float:
	var told := at+text.length()/LETTERS_PER_SECOND
	_lines.append({"text":text,"at":at,"told":told,"done":told+BREATH+text.length()*0.012})
	return _lines[-1]["done"]

func _next() -> void:
	_cut_film()
	shot = _shots.pop_front()
	_clock = 0.0
	var card: Dictionary = Cards.card(chapter)
	var loan: bool = Cards.REINFORCEMENT.has(chapter)
	var role: String = Cards.REINFORCEMENT.get(chapter,Cards.NEW_UNIT.get(chapter,""))
	var first_of_act: bool = (chapter-1)%10 == 0
	var act := (chapter-1)/10
	_crest.visible = shot not in ["route","field"]
	_portrait.visible = shot in ["command","field"] or (shot == "task" and role.is_empty())
	_text.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED if shot == "field" else Node.AUTO_TRANSLATE_MODE_INHERIT
	_unit.visible = shot == "task" and not role.is_empty()
	_unit_name.visible = _unit.visible
	_unit_text.visible = _unit.visible
	start_button.visible = shot == "task"
	skip_button.visible = shot != "task"
	match shot:
		"route":
			_over.text = "ACTO %s" % ROMAN[act] if first_of_act else "LA RED DE MERIDIAN"
			_title.text = Menu.ACTS[act] if first_of_act else "CAPÍTULO %02d" % chapter
			_text.text = ""
		"command","field":
			_over.text = "CAPÍTULO %02d  ·  %s" % [chapter,str(Style.FACTIONS[_faction]["name"]).to_upper()]
			_title.text = Menu.CHAPTERS[chapter-1]
			_text.text = _spoken(card["briefing"])
			if shot == "field":
				_speech(_text.text)
				_flight = maxf(SHORTEST_FLIGHT,_lines[-1]["done"]+0.6)
				_film = Film.new(_board,_flight,role)
				_text.text = _lines[0]["text"]
		"task":
			_over.text = "TU MISIÓN"
			_title.text = Menu.CHAPTERS[chapter-1]
			_text.text = _spoken(card["objective"])
			var letters := Cards.letters(chapter,card["objective"])
			if not letters.is_empty():
				_text.text += "\n"+letters
			if _unit.visible:
				_unit.display(role,_faction,"idle",Vector2.ZERO)
				_unit_name.text = ("REFUERZO · " if loan else "NUEVA UNIDAD · ")+Roles.label(role).to_upper()
				_unit_text.text = Loading._advice(role,true)
	_layout()
	_animate()

# The dossiers write G15 or A06. A commander says what it is.
static func _spoken(text: String) -> String:
	for role in Arsenal.ORDER:
		var code: String = Arsenal.PROFILES[role]["code"]
		if text.contains(code):
			text = text.replace(code,str(Arsenal.PROFILES[role]["label"]).to_lower())
	return text

func _layout() -> void:
	if size.x < 1.0 or size.y < 1.0 or skip_button == null:
		return
	var bar := size.y*BAR
	var edge := maxf(26.0,size.x*0.035)
	var tall := size.y-bar*2.0
	skip_button.size = Vector2(132,46)
	skip_button.position = Vector2(size.x-edge-132.0,bar+12.0)
	var left := edge
	var wide := size.x-edge*2.0
	if shot != "route":
		left = size.x*0.44
		wide = size.x-left-edge
	_over.position = Vector2(left,bar+(tall*0.74 if shot == "route" else tall*0.13))
	# A line that does not fit whole in its label is not drawn at all.
	_over.size = Vector2(wide-(140.0 if shot == "command" else 0.0),32)
	_title.position = _over.position+Vector2(0,25)
	_title.size = Vector2(wide,54)
	_title.reset_size()
	_title.size.x = wide
	_text.position = _title.position+Vector2(0,maxf(64.0,_title.get_combined_minimum_size().y+14.0))
	_text.size = Vector2(wide,tall*0.45)
	if shot == "field":
		# Who speaks, and the words next to the face, on the land itself.
		var face := Vector2(160.0,113.0)*(tall*0.25/113.0)
		_portrait.size = face
		_over.position = Vector2(edge,bar+tall*0.05)
		_over.size = Vector2(size.x*0.6,32)
		_title.position = _over.position+Vector2(0,25)
		_title.size.x = size.x*0.62
		_text.position = Vector2(edge+face.x+24.0,size.y-bar-tall*0.05-face.y)
		_text.size = Vector2(size.x-edge-_text.position.x,face.y)
	for label in [_over,_title,_text]:
		label.add_theme_constant_override("outline_size",7 if shot == "field" else 0)
		label.add_theme_color_override("font_outline_color",Color(0,0,0,0.75))
	_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER if shot == "field" else VERTICAL_ALIGNMENT_TOP
	start_button.size = Vector2(minf(340.0,wide),58)
	start_button.position = Vector2(size.x-edge-start_button.size.x,size.y-bar-76.0)
	_crest.size = Vector2.ONE*tall
	_crest.position = Vector2(size.x*0.62-_crest.size.x*0.5,size.y*0.5-_crest.size.y*0.5)
	_crest.material.set_shader_parameter("box",_crest.size)
	if shot != "field":
		_portrait.size = Vector2(size.x*0.34,size.x*0.34*113.0/160.0)
	# As wide as the panel at its foot, where the slanted line comes closest.
	# Long names take two lines and large letters more: the model gives way.
	var column := size.x*0.38-edge*0.8
	var named := _unit_name.text.replace("\n"," · ")
	_unit_name.text = named if _tall(_unit_name,named,INF) >= _tall(_unit_name,named,column) else named.replace(" · ","\n")
	var name_tall := _tall(_unit_name,_unit_name.text,column)
	var text_tall := _tall(_unit_text,_unit_text.text,column)
	_unit.size = Vector2.ONE*maxf(96.0,minf(minf(column,tall*0.68),tall*0.92-name_tall-text_tall))
	_unit.position = Vector2(edge+(column-_unit.size.x)*0.5,bar+tall*0.05)
	_unit_name.size = Vector2(column,name_tall)
	_unit_name.position = Vector2(edge,_unit.position.y+_unit.size.y+2.0)
	_unit_text.size = Vector2(column,text_tall)
	_unit_text.position = _unit_name.position+Vector2(0,name_tall)

# A label that folds its lines only knows its height one frame later.
func _tall(label: Label, text: String, width: float) -> float:
	var points: int = label.get_theme_font_size("font_size")
	var line: float = label.get_theme_font("font").get_height(points)
	var body: float = label.get_theme_font("font").get_multiline_string_size(Language.say(text),HORIZONTAL_ALIGNMENT_CENTER,width if is_finite(width) else -1.0,points).y
	return body+roundf(body/line)*label.get_theme_constant("line_spacing")

func _process(delta: float) -> void:
	Pace.stir()
	_clock += minf(delta,0.1) # A slow frame must not swallow a scene.
	if shot == "route" and _clock >= ROUTE_SECONDS:
		_next()
	elif shot == "command" and _clock >= _reading()+3.4:
		_next()
	elif shot == "field" and _film != null and (_clock >= _flight or not _film.alive()):
		_next()
	_animate()

func _animate() -> void:
	var arrival := ease(clampf(_clock/0.7,0.0,1.0),0.3)
	_over.modulate.a = arrival
	_title.modulate.a = ease(clampf((_clock-0.15)/0.6,0.0,1.0),0.4)
	_text.visible_ratio = clampf((_clock-0.4)/maxf(0.01,_reading()),0.0,1.0)
	# The commander arrives and keeps coming closer, very slowly.
	_portrait.pivot_offset = _portrait.size*0.5
	_portrait.scale = Vector2.ONE*(1.0+minf(_clock,14.0)*0.006)
	_portrait.position = Vector2(size.x*0.035-(1.0-arrival)*size.x*0.12,size.y*0.5-_portrait.size.y*0.5)
	_portrait.modulate.a = arrival
	if shot == "field" and _film != null:
		_speak()
	_unit.modulate.a = arrival
	if _unit.visible and Engine.get_process_frames()%2 == 0:
		_unit.turn(_clock*0.35)
	start_button.modulate.a = arrival
	queue_redraw()

func _speak() -> void:
	_film.show_at(_clock)
	var line: Dictionary = _lines[0]
	for next in _lines:
		if _clock >= next["at"]:
			line = next
	_text.text = line["text"]
	# Before it had its width it was as tall as its letters one under another.
	_text.size = Vector2(size.x-maxf(26.0,size.x*0.035)-_text.position.x,_portrait.size.y)
	_text.visible_ratio = clampf((_clock-line["at"])/maxf(0.01,line["told"]-line["at"]),0.0,1.0)
	_portrait.scale = Vector2.ONE
	_portrait.position = Vector2(maxf(26.0,size.x*0.035),_text.position.y)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color("#061019"))
	if shot == "field":
		_draw_field()
	elif shot == "route":
		_draw_route()
	else:
		_draw_stage()
	var bar := size.y*BAR
	draw_rect(Rect2(0,0,size.x,bar),Color.BLACK)
	draw_rect(Rect2(0,size.y-bar,size.x,bar),Color.BLACK)
	if _clock < 0.35:
		draw_rect(Rect2(Vector2.ZERO,size),Color(0,0,0,1.0-_clock/0.35))

func _node_at(number: int) -> Vector2:
	return RouteMap.NODES[(number-1)%10]*size

func _draw_route() -> void:
	var here := _node_at(chapter)
	var before := here-Vector2(size.x*0.2,0) if (chapter-1)%10 == 0 else _node_at(chapter-1)
	var going := smoothstep(0.5,2.3,_clock)
	var light := before.lerp(here,going)
	var zoom := lerpf(1.5,2.1,smoothstep(0.0,ROUTE_SECONDS,_clock))
	var origin := size*Vector2(0.5,0.44)-light*zoom
	# The land always fills the frame.
	origin = origin.clamp(size-size*zoom,Vector2.ZERO)
	draw_set_transform(origin,0.0,Vector2.ONE*zoom)
	RouteMap.draw_land(self,size,(chapter-1)/10)
	var first := chapter-(chapter-1)%10
	for number in range(first,first+9):
		draw_line(_node_at(number),_node_at(number+1),Color(0.02,0.06,0.09,0.7),4.0,true)
		if number+1 < chapter:
			draw_line(_node_at(number),_node_at(number+1),Color("#83E3AB"),2.4,true)
	draw_line(before,light,Chrome.GOLD,3.0,true)
	for number in range(first,first+10):
		draw_circle(_node_at(number),5.0,Color("#83E3AB") if number < chapter else Color("#718898"))
	var pulse := fmod(_clock,0.9)/0.9
	draw_arc(here,8.0+pulse*16.0,0.0,TAU,40,Color(Chrome.GOLD,(1.0-pulse)*going),2.0,true)
	draw_circle(light,6.0,Chrome.GOLD)
	draw_set_transform(Vector2.ZERO)
	# The words stand on a shade of their own.
	var low := size.y*0.66
	draw_polygon(PackedVector2Array([Vector2(0,low),Vector2(size.x,low),size,Vector2(0,size.y)]),
		PackedColorArray([Color(0,0,0,0),Color(0,0,0,0),Color(0,0,0,0.85),Color(0,0,0,0.85)]))

# The picture of the board itself, as large as the screen.
func _draw_field() -> void:
	var picture: Texture2D = _film.picture() if _film != null else null
	if picture == null:
		return
	var whole := picture.get_size()
	var scaled := whole*maxf(size.x/whole.x,size.y/whole.y)
	draw_texture_rect(picture,Rect2((size-scaled)*0.5,scaled),false)
	var clear := Color(0,0,0,0)
	_draw_sign((size-scaled)*0.5,scaled)
	for shade: Array in [[0.0,0.38,Color(0,0,0,0.85),clear],[0.52,1.0,clear,Color(0,0,0,0.9)]]:
		var top: float = size.y*shade[0]
		var low: float = size.y*shade[1]
		draw_polygon(PackedVector2Array([Vector2(0,top),Vector2(size.x,top),Vector2(size.x,low),Vector2(0,low)]),
			PackedColorArray([shade[2],shade[2],shade[3],shade[3]]))
	var dark: float = _film.cut(_clock)
	if dark > 0.0:
		draw_rect(Rect2(Vector2.ZERO,size),Color(0,0,0,dark))
	draw_rect(Rect2(_portrait.position,_portrait.size).grow(2.0),Color(Chrome.GOLD,_portrait.modulate.a))

# The name of the place, over a thin line that stands on it.
func _draw_sign(origin: Vector2, scaled: Vector2) -> void:
	var place: Array = _film.sign_at(_clock)
	if place.is_empty() or place[2] <= 0.0:
		return
	var font := get_theme_default_font()
	var words: String = Language.say(place[0])
	var foot: Vector2 = origin+place[1]*scaled
	var top := foot-Vector2(0,size.y*0.15*place[2])
	var wide: float = font.get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,18).x
	var box := Rect2(top-Vector2(wide*0.5+12.0,32.0),Vector2(wide+24.0,32.0))
	draw_line(foot,top,Color(Chrome.GOLD,place[2]),2.0,true)
	draw_circle(foot,4.0,Color(Chrome.GOLD,place[2]))
	draw_rect(box,Color(0.02,0.06,0.10,0.88*place[2]))
	draw_rect(box,Color(Chrome.GOLD,place[2]),false,1.5)
	draw_string(font,box.position+Vector2(12.0,22.0),words,HORIZONTAL_ALIGNMENT_LEFT,-1,18,Color(Chrome.GOLD,place[2]))

func _draw_stage() -> void:
	var dark := Color("#071320")
	var side := _tint.darkened(0.45)
	draw_polygon(PackedVector2Array([Vector2.ZERO,Vector2(size.x,0),size,Vector2(0,size.y)]),
		PackedColorArray([side,dark,dark,side.darkened(0.55)]))
	var drift := fmod(_clock*14.0,64.0)
	for i in range(-2,int(size.x/64.0)+4):
		var x := i*64.0+drift
		draw_line(Vector2(x,0),Vector2(x-size.y*0.35,size.y),Color(1,1,1,0.022),1.0)
	var seam := size.x*0.415
	draw_line(Vector2(seam+size.y*0.05,0),Vector2(seam-size.y*0.05,size.y),Color(Chrome.GOLD,0.55),2.0,true)
	if _portrait.visible:
		var frame := Rect2(_portrait.position-_portrait.size*(_portrait.scale.x-1.0)*0.5,_portrait.size*_portrait.scale)
		draw_rect(frame.grow(9.0),Color(0,0,0,0.35*_portrait.modulate.a))
		draw_rect(frame.grow(3.0),Color(Chrome.GOLD,_portrait.modulate.a))
