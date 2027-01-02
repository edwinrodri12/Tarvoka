extends RefCounted
# The one name of each building on every screen of the game.

const NAMES := {
    "headquarters":"Cuartel general",
    "city":"Ciudad",
    "factory":"Cuartel",
    "armor_plant":"Taller de Blindados",
    "artillery_depot":"Depósito de artillería",
    "drone_center":"Centro de drones",
    "airbase":"Base aérea",
    "shipyard":"Astillero"
}

static func of(kind: String, fallback := "Instalación") -> String:
    return str(NAMES.get(kind,fallback))
