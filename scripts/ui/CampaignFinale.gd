extends Control
const Language = preload("res://scripts/lang/Language.gd")

# The end of the campaign, played by the game itself: the light comes back, the
# peace the player has earned and the answer that was waiting in the network.
# A tap goes on. SALTAR goes to the last card. Presentation only.
signal finished

const Chrome = preload("res://scripts/ui/GameUiTheme.gd")
const Style = preload("res://scripts/ui/VisualStyle.gd")
const RouteMap = preload("res://scripts/ui/StoryCampaignMap.gd")
const Epilogue = preload("res://scripts/core/CampaignEpilogue.gd")
const Director = preload("res://scripts/audio/AudioDirector.gd")
const Bank = preload("res://scripts/audio/SfxBankV1.gd")
const BAR := 0.075 # Dark bands of a film, as a part of the height.
const LETTERS_PER_SECOND := 34.0
const PAUSE := 1.25 # Between paragraphs.
const READING := 15.0 # Letters per second that anybody can follow without haste.
const HOLD := {"light":3.4,"peace":3.6,"queue":2.6,"voice":3.4,"plan":3.2,"radar":2.4,"end":0.0}
const SILENT := ["queue","voice","plan","radar"] # The music stops for the answer.
# The seven knots on the map of Meridian, the last one in the middle of all.
const KNOTS := [Vector2(0.20,0.61),Vector2(0.27,0.31),Vector2(0.46,0.17),Vector2(0.67,0.28),
	Vector2(0.74,0.57),Vector2(0.52,0.71),Vector2(0.47,0.44)]
const LINE := Color("#9FD8F0")

var kind := ""
var paragraph := -1 # The one being told.
var skip_button: Button
var again_button: Button
var close_button: Button
var _scenes: Array[Dictionary] = []
var _peace := ""
var _index := -1
var _clock := 0.0
var _marks: Array[Dictionary] = []
var _length := 0.0
var _beats := 0
var _over: Label
var _title: Label
var _text: RichTextLabel
var _note: Label
var _portrait: TextureRect
var _voice: AudioStreamPlayer
var _quiet: Director
var _blips: Array[Vector2] = []
# Kept, or they would vanish before the screen is drawn.
var _crests: Array[Texture2D] = []
var _faces: Array[Texture2D] = []

func _init(state: Dictionary) -> void:
	name = "FinalDeCampaña"
	_scenes = Epilogue.scenes(state)
	_peace = state.get("context","")
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dice := RandomNumberGenerator.new()
	dice.seed = 8
	for i in range(170):
		# They come from the open sea, down and to the right.
		_blips.append(Vector2.from_angle(dice.randf_range(-0.42,1.25))*sqrt(dice.randf_range(0.12,0.98)))
	_blips[0] = Vector2.from_angle(0.62)*0.95

func _ready() -> void:
	theme = Chrome.create_theme()
	for faction in range(8):
		_crests.append(Style.emblem_texture(faction))
		_faces.append(Style.commander_texture(faction))
	_portrait = TextureRect.new()
	_portrait.texture = Style.commander_texture(7,true)
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_portrait)
	_over = _label(17,Chrome.GOLD)
	_title = _label(40,Chrome.TEXT)
	_text = RichTextLabel.new()
	_text.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED # Its words come translated.
	_text.scroll_active = false
	# The lines keep their place while they are being written.
	_text.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.add_theme_color_override("default_color",Chrome.TEXT)
	_text.add_theme_color_override("font_shadow_color",Color(0,0,0,0.6))
	_text.add_theme_constant_override("line_separation",5)
	add_child(_text)
	_note = _label(15,Chrome.MUTED)
	_note.text = "Tu final: %s. Otras decisiones llevan a otra paz." % Epilogue.title({"context":_peace})
	skip_button = _button("SALTAR »","secondary",skip)
	again_button = _button("VER OTRA VEZ","secondary",_open.bind(0))
	close_button = _button("CERRAR","primary",close)
	if AudioServer.get_bus_index(Director.BUS_EFFECTS) >= 0:
		_voice = AudioStreamPlayer.new()
		_voice.bus = Director.BUS_EFFECTS
		add_child(_voice)
	resized.connect(_layout)
	_open(0)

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

func close() -> void:
	if is_queued_for_deletion():
		return
	_hush(false)
	finished.emit()
	queue_free()

func _exit_tree() -> void:
	_hush(false)

