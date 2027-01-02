extends CanvasLayer

# Comes down when a chapter is chosen, so that the tap is answered at once, and
# goes up when its map has been drawn: opening one takes a second or two, and
# several the first time after an install (BattleLoadingScreen.gd). Meanwhile
# nothing of the chapter begins (after). Presentation only.
const Loading = preload("res://scripts/ui/BattleLoadingScreen.gd")
const Card = preload("res://scripts/ui/ChapterCard.gd")
const ViewMode = preload("res://scripts/ui/BattleViewMode.gd")
signal lifted
# Frames that a chapter without a map to show may take before it is seen.
const PATIENCE := 30
const MENUS := "res://scenes/Main.tscn"

static var _down: CanvasLayer

var screen: Loading
var _path := ""
var _frames := 0
var _opened := false
var _lit := false
var _patience := PATIENCE

static func is_down() -> bool:
	return is_instance_valid(_down) and not _down.is_queued_for_deletion()

# Opens the scene of a chapter behind the curtain.
static func open(tree: SceneTree, number: int, path: String) -> Error:
	if not ViewMode.always_3d():
		return tree.change_scene_to_file(path)
	if is_down() or not ResourceLoader.exists(path):
		return ERR_CANT_OPEN
	# Nobody is told what to do when the passage that comes next does it.
	var told: bool = tree.get_meta(&"tarvoka_story_entrance",{}).get("story",false)
	_down = new(path,Card.new(number,not told))
	tree.root.add_child(_down)
	return OK

# Back from a chapter: the menus take a second to be built again.
static func leave(tree: SceneTree, number: int) -> void:
	if not ViewMode.always_3d():
		tree.change_scene_to_file.call_deferred(MENUS)
	elif not is_down():
		_down = new(MENUS,Card.new(number,false,true))
		_down._patience = 0
		_down.screen.bar.hide()
		_down.screen.stage.text = "Volviendo al mapa de campaña"
		tree.root.add_child(_down)

# The map of the chapter is there and about to be drawn.
static func light(scene: Node3D) -> bool:
	if not is_down() or not _down._opened:
		return false
	_down._lit = true
	_down.screen.reveal(scene)
	return true

# What has to wait until it is up; at once when there is none.
static func after(then: Callable) -> void:
	if is_down():
		_down.lifted.connect(then,CONNECT_ONE_SHOT)
	else:
		then.call()

func _init(path: String, card: Control) -> void:
	name = "TelonDeCapitulo"
	layer = 90
	_path = path
	screen = Loading.new(card)
	screen.what = "la misión"
	add_child(screen)
	screen.appear()

func _process(_delta: float) -> void:
	if screen.revealing():
		screen.step_reveal()
		return
	_frames += 1
	if not _opened:
		# On the screen before the long step.
		if _frames > Loading.DRAWN_FRAMES:
			_opened = true
			_frames = 0
			if get_tree().change_scene_to_file(_path) != OK:
				_lift()
	elif _lit or _frames > _patience:
		_lift()

func _lift() -> void:
	screen.finish()
	queue_free()
	lifted.emit()
