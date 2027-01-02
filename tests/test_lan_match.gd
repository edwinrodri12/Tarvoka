extends SceneTree

# Two boards joined by real TCP sockets on this computer. It is not a test
# between two phones.
const Board = preload("res://scripts/ui/TouchBoard.gd")
const Match = preload("res://scripts/lan/LanMatch.gd")
const Code = preload("res://scripts/lan/LanCode.gd")
const View = preload("res://scripts/lan/LanView.gd")
const Driver = preload("res://tests/support/LanDriver.gd")
const Visibility = preload("res://scripts/core/Visibility.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")
var checks := 0
var failures := 0
var host: Node
var guest: Node

func _check(value: bool, what: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error("FAIL "+what)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	Engine.time_scale = 20.0 # The rival's orders are shown one by one.
	_codes()
	for fog in [false,true]:
		for conquest in [false,true]:
			for opener in [0,1]:
				_mirror(fog,conquest,opener)
	for setting in [[true,true,0],[false,false,1],[true,false,1]]:
		await _battle(setting[0],setting[1],setting[2])
	await _strangers()
	await _closed_by_android()
	if failures == 0:
		print("PASS lan match: %d checks; codes, mirrored seats, filtered fog, whole battles over loopback, reconnection, strangers and a closed game" % checks)
	quit(1 if failures else 0)

func _codes() -> void:
	for sample in [["192.168.1.34",47810,0],["10.0.0.255",47813,65535],["172.31.255.1",47812,4242],["255.255.255.255",47813,65535],["0.0.0.0",47810,1]]:
		var text := Code.write(sample[0],sample[1],sample[2])
		_check(Code.read(text) == {"address":sample[0],"port":sample[1],"secret":sample[2]},"code %s %s" % [sample,text])
		_check(Code.read(" "+text.to_lower().replace("0","o").replace("1","l")+" ") == Code.read(text),"typed by hand "+text)
	for wrong in ["","ABC","AAAAA-AAAAU","1234567890123"]:
		_check(Code.read(wrong).is_empty(),"wrong code "+wrong)
	_check(Code.write("192.168.1",47810,1).is_empty() and Code.write("192.168.1.300",47810,1).is_empty() and Code.write("192.168.1.3",80,1).is_empty(),"bad addresses")

func _new_board(fog: bool, conquest: bool, opener: int) -> Control:
	var board := Board.new()
	board.size = Vector2(800,600)
	root.add_child(board)
	board.ai_enabled = opener == 0
	board.new_game(0,true,fog,not conquest,true,true,true,opener,0,Vector2i(16,12),{"0":2,"1":5},"clear",true,"temperate",conquest,true)
	board.ai_enabled = true
	return board

func _mirror(fog: bool, conquest: bool, opener: int) -> void:
	var board := _new_board(fog,conquest,opener)
	var state: Dictionary = board.state
	var twice := View.swapped(View.swapped(state))
	twice["economy"].erase("command_ready")
	_check(twice == state,"swapping twice")
	var seen := View.guest_state(state)
	_check(fog or not Codec.encode(seen).is_empty(),"the guest board is a valid match")
	_check(seen["faction"] == 1-opener and seen["terrain"] == state["terrain"],"turn and map")
	if fog:
		var sight := Visibility.visible_cells(state,1)
		_check(Visibility.visible_cells(seen,0) == sight,"same sight")
		_check(seen["units"].filter(func(u): return u["faction"] == 1).all(func(u): return sight.has(u["pos"])),"hidden units stay home")
		_check(seen["economy"]["credits"][1] == 0 and seen["explored"]["1"].is_empty(),"private treasury and memory")
	board.free()

func _until(done: Callable, limit: int = 20000) -> bool:
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec()-start < limit:
		if done.call():
			return true
		await process_frame
	return done.call()

func _seat(fog: bool, conquest: bool, opener: int) -> Array:
	var first := _new_board(fog,conquest,opener)
	host = Match.new()
	root.add_child(host)
	_check(host.host(first.state,"127.0.0.1"),"the match opens")
	first.play_remote(host,{})
	var second := Board.new()
	second.size = Vector2(800,600)
	root.add_child(second)
	guest = Match.new()
	root.add_child(guest)
	_check(guest.join(host.code),"code accepted")
	_check(await _until(func(): return guest.arrived),"the second phone is seated")
	guest.while_waiting = func(): host.tick(Time.get_ticks_msec())
	second.play_remote(guest,guest.view)
	return [first,second]

func _same(first: Control, second: Control) -> bool:
	return View.guest_state(first.state) == second.state

func _difference(first: Control, second: Control) -> String:
	var expected := View.guest_state(first.state)
	for key in expected:
		if expected[key] != second.state.get(key):
			return "%s: %s / %s" % [key,str(expected[key]).left(700),str(second.state.get(key)).left(700)]
	return "keys %s" % [second.state.keys()]

func _battle(fog: bool, conquest: bool, opener: int) -> void:
	var seats := await _seat(fog,conquest,opener)
	var first: Control = seats[0]
	var second: Control = seats[1]
	var orders := [0,0]
	var turns := 0
	while turns < 14 and first.state["winner"] == -1:
		var mine: bool = first.state["faction"] == 0
		var active: Control = first if mine else second
		if not await _until(func(): return active._may_command() and not active._ai_running):
			_check(false,"turn %d never arrived fog=%s conquest=%s: %s / %s" % [turns,fog,conquest,host.status(),guest.status()])
			break
		_check(not (second if mine else first)._may_command(),"only one phone commands")
		var limit := 60
		while limit > 0 and active.state["winner"] == -1 and Driver.decide(active):
			limit -= 1
			orders[0 if mine else 1] += 1
		active.selected_id = ""
		if turns == 5:
			# The Wi-Fi drops for a moment.
			guest._link.close()
			_check(await _until(func(): return guest.connected and host.connected and guest._link != null and guest._link.open()),"reconnects by itself")
			await process_frame
		active.finish_turn()
		turns += 1
		_check(await _until(func(): return not host.has_step() and not guest.has_step() and _same(first,second)),"both phones show the same battle, turn %d %s" % [turns,"" if _same(first,second) else _difference(first,second)])
	_check(orders[0] > 5 and orders[1] > 5,"both sides played %s" % [orders])
	print("LAN fog=",fog," conquest=",conquest," opener=",opener," turns=",turns," orders=",orders," winner=",first.state["winner"])
	guest.leave()
	_check(await _until(func(): return host.rival_left),"the host learns that the rival left")
	host.leave()
	for node in [first,second]:
		node.stop_remote()
		node.free()
	host.free()
	guest.free()

# The phone that keeps the battle loses its game without a word.
func _closed_by_android() -> void:
	_check(Match.unfinished().is_empty(),"leaving on purpose keeps nothing")
	var seats := await _seat(true,true,0)
	var first: Control = seats[0]
	var second: Control = seats[1]
	for i in 6: Driver.decide(first)
	first.selected_id = ""
	first.finish_turn()
	_check(await _until(func(): return second._may_command() and not second._ai_running),"the rival plays")
	for i in 3: Driver.decide(second)
	var truth: Dictionary = host._state.duplicate(true)
	var code: String = host.code
	host._server.stop()
	host._phones[0]["link"].close()
	host.free()
	first.remote = null
	first.free()
	_check(await _until(func(): return not guest.connected),"the rival notices")
	_check(not second._may_command(),"and cannot command meanwhile")
	# Another match that nobody joins does not erase the one cut short.
	var other := Match.new()
	root.add_child(other)
	_check(other.host(truth,"127.0.0.1"),"another door opens")
	other.leave()
	other.free()
	var kept := Match.unfinished()
	_check(not kept.is_empty() and Codec.encode(kept["state"]) == Codec.encode(truth),"the last order is on disk")
	if kept.is_empty(): return
	# The wait may be given up and taken again.
	host = Match.new()
	root.add_child(host)
	_check(host.resume(kept,"127.0.0.1"),"the door opens again")
	host.leave()
	_check(not Match.unfinished().is_empty(),"giving up the wait keeps the battle")
	_check(host.resume(Match.unfinished(),"127.0.0.1"),"and again")
	_check(host.code == code,"with the same code")
	first = Board.new()
	first.size = Vector2(800,600)
	root.add_child(first)
	first.play_remote(host,kept["state"])
	_check(await _until(func(): return host.connected and guest.connected),"the rival comes back alone")
	_check(await _until(func(): return _same(first,second)),"same battle in both "+_difference(first,second))
	_check(await _until(func(): return second._may_command() and not second._ai_running),"the turn is still the rival's")
	for i in 3: Driver.decide(second)
	second.selected_id = ""
	second.finish_turn()
	_check(await _until(func(): return first._may_command() and not first._ai_running and _same(first,second)),"and it goes on")
	Driver.decide(first)
	guest.leave()
	await _until(func(): return host.rival_left)
	host.leave()
	_check(Match.unfinished().is_empty(),"leaving on purpose forgets it")
	# Damaged files are ignored.
	Match._write(Match.DOOR,"{\"port\":1,\"secret\":2}")
	_check(Match.unfinished().is_empty(),"a damaged door")
	Match.forget()
	for node in [first,second]:
		node.stop_remote()
		node.free()
	host.free()
	guest.free()

func _strangers() -> void:
	var board := _new_board(true,true,0)
	host = Match.new()
	root.add_child(host)
	host.host(board.state,"127.0.0.1")
	var place := Code.read(host.code)
	guest = Match.new()
	root.add_child(guest)
	guest.join(Code.write("127.0.0.1",place["port"],(int(place["secret"])+1)%65536))
	await _until(func(): return false,1200)
	_check(not guest.arrived and not host.arrived,"a wrong secret stays outside")
	guest.leave()
	# Orders with a wrong shape, out of turn or for another board.
	guest.join(host.code)
	_check(await _until(func(): return guest.arrived),"the right one enters")
	var before: Dictionary = host._state
	for order in [null,{},{"kind":"end_turn"},{"kind":"move","unit":"A","cell":[1,2]},{"kind":"attack","unit":"A"},{"kind":"end_turn","x":1}]:
		guest._link.send({"t":"order","rev":guest._revision,"order":order})
	guest._link.send({"t":"order","rev":99,"order":{"kind":"end_turn"}})
	await _until(func(): return false,500)
	_check(host._state == before and host.connected,"bad orders change nothing")
	# Garbage instead of messages.
	var noise := StreamPeerTCP.new()
	noise.connect_to_host("127.0.0.1",place["port"])
	await _until(func(): noise.poll(); return noise.get_status() == StreamPeerTCP.STATUS_CONNECTED,1000)
	noise.put_data("GET / HTTP/1.1\r\n\r\n".to_utf8_buffer())
	await _until(func(): return false,300)
	_check(host.connected and host._strangers.is_empty(),"noise is dropped")
	guest.leave()
	host.leave()
	for node in [board,host,guest]:
		node.free()