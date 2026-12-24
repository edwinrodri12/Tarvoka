extends Node

# A duel between two people on two phones that share a Wi-Fi or a hotspot.
# The phone that creates the match keeps the real battle and applies the
# rules to both; the other one receives what its side may see, already
# seated as side 0. No accounts, no server and no cost.
signal joined # Guest: seated for the first time. "view" holds the board.
signal rival_arrived # Host: the other phone is in, for the first time.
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
const PROTOCOL := 1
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
var _link: RefCounted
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
	return {"state":state,"port":int(door["port"]),"secret":int(door["secret"])}

func resume(kept: Dictionary, address: String = "") -> bool:
	if not _open(kept["state"],address,kept["port"],kept["secret"]):
		return false
	_unfinished = true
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
		_write(DOOR,JSON.stringify({"port":Code.read(code)["port"],"secret":_secret}))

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
	status_changed.emit()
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
	if _link != null:
		_link.send({"t":"leave"})
		_link.poll()
		_link.close()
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
	_state = {}
	view = {}

func active() -> bool:
	return _secret >= 0

func status() -> String:
	if rival_left:
		return "El rival ha salido de la partida."
	if not arrived:
		if _unfinished:
			return "Tu duelo sigue donde estaba. Esperando a que vuelva el rival…"
		return "Esperando al otro teléfono…" if hosting else "Buscando la partida…"
	if not connected:
		return "Conexión perdida. Reintentando…"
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
	var result: Dictionary = Orders.apply(state,order)
	if result.get("valid",false):
		_publish(state,order,result,false)
	return result

func awaiting() -> bool:
	return not _asked.is_empty()

# Has the rival done something that is still to be shown?
func has_step() -> bool:
	return not _steps.is_empty()

# Next action of the rival. An invalid one means their turn is over.
func step(state: Dictionary) -> Dictionary:
	if _steps.is_empty() or _steps[0]["t"] == "turn":
		return {"valid":false,"state":state}
	var message: Dictionary = _steps.pop_front()
	var result: Dictionary = message["facts"]
	result["valid"] = true
	result["state"] = message["state"]
	return result

# The rival has finished: the board passes the turn to this phone.
func close_turn(state: Dictionary) -> Dictionary:
	var message: Dictionary = _steps.pop_front() if not _steps.is_empty() else {}
	return {"valid":true,"state":message["state"]} if message.get("t") == "turn" else {"valid":false,"state":state}

# --- traffic -------------------------------------------------------------

func _process(_delta: float) -> void:
	tick(Time.get_ticks_msec())

func tick(now: int) -> void:
	if not active():
		return
	if hosting:
		_answer_the_door(now)
	elif _link == null and now >= _next_try and not rival_left:
		_dial()
	if _link == null:
		return
	for message in _link.poll():
		_last_heard = now
		if hosting:
			_from_guest(message)
		else:
			_from_host(message)
		if _link == null:
			return
	if _link.broken or now-_last_heard > SILENCE_MS:
		_drop(now)
		return
	if _link.open() and now-_last_ping > PING_MS:
		_last_ping = now
		_link.send({"t":"ping"})

func _dial() -> void:
	var peer := StreamPeerTCP.new()
	_last_heard = Time.get_ticks_msec()
	_next_try = _last_heard+RETRY_MS
	if peer.connect_to_host(_place["address"],_place["port"]) != OK:
		return
	peer.set_no_delay(true)
	_link = Link.new(peer)
	_link.send({"t":"hello","protocol":PROTOCOL,"game":_game(),"secret":_secret})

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
		if now < _door_until or _strangers.size() >= 4:
			peer.disconnect_from_host()
			continue
		peer.set_no_delay(true)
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
		if hello.get("protocol") != PROTOCOL or hello.get("game") != _game():
			link.send({"t":"other_version"})
			link.poll()
			continue
		if _link != null:
			_link.close()
		_link = link
		_last_heard = now
		connected = true
		rival_left = false
		_link.send({"t":"welcome","rev":_revision,"state":View.guest_state(_state)})
		if not arrived:
			arrived = true
			_keep()
			rival_arrived.emit()
		status_changed.emit()

func _from_guest(message: Dictionary) -> void:
	match message.get("t"):
		"order":
			# Resolved now on the real battle; this phone shows it in turn.
			var order: Variant = message.get("order")
			if message.get("rev") is int and message["rev"] == _revision and int(_state["faction"]) == View.GUEST \
					and int(_state["winner"]) == -1 and Orders.valid(order):
				var result: Dictionary = Orders.apply(_state,order)
				if result.get("valid",false):
					var facts: Dictionary = Orders.shown(order,result)
					_publish(_state,order,result,true)
					_steps.append({"t":"turn" if order["kind"] == "end_turn" else "step","facts":facts,"state":_state})
					return
			_refuse()
		"leave":
			_rival_gone()

# Every order names the board it was given on, so none is played twice.
func _publish(before: Dictionary, order: Dictionary, result: Dictionary, own: bool) -> void:
	_state = result["state"]
	_revision += 1
	_keep()
	if _link == null:
		return
	var kind := "turn" if order["kind"] == "end_turn" else "step"
	var facts: Dictionary = View.own_facts(result) if own else ({} if kind == "turn" else View.facts(before,order,result))
	_link.send({"t":kind,"own":own,"rev":_revision,"facts":facts,"state":View.guest_state(_state)})

func _refuse() -> void:
	if _link != null:
		_link.send({"t":"refused","rev":_revision,"state":View.guest_state(_state)})

func _from_host(message: Dictionary) -> void:
	match message.get("t"):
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
			_end("Los dos teléfonos necesitan la misma versión de TARVOKA.")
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
	_link.close()
	_link = null
	status_changed.emit()

func _end(reason: String) -> void:
	leave()
	finished.emit(reason)