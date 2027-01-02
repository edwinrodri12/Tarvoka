extends Control

# What the player sees while a battle is prepared (Edwin, 23-dic: the loading
# screen "podríamos mejorarla aún bastante"): both sides, the mission, the
# player's own army and one piece of advice. Everything is public before the
# first turn; the rival army is never shown nor hinted.
const Identity = preload("res://scripts/ui/FactionIdentity.gd")
const Style = preload("res://scripts/ui/VisualStyle.gd")
const Biomes = preload("res://scripts/ui/WinterBattleBiome.gd")
const Weather = preload("res://scripts/core/Weather.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Tactics = preload("res://scripts/core/UnitTacticalProfile.gd")
const Icon = preload("res://scripts/ui/UnitArtIcon.gd")
const Chrome = preload("res://scripts/ui/GameUiTheme.gd")
const BIOME_NAMES := {"winter":"Nevado","canyon":"Cañón rocoso"}
# Each one restates a rule: UrbanEconomy.CAPTURE_*, TerrainTactics.COVER and
# FLANK_BONUS, BattleActions ("reacted") and Rules.entry_cost_half.
const GENERAL_TIPS := [
	"La infantería sana captura en dos turnos. Si se va o cae, la cuenta vuelve a empezar.",
	"Bosque y ciudad dan +1 de cobertura a las unidades de tierra; la montaña, +2.",
	"Una unidad responde al fuego una sola vez por turno rival: concentra los ataques.",
	"Flanquea: +1 de ataque si otra unidad tuya está justo al otro lado del objetivo.",
	"Toca una unidad enemiga para ver hasta dónde puede llegar y disparar.",
	"Con buen tiempo, los vehículos avanzan el doble por carretera."]

var mission: Label
var tip_name: Label
var tip_text: Label
var army: HBoxContainer
var _tip_icon: Control
var _tips: Array = []
var _colors: Array[Color] = [Color("#2f7fd0"),Color("#c0473f")]
var _emblems: Array = [null,null]
var _names: Array[Label] = []
var _sides: Array[Label] = []
var _vs: Label
var _army_title: Label
var _tip_panel: PanelContainer
var _shown_tip := -1

func _init() -> void:
	name = "PresentacionDeBatalla"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	for i in 2:
		_sides.append(_text(14,Color(1,1,1,0.72)))
		_names.append(_text(27,Color.WHITE))
	_vs = _text(46,Chrome.GOLD)
	_vs.text = "VS"
	mission = _text(18,Chrome.GOLD)
	_army_title = _text(13,Chrome.MUTED)
	_army_title.text = "TU EJÉRCITO"
	army = HBoxContainer.new()
	army.alignment = BoxContainer.ALIGNMENT_CENTER
	army.add_theme_constant_override("separation",10)
	army.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(army)
	_tip_panel = PanelContainer.new()
	_tip_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip_panel.add_theme_stylebox_override("panel",Chrome.box_style(Color("#0A1C2BE0"),Chrome.EDGE,9,9))
	add_child(_tip_panel)
	_tip_panel.minimum_size_changed.connect(_layout,CONNECT_DEFERRED)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",12)
	_tip_panel.add_child(row)
	_tip_icon = Icon.new()
	row.add_child(_tip_icon)
	_tip_icon.custom_minimum_size = Vector2(64,64)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(words)
	tip_name = Label.new()
	tip_name.add_theme_font_size_override("font_size",14)
	tip_name.add_theme_color_override("font_color",Chrome.GOLD)
	words.add_child(tip_name)
	tip_text = Label.new()
	tip_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip_text.add_theme_font_size_override("font_size",15)
	tip_text.add_theme_color_override("font_color",Chrome.TEXT)
	words.add_child(tip_text)
	resized.connect(_layout)

func _text(size: int, tint: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size",size)
	label.add_theme_color_override("font_color",tint)
	label.add_theme_color_override("font_outline_color",Color("#06101A"))
	label.add_theme_constant_override("outline_size",5)
	add_child(label)
	return label

func present(state: Dictionary, viewer: int, against_ai: bool) -> void:
	var own: int = viewer if viewer in [0,1] else 0
	for i in 2:
		var side: int = own if i == 0 else 1-own
		_colors[i] = Identity.color_for(state,side)
		_emblems[i] = Style.emblem_texture(Identity.index_for(Identity.key_for(state,side)))
		_names[i].text = Identity.name_for(state,side).to_upper()
	_sides[0].text = "TU BANDO" if against_ai else "JUGADOR %d" % (own+1)
	_sides[1].text = "RIVAL" if against_ai else "JUGADOR %d" % (2-own)
	var economy: Dictionary = state.get("economy",{})
	var facts: PackedStringArray = ["CONQUISTA" if economy.get(Economy.CONQUEST_FIELD,false) else ("CONTROL DE SEÑAL" if state.has("control") else "COMBATE")]
	var biome: String = Biomes.from_state(state)
	facts.append(BIOME_NAMES.get(biome,Biomes.label_for(biome)))
	var dims: Vector2i = Rules.map_size(state.get("terrain",[]))
	facts.append("%d × %d" % [dims.x,dims.y])
	facts.append(Weather.label(Weather.from_state(state)))
	if bool(state.get("fog_enabled",false)):
		facts.append("Niebla de guerra")
	mission.text = "   ·   ".join(facts)
	var counts: Dictionary = {}
	for unit in state.get("units",[]):
		if unit is Dictionary and viewer == own and int(unit.get("faction",-1)) == own and int(unit.get("hp",0)) > 0:
			var role: String = str(unit.get("role",""))
			if Roles.valid(role):
				counts[role] = int(counts.get(role,0))+1
	for child in army.get_children():
		army.remove_child(child)
		child.queue_free()
	_tips.clear()
	for role in counts.keys().slice(0,9):
		var cell := VBoxContainer.new()
		cell.add_theme_constant_override("separation",-2)
		army.add_child(cell)
		var picture := Icon.new()
		cell.add_child(picture)
		picture.custom_minimum_size = Vector2(62,62)
		picture.configure(role,_colors[0])
		var amount := Label.new()
		amount.text = "×%d" % counts[role]
		amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		amount.add_theme_font_size_override("font_size",14)
		amount.add_theme_color_override("font_color",Chrome.TEXT)
		cell.add_child(amount)
		var tip: String = _advice(role,bool(economy.get("modern",false)))
		if not tip.is_empty():
			_tips.append([role,Roles.label(role).to_upper(),tip])
	_army_title.visible = not counts.is_empty()
	for i in GENERAL_TIPS.size():
		_tips.insert(mini(i*2,_tips.size()),["","CONSEJO",GENERAL_TIPS[i]])
	_shown_tip = -1
	# A different first card each time; presentation only, no game randomness.
	turn_tip(int(Time.get_ticks_usec()/1000)%_tips.size())
	_layout()

# From the same measured matchups as the purchase sheet.
static func _advice(role: String, modern: bool) -> String:
	var lists: Dictionary = Tactics.matchups(role,modern)
	var names := func(rows: Array) -> String:
		var out: PackedStringArray = []
		for row in Tactics.spread(rows,3,1):
			out.append(str(row["label"]))
		return ", ".join(out)
	var parts: PackedStringArray = []
	if not lists["strong"].is_empty():
		parts.append("Fuerte contra %s." % names.call(lists["strong"]))
	if not lists["weak"].is_empty():
		parts.append("Cuidado con %s." % names.call(lists["weak"]))
	return " ".join(parts)

func tip_count() -> int:
	return _tips.size()

func turn_tip(index: int) -> void:
	if _tips.is_empty() or index%_tips.size() == _shown_tip:
		return
	_shown_tip = index%_tips.size()
	var tip: Array = _tips[_shown_tip]
	_tip_icon.visible = not str(tip[0]).is_empty()
	if _tip_icon.visible:
		_tip_icon.configure(str(tip[0]),_colors[0])
	tip_name.text = tip[1]
	tip_text.text = tip[2]

func _emblem_side() -> float:
	return clampf(size.y*0.42-97.0,110.0,210.0)

func _layout() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var side: float = _emblem_side()
	var top: float = size.y*0.07
	for i in 2:
		var center: float = size.x*(0.25 if i == 0 else 0.75)
		var half: float = size.x*0.22
		_sides[i].position = Vector2(center-half,top+side*1.07+2.0)
		_sides[i].size = Vector2(half*2.0,20.0)
		_names[i].position = Vector2(center-half,top+side*1.07+19.0)
		_names[i].size = Vector2(half*2.0,36.0)
	_vs.position = Vector2(size.x*0.5-60.0,top+side*0.5-32.0)
	_vs.size = Vector2(120.0,64.0)
	mission.position = Vector2(0.0,top+side*1.07+58.0)
	mission.size = Vector2(size.x,28.0)
	_army_title.position = Vector2(0.0,top+side*1.07+90.0)
	_army_title.size = Vector2(size.x,18.0)
	army.position = Vector2(0.0,top+side*1.07+108.0)
	army.size = Vector2(size.x,82.0)
	var wide: float = minf(760.0,size.x-60.0)
	_tip_panel.position = Vector2((size.x-wide)*0.5,size.y-164.0)
	# The text wraps at its real width; measured narrow, it made the panel so
	# tall that the advice ended below the screen.
	tip_text.custom_minimum_size.x = wide-110.0
	_tip_panel.size = Vector2(wide,84.0)
	queue_redraw()

func _draw() -> void:
	var dark := Color("#070f18")
	draw_rect(Rect2(Vector2.ZERO,size),dark)
	# The two sides meet on a diagonal seam, each fading into the dark below.
	var lean: float = size.y*0.16
	var middle: float = size.x*0.5
	var ground := Color(dark,1.0)
	draw_polygon(PackedVector2Array([Vector2.ZERO,Vector2(middle+lean,0),Vector2(middle-lean,size.y),Vector2(0,size.y)]),
		PackedColorArray([_colors[0].darkened(0.35),_colors[0].darkened(0.62),ground,ground]))
	draw_polygon(PackedVector2Array([Vector2(middle+lean,0),Vector2(size.x,0),Vector2(size.x,size.y),Vector2(middle-lean,size.y)]),
		PackedColorArray([_colors[1].darkened(0.62),_colors[1].darkened(0.35),ground,ground]))
	var grid := Color(1,1,1,0.035)
	for x in range(0,int(size.x),64):
		draw_line(Vector2(x,0),Vector2(x,size.y),grid,1.0)
	for y in range(0,int(size.y),64):
		draw_line(Vector2(0,y),Vector2(size.x,y),grid,1.0)
	draw_line(Vector2(middle+lean,0),Vector2(middle-lean,size.y),Color(Chrome.GOLD,0.55),2.0,true)
	var side: float = _emblem_side()
	for i in 2:
		var at := Vector2(size.x*(0.25 if i == 0 else 0.75),size.y*0.07+side*0.5)
		draw_circle(at,side*0.56,Color(_colors[i],0.20))
		draw_arc(at,side*0.56,0.0,TAU,64,Color(_colors[i].lightened(0.35),0.8),2.5,true)
		if _emblems[i] != null:
			# The badge is a cut-corner square, a little off the middle of an
			# opaque tile: draw only the badge.
			var points: PackedVector2Array = []
			var uvs: PackedVector2Array = []
			for corner in [Vector2(0.17,0.01),Vector2(0.86,0.01),Vector2(0.985,0.13),Vector2(0.985,0.87),Vector2(0.86,0.99),Vector2(0.17,0.99),Vector2(0.045,0.87),Vector2(0.045,0.13)]:
				points.append(at+(corner-Vector2.ONE*0.5)*side)
				uvs.append(_uv(_emblems[i],corner))
			draw_polygon(points,PackedColorArray([Color.WHITE]),uvs,_emblems[i].atlas if _emblems[i] is AtlasTexture else _emblems[i])

static func _uv(texture: Texture2D, at: Vector2) -> Vector2:
	if texture is AtlasTexture:
		return (texture.region.position+at*texture.region.size)/Vector2(texture.atlas.get_size())
	return at
