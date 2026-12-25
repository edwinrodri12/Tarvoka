extends Control

# A pause for a video (docs/VENTA_43.md): with the results already read and
# nothing being played, after every skirmish and every few missions of the
# story. The videos would come from an Android plugin that does not exist yet.
# Without it, as in the version sold without ads, nothing here has any effect:
# no card, no wait, no file and no network.
#
# What the plugin has to offer: video_ready() -> bool, show_video() and the
# signal "video_closed", also when the video could not be played.
const PLUGIN := "TarvokaAds"
const MISSIONS := 3 # Of the story, won or lost, from one video to the next.
const PATIENCE := 4.0 # Seconds before one can go on without waiting for it.

const Chrome = preload("res://scripts/ui/GameUiTheme.gd")

static var provider: Object # A double, in the tests.
static var path := "user://tarvoka_ad_break_v1.json"
static var shown: Control # The pause on the screen, if there is one.
# What has just ended: only then, never on opening the game some other day.
static var _battle := false
static var _mission := false

var button: Button
var _then: Callable
var _left := PATIENCE

static func source() -> Object:
	if is_instance_valid(provider):
		return provider
	return Engine.get_singleton(PLUGIN) if Engine.has_singleton(PLUGIN) else null

static func battle_over() -> void:
	_battle = source() != null

# Nothing is shown behind the end of the story: it starts counting again.
static func mission_over(end_of_story: bool) -> void:
	if source() != null:
		_mission = true
		_keep(0 if end_of_story else _missions()+1)

static func due() -> bool:
	return source() != null and (_battle or (_mission and _missions() >= MISSIONS))

# To be called on arriving where the player can rest. "then" goes on, at once
# when there is nothing to show.
static func take(host: Node, then := Callable()) -> void:
	var play: bool = due() and not is_instance_valid(shown) and source().video_ready()
	# Now or never: not later, in the middle of something else.
	_battle = false
	_mission = false
	if not play:
		if then.is_valid():
			then.call()
		return
	_keep(0)
	shown = new()
	shown._then = then
	host.add_child(shown)

static func _missions() -> int:
	if not FileAccess.file_exists(path):
		return 0
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return clampi(int(data["missions"]),0,MISSIONS) if data is Dictionary and data.get("missions") is float else 0

static func _keep(missions: int) -> void:
	var file := FileAccess.open(path,FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"version":1,"missions":mini(missions,MISSIONS)}))

func _init() -> void:
	name = "Descanso"
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = 200

func _ready() -> void:
	theme = Chrome.create_theme()
	var night := ColorRect.new()
	night.color = Color("#04101A")
	night.mouse_filter = Control.MOUSE_FILTER_IGNORE
	night.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(night)
	var middle := CenterContainer.new()
	middle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(middle)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",14)
	middle.add_child(column)
	for line in [["UN DESCANSO",34,Chrome.TEXT],["Un vídeo y seguimos. Los anuncios mantienen gratis el juego.",19,Chrome.MUTED]]:
		var label := Label.new()
		label.text = line[0]
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size",line[1])
		label.add_theme_color_override("font_color",line[2])
		column.add_child(label)
	button = Button.new()
	button.text = "CONTINUAR"
	button.custom_minimum_size = Vector2(260,56)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.modulate.a = 0.0 # It keeps its place while it waits.
	button.disabled = true
	button.pressed.connect(close)
	column.add_child(button)
	Chrome.emphasize(button,"primary")
	source().connect("video_closed",close)
	source().call("show_video")

func _process(delta: float) -> void:
	if button.disabled:
		_left -= delta
		if _left <= 0.0:
			button.modulate.a = 1.0
			button.disabled = false

# Android Back goes on too, once one can.
func go_back() -> void:
	if not button.disabled:
		close()

func close() -> void:
	if is_queued_for_deletion():
		return
	queue_free()
	if _then.is_valid():
		_then.call()

func _exit_tree() -> void:
	var plugin: Object = source()
	if plugin != null and plugin.is_connected("video_closed",close):
		plugin.disconnect("video_closed",close)
	if shown == self:
		shown = null