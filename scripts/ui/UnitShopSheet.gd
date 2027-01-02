extends VBoxContainer
const Language = preload("res://scripts/lang/Language.gd")

# Edwin (S23 Ultra, 23-dic): "lo único que considero que aún nos falta es la
# parte de a qué unidades puede atacar, a qué tipo de unidades no, y sus
# debilidades [...] que toda esta información sea mucho más gráfica" and "al
# seleccionar la unidad se mostrará una vista más completa de la unidad con
# información detallada". The full view of the unit chosen in a building:
# the finished 3D model, its numbers, what it can hit, who it beats and who
# beats it. Every value comes from UnitTacticalProfile, that is, from the
# rules the battle uses.
signal produce_requested(role: String)

const Chrome = preload("res://scripts/ui/GameUiTheme.gd")
const Tactics = preload("res://scripts/core/UnitTacticalProfile.gd")
const Icon = preload("res://scripts/ui/UnitArtIcon.gd")
const Preview = preload("res://scripts/ui/ArsenalPreview3D.gd")
const Diagram = preload("res://scripts/ui/UnitRangeDiagram.gd")
const GOOD := Color("#54D08A")
const BAD := Color("#FF6B5E")
const DOMAINS := [["ground","TIERRA"],["air","AIRE"],["naval","MAR"]]
const STATS := [["hp","Vida",Color("#54D08A")],["attack","Ataque",Color("#FF9361")],
	["defense","Defensa",Color("#5FB6E8")],["move","Movimiento",Color("#B9E06A")],
	["range_max","Alcance",Color("#F2C94C")],["vision","Visión",Color("#B79CF2")]]

# One target domain: a picture, its name and a tick or a cross. Shape, text
# and colour all say the same, so it does not depend on colour alone.
class DomainTile extends Control:
	var domain := "ground"
	var label := ""
	var allowed := false
	var small := false
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func setup(key: String, text: String, can: bool, compact: bool = false) -> void:
		domain = key
		label = text
		allowed = can
		small = compact
		custom_minimum_size = Vector2(30,30) if compact else Vector2(118,54)
		tooltip_text = "%s %s" % ["Puede atacar" if can else "No puede atacar",text.to_lower()]
		queue_redraw()
	static func glyph(canvas: CanvasItem, key: String, box: Rect2, tint: Color) -> void:
		var at := func(x: float, y: float) -> Vector2: return box.position + Vector2(x,y)*box.size
		match key:
			"air":
				canvas.draw_colored_polygon(PackedVector2Array([at.call(0.5,0.02),at.call(0.58,0.34),at.call(0.98,0.60),at.call(0.98,0.70),
					at.call(0.58,0.62),at.call(0.55,0.84),at.call(0.70,0.94),at.call(0.70,1.0),at.call(0.5,0.95),at.call(0.30,1.0),at.call(0.30,0.94),
					at.call(0.45,0.84),at.call(0.42,0.62),at.call(0.02,0.70),at.call(0.02,0.60),at.call(0.42,0.34)]),tint)
			"naval":
				canvas.draw_colored_polygon(PackedVector2Array([at.call(0.02,0.60),at.call(0.98,0.60),at.call(0.82,0.88),at.call(0.16,0.88)]),tint)
				canvas.draw_rect(Rect2(at.call(0.30,0.36),Vector2(0.36,0.20)*box.size),tint)
				canvas.draw_rect(Rect2(at.call(0.45,0.10),Vector2(0.07,0.28)*box.size),tint)
				canvas.draw_rect(Rect2(at.call(0.70,0.46),Vector2(0.20,0.06)*box.size),tint)
			_:
				canvas.draw_colored_polygon(PackedVector2Array([at.call(0.06,0.60),at.call(0.94,0.60),at.call(1.0,0.72),at.call(0.86,0.90),at.call(0.14,0.90),at.call(0.0,0.72)]),tint)
				canvas.draw_rect(Rect2(at.call(0.24,0.36),Vector2(0.40,0.20)*box.size),tint)
				canvas.draw_rect(Rect2(at.call(0.62,0.41),Vector2(0.38,0.07)*box.size),tint)
	func _draw() -> void:
		var tint: Color = GOOD if allowed else BAD
		var back := StyleBoxFlat.new()
		back.bg_color = Color(tint,0.17 if allowed else 0.08)
		back.border_color = Color(tint,0.9 if allowed else 0.45)
		back.set_border_width_all(1 if small else 2)
		back.set_corner_radius_all(5 if small else 8)
		draw_style_box(back,Rect2(Vector2.ZERO,size))
		var picture := Rect2(4,4,size.y-8,size.y-8) if small else Rect2(10,8,size.y-16,size.y-16)
		glyph(self,domain,picture,Color(1,1,1,0.95) if allowed else Color(1,1,1,0.30))
		if small:
			if not allowed:
				draw_line(Vector2(4,size.y-4),Vector2(size.x-4,4),BAD,2.5,true)
			return
		var font: Font = get_theme_default_font()
		var left: float = picture.end.x + 9.0
		draw_string(font,Vector2(left,size.y*0.44),Language.say(label),HORIZONTAL_ALIGNMENT_LEFT,-1,15,Chrome.TEXT if allowed else Chrome.MUTED)
		var mark := Vector2(left+7,size.y*0.70)
		if allowed:
			draw_polyline(PackedVector2Array([mark+Vector2(-6,0),mark+Vector2(-1,6),mark+Vector2(8,-6)]),tint,3.0,true)
		else:
			draw_line(mark+Vector2(-5,-5),mark+Vector2(5,5),tint,3.0,true)
			draw_line(mark+Vector2(-5,5),mark+Vector2(5,-5),tint,3.0,true)
		draw_string(font,Vector2(left+19,size.y*0.79),Language.say("ATACA" if allowed else "NO ATACA"),HORIZONTAL_ALIGNMENT_LEFT,-1,12,tint)

