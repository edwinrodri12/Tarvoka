extends Control

# Edwin (S23 Ultra, 24-dic): the story missions showed a small map in half of
# the screen. Here the map covers it, like a skirmish in full screen, with
# floating controls over it. The chapter keeps its own nodes and handlers:
# this only places them. The briefing opens over the map and closes again;
# the orders stay at hand in the corner.
const Maps = preload("res://scripts/core/CampaignMaps.gd")
const Chrome = preload("res://scripts/ui/GameUiTheme.gd")
const Style = preload("res://scripts/ui/VisualStyle.gd")
const ViewMode = preload("res://scripts/ui/BattleViewMode.gd")
const Prefs = preload("res://scripts/ui/DisplayPreferences.gd")
const Settings = preload("res://scripts/ui/SettingsHomeScreen.gd")
const Director = preload("res://scripts/audio/AudioDirector.gd")
const SafeRect = preload("res://scripts/ui/MobileSafeRect.gd")
const Interlude = preload("res://scripts/ui/CampaignInterlude.gd")
const Finale = preload("res://scripts/ui/CampaignFinale.gd")
const Help = preload("res://scripts/core/CampaignHelp.gd")
const AdBreak = preload("res://scripts/ui/AdBreak.gd")
const Curtain = preload("res://scripts/ui/StoryCurtain.gd")
const Level = preload("res://scripts/core/CampaignLevel.gd")
const Picker = preload("res://scripts/ui/DifficultyPicker.gd")
const SafeDialogs = preload("res://scripts/ui/EmbeddedDialogSafeLayout.gd")
const ENTRANCE := &"tarvoka_story_entrance"
const EDGE := 9.0
const RADIO_SECONDS := 9.0
const OVER := ["won","completed","lost","failed"]
const LONGEST_LOOK := 5.0

# What the settings screen reads from a skirmish board.
class Display extends Control:
	var battery_saver := false
	var ai_detailed := false

var board: Control
var native: Control
var side: PanelContainer
var briefing: ScrollContainer
var capsule: PanelContainer
var turn: Label
var status: Label
var tools: HBoxContainer
var mission_button: Button
var settings: Settings
var radio_card: PanelContainer
var radio_text: Label

var interlude: Control
var next_button: Button # After a victory, straight to the next chapter.
var chapter := 0
var level_box: VBoxContainer # The level of the mission, in the briefing.
var level_picker: Picker
var level_dialog: ConfirmationDialog
var veil: Control # Over the panels while the last order is being seen.

var _look_left := 0.0
var _wanted := "" # Asked for in the middle of a mission, still to be confirmed.
var _mission: Callable
var _saved: Callable
var _again: Callable
var _begin: Callable
var _resolved: Callable
var _lost: Callable
var _playing := false
var _passing := false # The button goes on without winning.
var _status: Callable
var _radio: Callable
var _waiting: Callable
var _resync: Callable
var _display := Display.new()
var _open := true
var _was_waiting := true
var _radio_seen := ""
var _radio_left := 0.0
var _open_style: StyleBox
var _insets: Object
var _safe := Rect2()
var _poll := 0.0