func skip() -> void:
	if kind != "end":
		_open(_scenes.size()-1)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		advance()

# A tap completes the paragraph; the next one brings the following.
func advance() -> void:
	for mark in _marks:
		if _clock < mark["at"]:
			_clock = mark["at"]
			_animate()
			return
		if _clock < mark["done"]:
			_clock = mark["done"]
			_animate()
			return
	if kind != "end":
		_open(_index+1)

func _open(index: int) -> void:
	_index = index
	kind = _scenes[index]["kind"]
	_clock = 0.0
	_beats = 0
	paragraph = -1
	_marks.clear()
	_over.text = _scenes[index]["over"]
	_title.text = _scenes[index]["title"]
	var at := 0.9
	var told := 0
	var styled: Array[String] = []
	for words: String in _scenes[index]["words"].map(Language.say):
		var done: float = at+words.length()/LETTERS_PER_SECOND
		_marks.append({"at":at,"done":done,"from":told,"letters":words.length()})
		told += words.length()+1
		at = done+PAUSE
		styled.append(_styled(words))
	_length = maxf(at-PAUSE+HOLD[kind],0.9+told/READING)
	_text.text = ""
	_text.bbcode_enabled = true
	_text.text = "\n".join(styled)
	_over.visible = not _over.text.is_empty()
	_title.visible = not _title.text.is_empty()
	_portrait.visible = kind == "plan"
	_note.visible = kind == "end"
	skip_button.visible = kind != "end"
	again_button.visible = kind == "end"
	close_button.visible = kind == "end"
	_hush(kind in SILENT)
	_layout()
	_animate()

func _styled(paragraph_words: String) -> String:
	var gap := "\n" if paragraph_words.begins_with("\n") else ""
	return gap+_tinted(paragraph_words)

func _tinted(words: String) -> String:
	words = words.strip_edges()
	if words.begins_with("«") or words.begins_with("“"):
		return "[color=#FFD44A]%s[/color]" % words
	if kind == "queue" and words.left(2).is_valid_int():
		return "[color=#8FE3B4]%s[/color]" % words
	if kind == "queue" and words == words.to_upper():
		return "[color=#FFD44A]%s[/color]" % words
	return words

# The director of the scene in play, a mission or the menu.
func _hush(quiet: bool) -> void:
	if quiet and _quiet == null and is_inside_tree() and get_tree().current_scene != null:
		for node in get_tree().current_scene.find_children("*","Node",true,false):
			if node is Director:
				_quiet = node
				break
	if is_instance_valid(_quiet):
		_quiet.set_hushed(quiet)

func _sound(cue: String, pitch: float = 1.0, volume: float = -7.0) -> void:
	if _voice == null or not _voice.is_inside_tree():
		return
	_voice.stream = Bank.clip(cue)
	_voice.pitch_scale = pitch
	_voice.volume_db = volume
	_voice.play()

func _process(delta: float) -> void:
	_clock += minf(delta,0.1) # A slow frame must not swallow a scene.
	if kind != "end" and _clock >= _length:
		_open(_index+1)
	_animate()

func _animate() -> void:
	var told := 0
	var now := -1
	for i in range(_marks.size()):
		if _clock >= _marks[i]["at"]:
			now = i
			told = _marks[i]["from"]+int(clampf((_clock-_marks[i]["at"])*LETTERS_PER_SECOND,0.0,_marks[i]["letters"]))
	_text.visible_characters = told
	if now != paragraph:
		paragraph = now
		_begin_paragraph()
	_keep_time()
	var arrival := ease(clampf(_clock/0.7,0.0,1.0),0.3)
	_over.modulate.a = arrival
	_title.modulate.a = ease(clampf((_clock-0.15)/0.6,0.0,1.0),0.4)
	_portrait.modulate.a = arrival
	if kind == "end":
		_title.modulate.a = smoothstep(_marks[1]["done"]+0.5,_marks[1]["done"]+2.2,_clock)
		var last := smoothstep(_marks[1]["done"]+1.6,_marks[1]["done"]+2.6,_clock)
		for control in [again_button,close_button,_note]:
			control.modulate.a = last
	queue_redraw()

func _begin_paragraph() -> void:
	if paragraph < 0:
		return
	match kind:
		"queue":
			_sound("radar" if paragraph == _marks.size()-1 else "ui_select",1.0 if paragraph == _marks.size()-1 else 0.8,-5.0)
		"voice":
			if paragraph < 2:
				_sound("ui_select",0.6)
		"plan":
			if paragraph == 1:
				_sound("radar",0.7)

