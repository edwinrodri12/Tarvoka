extends RefCounted

# When each step of a round is shown. Moves follow each other closely and
# overlap; nobody fires while somebody is still on the way, and the tile where
# a unit may have fallen is not entered before it has been seen falling. A
# step carries how long it still waits as a negative "elapsed".
const STAGGER := 0.14
const AFTER_SHOT := 0.75
const AFTER_ANSWER := 1.25 # The defender fires back.
const CLEAR_TILE := 0.35
# The longest walk: of a unit of the player, and of each one in a rival round.
const PACE := 1.6
const RIVAL_PACE := 0.8

var _move := 0.0 # The earliest that the next one may set off,
var _shot := 0.0 # that it may fire,
var _still := 0.0 # and when the last of those on the way arrives.

static func walk(tiles: int, own: bool) -> float:
	return minf(0.26+0.06*(tiles-1) if tiles <= 2 else 0.16*tiles,PACE if own else RIVAL_PACE)

func move(cue: Dictionary) -> void:
	cue["elapsed"] = -_move
	_still = maxf(_still,_move+float(cue["duration"]))
	_move += STAGGER

func shot(effect: Dictionary) -> void:
	var at: float = maxf(_shot,_still)
	effect["elapsed"] = -at
	_shot = at+(AFTER_ANSWER if int(effect.get("counter_damage",0)) > 0 else AFTER_SHOT)
	_move = maxf(_move,at+CLEAR_TILE)

# When everything told so far has been seen.
func rest() -> float:
	return maxf(_still,_shot)

# Nobody else begins before then: a leader's card is being read, or somebody
# is getting into the transport that leaves next.
func hold(until: float) -> void:
	_move = maxf(_move,until)
	_shot = maxf(_shot,until)