# spec: title, faction, board, native, side, briefing (its scroll), legacy (the
# frame the chapter was built in), back, archive
# (controls that belong with the briefing, like restarting), and the callables
# status() and radio() -> String, waiting() -> bool (the briefing must be read
# or answered before playing), resync(), mission() -> the mission in play,
# saved() -> bool (there is one to be resumed) and again() (starts it anew).
func _init(spec: Dictionary) -> void:
	name = "PantallaDeMision"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_status = spec["status"]
	_radio = spec["radio"]
	_waiting = spec["waiting"]
	_resync = spec["resync"]
	chapter = int(str(spec["title"]).left(2))
	_begin = spec.get("begin",Callable())
	_resolved = spec.get("resolved",Callable())
	_lost = spec.get("lost",Callable())
	native = spec["native"]
	native.set_full_board(ViewMode.story_full_screen())
	board = spec["board"]
	_adopt(board,self)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_capsule(spec["title"],spec["faction"])
	_build_radio()
	side = spec["side"]
	briefing = spec["briefing"]
	_mission = spec["mission"]
	_saved = spec["saved"]
	_again = spec["again"]
	_build_level()
	_adopt(side,self)
	side.set_anchors_preset(Control.PRESET_TOP_LEFT)
	for control in spec.get("archive",[]):
		_adopt(control,briefing.get_child(0))
	_open_style = Chrome.box_style(Color("#0C1C29F2"),Chrome.EDGE,9,11)
	tools = HBoxContainer.new()
	tools.name = "HerramientasDeMision"
	tools.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tools.alignment = BoxContainer.ALIGNMENT_END
	tools.add_theme_constant_override("separation",5)
	add_child(tools)
	mission_button = _tool("MISIÓN","Objetivos, comunicaciones y reinicio",toggle_briefing)
	_tool("AJUSTES","Pantalla, gráficos, rendimiento y sonido",open_settings)
	_adopt(spec["back"],tools)
	_compact(spec["back"])
	next_button = Button.new()
	next_button.name = "SiguienteCapitulo"
	next_button.custom_minimum_size = Vector2(300,66)
	next_button.pressed.connect(_go_on)
	add_child(next_button)
	Chrome.emphasize(next_button,"primary")
	next_button.hide()
	veil = Control.new()
	veil.name = "UltimaMirada"
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.pressed:
			_show_panels(0.12))
	veil.hide()
	add_child(veil)
	move_child(tools,-1) # Leaving, or the settings, wait for nothing.
	if spec.has("legacy"):
		spec["legacy"].hide()
	side.minimum_size_changed.connect(arrange,CONNECT_DEFERRED)
	tools.minimum_size_changed.connect(arrange,CONNECT_DEFERRED)
	resized.connect(arrange)

func _ready() -> void:
	theme = Chrome.create_theme()
	if Engine.has_singleton("TarvokaSafeInsets"):
		_insets = Engine.get_singleton("TarvokaSafeInsets")
	_apply_open()
	if get_tree().has_meta(ENTRANCE):
		var entrance: Dictionary = get_tree().get_meta(ENTRANCE)
		get_tree().remove_meta(ENTRANCE)
		if entrance["chapter"] == chapter:
			Curtain.after(_come_in.bind(entrance["story"]))

func _come_in(story: bool) -> void:
	if AdBreak.due(): # This scene is still being put together.
		AdBreak.take.call_deferred(get_parent(),_enter.bind(story))
	else:
		_enter(story)

# Leaves word for the chapter about to open: it starts on its own, after its
# introduction when it has never been played.
static func announce(tree: SceneTree, number: int) -> void:
	var path := "user://tarvoka_campaign_c%02d_v1.json" % number
	tree.set_meta(ENTRANCE,{"chapter":number,"story":not FileAccess.file_exists(path) and not FileAccess.file_exists(path+".bak")})

func _enter(story: bool) -> void:
	if not story:
		if _begin.is_valid():
			_begin.call_deferred()
		return
	interlude = Interlude.new(chapter,native)
	interlude.finished.connect(func():
		interlude = null
		if _begin.is_valid():
			_begin.call())
	# Over everything the chapter has built, dialogs apart.
	get_parent().add_child.call_deferred(interlude)

# The end of the campaign, over everything as well.
func play_finale(state: Dictionary) -> void:
	if is_instance_valid(interlude):
		return
	interlude = Finale.new(state)
	interlude.finished.connect(func(): interlude = null)
	get_parent().add_child(interlude)

func _go_on() -> void:
	next_button.disabled = true
	if _passing and not Help.pass_over(chapter):
		next_button.disabled = false
		return
	announce(get_tree(),chapter+1)
	if Curtain.open(get_tree(),chapter+1,"res://scenes/CampaignChapter%02d.tscn" % (chapter+1)) != OK:
		next_button.disabled = false

