extends SceneTree
# Intentionally executed on a clean checkout BEFORE editor import.
# Preloaded nested classes must not depend on global script-class caches.
const Terrain=preload("res://scripts/ui/BattleTerrain3D.gd")
const View=preload("res://scripts/ui/Battle3DMapView.gd")
const Main=preload("res://scripts/ui/Main.gd")

func _initialize() -> void:
    var scripts:Array[Script]=[Terrain,View,Main]
    for script in scripts:
        if script==null or not script.can_instantiate():
            push_error("A08 cold load: production script could not instantiate")
            quit(1)
            return
    var actions:=Terrain.BomberActions.new()
    if not is_equal_approx(actions.cell_span,0.0):
        push_error("A08 cold load: unconfigured controller must reject movement")
        actions.free()
        quit(1)
        return
    actions.free()
    print("PASS A08 COLD LOAD: Main, 3D map and nested bomber controller")
    quit(0)
