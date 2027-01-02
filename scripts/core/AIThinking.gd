extends RefCounted

# The computer thinks on another thread, so the screen never stops: its whole
# wait, command after command, until a person is on duty or somebody wins.
# Same calls and same order as on the board, hence the same decisions.
#
# Nothing is shared with the game: it starts from a copy of the battle and
# hands over copies. The board takes them one by one with order() and close().
const AI = preload("res://scripts/core/BasicAI.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Commands = preload("res://scripts/core/MatchCommands.gd")

var _thread := Thread.new()
var _lock := Mutex.new()
var _queue: Array = []
var _turns := 0 # Whole turns waiting in the queue.
var _over := false
var _dropped := false

# Actions one command may take in its turn, at most.
static func limit(state: Dictionary) -> int:
	var actions: int = (state.get("units",[]) as Array).size()*2
	if state.has("economy"):
		actions += state["economy"]["sites"].size()
	if Session.Progression.enabled(state.get("economy",{})):
		actions += 4 # Investment, power and up to two renewed attacks.
	return actions

func begin(state: Dictionary) -> bool:
	return _thread.start(_think.bind(state.duplicate(true))) == OK

# Something to take without waiting.
func ready() -> bool:
	_lock.lock()
	var result: bool = _over or not _queue.is_empty()
	_lock.unlock()
	return result

func over() -> bool:
	_lock.lock()
	var result: bool = _over
	_lock.unlock()
	return result

# The whole turn of the command on duty, or all there is.
func turn_ready() -> bool:
	_lock.lock()
	var result: bool = _over or _turns > 0
	_lock.unlock()
	return result

# Next order of the command on duty; not valid when it has no more.
func order() -> Dictionary:
	return _take("order")

# Its end of turn.
func close() -> Dictionary:
	return _take("close")

func _take(kind: String) -> Dictionary:
	var result := {"valid":false}
	_lock.lock()
	if not _queue.is_empty() and _queue[0][0] == kind:
		result = _queue.pop_front()[1]
		_turns -= int(kind == "close")
	_lock.unlock()
	return result

# Nobody wants the answer any more; it stops after the order it is thinking.
func drop() -> void:
	_lock.lock()
	_dropped = true
	_queue.clear()
	_lock.unlock()

func finished() -> bool:
	return not _thread.is_alive()

func wait() -> void:
	if _thread.is_started():
		_thread.wait_to_finish()

# False once dropped.
func _put(kind: String, result: Dictionary) -> bool:
	var copy: Dictionary = result.duplicate(true)
	_lock.lock()
	var wanted: bool = not _dropped
	if wanted:
		_queue.append([kind,copy])
		_turns += int(kind == "close")
	_lock.unlock()
	return wanted

func _think(state: Dictionary) -> void:
	var options := {"memory":{}}
	while int(state.get("winner",-1)) == -1 and Commands.computer_turn(state):
		var left: int = limit(state)
		var wanted := true
		while left > 0 and wanted and int(state.get("winner",-1)) == -1 and Commands.computer_turn(state):
			left -= 1
			var result: Dictionary = AI.step(state,options)
			if not result.get("valid",false):
				break
			wanted = _put("order",result)
			state = result["state"]
		if not wanted or int(state.get("winner",-1)) != -1:
			break
		var closing: Dictionary = Session.end_turn(state)
		if not _put("close",closing) or not closing.get("valid",false):
			break
		state = closing["state"]
	_lock.lock()
	_over = true
	_lock.unlock()