func _exit_tree() -> void:
	_display.free()

static func _adopt(control: Control, parent: Node) -> void:
	if control.get_parent() != null:
		control.get_parent().remove_child(control)
	parent.add_child(control)

static func _compact(button: Button) -> void:
	button.custom_minimum_size = Vector2(48,46)
	button.size_flags_horizontal = Control.SIZE_SHRINK_END
	button.add_theme_font_size_override("font_size",14)

func _tool(text: String, hint: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.tooltip_text = hint
	button.pressed.connect(action)
	_compact(button)
	tools.add_child(button)
	return button

func _line(parent: Node, size_px: int, tint: Color) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size",size_px)
	label.add_theme_color_override("font_color",tint)
	parent.add_child(label)
	return label

func _build_capsule(title: String, faction: int) -> void:
	capsule = PanelContainer.new()
	capsule.name = "CapsulaDeMision"
	capsule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	capsule.add_theme_stylebox_override("panel",Chrome.box_style(Color("#091C2DD8"),Chrome.GOLD,8,7))
	add_child(capsule)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation",9)
	capsule.add_child(row)
	var crest := TextureRect.new()
	crest.texture = Style.emblem_texture(faction)
	crest.custom_minimum_size = Vector2(36,36)
	crest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	crest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	crest.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(crest)
	var words := VBoxContainer.new()
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.add_theme_constant_override("separation",-1)
	row.add_child(words)
	turn = _line(words,15,Chrome.GOLD)
	turn.text = title
	status = _line(words,14,Chrome.TEXT)

func _build_radio() -> void:
	radio_card = PanelContainer.new()
	radio_card.name = "MensajeDeRadio"
	radio_card.add_theme_stylebox_override("panel",Chrome.box_style(Color("#091C2DE6"),Chrome.EDGE,8,9))
	radio_card.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.pressed:
			radio_card.hide())
	add_child(radio_card)
	radio_text = _line(radio_card,15,Chrome.TEXT)
	radio_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	radio_card.hide()

# Always in sight with the orders. The mission keeps the level it started with.
func _build_level() -> void:
	level_box = VBoxContainer.new()
	level_box.name = "NivelDeMision"
	level_box.add_theme_constant_override("separation",3)
	var column: Node = briefing.get_parent()
	column.add_child(level_box)
	column.move_child(level_box,briefing.get_index()+1)
	_line(level_box,13,Chrome.GOLD).text = "DIFICULTAD"
	level_picker = Picker.new()
	level_picker.explain(func(level: String) -> String: return Level.about(level,"C%02d" % chapter))
	level_picker.item_selected.connect(_choose_level)
	level_box.add_child(level_picker)
	level_dialog = ConfirmationDialog.new()
	level_dialog.title = "Cambiar la dificultad"
	Chrome.style_confirmation(level_dialog,"Empezar de nuevo","Seguir jugando","danger")
	level_dialog.confirmed.connect(_change_level)
	level_dialog.visibility_changed.connect(func():
		if not level_dialog.visible:
			SafeDialogs.clear(level_dialog)
			_sync_level())
	add_child(level_dialog)

func _underway() -> bool:
	return _mission.call().get("status") in ["active","holding"]

func _sync_level() -> void:
	# A saved mission has its own; it is shown as soon as it is resumed.
	level_box.visible = _open and not _saved.call()
	level_picker.choose(Level.of(_mission.call()) if _underway() else Level.Difficulty.preferred())

func _choose_level(_index: int) -> void:
	var level: String = level_picker.level()
	if not _underway():
		Level.Difficulty.prefer(level)
		_resync.call()
	elif level != Level.of(_mission.call()):
		_wanted = level
		if Level.untouched(_mission.call()):
			_change_level()
			return
		level_dialog.dialog_text = "La misión empezará de nuevo en %s. Se pierde el avance de esta partida." % Level.Difficulty.title(level)
		level_dialog.popup_centered()
		level_dialog.get_cancel_button().grab_focus()
		if _safe.has_area():
			SafeDialogs.apply(level_dialog,_safe)

