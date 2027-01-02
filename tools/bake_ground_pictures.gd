extends SceneTree

# Draws once and for all the grain of the grounds, the broken stone and the
# mist: assets/ground/*.res. The battle only reads them; drawing them point by
# point in the phone held up its opening. No window is needed:
#   godot --headless --path . --script res://tools/bake_ground_pictures.gd
# After a change in one of those drawings, bake again:
# tests/test_ground_pictures.gd says which one is old.
const Grain = preload("res://scripts/ui/TerrainSurfaceFinish3D.gd")
const Rock = preload("res://scripts/ui/BattleStudioMountain3D.gd")
const Sight = preload("res://scripts/ui/BattleSight3D.gd")

# Name of the file -> who draws it.
static func pictures() -> Dictionary:
	var all := {"stone":Rock.stone_picture,"mist":Sight.mist_picture}
	for pixels in [Grain.TILE_SIZE,Grain.HIGH_TILE_SIZE]:
		for style in Grain.STYLES:
			all["%s_%d" % [style,pixels]] = Grain.picture.bind(style,pixels)
		for biome in Grain.BIOMES:
			all["biome_%s_%d" % [biome,pixels]] = Grain.biome_picture.bind(biome,pixels)
	return all

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(Grain.FOLDER))
	var all := pictures()
	var bytes := 0
	for name in all:
		var path := "%s/%s.res" % [Grain.FOLDER,name]
		var saved := ResourceSaver.save(ImageTexture.create_from_image(all[name].call()),path,ResourceSaver.FLAG_COMPRESS)
		if saved != OK:
			printerr("NOT SAVED ",path," ",error_string(saved))
			quit(1)
			return
		bytes += FileAccess.get_file_as_bytes(path).size()
	print("BAKED %d ground pictures, %d KB" % [all.size(),bytes/1024])
	quit()