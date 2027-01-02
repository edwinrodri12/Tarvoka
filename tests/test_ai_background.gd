extends SceneTree
# The computer thinks on another thread and the battle is the same, order by
# order, as when the whole turn was resolved within one call.
const Board = preload("res://scripts/ui/TouchBoard.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
const Commands = preload("res://scripts/core/MatchCommands.gd")
var checks := 0
var failures := 0

func _initialize() -> void: call_deferred("_run")

func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("AI BACKGROUND: "+what)

func _board(background: bool, detailed: bool, format: String, fog: bool, first: int) -> Control:
	var board: Control = Board.new()
	board.size = Vector2(1280,720)
	root.add_child(board)
	board.ai_background = background
	board.ai_detailed = detailed
	board.battery_saver = true
	if format.is_empty():
		board.new_game(0,true,fog,false,true,true,true,first,0,Vector2i(16,12))
	else:
		var land: Array = board.Scenarios.selected_terrain(0,Vector2i(32,24),0,"temperate")
		var opening: Dictionary = board.Conquest.deploy_format(format,land)
		board.Session.Progression.enable(opening["economy"])
		var fresh: Dictionary = board.Session.start(opening["units"],land,0,fog,false,true,true,true)
		board.Session.adopt_economy(fresh,opening["economy"])
		_check(board._adopt_battle(fresh,false,false),"adopt "+format)
	return board

# Frames until the person can play; the slowest one in "worst".
func _settle(board: Control, worst: Array) -> int:
	var frames := 0
	while board._ai_running and frames < 60000:
		var from := Time.get_ticks_usec()
		await process_frame
		worst[0] = maxf(worst[0],(Time.get_ticks_usec()-from)/1000.0)
		frames += 1
	return frames

func _run() -> void:
	for spec in [["",false,false,0],["",true,false,1],["",true,true,0],["2v2",true,false,0],["ffa",true,false,0]]:
		var format: String = spec[0]
		var plain := _board(false,false,format,spec[1],spec[3])
		var threaded := _board(true,spec[2],format,spec[1],spec[3])
		var name := "%s fog %s detailed %s first %d" % spec
		var worst := [0.0]
		var longest := 0
		await _settle(threaded,worst)
		_check(Codec.encode(plain.state) == Codec.encode(threaded.state),"opening "+name)
		for turn in range(2 if spec[2] else 4):
			if plain.state["winner"] != -1: break
			var from := Time.get_ticks_msec()
			plain.finish_turn()
			longest = maxi(longest,Time.get_ticks_msec()-from)
			from = Time.get_ticks_msec()
			threaded.finish_turn()
			var call_ms := Time.get_ticks_msec()-from
			_check(threaded._ai_running and not threaded.save_game("user://no_debe_existir.json"),"locked while thinking "+name)
			_check(call_ms < 200,"end turn returns at once, %d ms %s" % [call_ms,name])
			_check(await _settle(threaded,worst) > 0,"takes frames "+name)
			_check(not threaded._ai_running and threaded._thinking == null,"released "+name)
			_check(Codec.encode(plain.state) == Codec.encode(threaded.state),"same battle, turn %d %s" % [turn,name])
			_check(plain.last_enemy_turn_report == threaded.last_enemy_turn_report and plain.message == threaded.message,"same report "+name)
		print("THINK ",name," in one call ",longest," ms; slowest frame in the background ",snappedf(worst[0],0.1)," ms")
		plain.queue_free()
		threaded.queue_free()
		await process_frame
	# Leaving in the middle: another battle, and freeing the board.
	var board := _board(true,false,"2v2",true,0)
	board.finish_turn()
	_check(board._ai_running,"thinking")
	board.new_game(0,true,false,false,true,true,true,0,0,Vector2i(16,12))
	_check(not board._ai_running and board._thinking == null,"a new battle forgets the old one")
	var fresh: String = Codec.encode(board.state)
	for i in range(30): await process_frame
	_check(Codec.encode(board.state) == fresh,"nothing of the old battle arrives")
	board.finish_turn()
	board.queue_free()
	await process_frame
	await process_frame
	# Fast chosen while the detailed turn plays: the same thread ends it.
	board = _board(true,true,"",false,0)
	board.finish_turn()
	await process_frame
	board.set_ai_detailed(false)
	await _settle(board,[0.0])
	_check(Commands.at_the_controls(board.state,true) and not board._ai_running,"from detailed to fast")
	board.queue_free()
	await process_frame
	print("PASS AI in the background: " if failures == 0 else "FAIL ",checks," checks, ",failures," failures")
	quit(1 if failures > 0 else 0)