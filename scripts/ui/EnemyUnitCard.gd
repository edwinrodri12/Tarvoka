extends PanelContainer

# Edwin (S23 Ultra, 20-dic): tapping an enemy gave no information. This small
# card shows what a commander can see of a VISIBLE enemy: type and health
# and, with full enemy intel (the match option, on by default), how far it
# can move, its attack reach, attack/defense and what it can hit. The map
# paints its theoretical reach (blue: moves, orange: could attack) through
# TacticalHints.inspect_enemy, which only uses observed, public facts.
signal close_requested

const Chrome = preload("res://scripts/ui/GameUiTheme.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Logistics = preload("res://scripts/core/Logistics.gd")
const Overlay = preload("res://scripts/ui/UnitStatusOverlay3D.gd")
const TARGET_NAMES := {"ground": "Tierra", "air": "Aire", "naval": "Mar"}
const RANGE_BLUE := Color("#3FA4FF")
const RANGE_ORANGE := Color("#FF9A3C")

var unit_id := ""
var title_label: Label
var health_bar: ProgressBar
var health_label: Label
var stats_box: GridContainer
var legend_box: VBoxContainer
var close_button: Button

func _ready() -> void:
	name = "FichaUnidadEnemiga"
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", Chrome.box_style(Color("#1A0E12F2"), Chrome.RED, 12, 10))
	var shell := VBoxContainer.new()
	shell.add_theme_constant_override("separation", 6)
	add_child(shell)
	var top := HBoxContainer.new()
	shell.add_child(top)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.add_theme_constant_override("separation", 0)
	top.add_child(titles)
	_label(titles, "UNIDAD ENEMIGA", 11, Chrome.RED.lightened(0.25))
	title_label = _label(titles, "", 18, Chrome.TEXT)
	close_button = Button.new()
	close_button.name = "CerrarFichaEnemiga"
	close_button.text = "✕"
	close_button.custom_minimum_size = Vector2(44, 44)
	close_button.pressed.connect(func(): close_requested.emit())
	top.add_child(close_button)
	var life := HBoxContainer.new()
	life.add_theme_constant_override("separation", 8)
	shell.add_child(life)
	health_bar = ProgressBar.new()
	health_bar.show_percentage = false
	health_bar.custom_minimum_size = Vector2(120, 14)
	health_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	health_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	health_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	health_bar.add_theme_stylebox_override("background", Chrome.box_style(Color("#0B141C"), Color("#33404A"), 4, 0))
	life.add_child(health_bar)
	health_label = _label(life, "", 15, Chrome.TEXT)
	stats_box = GridContainer.new()
	stats_box.columns = 2
	stats_box.add_theme_constant_override("h_separation", 12)
	stats_box.add_theme_constant_override("v_separation", 4)
	shell.add_child(stats_box)
	legend_box = VBoxContainer.new()
	legend_box.add_theme_constant_override("separation", 2)
	shell.add_child(legend_box)
	_legend(legend_box, RANGE_BLUE, "Azul: hasta dónde puede moverse")
	_legend(legend_box, RANGE_ORANGE, "Naranja: dónde podría atacar")
	hide()

func _label(parent: Node, text: String, size: int, tint: Color) -> Label:
	var item := Label.new()
	item.text = text
	item.add_theme_font_size_override("font_size", size)
	item.add_theme_color_override("font_color", tint)
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(item)
	return item

func _legend(parent: Node, tint: Color, text: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)
	var swatch := ColorRect.new()
	swatch.color = tint
	swatch.custom_minimum_size = Vector2(14, 14)
	swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(swatch)
	_label(row, text, 12, Chrome.MUTED)

func _stat(icon: String, name_text: String, value: String) -> void:
	var key := _label(stats_box, icon + "  " + name_text, 13, Chrome.MUTED)
	key.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(stats_box, value, 14, Chrome.TEXT)

# enemy: the public unit dictionary of a currently visible enemy.
# full: the match's enemy-intel option ("full" by default, "basic" hides
# its numbers and reach and leaves type and health).
func bind(enemy: Dictionary, full: bool) -> void:
	unit_id = str(enemy.get("id", ""))
	var role: String = str(enemy.get("role", ""))
	title_label.text = (Roles.label(role) if Roles.valid(role) else "Unidad").to_upper()
	var hp: int = int(enemy.get("hp", 0))
	var top: int = Overlay.max_hp(enemy)
	health_bar.max_value = maxi(top, 1)
	health_bar.value = hp
	var ratio: float = float(hp) / float(maxi(top, 1))
	var fill: Color = Overlay.FULL if ratio > 0.6 else (Overlay.HALF if ratio > 0.3 else Overlay.LOW)
	health_bar.add_theme_stylebox_override("fill", Chrome.box_style(fill, fill, 4, 0))
	health_label.text = "%d / %d" % [hp, top]
	for child in stats_box.get_children():
		stats_box.remove_child(child)
		child.queue_free()
	stats_box.visible = full
	legend_box.visible = full
	if full:
		var moves: int = maxi(0, int(enemy.get("move_points", 0)))
		_stat("➜", "Movimiento", "%d casillas%s" % [moves, "  (×2 en carretera)" if Logistics.road_fast(enemy) else ""])
		var low: int = int(enemy.get("attack_min_range", 1))
		var high: int = int(enemy.get("attack_range", 1))
		var targets: Array = Domains.targets(enemy)
		if int(enemy.get("attack", 0)) > 0 and not targets.is_empty():
			_stat("◎", "Alcance", ("%d casilla" % high) if low == high and high == 1 else ("%d–%d casillas" % [low, high]))
			var names: Array = []
			for target in targets:
				names.append(TARGET_NAMES.get(str(target), str(target)))
			_stat("✦", "Ataca a", " · ".join(names))
		else:
			_stat("◎", "Alcance", "Sin ataque")
		_stat("⚔", "Ataque", str(int(enemy.get("attack", 0))))
		_stat("⛨", "Defensa", str(int(enemy.get("defense", 0))))
	show()
