extends SceneTree

# The power of the leader on the mission screen: the button appears where the
# chapter has one, explains why not, asks before using it, saves and leaves.
# With SHEET_OUT it writes pictures.
const Power = preload("res://scripts/core/CampaignPower.gd")

var checks := 0
var failures := 0

func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL "+what)
		print("FAIL "+what)

func _initialize() -> void:
	_run.call_deferred()

func _photo(name: String) -> void:
	for _i in range(12):
		await process_frame
	var folder := OS.get_environment("SHEET_OUT")
	if folder.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder+"/poder_%s.png" % name)

func _run() -> void:
	for chapter in [8,14,31]:
		await _chapter(chapter)
	for chapter in [26,41]:
		var screen: Control = load("res://scenes/CampaignChapter%02d.tscn" % chapter).instantiate()
		root.add_child(screen)
		await process_frame
		_check(not screen.power_button.visible,"C%02d shows no power" % chapter)
		screen.queue_free()
		await process_frame
	print("%s campaign power screen: %d checks, %d failures" % ["PASS" if failures == 0 else "FAILED",checks,failures])
	quit(1 if failures > 0 else 0)

func _chapter(chapter: int) -> void:
	var name := "C%02d" % chapter
	var screen: Control = load("res://scenes/CampaignChapter%02d.tscn" % chapter).instantiate()
	root.add_child(screen)
	await process_frame
	screen.checkpoint_path = "user://tarvoka_campaign_c%02d_prueba_poder.json" % chapter
	screen.mission = screen.briefing["setup"].call() if screen.briefing.has("setup") else screen.mission_rules.start()
	screen._refresh()
	_check(screen.power_button.is_visible_in_tree() and screen.power_button.text == "PODER",name+" shows the power, not ready yet")
	screen.power_button.pressed.emit()
	_check(screen.power_note.visible and screen.power_note.text.contains("segunda ronda") and screen.pending_order.is_empty(),name+" says when it will be")
	await _photo("%d_espera" % chapter)
	screen._apply("end")
	_check(screen.mission["turn"] == 2,name+" goes on to the second round")
	var ready: bool = Power.quote(chapter,screen.mission)["ready"]
	_check(screen.power_button.text == ("★ PODER" if ready else "PODER"),name+" the star says it can be used")
	_check(ready or chapter == 31,name+" is ready") # Nobody in sight in the fog of 31.
	if not ready:
		screen.power_button.pressed.emit()
		_check(screen.pending_order.is_empty() and screen.power_note.text.contains("visible"),name+" says why not")
		await _photo("%d_nadie" % chapter)
		screen.queue_free()
		await process_frame
		return
	var before: Dictionary = screen.mission.duplicate(true)
	screen.power_button.pressed.emit()
	_check(screen.pending_order == Power.ORDER and screen.confirm.visible and screen.confirm.text == "ACTIVAR PODER" and screen.mission == before,name+" asks first")
	await _photo("%d_pregunta" % chapter)
	screen._clear()
	_check(not screen.power_note.visible and screen.pending_order.is_empty() and screen.mission == before,name+" may be cancelled")
	screen.power_button.pressed.emit()
	screen.confirm.pressed.emit()
	_check(Power.used(screen.mission) and not screen.power_button.visible and not screen.power_note.visible,name+" is used once")
	_check(screen.get_node_or_null("CommanderFlash") != null,name+" the leader appears")
	_check(screen.store.load(screen.checkpoint_path) == screen.mission,name+" is saved")
	await _photo("%d_activado" % chapter)
	screen.queue_free()
	await process_frame