# What sounds in time with the picture.
func _keep_time() -> void:
	var due := 0
	match kind:
		"light":
			due = clampi(int((_clock-0.7)/0.62)+1,0,KNOTS.size()) if _clock >= 0.7 else 0
			if due > _beats:
				_sound("ui_confirm",0.84+due*0.08,-10.0)
		"plan":
			due = _signed()
			if due > _beats:
				_sound("ui_confirm",0.55,-7.0)
		"radar":
			due = int(_clock/_sweep_seconds())
			if due > _beats:
				_sound("radar",1.0,-4.0)
	_beats = maxi(_beats,due)

func _sweep_seconds() -> float:
	return 1.6

func _signed() -> int:
	if kind != "plan" or paragraph < 2:
		return 0
	return clampi(int((_clock-_marks[2]["at"])/0.3),0,8)

# --- places -----------------------------------------------------------------
func _layout() -> void:
	if size.x < 1.0 or size.y < 1.0 or close_button == null:
		return
	var bar := size.y*BAR
	var edge := maxf(26.0,size.x*0.035)
	var tall := size.y-bar*2.0
	skip_button.size = Vector2(132,46)
	skip_button.position = Vector2(size.x-edge-132.0,(bar-46.0)*0.5)
	var area := Rect2(edge,bar,size.x-edge*2.0,tall)
	var center := false
	var letters := 23
	match kind:
		"light":
			area = Rect2(edge,bar+tall*0.70,size.x-edge*2.0,tall*0.28)
		"peace":
			area = Rect2(size.x*0.17,bar+tall*0.52,size.x*0.66,tall*0.46)
			center = true
			letters = 21
		"queue":
			area = Rect2(size.x*0.17,bar+tall*0.10,size.x*0.66,tall*0.84)
			letters = 24
		"voice":
			area = Rect2(size.x*0.12,bar+tall*0.10,size.x*0.76,tall*0.86)
			center = true
			letters = 28
		"plan":
			area = Rect2(edge,bar+tall*0.50,size.x*0.35,tall*0.48)
			letters = 19
		"radar":
			area = Rect2(edge,bar+tall*0.10,size.x*0.42,tall*0.7)
			letters = 25
		"end":
			area = Rect2(size.x*0.10,bar+tall*0.16,size.x*0.80,tall*0.8)
			center = true
			letters = 27
	var align := HORIZONTAL_ALIGNMENT_CENTER if center else HORIZONTAL_ALIGNMENT_LEFT
	_over.horizontal_alignment = align
	_title.horizontal_alignment = align
	_text.add_theme_font_size_override("normal_font_size",letters)
	var large: int = 30 if kind == "plan" else (64 if kind == "end" else 40)
	_title.add_theme_font_size_override("font_size",large)
	_over.position = area.position
	_over.size = Vector2(area.size.x,24)
	_title.position = area.position+Vector2(0,25)
	_title.size = Vector2(area.size.x,0)
	_title.reset_size()
	_title.size.x = area.size.x
	var top := area.position.y
	if _title.visible:
		# Measured, because the label does not know its lines until the next frame.
		top = _title.position.y+_title.get_theme_font("font").get_multiline_string_size(Language.say(_title.text),align,area.size.x,large).y+12.0
	if kind == "voice":
		top = bar+tall*0.56
	elif kind == "end":
		_over.position.y = bar+tall*0.45
		_title.position.y = bar+tall*0.48
		top = bar+tall*0.10
	_text.position = Vector2(area.position.x,top)
	_text.size = Vector2(area.size.x,area.end.y-top)
	if center:
		_text.text = "[center]%s[/center]" % "\n".join(_scenes[_index]["words"].map(Language.say).map(_styled))
	while letters > 14 and _text.get_content_height() > _text.size.y:
		letters -= 1 # Squarer screens.
		_text.add_theme_font_size_override("normal_font_size",letters)
	_portrait.size = Vector2(size.x*0.30,size.x*0.30*113.0/160.0)
	if _portrait.size.y > tall*0.44:
		_portrait.size *= tall*0.44/_portrait.size.y
	_portrait.position = Vector2(edge,bar+tall*0.03)
	var wide := 236.0
	again_button.size = Vector2(wide,54)
	close_button.size = Vector2(wide,54)
	again_button.position = Vector2(size.x*0.5-wide-8.0,bar+tall*0.80)
	close_button.position = Vector2(size.x*0.5+8.0,bar+tall*0.80)
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note.position = Vector2(area.position.x,bar+tall*0.72)
	_note.size = Vector2(area.size.x,24)

