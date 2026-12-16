extends SceneTree

const Catalog = preload("res://scripts/ui/SkirmishMapCatalog.gd")
const MapCode = preload("res://scripts/ui/SkirmishMapCode.gd")
const Preview = preload("res://scripts/ui/BattlefieldPreview.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Relays = preload("res://scripts/core/RelayControl.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Codec = preload("res://scripts/core/SaveCodec.gd")

func _reachable(terrain: Array, start: Vector2i, domain: String) -> Dictionary:
    var dims := Rules.map_size(terrain)
    var queue: Array[Vector2i] = [start]
    var visited := {start:0}
    var i := 0
    while i < queue.size():
        var pos: Vector2i = queue[i]
        i += 1
        for direction in Rules.DIRECTIONS:
            var next: Vector2i = pos + direction
            if next.x < 0 or next.y < 0 or next.x >= dims.x or next.y >= dims.y or visited.has(next):
                continue
            if Rules.movement_cost_for(terrain[next.y][next.x],domain) <= 0:
                continue
            visited[next] = visited[pos] + 1
            queue.append(next)
    return visited

func _initialize() -> void:
    var hashes := {}
    var biomes := {}
    var templates := {}
    var naval_maps := 0
    for index in range(Catalog.MAPS.size()):
        var entry: Dictionary = Catalog.MAPS[index]
        var dims: Vector2i = Preview.SIZES[entry.size]
        var terrain := Scenarios.seeded_terrain(entry.seed,dims)
        assert(Catalog.find_map(entry.seed,entry.size,entry.biome)==index)
        assert(Rules.valid_terrain(terrain))
        var digest := JSON.stringify(terrain).sha256_text()
        assert(not hashes.has(digest))
        hashes[digest] = true
        biomes[entry.biome] = true
        var kind := Scenarios.seeded_template(entry.seed)
        templates[Vector2i(kind,entry.size)] = true
        var code := MapCode.encode(Scenarios.RANDOM_SCENARIO_ID,entry.size,entry.biome,entry.seed)
        assert(MapCode.decode(code)=={"scenario":4,"biome":entry.biome,"size":entry.size,"seed":entry.seed})
        for row in terrain:
            for x in range(int(dims.x/2)):
                assert(row[x]==row[dims.x-1-x])
        var ground := _reachable(terrain,Vector2i(0,Scenarios.scale_y(3,dims)),"ground")
        assert(_reachable(terrain,Vector2i.ZERO,"air").size()==dims.x*dims.y)
        var economy := Economy.create(terrain,true)
        var docks: Array[Vector2i] = []
        assert(Economy.valid(economy,terrain))
        for facility in economy.sites:
            if facility.kind == "shipyard":
                docks.append(facility.pos)
            else:
                assert(ground.has(facility.pos))
        if kind in [2,3]:
            assert(docks.size()==2)
            var water := _reachable(terrain,docks[0],"naval")
            assert(water.size()>2 and water.has(docks[1]))
            naval_maps+=1
        else:
            assert(docks.is_empty())
        for modern in [false,true]:
            var control := Relays.create(terrain,Relays.DEFAULT_TARGET,modern)
            assert(Relays.valid(control,terrain))
            for objective in control.nodes:
                assert(ground.has(objective.pos))
            var units := Roles.modern_armies() if modern else Roles.experimental_armies()
            for unit in units:
                var old: Vector2i = unit.pos
                unit.pos = Vector2i(Scenarios.scale_x(old.x,dims),Scenarios.scale_y(old.y,dims))
                assert(ground.has(unit.pos))
            for side in [0,1]:
                var state := Session.start(units,terrain,side,true,true,true,modern,true)
                state.map_seed=entry.seed
                assert(Codec.decode(Codec.encode(state))==state)
    assert(hashes.size()==24 and templates.size()==12 and biomes.size()==6 and naval_maps==12)
    print("PASS tactical catalogue: 24 distinct mirrored fields, 12 navigable dock pairs, 6 biomes, 96 valid deployments, routes and TV1 round trips")
    quit(0)
