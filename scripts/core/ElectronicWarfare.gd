extends RefCounted

# G15: remote-controlled weapons lose their link near an enemy jammer. They
# may still fly home, but they do not fire until they leave its radius.
const RADIUS := 3
static var LINKED := ["uav_recon","fpv","loitering","ucav","usv"]
const NOTICE := "INTERFERIDO: una unidad de guerra electrónica corta su enlace. No puede atacar hasta alejarse."

# "units" may be only what one side sees: its own drones then carry the mark
# that their owner is entitled to know (Visibility.observed_state).
static func jammed(unit: Dictionary, units: Array) -> bool:
	if unit.get("role","") not in LINKED:
		return false
	if unit.get("jammed",false):
		return true
	for other in units:
		if other is Dictionary and other.get("role","") == "ew" and other.get("faction") != unit.get("faction") and int(other.get("hp",0)) > 0:
			var gap: Vector2i = (other["pos"]-unit["pos"]).abs()
			if gap.x+gap.y <= RADIUS:
				return true
	return false