# --- pictures ---------------------------------------------------------------
func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color.BLACK if kind in ["voice","end"] else Color("#050D15"))
	match kind:
		"light":
			_draw_light()
		"peace":
			_draw_peace()
		"queue":
			_draw_queue()
		"voice":
			_draw_voice()
		"plan":
			_draw_plan()
		"radar":
			_draw_radar()
		"end":
			_draw_end()
	var bar := size.y*BAR
	draw_rect(Rect2(0,0,size.x,bar),Color.BLACK)
	draw_rect(Rect2(0,size.y-bar,size.x,bar),Color.BLACK)
	if _clock < 0.45:
		draw_rect(Rect2(Vector2.ZERO,size),Color(0,0,0,1.0-_clock/0.45))
	elif kind != "end" and _clock > _length-0.35:
		draw_rect(Rect2(Vector2.ZERO,size),Color(0,0,0,clampf((_clock-_length+0.35)/0.35,0.0,1.0)))

func _glow(at: Vector2, radius: float, tint: Color, strength: float) -> void:
	for ring in range(5,0,-1):
		draw_circle(at,radius*ring*0.55,Color(tint,0.05*strength*(6-ring)))
	draw_circle(at,radius*0.42,Color(tint.lightened(0.4),strength))

func _draw_light() -> void:
	var zoom := lerpf(1.16,1.0,smoothstep(0.0,_length,_clock))
	draw_set_transform(size*0.5-size*0.5*zoom,0.0,Vector2.ONE*zoom)
	RouteMap.draw_land(self,size,4)
	var lit := clampf((_clock-0.7)/0.62,0.0,KNOTS.size())
	draw_rect(Rect2(Vector2.ZERO,size),Color(0.01,0.03,0.07,lerpf(0.88,0.34,lit/KNOTS.size())))
	for i in range(KNOTS.size()):
		var on := clampf(lit-i,0.0,1.0)
		if on <= 0.0:
			draw_circle(KNOTS[i]*size,5.0,Color(0.35,0.42,0.48,0.55))
			continue
		var before: Vector2 = KNOTS[(i+5)%6 if i < 6 else 5]*size
		if i > 0:
			draw_line(before,before.lerp(KNOTS[i]*size,on),Color(Chrome.GOLD,0.85),3.0,true)
		if i == 5:
			draw_line(KNOTS[5]*size,(KNOTS[5]*size).lerp(KNOTS[0]*size,on),Color(Chrome.GOLD,0.85),3.0,true)
		if i == 6:
			for other in range(5):
				draw_line(KNOTS[6]*size,(KNOTS[6]*size).lerp(KNOTS[other]*size,on),Color(Chrome.GOLD,0.55),2.0,true)
		_glow(KNOTS[i]*size,26.0 if i == 6 else 17.0,Chrome.GOLD,on)
	draw_set_transform(Vector2.ZERO)
	var low := size.y*0.56
	draw_polygon(PackedVector2Array([Vector2(0,low),Vector2(size.x,low),size,Vector2(0,size.y)]),
		PackedColorArray([Color(0,0,0,0),Color(0,0,0,0),Color(0,0,0,0.9),Color(0,0,0,0.9)]))

func _crest(faction: int, box: Rect2, tint: Color = Color.WHITE) -> void:
	draw_texture_rect(_crests[faction],box,false,tint)