func _change_level() -> void:
	Level.Difficulty.prefer(_wanted)
	_again.call()

func toggle_view() -> void:
	ViewMode.set_story_full_screen(not ViewMode.story_full_screen())
	native.set_full_board(ViewMode.story_full_screen())

func briefing_open() -> bool:
	return _open

func open_briefing() -> void:
	_open = true
	_apply_open()

func toggle_briefing() -> void:
	_open = not _open
	_apply_open()

func _apply_open() -> void:
	briefing.visible = _open
	_sync_level()
	side.add_theme_stylebox_override("panel",_open_style if _open else Chrome.box_style(Color("#091C2DB8"),Color("#091C2D00"),9,7))
	side.mouse_filter = Control.MOUSE_FILTER_STOP if _open else Control.MOUSE_FILTER_IGNORE
	mission_button.text = "CERRAR" if _open else "MISIÓN"
	if _open:
		radio_card.hide()
	arrange()

# After every refresh of the chapter. The briefing opens by itself when the
# mission needs an answer or ends, and gives the map back when play goes on.
func sync() -> void:
	status.text = _status.call()
	status.visible = not status.text.is_empty()
	var waiting: bool = _waiting.call()
	mission_button.disabled = waiting
	var won: bool = _resolved.is_valid() and _resolved.call()
	var lost: bool = not won and _lost.is_valid() and _lost.call()
	if lost and _playing:
		Help.defeat(chapter)
	var state: String = str(_mission.call().get("status",""))
	if _playing and state in OVER:
		AdBreak.mission_over(chapter == 50 and state == "won")
	_playing = not waiting
	_passing = lost and Help.offers(chapter)
	next_button.visible = chapter < 50 and (won or _passing)
	if next_button.visible:
		next_button.text = "SEGUIR CON LA HISTORIA  »\nEsta misión queda pendiente" if _passing else "CAPÍTULO %02d  »" % (chapter+1)
	if waiting != _was_waiting:
		_was_waiting = waiting
		_open = waiting
		_apply_open()
		_hold_panels()
	else:
		_sync_level()
	var message: String = _radio.call()
	if message != _radio_seen:
		_radio_seen = message
		if not _open and not message.is_empty():
			radio_text.text = message
			_radio_left = RADIO_SECONDS
			radio_card.show()
	arrange()

# The report of the mission, or a question of the story, covers a good part of
# the map: it waits until the order that brought it has been seen there.
func _hold_panels() -> void:
	var hold: bool = _open and native.showing()
	veil.visible = hold
	_look_left = LONGEST_LOOK
	for panel: Control in [side,next_button]:
		panel.modulate.a = 0.0 if hold else 1.0

func _show_panels(seconds: float) -> void:
	veil.hide()
	for panel: Control in [side,next_button]:
		create_tween().tween_property(panel,"modulate:a",1.0,seconds)