# Numbers as bars against the best model of the same building.
class Bars extends Control:
	var values := {}
	var caps := {}
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(230,STATS.size()*23)
	func setup(record: Dictionary, top: Dictionary) -> void:
		values = record
		caps = top
		queue_redraw()
	func _draw() -> void:
		var font: Font = get_theme_default_font()
		var row: float = size.y / STATS.size()
		for i in range(STATS.size()):
			var value: int = int(values.get(STATS[i][0],0))
			var y: float = i*row
			draw_string(font,Vector2(0,y+row*0.72),Language.say(STATS[i][1]),HORIZONTAL_ALIGNMENT_LEFT,92,14,Chrome.MUTED)
			draw_string(font,Vector2(94,y+row*0.72),str(value),HORIZONTAL_ALIGNMENT_RIGHT,26,16,Chrome.TEXT)
			var track := Rect2(130,y+row*0.30,maxf(20.0,size.x-132),row*0.42)
			draw_rect(track,Color("#0A1722"))
			var ratio: float = clampf(float(value)/float(maxi(1,int(caps.get(STATS[i][0],1)))),0.0,1.0)
			draw_rect(Rect2(track.position,Vector2(track.size.x*ratio,track.size.y)),STATS[i][2])

var role := ""
var produce_button: Button
var body_scroll: ScrollContainer
var domain_tiles := {}
var strong_roles: Array = []
var weak_roles: Array = []
var _preview: Control
var _name: Label
var _line: Label
var _price: Label
var _reason: Label
var _note: Label
var _bars: Control
var _facts: HFlowContainer
var _strong: HBoxContainer
var _weak: HBoxContainer
var _strong_empty: Label
var _weak_empty: Label
var _diagram: Control
var _legend: Label
var _faction := 0
var _attack_button: Button
var _good_title: Label
var _bad_title: Label

func _text(parent: Node, size: int, tint: Color, value: String = "") -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size",size)
	label.add_theme_color_override("font_color",tint)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label

