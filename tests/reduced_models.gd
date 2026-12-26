extends RefCounted
# For the tests of the reduced models. A battle builds them only for the kinds
# that have no ready-made file (scripts/ui/UnitArtShelf.gd) and the buildings
# that have no joined one (scripts/ui/FinishedBuilding3D.gd): what the player
# sees is in test_finished_units.gd and test_finished_buildings.gd.
const Shelf = preload("res://scripts/ui/UnitArtShelf.gd")
const FinishedBuilding = preload("res://scripts/ui/FinishedBuilding3D.gd")

static func units() -> void:
	Shelf.folder = "res://nada/"
	Shelf.clear()

static func buildings() -> void:
	FinishedBuilding.enabled = false

# Back to what the player sees.
static func none() -> void:
	Shelf.folder = Shelf.FOLDER
	Shelf.clear()
	FinishedBuilding.enabled = true
