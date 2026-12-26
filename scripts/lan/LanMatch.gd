extends Node

# People on phones that share a Wi-Fi or a hotspot: a duel, teams or everybody
# against everybody, up to eight. The phone that creates the match keeps the
# real battle and applies the rules to all; the others receive what their
# command may see, already seated as side 0. The computer of the first phone
# plays the commands without a person. No accounts, no server and no cost.
signal joined # Guest: seated for the first time. "view" holds the board.
signal rival_arrived # Host: the battle begins, with whoever has come.
signal resolved(order: Dictionary, result: Dictionary) # Guest: own order.
signal refreshed(state: Dictionary) # Guest: whole board after a cut.
signal status_changed
signal finished(reason: String)

const Code = preload("res://scripts/lan/LanCode.gd")
const Link = preload("res://scripts/lan/LanLink.gd")
const View = preload("res://scripts/lan/LanView.gd")
const Orders = preload("res://scripts/lan/LanOrders.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Store = preload("res://scripts/core/SaveStore.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const AI = preload("res://scripts/core/BasicAI.gd")
const Commands = preload("res://scripts/core/MatchCommands.gd")
const PROTOCOL := 3
const ORDER_LIMIT := 4096
const PING_MS := 2000
const SILENCE_MS := 12000 # Building a battle in 3D can keep a phone busy.
const HELLO_MS := 5000
const RETRY_MS := 1500
const ANSWER_MS := 1500 # A local network answers far sooner.
const MOST_WRONG := 20 # Wrong codes before the door closes for a while.
const DOOR_MS := 30000
# Android may close the game of the phone that keeps the battle. It is saved
# after every order, apart from the person's own matches, with its door: at
# the same address the code is the same and the rival comes back alone.
const BATTLE := "user://tarvoka_wifi_batalla_v1.json"
const DOOR := "user://tarvoka_wifi_puerta_v1.json"
const LAST_CODE := "user://tarvoka_wifi_codigo_v1.txt"
# A random name for this phone, so that it finds its own seat when it returns.
const PHONE := "user://tarvoka_wifi_telefono_v1.txt"

var hosting := false
var code := ""
var networks: Array = [] # Addresses of this phone, the likeliest first.
var view: Dictionary = {}
var connected := false
var arrived := false
var rival_left := false
var _server: TCPServer
var _secret := -1
var _place: Dictionary = {}
var _link: RefCounted # Guest: the way to the phone that keeps the battle.
# Host: the others. {"phone","command" (-1 in a duel),"link","heard","ping"};
# without a link that person is away and their seat waits for them.
var _phones: Array = []
var phone := ""
var command := -1 # Seat of this phone in a match of several commands.
# Who plays each command: {"side","nation","who","level"}, with "who" one of
# "host", "phone", "away" and "ai", and "level" how well the computer plays the
# seats that nobody takes. Empty in a duel.
var seats: Array = []
var _was_missed := ""
var _computer_left := 0 # Orders the computer may still give in this turn.
# The host's screen must not stop while the computer thinks its next order.
var computer_in_background := false
var _thinking: Thread = null
var _thought_about: Array = [] # What the battle was like when it began to think.
var _ai_options := {"memory":{}}
var _strangers: Array = [] # Connections that have not said the code yet.
var _state: Dictionary = {} # Host: the battle as last published.
var _revision := 0
var _steps: Array = [] # What the rival did and this phone has not shown yet.
var _asked: Dictionary = {}
var _answer: Variant = null
var _listening := false
var while_waiting := Callable() # Tests keep the other phone alive here.
var _last_heard := 0
var _last_ping := 0
var _next_try := 0
var _wrong := 0
var _door_until := 0
var _unfinished := false # A saved battle whose rival has not come back yet.

func _init() -> void:
	name = "PartidaWifi"
	process_mode = Node.PROCESS_MODE_ALWAYS
	phone = FileAccess.get_file_as_string(PHONE) if FileAccess.file_exists(PHONE) else ""
	if not _phone_name(phone):
		phone = Crypto.new().generate_random_bytes(8).hex_encode()
		_write(PHONE,phone)

static func _phone_name(value: Variant) -> bool:
	return value is String and value.length() == 16 and value.is_valid_hex_number()

# Whoever has nobody plays at the level of the room, on both sides.
func _computer_options() -> Dictionary:
	_ai_options["ai_level"] = str(_state.get("ai_level",""))
	return _ai_options

# --- opening and closing -------------------------------------------------

func host(state: Dictionary, address: String = "") -> bool:
	return _open(state,address,-1,Crypto.new().generate_random_bytes(2).decode_u16(0))

# The battle that this phone was keeping when the game was closed, or {}.
static func unfinished() -> Dictionary:
	if not FileAccess.file_exists(DOOR):
		return {}
	var door: Variant = JSON.parse_string(FileAccess.get_file_as_string(DOOR))
	if not door is Dictionary or not door.get("port") is float or not door.get("secret") is float \
			or int(door["port"]) not in Code.PORTS or int(door["secret"]) not in range(65536):
		return {}
	var state: Dictionary = Store.load(BATTLE)
	if state.is_empty() or int(state.get("winner",-1)) != -1:
		return {}
	var phones: Array = []
	var several: bool = Commands.present(state.get("economy"))
	for entry in door.get("phones",[]) if door.get("phones",[]) is Array else []:
		if entry is Dictionary and _phone_name(entry.get("phone")) and entry.get("command") is float and several and int(entry["command"]) in range(1,Commands.count(state["economy"])):
			phones.append(_seat_for(entry["phone"],int(entry["command"])))
	return {"state":state,"port":int(door["port"]),"secret":int(door["secret"]),"phones":phones}

static func _seat_for(name_: String, command_: int) -> Dictionary:
	return {"phone":name_,"command":command_,"link":null,"heard":0,"ping":0}

func resume(kept: Dictionary, address: String = "") -> bool:
	if not _open(kept["state"],address,kept["port"],kept["secret"]):
		return false
	_unfinished = true
	_phones = kept.get("phones",[]).duplicate(true)
	_seats_changed()
	return true

static func forget() -> void:
	for path in [DOOR,BATTLE,BATTLE+".bak"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

static func last_code() -> String:
	return FileAccess.get_file_as_string(LAST_CODE) if FileAccess.file_exists(LAST_CODE) else ""

static func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path,FileAccess.WRITE)
	if file != null:
		file.store_string(text)

func _keep() -> void:
	if int(_state.get("winner",-1)) != -1:
		forget()
	elif Store.save(_state,BATTLE,_revision > 1 or _unfinished):
		_write(DOOR,JSON.stringify({"port":Code.read(code)["port"],"secret":_secret,
			"phones":_phones.filter(func(p): return p["command"] >= 0).map(func(p): return {"phone":p["phone"],"command":p["command"]})}))

func _open(state: Dictionary, address: String, usual_port: int, secret: int) -> bool:
	leave()
	networks = Code.addresses() if address.is_empty() else [address]
	if networks.is_empty():
		return false
	address = networks[0]
	var ports: Array = Code.PORTS.duplicate()
	if usual_port in ports:
		ports.erase(usual_port)
		ports.push_front(usual_port)
	for port in ports:
		_server = TCPServer.new()
		if _server.listen(port,"*") == OK:
			_secret = secret
			code = Code.write(address,port,_secret)
			hosting = not code.is_empty()
			break
	if not hosting:
		_server = null
		return false
	_state = state
	_revision = 1
	command = 0 if teams() else -1
	_seats_changed()
	return true

# The same open door, reached through another network of this phone.
func next_network() -> void:
	networks.append(networks.pop_front())
	code = Code.write(networks[0],Code.read(code)["port"],_secret)

func join(text: String) -> bool:
	leave()
	_place = Code.read(text)
	if _place.is_empty():
		return false
	code = text
	_secret = _place["secret"]
	_write(LAST_CODE,text)
	_dial()
	return true

func leave() -> void:
	# Leaving on purpose ends the battle; giving up the wait for a rival who
	# has not come (back) does not touch what was saved.
	if hosting and arrived:
		forget()
	elif arrived and FileAccess.file_exists(LAST_CODE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(LAST_CODE))
	_unfinished = false
	for link in _phones.map(func(p): return p["link"])+[_link]:
		if link != null:
			link.send({"t":"leave"})
			link.poll()
			link.close()
	_phones.clear()
	seats = []
	command = -1
	for stranger in _strangers:
		stranger["link"].close()
	_strangers.clear()
	if _server != null:
		_server.stop()
	_server = null
	_link = null
	_place = {}
	_secret = -1
	code = ""
	hosting = false
	connected = false
	arrived = false
	rival_left = false
	_steps.clear()
	_asked.clear()
	_thought()
	_state = {}
	view = {}

func active() -> bool:
	return _secret >= 0

# --- several commands ----------------------------------------------------

func teams() -> bool:
	return Commands.present(_state.get("economy")) if hosting else not seats.is_empty()

func _on_duty() -> int:
	return Commands.active(_state["economy"])

func _phone_of(seat: int) -> Dictionary:
	for entry in _phones:
		if entry["command"] == seat:
			return entry
	return {}

# Host: works out who sits where and tells everybody.
func _seats_changed() -> void:
	seats = []
	if teams():
		var board: Dictionary = View.dealt(_state,0)
		var data: Dictionary = board["economy"][Commands.FIELD]
		for i in range(data["sides"].size()):
			var entry := _phone_of(i)
			var who := "host" if i == 0 else ("ai" if entry.is_empty() else ("away" if entry["link"] == null else "phone"))
			seats.append({"side":Commands.edges(board["economy"])[i],"nation":data[Commands.NATIONS][i],"who":who,"level":str(_state.get("ai_level","")),"free":data.has(Commands.FREE),"covered":arrived and not Commands.human(_state["economy"],i),"out":not Commands.fighting(_state["units"],i)})
		for entry in _phones:
			if entry["link"] != null:
				entry["link"].send({"t":"seats","command":entry["command"],"seats":seats})
	status_changed.emit()

# Another place at the table, before the battle begins.
func choose(seat: int) -> void:
	if not hosting and _link != null and not arrived:
		_link.send({"t":"seat","command":seat})

# Host: the battle begins, or goes on, with the people who are here. The
# computer plays the rest.
func begin() -> void:
	if not hosting or arrived or not teams():
		return
	arrived = true
	connected = true
	var people: Array = _state["economy"][Commands.FIELD]["human"]
	for i in range(people.size()):
		var was: bool = people[i] or not _unfinished
		people[i] = i == 0 or (not _phone_of(i).is_empty() and (was or Commands.fighting(_state["units"],i)))
	_deal_for_viewer()
	_count_for_computer()
	_keep()
	_unfinished = false
	_seats_changed()
	for entry in _phones:
		_welcome(entry)
	refreshed.emit(host_view())
	rival_arrived.emit()

# Host: the computer takes over from whoever is away, until they return.
func relieve() -> void:
	if not hosting or not arrived:
		return
	for entry in _phones:
		if entry["link"] == null:
			_state["economy"][Commands.FIELD]["human"][entry["command"]] = false
	_deal_for_viewer()
	_seats_changed()

# Nation of the person everybody is waiting for, or "".
func missed() -> String:
	if not arrived or not teams():
		return ""
	var seat: int = _on_duty() if hosting else Commands.active(view.get("economy"))
	if seat < 0 or seat >= seats.size() or seats[seat]["who"] != "away" or (hosting and _computer_on_duty()):
		return ""
	return seats[seat]["nation"]

# Everybody alone: between orders the real battle is kept as its viewer has
# it, and who that is depends on which commands have a person.
func _deal_for_viewer() -> void:
	if Commands.everyone_alone(_state["economy"]):
		Session.come_home_owned(_state)

func host_view() -> Dictionary:
	return View.dealt(_state,0) if teams() else _state

func _computer_on_duty() -> bool:
	return hosting and arrived and teams() and int(_state["winner"]) == -1 and Commands.computer_turn(_state)

func _count_for_computer() -> void:
	_computer_left = _state["units"].size()*2+_state["economy"]["sites"].size()+4

# --- state for the person ------------------------------------------------

func status() -> String:
	if rival_left:
		return "Quien creó la partida ha salido." if teams() else "El rival ha salido de la partida."
	if not arrived and teams():
		if not hosting:
			return "Toca un puesto libre para cambiar. La batalla empieza cuando lo diga quien la creó."
		var here: int = _phones.filter(func(p): return p["link"] != null).size()
		var count := "Nadie más ha entrado todavía" if here == 0 else ("Ha entrado 1 teléfono" if here == 1 else "Han entrado %d teléfonos" % here)
		return count+(". Tu partida sigue donde estaba." if _unfinished else (". Todos los puestos están ocupados." if here >= seats.size()-1 else ". La IA jugará los puestos libres."))
	if not arrived:
		if _unfinished:
			return "Tu duelo sigue donde estaba. Esperando a que vuelva el rival…"
		return "Esperando al otro teléfono…" if hosting else "Buscando la partida…"
	if not connected:
		return "Conexión perdida. Reintentando…"
	if not missed().is_empty():
		return "Esperando a que vuelva %s…" % View.Identity.Style.faction_info(View.Identity.index_for(missed())).get("name","")
	return "Conectado"

# --- what the board uses -------------------------------------------------

# An order of the person holding this phone. The guest waits a moment for the
# answer, so the board animates it like any other; if the other phone is busy
# the answer comes later through "resolved".
func carry(state: Dictionary, order: Dictionary) -> Dictionary:
	if not hosting:
		if not connected or not _asked.is_empty():
			return {"valid":false,"state":state}
		_asked = order
		_link.send({"t":"order","rev":_revision,"order":order})
		_answer = null
		_listening = true
		var limit := Time.get_ticks_msec()+ANSWER_MS
		while _answer == null and _link != null and Time.get_ticks_msec() < limit:
			if while_waiting.is_valid():
				while_waiting.call()
			tick(Time.get_ticks_msec())
			OS.delay_msec(2)
		_listening = false
		if _answer != null:
			return _answer
		return {"valid":false,"pending":not _asked.is_empty(),"state":state}
	if teams():
		if _on_duty() != command or _computer_on_duty():
			return {"valid":false,"state":state}
		state = _state
	var result: Dictionary = Orders.apply(state,order)
	if result.get("valid",false):
		_publish(state,order,result)
	if teams():
		result["state"] = host_view()
	return result

func awaiting() -> bool:
	return not _asked.is_empty()

# Has the rival done something that is still to be shown?
func has_step() -> bool:
	return not _steps.is_empty() or (_computer_on_duty() and _computer_ready())

# True when asking for its next order will not stop the screen.
func _computer_ready() -> bool:
	if not computer_in_background or _computer_left <= 0:
		return _thinking == null or not _thinking.is_alive()
	if _thinking == null:
		_thinking = Thread.new()
		_thought_about = _battle_now()
		if _thinking.start(AI.step.bind(_state.duplicate(true),_computer_options())) != OK:
			_thinking = null
			return true
	return not _thinking.is_alive()

func _battle_now() -> Array:
	return [_revision,_state["economy"][Commands.FIELD]["human"].duplicate()]

# What it thought, or {} if nothing or if the battle is another one now.
func _thought() -> Dictionary:
	if _thinking == null:
		return {}
	var result: Dictionary = _thinking.wait_to_finish()
	_thinking = null
	return result if not _state.is_empty() and teams() and _thought_about == _battle_now() else {}

# Next action of the rival. An invalid one means their turn is over.
func step(state: Dictionary) -> Dictionary:
	if _steps.is_empty() and _computer_on_duty():
		return _computer_step(state)
	if _steps.is_empty() or _steps[0]["t"] == "turn":
		return {"valid":false,"state":state}
	var message: Dictionary = _steps.pop_front()
	var result: Dictionary = message["facts"]
	result["valid"] = true
	result["state"] = message["state"]
	return result

# One order of the computer, shown here and told to the other phones.
func _computer_step(state: Dictionary) -> Dictionary:
	_computer_left -= 1
	var result: Dictionary = _thought()
	if _computer_left < 0:
		result = {"valid":false}
	elif result.is_empty():
		result = AI.step(_state,_computer_options())
	if not result.get("valid",false):
		return {"valid":false,"state":state}
	var kind: String = result.get("action","")
	var order := {"kind":"purchase" if kind == "produce" else kind,"unit":result.get("unit_id",result.get("attacker_id","")),"target":result.get("defender_id",result.get("passenger_id",""))}
	_publish(_state,order,result)
	result["state"] = host_view()
	return result

# The rival has finished: the board passes the turn to this phone.
func close_turn(state: Dictionary) -> Dictionary:
	if _steps.is_empty() and _computer_on_duty():
		var order := {"kind":"end_turn"}
		var result: Dictionary = Session.end_turn(_state)
		if result.get("valid",false):
			_publish(_state,order,result)
			result["state"] = host_view()
		return result
	var message: Dictionary = _steps.pop_front() if not _steps.is_empty() else {}
	return {"valid":true,"state":message["state"]} if message.get("t") == "turn" else {"valid":false,"state":state}

func _exit_tree() -> void:
	if _thinking != null:
		_thinking.wait_to_finish()
		_thinking = null

# --- traffic -------------------------------------------------------------

func _process(_delta: float) -> void:
	tick(Time.get_ticks_msec())

func tick(now: int) -> void:
	if not active():
		return
	if missed() != _was_missed:
		_was_missed = missed()
		status_changed.emit()
	if hosting:
		_answer_the_door(now)
		for entry in _phones.duplicate():
			_listen(entry,now)
		return
	if _link == null and now >= _next_try and not rival_left:
		_dial()
	if _link == null:
		return
	for message in _link.poll():
		_last_heard = now
		_from_host(message)
		if _link == null:
			return
	if _link.broken or now-_last_heard > SILENCE_MS:
		_drop(now)
		return
	if _link.open() and now-_last_ping > PING_MS:
		_last_ping = now
		_link.send({"t":"ping"})

func _listen(entry: Dictionary, now: int) -> void:
	if entry["link"] == null:
		return
	for message in entry["link"].poll():
		entry["heard"] = now
		_from_guest(entry,message)
		if entry["link"] == null:
			return
	if entry["link"].broken or now-entry["heard"] > SILENCE_MS:
		_away(entry)
	elif entry["link"].open() and now-entry["ping"] > PING_MS:
		entry["ping"] = now
		entry["link"].send({"t":"ping"})

# The connection of a guest is gone; their seat waits once the battle is on.
func _away(entry: Dictionary) -> void:
	entry["link"].close()
	entry["link"] = null
	if teams():
		if not arrived and not _unfinished:
			_phones.erase(entry)
	else:
		connected = false
	_seats_changed()

func _dial() -> void:
	var peer := StreamPeerTCP.new()
	_last_heard = Time.get_ticks_msec()
	_next_try = _last_heard+RETRY_MS
	if peer.connect_to_host(_place["address"],_place["port"]) != OK:
		return
	_link = Link.new(peer)
	_link.send({"t":"hello","protocol":PROTOCOL,"game":_game(),"secret":_secret,"phone":phone})

# Two versions with other units, prices or damage cannot share a battle.
static func _game() -> String:
	return JSON.stringify([Roles.PROFILES,Roles.Arsenal.PROFILES,Economy.COSTS,Session.Progression.UNLOCKS,Session.Progression.PRICES]).md5_text()

func _drop(now: int) -> void:
	_link.close()
	_link = null
	_next_try = now+RETRY_MS
	_asked.clear()
	if connected:
		connected = false
		status_changed.emit()

func _answer_the_door(now: int) -> void:
	while _server.is_connection_available():
		var peer := _server.take_connection()
		if now < _door_until or _strangers.size() >= Commands.MAX_COMMANDS:
			peer.disconnect_from_host()
			continue
		_strangers.append({"link":Link.new(peer,ORDER_LIMIT),"until":now+HELLO_MS})
	for i in range(_strangers.size()-1,-1,-1):
		var link: RefCounted = _strangers[i]["link"]
		var messages: Array = link.poll()
		if messages.is_empty():
			if link.broken or now > _strangers[i]["until"]:
				link.close()
				_strangers.remove_at(i)
			continue
		_strangers.remove_at(i)
		var hello: Dictionary = messages[0]
		if hello.get("t") != "hello" or not hello.get("secret") is int or hello["secret"] != _secret:
			_wrong += 1
			if _wrong >= MOST_WRONG:
				_wrong = 0
				_door_until = now+DOOR_MS
			link.close()
			continue
		if hello.get("protocol") != PROTOCOL or hello.get("game") != _game() or not _phone_name(hello.get("phone")):
			link.send({"t":"other_version"})
			link.poll()
			continue
		var entry := _find_seat(hello["phone"])
		if entry.is_empty():
			link.send({"t":"full"})
			link.poll()
			continue
		if entry["link"] != null:
			entry["link"].close()
		entry["link"] = link
		entry["heard"] = now
		if teams():
			if arrived:
				# Back at their seat, unless their army is no more.
				if Commands.fighting(_state["units"],entry["command"]):
					_state["economy"][Commands.FIELD]["human"][entry["command"]] = true
					_deal_for_viewer()
				_keep()
				_welcome(entry)
			_seats_changed()
			continue
		connected = true
		rival_left = false
		_welcome(entry)
		if not arrived:
			arrived = true
			_keep()
			rival_arrived.emit()
		status_changed.emit()

func _welcome(entry: Dictionary) -> void:
	if entry["link"] != null:
		entry["link"].send({"t":"welcome","rev":_revision,"state":View.guest_state(_state,entry["command"])})

# The place of a phone that comes in: its own, or one nobody is using.
func _find_seat(name_: String) -> Dictionary:
	for entry in _phones:
		if entry["phone"] == name_:
			return entry
	var seat := -1
	if teams():
		for i in range(1,seats.size()):
			if seats[i]["who"] == "ai" and not seats[i]["out"]:
				seat = i
				break
		if seat < 0:
			return {}
	elif not _phones.is_empty():
		if _phones[0]["link"] != null:
			return {}
		_phones.clear() # The rival of the duel is back on another phone.
	var fresh := _seat_for(name_,seat)
	_phones.append(fresh)
	return fresh

func _from_guest(entry: Dictionary, message: Dictionary) -> void:
	match message.get("t"):
		"order":
			# Resolved now on the real battle; this phone shows it in turn.
			var order: Variant = message.get("order")
			var theirs: bool = arrived and (_on_duty() == entry["command"] and not _computer_on_duty() if teams() else int(_state["faction"]) == View.GUEST)
			if message.get("rev") is int and message["rev"] == _revision and theirs \
					and int(_state["winner"]) == -1 and Orders.valid(order):
				var result: Dictionary = Orders.apply(_state,order)
				if result.get("valid",false):
					var facts: Dictionary = Orders.shown(order,result)
					_publish(_state,order,result,entry)
					_steps.append({"t":"turn" if order["kind"] == "end_turn" else "step","facts":facts,"state":host_view()})
					return
			entry["link"].send({"t":"refused","rev":_revision,"state":View.guest_state(_state,entry["command"])})
		"seat":
			var seat: Variant = message.get("command")
			if teams() and not arrived and not _unfinished and seat is int and seat in range(1,seats.size()) and seats[seat]["who"] == "ai":
				entry["command"] = seat
				_seats_changed()
		"leave":
			if not teams():
				_rival_gone()
				return
			entry["link"].close()
			entry["link"] = null
			_phones.erase(entry)
			if arrived:
				_state["economy"][Commands.FIELD]["human"][entry["command"]] = false
				_deal_for_viewer()
				_keep()
			_seats_changed()

# Every order names the board it was given on, so none is played twice.
# "author": the entry of the guest that gave it; empty for this phone and for
# the computer.
func _publish(before: Dictionary, order: Dictionary, result: Dictionary, author: Dictionary = {}) -> void:
	_state = result["state"]
	_revision += 1
	var kind := "turn" if order["kind"] == "end_turn" else "step"
	if kind == "turn" and teams():
		_count_for_computer()
	for entry in _phones:
		if entry["link"] == null:
			continue
		var seat: int = entry["command"]
		var now: Dictionary = View.dealt(_state,seat)
		if seat >= 0 and Commands.everyone_alone(_state["economy"]) and now.has("explored") and Commands.focus(_state["economy"]) != seat:
			# What this person sees while others play is remembered for them.
			_state["economy"][Commands.FIELD][Commands.MEMORY][seat] = Commands.memory_of(now)
		var own: bool = not author.is_empty() and author["command"] == seat
		var facts: Dictionary = View.own_facts(result) if own else ({} if kind == "turn" else View.facts(View.dealt(before,seat) if teams() and Commands.everyone_alone(before["economy"]) else before,order,result,now,seat))
		entry["link"].send({"t":kind,"own":own,"rev":_revision,"facts":facts,"state":View.filtered(now,seat)})
	_keep()

func _from_host(message: Dictionary) -> void:
	match message.get("t"):
		"seats":
			command = message["command"]
			seats = message["seats"]
			connected = true
			status_changed.emit()
		"full":
			_end("Esa partida ya no tiene puestos libres.")
		"welcome":
			_revision = message["rev"]
			_steps.clear()
			_asked.clear()
			view = message["state"]
			connected = true
			if arrived:
				refreshed.emit(view)
			else:
				arrived = true
				joined.emit()
			status_changed.emit()
		"step","turn":
			_revision = message["rev"]
			view = message["state"]
			if message["own"]:
				var order := _asked
				_asked = {}
				var result: Dictionary = message["facts"]
				result["valid"] = true
				result["state"] = message["state"]
				_reply(order,result)
			else:
				_steps.append(message)
		"refused":
			_revision = message["rev"]
			var order := _asked
			_asked = {}
			_reply(order,{"valid":false,"refused":true,"state":message["state"]})
		"other_version":
			_end("Todos los teléfonos necesitan la misma versión de TARVOKA.")
		"leave":
			_rival_gone()

func _reply(order: Dictionary, result: Dictionary) -> void:
	if _listening:
		_answer = result
	else:
		resolved.emit(order,result)

func _rival_gone() -> void:
	rival_left = true
	connected = false
	if hosting:
		_phones[0]["link"].close()
		_phones[0]["link"] = null
	else:
		_link.close()
		_link = null
	status_changed.emit()

func _end(reason: String) -> void:
	leave()
	finished.emit(reason)