# One table for all, a single fence around everybody or eight closed doors.
func _draw_peace() -> void:
	var tint: Color = {"armistice":Color("#2C7A66"),"iron":Color("#7A3B2C"),"borders":Color("#3A4C66")}.get(_peace,Chrome.SURFACE)
	draw_polygon(PackedVector2Array([Vector2.ZERO,Vector2(size.x,0),size,Vector2(0,size.y)]),
		PackedColorArray([tint.darkened(0.45),tint.darkened(0.45),Color("#050D15"),Color("#050D15")]))
	var bar := size.y*BAR
	var tall := size.y-bar*2.0
	var side := minf(tall*0.17,size.x*0.085)
	var middle := Vector2(size.x*0.5,bar+tall*0.265)
	var going := ease(clampf((_clock-0.3)/1.8,0.0,1.0),0.35)
	if _peace == "armistice":
		side *= 0.88
		var table := Vector2(minf(size.x*0.30,tall*0.66),tall*0.155)
		var ring := PackedVector2Array()
		for i in range(65):
			ring.append(middle+Vector2.from_angle(TAU*i/64.0*going-PI*0.5)*table)
		draw_polyline(ring,Color(Chrome.GOLD,0.9),3.0,true)
		for faction in range(8):
			var at := middle+Vector2.from_angle(TAU*faction/8.0-PI*0.5)*table*Vector2(1.18,1.05)
			var seen := clampf(going*9.0-faction,0.0,1.0)
			_crest(faction,Rect2(at-Vector2.ONE*side*0.5,Vector2.ONE*side),Color(1,1,1,seen))
		return
	var step := side*(1.16 if _peace == "iron" else 1.42)
	for faction in range(8):
		var at := middle+Vector2((faction-3.5)*step,0)
		var box := Rect2(at-Vector2.ONE*side*0.5,Vector2.ONE*side)
		_crest(faction,box,Color(1,1,1,clampf(going*9.0-faction,0.0,1.0)))
		if _peace == "borders":
			var wall := box.grow(side*0.12)
			wall.size.y *= going
			draw_rect(wall,Color("#9FB4CC"),false,3.0)
	if _peace == "iron":
		var fence := Rect2(middle-Vector2(step*4.0+side*0.1,side*0.72),Vector2(step*8.0+side*0.2,side*1.44))
		var closed := fence.grow((1.0-going)*side*2.0)
		draw_rect(closed,Color(Color("#D9805F"),going),false,6.0)
		for i in range(1,24):
			var x: float = closed.position.x+closed.size.x*i/24.0
			draw_line(Vector2(x,closed.position.y),Vector2(x,closed.end.y),Color(0.85,0.5,0.37,0.17*going),3.0)

func _draw_queue() -> void:
	var bar := size.y*BAR
	var panel := Rect2(size.x*0.13,bar+size.y*0.055,size.x*0.74,size.y-bar*2.0-size.y*0.11)
	draw_rect(panel,Color("#06171A"))
	draw_rect(panel,Color("#2B6E63"),false,2.0)
	var y := panel.position.y+fmod(_clock*26.0,6.0)
	while y < panel.end.y:
		draw_line(Vector2(panel.position.x,y),Vector2(panel.end.x,y),Color(0.5,1.0,0.85,0.022),2.0)
		y += 6.0
	# The answer waits, blinking.
	if paragraph == _marks.size()-1 and fmod(_clock,0.9) < 0.55:
		draw_rect(Rect2(panel.position+Vector2(10,10),Vector2(10,panel.size.y-20.0)),Color(Chrome.GOLD,0.85))

# While it speaks, its voice. Then those who hear it: around one table, each on
# its own, or nobody, because the channel that was closed goes on.
func _draw_voice() -> void:
	var middle := size.y*0.36
	var speaking := 0.0
	if paragraph in [0,1]:
		speaking = clampf((_marks[paragraph]["done"]+0.35-_clock)/0.35,0.0,1.0)
	var heard := 0.0
	if paragraph == 2:
		heard = smoothstep(0.0,1.1,_clock-_marks[2]["at"])
		if _peace == "iron":
			speaking = smoothstep(0.2,1.0,_clock-_marks[2]["done"])
			heard = 0.0
	var count := int(size.x*0.72/9.0)
	for i in range(count):
		var x := size.x*0.14+i*9.0
		var from_middle := absf(i-count*0.5)/(count*0.5)
		var wave := absf(sin(_clock*9.0+i*0.55)*sin(_clock*5.3-i*0.21)+0.5*sin(_clock*17.0+i*1.7))
		var height := 2.0+size.y*0.098*wave*speaking*(1.0-from_middle*from_middle)
		draw_line(Vector2(x,middle-height),Vector2(x,middle+height),Color(Chrome.GOLD,(0.35+0.6*speaking*(1.0-from_middle))*(1.0-heard)),4.0)
	if heard <= 0.0:
		return
	var gap := size.x*(0.004 if _peace == "armistice" else 0.018)
	var wide := (size.x*0.80-gap*7.0)/8.0
	var tall := wide*113.0/160.0
	for faction in range(8):
		var box := Rect2(size.x*0.10+faction*(wide+gap),middle-tall*0.5,wide,tall)
		var seen := clampf(heard*4.0-(faction*0.35 if _peace == "borders" else 0.0),0.0,1.0)
		draw_texture_rect(_faces[faction],box,false,Color(0.80,0.84,0.92,seen))
		draw_rect(box,Color(Style.faction_color(faction),0.9*seen),false,2.0)
	if _peace == "armistice":
		draw_line(Vector2(size.x*0.10,middle+tall*0.5+9.0),Vector2(size.x*0.90,middle+tall*0.5+9.0),Color(Chrome.GOLD,heard),3.0)