func arrange() -> void:
	if side == null or tools == null or not is_inside_tree():
		return
	var room: Rect2 = _safe if _safe.has_area() else Rect2(Vector2.ZERO,size)
	room = room.grow(-EDGE)
	if room.size.x < 1.0 or room.size.y < 1.0:
		return
	tools.size = tools.get_combined_minimum_size()
	tools.position = Vector2(room.end.x-tools.size.x,room.position.y)
	# The status keeps clear of the buttons; long ones go on under them.
	var least: Vector2 = side.get_combined_minimum_size()
	var width: float = clampf(room.size.x*0.34,maxf(300.0,least.x),maxf(least.x,560.0)) if _open else clampf(least.x,250.0,330.0)
	width = minf(width,room.size.x)
	var free: float = room.size.x-tools.size.x-EDGE
	status.autowrap_mode = TextServer.AUTOWRAP_OFF
	status.custom_minimum_size.x = 0.0
	if capsule.get_combined_minimum_size().x > free:
		status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_set_width(status,maxf(160.0,free-70.0))
	capsule.position = room.position
	capsule.size = capsule.get_combined_minimum_size()
	if capsule.size.x > free:
		capsule.position.y = tools.position.y+tools.size.y+6.0
	var top: float = tools.position.y+tools.size.y+7.0
	if _open:
		side.position = Vector2(room.end.x-width,top)
		side.size = Vector2(width,room.end.y-top)
	else:
		side.size = Vector2(width,least.y)
		side.position = room.end-side.size
	next_button.size = next_button.custom_minimum_size
	next_button.position = Vector2(room.position.x+(room.size.x-width-next_button.size.x)*0.5,room.end.y-next_button.size.y-14.0)
	if radio_card.visible:
		var wide: float = clampf(room.size.x-width-EDGE*2.0,220.0,620.0)
		_set_width(radio_text,wide-20.0)
		radio_card.size = Vector2(wide,0.0)
		radio_card.size.y = radio_card.get_combined_minimum_size().y
		radio_card.position = Vector2(room.position.x,room.end.y-radio_card.size.y)

# A text that wraps only knows how tall it is once it has its width, and its
# container gives it one a frame later: the first message of the radio was
# measured one letter wide and covered half the map, empty.
static func _set_width(text: Label, width: float) -> void:
	text.custom_minimum_size.x = width
	text.size.x = width
	text.update_minimum_size() # It keeps the last height that it was asked for.

func _process(delta: float) -> void:
	native.actions.quiet = is_instance_valid(interlude) and not (interlude is Interlude and interlude.filming())
	if veil.visible:
		_look_left -= delta
		if _look_left <= 0.0 or not native.showing():
			_show_panels(0.3)
	if radio_card.visible:
		_radio_left -= delta
		if _radio_left <= 0.0:
			radio_card.hide()
	if _insets != null:
		_poll -= delta
		if _poll <= 0.0:
			_poll = 0.5
			var measured: Dictionary = SafeRect.decode_canvas_snapshot(str(_insets.call("requestSnapshot")),get_viewport_rect())
			if not measured.is_empty() and measured["logical_safe"] != _safe:
				_safe = measured["logical_safe"]
				arrange()

# --- settings ---------------------------------------------------------------
func open_settings() -> void:
	if settings == null:
		settings = Settings.new()
		settings.story = true
		add_child(settings)
		settings.close_requested.connect(close_settings)
		settings.setting_requested.connect(_apply_setting)
		settings.graphics_changed.connect(func(_key: String): native.apply_graphics(_display.battery_saver))
		var player: Node = get_parent().get_node_or_null("CampaignAudioDirector")
		if player is Director:
			settings.bind_audio(player)
	_display.battery_saver = bool(Prefs.load_config(OS.has_feature("mobile"))["battery_saver"])
	settings.open_for(_display,true,0)

func close_settings() -> void:
	settings.hide()

func _apply_setting(key: String) -> void:
	match key:
		"full_screen":
			toggle_view()
		"battery_saver":
			var values: Dictionary = Prefs.load_config(OS.has_feature("mobile"))
			values["battery_saver"] = not bool(values["battery_saver"])
			settings.show_display_save_result(Prefs.save_config(values))
			_display.battery_saver = values["battery_saver"]
			native.apply_graphics(_display.battery_saver)
			_resync.call()
	settings.sync_from(_display,true)

# Android Back: first the open layer, then whatever the chapter does.
func go_back() -> bool:
	if is_instance_valid(AdBreak.shown):
		AdBreak.shown.go_back()
		return true
	if is_instance_valid(interlude):
		interlude.close()
		return true
	if level_dialog.visible:
		level_dialog.hide()
		return true
	if settings != null and settings.visible:
		close_settings()
		return true
	if _open and not _was_waiting:
		toggle_briefing()
		return true
	return false