func _panel(parent: Node, fill: Color, edge: Color, stretch: float = 1.0) -> VBoxContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_stretch_ratio = stretch
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	card.add_theme_stylebox_override("panel",Chrome.box_style(fill,edge,8,8))
	parent.add_child(card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation",5)
	card.add_child(box)
	return box

func _init() -> void:
	name = "FichaCompletaDeCompra"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation",8)
	# Name, price and the purchase itself never scroll out of reach.
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation",12)
	add_child(head)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.add_theme_constant_override("separation",1)
	head.add_child(titles)
	_name = _text(titles,25,Chrome.GOLD)
	_line = _text(titles,13,Chrome.MUTED)
	var buy := VBoxContainer.new()
	buy.custom_minimum_size.x = 250
	buy.add_theme_constant_override("separation",2)
	head.add_child(buy)
	produce_button = Button.new()
	produce_button.name = "ProducirUnidadElegida"
	produce_button.custom_minimum_size.y = 52
	produce_button.add_theme_font_size_override("font_size",18)
	produce_button.pressed.connect(func(): produce_requested.emit(role))
	buy.add_child(produce_button)
	Chrome.emphasize(produce_button,"primary")
	_reason = _text(buy,13,Chrome.MUTED)
	_reason.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body_scroll = ScrollContainer.new()
	body_scroll.name = "DetalleDeUnidad"
	body_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(body_scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation",6)
	body_scroll.add_child(body)

	var first := HBoxContainer.new()
	first.add_theme_constant_override("separation",8)
	body.add_child(first)
	var stage := _panel(first,Color("#16374C"),Chrome.EDGE,0.9)
	_preview = Preview.new()
	_preview.name = "ModeloTerminado3D"
	_preview.custom_minimum_size = Vector2(212,212)
	_preview.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	stage.add_child(_preview)
	var moves := HBoxContainer.new()
	moves.alignment = BoxContainer.ALIGNMENT_CENTER
	stage.add_child(moves)
	for action in [["REPOSO","idle"],["MOVER","move"],["ATACAR","attack"]]:
		var button := Button.new()
		button.name = "Ver_" + action[1]
		button.text = action[0]
		button.custom_minimum_size = Vector2(74,40)
		button.add_theme_font_size_override("font_size",13)
		button.pressed.connect(func(): _preview.call("display",role,_faction,action[1],Vector2.ZERO))
		if action[1] == "attack":
			_attack_button = button
		moves.add_child(button)
	var numbers := _panel(first,Color("#102A3B"),Chrome.EDGE)
	_bars = Bars.new()
	_bars.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	numbers.add_child(_bars)
	_note = _text(numbers,13,Chrome.TEXT)
	_facts = HFlowContainer.new()
	_facts.add_theme_constant_override("h_separation",6)
	_facts.add_theme_constant_override("v_separation",5)
	numbers.add_child(_facts)

	var aim := _panel(body,Color("#0E2536"),Chrome.EDGE)
	_text(aim,14,Chrome.GOLD,"QUÉ PUEDE ATACAR")
	var tiles := HBoxContainer.new()
	tiles.add_theme_constant_override("separation",8)
	aim.add_child(tiles)
	for domain in DOMAINS:
		var tile := DomainTile.new()
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tiles.add_child(tile)
		domain_tiles[domain[0]] = tile

	var match_row := HBoxContainer.new()
	match_row.add_theme_constant_override("separation",8)
	body.add_child(match_row)
	var good := _panel(match_row,Color("#0F2E27"),GOOD)
	_good_title = _text(good,14,GOOD)
	_strong = _row(good)
	_strong_empty = _text(good,13,Chrome.MUTED)
	var bad := _panel(match_row,Color("#331C20"),BAD)
	_bad_title = _text(bad,14,BAD)
	_weak = _row(bad)
	_weak_empty = _text(bad,13,Chrome.MUTED)

	var reach := _panel(body,Color("#0E2536"),Chrome.EDGE)
	_text(reach,14,Chrome.GOLD,"ALCANCE Y MOVIMIENTO")
	var reach_row := HBoxContainer.new()
	reach_row.add_theme_constant_override("separation",12)
	reach.add_child(reach_row)
	_diagram = Diagram.new()
	reach_row.add_child(_diagram)
	_legend = _text(reach_row,14,Chrome.TEXT)
	_legend.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_legend.size_flags_vertical = Control.SIZE_SHRINK_CENTER

func _row(parent: Node) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",5)
	parent.add_child(row)
	return row

func _fill(row: HBoxContainer, rows: Array, key: String, tint: Color, rival: Color) -> Array:
	for child in row.get_children():
		row.remove_child(child)
		child.queue_free()
	var shown: Array = []
	for entry in Tactics.spread(rows,4):
		shown.append(entry["role"])
		var cell := VBoxContainer.new()
		cell.name = "Rival_" + str(entry["role"])
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.size_flags_stretch_ratio = 1.0
		cell.custom_minimum_size.x = 60
		cell.add_theme_constant_override("separation",0)
		row.add_child(cell)
		var picture := Icon.new()
		cell.add_child(picture)
		picture.custom_minimum_size = Vector2(46,46)
		picture.configure(str(entry["role"]),rival)
		var amount := _text(cell,17,tint,"-%d %%" % roundi(100.0*float(entry[key])))
		amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var who := _text(cell,13,Chrome.TEXT,str(entry["label"]))
		who.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return shown

func _fact(value: String, tint: Color) -> void:
	var tag := Label.new()
	tag.text = value
	tag.add_theme_font_size_override("font_size",13)
	tag.add_theme_color_override("font_color",tint)
	tag.add_theme_stylebox_override("normal",Chrome.box_style(Color(tint,0.12),Color(tint,0.55),6,5))
	_facts.add_child(tag)

# record: UnitComparisonData.candidate with the live purchase gate applied.
func show_unit(record: Dictionary, caps: Dictionary, faction: int, tint: Color, rival: Color, modern: bool) -> void:
	var next: String = str(record.get("role",""))
	var profile: Dictionary = Tactics.for_role(next,modern)
	visible = not profile.is_empty()
	if profile.is_empty():
		return
	if next != role:
		body_scroll.scroll_vertical = 0
	role = next
	_faction = faction
	_name.text = str(record["name"]).to_upper()
	_line.text = "%s · %s" % [str(profile["domain_label"]),str(profile["traction_label"])]
	var ready: bool = bool(record.get("available",false))
	produce_button.text = "PRODUCIR · %d CR" % int(record["price"])
	produce_button.disabled = not ready
	_reason.text = str(record.get("reason",""))
	_reason.add_theme_color_override("font_color",GOOD if ready else Color("#F0B07E"))
	_attack_button.visible = bool(profile["armed"])
	var numbers: Dictionary = record.duplicate()
	if not profile["armed"]:
		numbers["range_max"] = 0
	_bars.setup(numbers,caps)
	_note.text = str(record.get("note",""))
	_note.visible = not _note.text.is_empty()
	for child in _facts.get_children():
		_facts.remove_child(child)
		child.queue_free()
	if profile["can_capture"]:
		_fact("CAPTURA EDIFICIOS",GOOD)
	if profile["one_way"]:
		_fact("SE CONSUME AL ATACAR",BAD)
	elif profile["armed"] and int(profile["reaction_pct"]) <= 0:
		_fact("NO RESPONDE AL FUEGO",BAD)
	elif profile["armed"]:
		_fact("RESPONDE AL %d %%" % int(profile["reaction_pct"]),Chrome.EDGE_BRIGHT)
	if int(profile["blind_zone"]) > 0:
		_fact("NO DISPARA DE CERCA",BAD)
	if profile["road_fast"]:
		_fact("RÁPIDA EN CARRETERA",GOOD)
	if int(profile["ammo_capacity"]) > 0 and profile["armed"]:
		_fact("MUNICIÓN %d" % int(profile["ammo_capacity"]),Chrome.MUTED)
	if int(profile["fuel_capacity"]) > 0:
		_fact("COMBUSTIBLE %d" % int(profile["fuel_capacity"]),Chrome.MUTED)
	for entry in profile["targets"]:
		for domain in DOMAINS:
			if domain[0] == entry["domain"]:
				domain_tiles[domain[0]].setup(domain[0],domain[1],bool(entry["allowed"]))
	var matchups: Dictionary = Tactics.matchups(next,modern)
	strong_roles = _fill(_strong,matchups["strong"],"dealt",GOOD,rival)
	weak_roles = _fill(_weak,matchups["weak"],"taken",BAD,rival)
	_strong_empty.text = "" if not strong_roles.is_empty() else ("Sin armas: su valor es el apoyo." if not profile["armed"] else "No gana claramente ningún duelo: úsala por su función.")
	_strong_empty.visible = strong_roles.is_empty()
	_weak_empty.text = "" if not weak_roles.is_empty() else "Ninguna unidad la supera con claridad."
	_weak_empty.visible = weak_roles.is_empty()
	_diagram.configure(int(profile["move"]),int(profile["range_min"]),int(profile["range_max"]),bool(profile["armed"]),bool(profile["one_way"]),
		"agua" if profile["domain"] == "naval" else ("aire" if profile["domain"] == "air" else "llanura"))
	_legend.text = "\n".join(_diagram.legend()) + "\n" + str(profile["moves_text"])
	_preview.call("display",role,faction,"idle",Vector2.ZERO)

func fit(viewport: Vector2) -> void:
	var tight: bool = viewport.y <= 600.0
	var side: float = 150.0 if tight else 178.0
	_preview.custom_minimum_size = Vector2(side,side)
	_name.add_theme_font_size_override("font_size",20 if tight else 25)
	var narrow: bool = viewport.x < 1200.0
	_good_title.text = "FUERTE CONTRA" if narrow else "FUERTE CONTRA · lo que les quita cada ataque"
	_bad_title.text = "DÉBIL CONTRA" if narrow else "DÉBIL CONTRA · lo que pierde en cada ataque"
