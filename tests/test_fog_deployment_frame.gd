extends SceneTree

const View = preload("res://scripts/ui/Battle3DMapView.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Terrain = preload("res://scripts/ui/BattleTerrain3D.gd")

func _initialize() -> void:
    var checks := 0
    for grid in [Vector2i(24,18), Vector2i(40,30)]:
        var state := {"opening":{"starter":0,"used":0,"limit":3},"fog_enabled":true,"units":Roles.modern_armies(true)}
        for unit in state.units:
            unit.pos = Vector2i(Scenarios.scale_x(unit.pos.x,grid),Scenarios.scale_y(unit.pos.y,grid))
        var snapshot := state.duplicate(true)
        for viewer in [0,1]:
            var public_state := state.duplicate(true)
            public_state.units = public_state.units.filter(func(u): return u.faction == viewer)
            public_state.units.reverse()
            for extent in [Vector2(960,720), Vector2(960,540), Vector2(780,360), Vector2(1600,720)]:
                var frame := View.deployment_frame(state,viewer,grid,extent)
                assert(not frame.is_empty() and frame.zoom < View.overview_size(grid,extent))
                var projection := View.deployment_frame(public_state,viewer,grid,extent)
                assert(frame.focus.is_equal_approx(projection.focus) and is_equal_approx(frame.zoom,projection.zoom))
                assert(frame.focus.is_finite() and is_equal_approx(frame.focus.y, View.GROUND_Y))
                for unit in public_state.units:
                    var delta:Vector3 = Terrain.world_at(unit.pos) - frame.focus
                    var x:float = 0.5 + (delta.x-delta.z)*cos(View.DEFAULT_YAW)*extent.y/(extent.x*frame.zoom)
                    var y:float = 0.5 + (delta.x+delta.z)*cos(View.DEFAULT_YAW)*sin(View.ELEVATION)/frame.zoom
                    assert(x>0.17 and x<0.83 and y>0.31 and y<0.81)
                    checks += 1
        assert(state == snapshot)
        assert(View.deployment_frame(state,2,grid,Vector2.ZERO).is_empty())
        assert(View.deployment_frame(state,0,Vector2i(10,8),Vector2.ZERO).is_empty())
        state.fog_enabled = false
        assert(View.deployment_frame(state,0,grid,Vector2.ZERO).is_empty())
        state.fog_enabled = true
        state.erase("opening")
        assert(View.deployment_frame(state,0,grid,Vector2.ZERO).is_empty())
    print("PASS deployment frame: ",checks," friendly centers, both sides, four ratios, 24x18 and 40x30, hidden roster parity")
    quit()