func _draw_plan() -> void:
	var bar := size.y*BAR
	var sheet := Rect2(size.x*0.41,bar+size.y*0.035,size.x*0.555,size.y-bar*2.0-size.y*0.07)
	draw_rect(Rect2(Vector2.ZERO,size),Color("#07121D"))
	draw_rect(sheet,Color("#0D3557"))
	for i in range(1,24):
		var x := sheet.position.x+sheet.size.x*i/24.0
		draw_line(Vector2(x,sheet.position.y),Vector2(x,sheet.end.y),Color(1,1,1,0.045 if i%4 else 0.10),1.0)
	for i in range(1,18):
		var y := sheet.position.y+sheet.size.y*i/18.0
		draw_line(Vector2(sheet.position.x,y),Vector2(sheet.end.x,y),Color(1,1,1,0.045 if i%3 else 0.10),1.0)
	draw_rect(sheet,LINE,false,2.0)
	var board := Rect2(sheet.position+Vector2(sheet.size.x*0.02,sheet.size.y*0.02),Vector2(sheet.size.x*0.92,sheet.size.y*0.72))
	var points: Array[Vector2] = []
	for knot in KNOTS:
		points.append(board.position+(knot-Vector2(0.10,0.05))*board.size*Vector2(1.05,1.18))
	for i in range(6):
		draw_line(points[i],points[(i+1)%6],LINE,2.0,true)
		draw_line(points[i],points[6],Color(LINE,0.6),1.5,true)
	var font: Font = ThemeDB.fallback_font
	for i in range(7):
		draw_circle(points[i],12.0,Color("#0D3557"))
		draw_arc(points[i],12.0,0.0,TAU,28,LINE,2.0,true)
		draw_string(font,points[i]+(Vector2(6,-17) if i == 6 else Vector2(-20,-20)),str(i+1),HORIZONTAL_ALIGNMENT_CENTER,40,16,LINE)
	if paragraph >= 1:
		var going := clampf((_clock-_marks[1]["at"])/1.6,0.0,1.0)
		var eighth := Vector2(sheet.end.x-sheet.size.x*0.075,board.end.y-6.0)
		draw_dashed_line(points[4],points[4].lerp(eighth,going),Chrome.GOLD,3.0,10.0,true,true)
		if going >= 1.0:
			var pulse := fmod(_clock,1.1)/1.1
			draw_arc(eighth,12.0+pulse*26.0,0.0,TAU,40,Color(Chrome.GOLD,1.0-pulse),2.0,true)
			draw_circle(eighth,12.0,Color("#0D3557"))
			draw_arc(eighth,12.0,0.0,TAU,28,Chrome.GOLD,3.0,true)
			draw_string(font,eighth+Vector2(-20,-22),"8",HORIZONTAL_ALIGNMENT_CENTER,40,21,Chrome.GOLD)
	var side := minf(sheet.size.y*0.15,sheet.size.x*0.105)
	draw_line(Vector2(sheet.position.x+14.0,sheet.end.y-side-22.0),Vector2(sheet.end.x-14.0,sheet.end.y-side-22.0),Color(LINE,0.5),1.0)
	for faction in range(_signed()):
		var age: float = _clock-_marks[2]["at"]-(faction+1)*0.3
		var grown := side*(1.0+0.5*(1.0-ease(clampf(age/0.22,0.0,1.0),0.4)))
		var at := Vector2(sheet.position.x+sheet.size.x*(faction+0.5)/8.0,sheet.end.y-side*0.5-12.0)
		_crest(faction,Rect2(at-Vector2.ONE*grown*0.5,Vector2.ONE*grown),Color(1,1,1,clampf(age/0.15,0.0,1.0)))

