extends SceneTree

# Several boards joined by real TCP sockets on this computer: teams, everybody
# against everybody, computer allies, people who go and come back. It is not a
# test between phones.
const Board = preload("res://scripts/ui/TouchBoard.gd")
const Match = preload("res://scripts/lan/LanMatch.gd")
const View = preload("res://scripts/lan/LanView.gd")
const Commands = preload("res://scripts/core/MatchCommands.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Driver = preload("res://tests/support/LanDriver.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
# How well the computer plays in each room; the usual level is not written.
const LEVELS := {"2v2":"estratega","1v2":"recluta"}
var checks := 0
var failures := 0
var host: Node
var first: Control
var guests: Array = [] # [match, board]
var background := false # The first 2v2 thinks in the usual thread; the rest do not.

func _check(value: bool, what: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error("FAIL "+what)

func _initialize() -> void:
	call_deferred("_run")

func _until(done: Callable, limit: int = 30000) -> bool:
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec()-start < limit:
		if done.call():
			return true
		await process_frame
	return done.call()

func _run() -> void:
	Engine.time_scale = 20.0
	await _whole("2v2",true,[2,1])
	await _whole("ffa",true,[1,3])
	await _whole("1v2",false,[2])
	await _comings_and_goings()
	print("%s lan teams: %d checks, %d failures; seats, private views, computer allies, absences and a resumed battle" % ["PASS" if failures == 0 else "FAILED",checks,failures])
	quit(1 if failures else 0)

func _board() -> Control:
	var board := Board.new()
	board.size = Vector2(800,600)
	root.add_child(board)
	return board

func _open(format: String, fog: bool) -> void:
	first = _board()
	first.autosave_enabled = false
	first.ai_enabled = false
	first.computer_level = LEVELS.get(format,"")
	first.new_game(0,true,fog,false,true,true,true,0,0,Vector2i(24,18),{"0":"alianza_norte","1":"pacto_escarlata"},"clear",true,"temperate",true,true,false,10,format)
	_check(Commands.present(first.state["economy"]),"the battle has several commands")
	host = Match.new()
	host.computer_in_background = format != "2v2" or background
	root.add_child(host)
	_check(host.host(first.state,"127.0.0.1"),"the match opens")
	first.play_remote(host,{})

func _enter(name_: String) -> Node:
	var guest := Match.new()
	guest.phone = name_.md5_text().left(16)
	root.add_child(guest)
	guest.while_waiting = func(): host.tick(Time.get_ticks_msec())
	_check(guest.join(host.code),"code accepted")
	return guest

func _sit(guest: Node, seat: int) -> void:
	_check(await _until(func(): return guest.command > 0),"a seat on arrival")
	if guest.command != seat:
		guest.choose(seat)
	_check(await _until(func(): return guest.command == seat and host.seats[seat]["who"] == "phone"),"seat %d is taken" % seat)

func _close() -> void:
	for pair in guests:
		pair[1].stop_remote()
		pair[0].leave()
		pair[1].free()
		pair[0].free()
	guests.clear()
	first.stop_remote()
	host.leave()
	first.free()
	host.free()

func _owner() -> int:
	return Commands.active(host._state["economy"])

func _boards() -> Dictionary:
	var result := {0:first}
	for pair in guests:
		result[pair[0].command] = pair[1]
	return result

func _agree() -> bool:
	if host._steps.size() > 0 or first.state != host.host_view():
		return false
	for pair in guests:
		if pair[0].has_step() or pair[1].state != View.guest_state(host._state,pair[0].command):
			return false
	return true

# What each phone receives never tells more than its command may know.
func _private(seat: int, board: Control) -> void:
	var state: Dictionary = board.state
	var economy: Dictionary = state["economy"]
	_check(Commands.side_of(economy,seat) == 0 and Commands.human(economy,seat) and Commands.people(economy) == 1,"seat %d is side 0 and the only person" % seat)
	_check(not Codec.encode(state).is_empty() or Visibility.enabled(state),"a valid board")
	var truth: Dictionary = View.dealt(host._state,seat)
	var side: int = Commands.side_of(truth["economy"],seat)
	_check(Commands.credits(economy,seat) == Commands.credits(host._state["economy"],seat),"own money")
	for i in range(Commands.count(economy)):
		_check(board.Identity.key_for(state,2+i) == first.Identity.key_for(first.state,2+i),"nation of %d" % i)
	if Visibility.enabled(state) and seat != 0:
		var sight := Visibility.visible_cells(truth,side)
		_check(Visibility.visible_cells(state,0) == sight,"same sight")
		_check(state["units"].all(func(u): return u["faction"] == 0 or sight.has(u["pos"])),"hidden units stay home")
		for i in range(Commands.count(economy)):
			if Commands.side_of(economy,i) == 1:
				_check(Commands.credits(economy,i) == 0,"private money of %d" % i)

func _whole(format: String, fog: bool, places: Array) -> void:
	await _open(format,fog)
	for i in range(places.size()):
		var guest := _enter("%s-%d" % [format,i])
		await _sit(guest,places[i])
		guests.append([guest,_board()])
	_check(not guests[0][0].arrived and not host.arrived,"nobody plays before the start")
	host.begin()
	for pair in guests:
		_check(await _until(func(): return pair[0].arrived),"the battle reaches everybody")
		pair[1].play_remote(pair[0],pair[0].view)
	_check(await _until(_agree),"all start equal")
	for pair in guests:
		_check(pair[0].seats.all(func(seat): return seat["level"] == LEVELS.get(format,"")) and str(pair[1].state.get("ai_level","")) == LEVELS.get(format,""),"everybody knows how well the computer plays")
	var orders := {}
	var turns := 0
	while turns < 14 and int(host._state["winner"]) == -1:
		var seat := _owner()
		var boards := _boards()
		if not boards.has(seat):
			# The computer of the first phone plays it by itself.
			_check(await _until(func(): return _owner() != seat or int(host._state["winner"]) != -1),"the computer finishes turn %d" % turns)
			_check(host._ai_options["ai_level"] == LEVELS.get(format,""),"on either side, at the level of the room")
		else:
			var board: Control = boards[seat]
			if not await _until(func(): return board._may_command() and not board._ai_running):
				_check(false,"%s: turn %d of %d never came: %s" % [format,turns,seat,host.status()])
				break
			for other in boards:
				_check(other == seat or not boards[other]._may_command(),"only one phone commands")
			await _until(_agree)
			for other in boards:
				_private(other,boards[other])
			var limit := 40
			while limit > 0 and int(board.state["winner"]) == -1 and Driver.decide(board):
				limit -= 1
				orders[seat] = orders.get(seat,0)+1
			board.selected_id = ""
			if turns == 4 and seat != 0:
				for pair in guests:
					if pair[0].command == seat:
						pair[0]._link.close()
						_check(await _until(func(): return pair[0].connected and pair[0]._link != null and pair[0]._link.open() and host.seats[seat]["who"] == "phone"),"reconnects by itself")
						await process_frame
			board.finish_turn()
		turns += 1
	_check(await _until(_agree),"%s: everybody has the same battle" % format)
	_check(orders.size() == places.size()+1 and orders.values().all(func(n): return n > 2),"%s: every person played %s" % [format,orders])
	print("TEAMS ",format," fog=",fog," turns=",turns," orders=",orders," winner=",host._state["winner"])
	_close()

func _comings_and_goings() -> void:
	background = true
	await _open("2v2",true)
	var one := _enter("one")
	await _sit(one,2)
	var two := _enter("two")
	await _sit(two,1)
	two.choose(2)
	await _until(func(): return false,300)
	_check(two.command == 1,"a taken seat is not given")
	two.choose(0)
	await _until(func(): return false,300)
	_check(two.command == 1,"nor that of the host")
	guests = [[one,_board()],[two,_board()]]
	host.begin()
	for pair in guests:
		await _until(func(): return pair[0].arrived)
		pair[1].play_remote(pair[0],pair[0].view)
	# Seat 1 goes away on its turn: everybody waits and then the computer plays.
	first.finish_turn()
	_check(await _until(func(): return guests[1][1]._may_command() and not guests[1][1]._ai_running),"seat 1 is on duty")
	two._link.close()
	two.set_process(false)
	_check(await _until(func(): return not host.missed().is_empty() and not one.missed().is_empty()),"everybody knows who is missing: %s" % host.status())
	_check(_owner() == 1,"the battle waits")
	host.relieve()
	_check(await _until(func(): return _owner() == 2),"the computer plays meanwhile")
	_check(await _until(func(): return guests[0][1]._may_command() and not guests[0][1]._ai_running),"and the ally goes on")
	two.set_process(true)
	_check(await _until(func(): return two.connected and host.seats[1]["who"] == "phone"),"the absent one returns to the same seat")
	_check(two.command == 1 and Commands.human(host._state["economy"],1),"and plays again")
	guests[0][1].finish_turn()
	# The game of the first phone is closed by Android.
	await _until(_agree)
	var truth := Codec.encode(host._state)
	var code: String = host.code
	host._server.stop()
	for entry in host._phones:
		entry["link"].close()
	host.free()
	first.remote = null
	first.free()
	_check(await _until(func(): return not one.connected and not two.connected),"the others notice")
	var kept := Match.unfinished()
	_check(not kept.is_empty() and kept["phones"].size() == 2,"saved with its seats")
	if kept.is_empty(): return
	host = Match.new()
	host.computer_in_background = true
	root.add_child(host)
	_check(host.resume(kept,"127.0.0.1") and host.code == code,"the same door")
	first = _board()
	first.play_remote(host,kept["state"])
	_check(await _until(func(): return host.seats[1]["who"] == "phone" and host.seats[2]["who"] == "phone"),"both come back alone to their seats")
	_check(one.command == 2 and two.command == 1,"the same ones")
	host.begin()
	_check(await _until(_agree),"the same battle for all")
	_check(Codec.encode(host._state) == truth or _owner() != 3,"where it was")
	# One leaves for good: the computer keeps their army.
	one.leave()
	_check(await _until(func(): return host.seats[2]["who"] == "ai" and not Commands.human(host._state["economy"],2)),"the computer keeps the army of whoever leaves: %s %s" % [host.seats[2],host._state["economy"][Commands.FIELD]["human"]])
	guests[0][1].stop_remote()
	guests[0][1].free()
	one.free()
	guests.remove_at(0)
	# The match has a place for somebody else, and only that one.
	var late := _enter("late")
	_check(await _until(func(): return late.arrived) and late.command == 2,"somebody else can take it")
	guests.append([late,_board()])
	guests[1][1].play_remote(late,late.view)
	var refused := []
	var third := _enter("third")
	third.finished.connect(func(reason): refused.append(reason))
	_check(await _until(func(): return third.arrived or not refused.is_empty()),"answered")
	_check(third.arrived and third.command == 3,"the last computer ally may be a person too")
	var fourth := _enter("fourth")
	fourth.finished.connect(func(reason): refused.append(reason))
	_check(await _until(func(): return not refused.is_empty()),"no room for more")
	for node in [third,fourth]:
		node.leave()
		node.free()
	# The first phone leaves: the match is over for all.
	host.leave()
	_check(await _until(func(): return two.rival_left and late.rival_left),"everybody learns that it is over")
	_check(Match.unfinished().is_empty(),"nothing pending")
	_close()