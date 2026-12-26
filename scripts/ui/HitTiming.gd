extends RefCounted

# One clock for what the player sees and hears when a unit is hit. The shot
# leaves at 0; the impact comes a moment later, so its sound and its reaction
# are never buried under the shot itself. Presentation only.
const SHOT_TO_IMPACT := 0.30
const BY_ATTACKER := {"missile_boat":0.40, "submarine":0.40, "mlrs":0.38,
	"fighter":0.30, "corvette":0.30, "bomber":0.55}
# The defender answers after its own reaction has been seen.
const COUNTER_AFTER := 0.65
# Louder than the shot's tail; the mixer still caps every voice.
const IMPACT_GAIN := {"explosion_heavy":-8.0, "explosion_light":-7.0}
const IMPACT_GAIN_DEFAULT := -6.0
# One late frame (the scene is rebuilt after each order) must not swallow the
# time between the shot and the impact.
const MAX_STEP := 0.05

static func impact_at(attacker_role: String) -> float:
	return float(BY_ATTACKER.get(attacker_role, SHOT_TO_IMPACT))

static func impact_gain(cue: String) -> float:
	return float(IMPACT_GAIN.get(cue, IMPACT_GAIN_DEFAULT))
