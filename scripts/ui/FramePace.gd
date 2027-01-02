extends RefCounted

# How many times a second the phone draws. Without a limit a screen of 120 Hz
# draws the whole 3D map 120 times a second, also while somebody only thinks:
# battery, heat and, once the phone is hot, a slower game.
#
# - Always: 60 a second, or the next exact part of what the screen does, so
#   that no frame stays longer than another (120 -> 60, 90 -> 90, 144 -> 72).
# - In a battle where nothing happens and nobody has touched the screen for a
#   few seconds: 30. The first touch or the first order gives all of it back.
#
# Only on phones. The battle views say at every frame whether they are calm;
# whoever shows something that moves over them calls stir().
const SMOOTH := 60.0
const CALM := 30.0
const PATIENCE_MS := 4000

# For the tests and the measures: a screen of that many Hz, also on a computer.
static var pretend := 0.0
static var _stirred := 0

static func works() -> bool:
	return pretend > 0.0 or OS.has_feature("mobile")

static func screen_rate() -> float:
	var rate: float = pretend if pretend > 0.0 else DisplayServer.screen_get_refresh_rate()
	return rate if rate >= 30.0 else 60.0 # Some phones do not say.

# An exact part of the rate of the screen, never below what is asked for. Zero
# is no limit: that of the screen itself.
static func limit(rate: float, wanted: float) -> int:
	var part: int = maxi(1,int((rate+1.0)/wanted))
	return 0 if part == 1 else roundi(rate/part)

static func begin() -> void:
	stir()
	_allow(SMOOTH)

static func stir() -> void:
	_stirred = Time.get_ticks_msec()

static func step(calm: bool) -> void:
	if not works():
		return
	if not calm or Input.is_anything_pressed():
		stir()
	_allow(CALM if Time.get_ticks_msec()-_stirred > PATIENCE_MS else SMOOTH)

static func _allow(wanted: float) -> void:
	if not works():
		return
	var most: int = limit(screen_rate(),wanted)
	if Engine.max_fps != most:
		Engine.max_fps = most