# It counts until there is nothing left to count.
func _contacts() -> String:
	if paragraph < 1:
		return "1"
	var since: float = _clock-_marks[paragraph]["at"]
	if paragraph == 1:
		return str(mini(12,1+int(since*14.0)))
	return str(12+int(pow(since*9.0,2.0))) if since < 2.2 else "- - -"

func _draw_radar() -> void:
	var bar := size.y*BAR
	var tall := size.y-bar*2.0
	var radius := tall*0.455
	var middle := Vector2(size.x-radius-size.x*0.06,size.y*0.5)
	var tint: Color = Style.faction_color(6)
	draw_rect(Rect2(Vector2.ZERO,size),Color("#03100F"))
	draw_circle(middle,radius,Color("#062422"))
	# The coast that watches, behind.
	var coast := PackedVector2Array()
	for i in range(49):
		coast.append(middle+Vector2.from_angle(lerpf(PI*0.58,PI*1.44,i/48.0))*radius*0.99)
	for i in range(48,-1,-1):
		var turn := lerpf(PI*0.58,PI*1.44,i/48.0)
		var land := 0.56+0.085*sin(turn*4.1+0.4)+0.035*sin(turn*11.0)+0.016*sin(turn*29.0)
		coast.append(middle+Vector2.from_angle(turn)*radius*lerpf(0.99,land,smoothstep(0.0,0.16,minf(i,48-i)/48.0)))
	draw_colored_polygon(coast,Color(tint.darkened(0.62),0.9))
	coast.append(coast[0])
	draw_polyline(coast,Color(tint,0.5),1.5,true)
	for ring in range(1,5):
		draw_arc(middle,radius*ring/4.0,0.0,TAU,96,Color(tint,0.75 if ring == 4 else 0.28),3.0 if ring == 4 else 1.0,true)
	draw_line(middle-Vector2(radius,0),middle+Vector2(radius,0),Color(tint,0.22),1.0)
	draw_line(middle-Vector2(0,radius),middle+Vector2(0,radius),Color(tint,0.22),1.0)
	var sweep := fmod(_clock/_sweep_seconds(),1.0)*TAU
	for i in range(26):
		var from := sweep-i*0.035
		draw_colored_polygon(PackedVector2Array([middle,middle+Vector2.from_angle(from)*radius,middle+Vector2.from_angle(from-0.035)*radius]),
			Color(tint,0.30*(1.0-i/26.0)))
	draw_line(middle,middle+Vector2.from_angle(sweep)*radius,tint.lightened(0.4),2.0,true)
	var seen: int = [0,1,12,_blips.size()][paragraph+1]
	if paragraph >= 0:
		var font: Font = ThemeDB.fallback_font
		var at := Vector2(maxf(26.0,size.x*0.035),size.y-bar-tall*0.10)
		draw_string(font,at-Vector2(0,78),Language.say("CONTACTOS"),HORIZONTAL_ALIGNMENT_LEFT,-1,16,Chrome.GOLD)
		draw_string(font,at,_contacts(),HORIZONTAL_ALIGNMENT_LEFT,-1,76,Color("#FFE9A6"))
	for i in range(seen):
		var place := _blips[i]*(1.0-0.05*smoothstep(0.0,_length,_clock))
		var since := fposmod(sweep-place.angle(),TAU)/TAU
		var shine := lerpf(1.0,0.35,since)
		if seen > 12:
			shine = maxf(shine,smoothstep(0.0,2.6,_clock-_marks[2]["at"]))
		draw_circle(middle+place*radius,7.0 if i == 0 else 4.6,Color(Color("#FFE9A6"),0.25*shine))
		draw_circle(middle+place*radius,4.0 if i == 0 else 2.7,Color(Color("#FFE9A6"),shine))

# The eighth knot goes on calling in the dark.
func _draw_end() -> void:
	var at := Vector2(size.x*0.5,size.y*BAR+(size.y-size.y*BAR*2.0)*0.375)
	var shown := smoothstep(_marks[1]["done"]-0.4,_marks[1]["done"]+0.8,_clock)
	if shown <= 0.0:
		return
	for wave in range(2):
		var pulse := fposmod(_clock*0.5+wave*0.5,1.0)
		draw_arc(at,6.0+pulse*size.x*0.055,0.0,TAU,64,Color(Chrome.GOLD,(1.0-pulse)*0.7*shown),2.0,true)
	_glow(at,13.0,Chrome.GOLD,shown)
