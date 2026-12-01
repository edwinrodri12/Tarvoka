extends SceneTree

const Rules = preload("res://scripts/core/Rules.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Economy = preload("res://scripts/core/UrbanEconomy.gd")
const Relays = preload("res://scripts/core/RelayControl.gd")
const Roles = preload("res://scripts/core/UnitRoles.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Session = preload("res://scripts/core/BattleSession.gd")
const Save = preload("res://scripts/core/SaveCodec.gd")

# Geometry/economy certificate only; not evidence of competitive win rates.
# Use actual gameplay layouts rather than the independent balance-lab sites.
func _mirror(cell: Vector2i,dims: Vector2i) -> Vector2i:
    return Vector2i(dims.x-1-cell.x,cell.y)

func _ground(terrain: Array,cell: Vector2i) -> bool:
    return Rules.inside(cell,terrain) and Rules.movement_cost(str(terrain[cell.y][cell.x])) >= 0

func _edge(graph: Array,u: int,v: int,capacity: int) -> void:
    var forward: Dictionary = graph[u]
    var reverse: Dictionary = graph[v]
    forward[v] = int(forward.get(v,0))+capacity
    if not reverse.has(u):
        reverse[u] = 0

# Split each passable vertex into in/out with unit capacity. Two augmenting
# paths in the residual graph prove two vertex-disjoint traversals between
# opposite borders, unlike counting separated edges on the central line.
func _disjoint_crossings(terrain: Array) -> int:
    var dims: Vector2i = Rules.map_size(terrain)
    var source: int = dims.x*dims.y*2
    var sink: int = source+1
    var graph: Array = []
    for n in range(sink+1):
        graph.append({})
    for y in range(dims.y):
        for x in range(dims.x):
            var cell := Vector2i(x,y)
            if not _ground(terrain,cell):
                continue
            var v: int = (y*dims.x+x)*2
            _edge(graph,v,v+1,1)
            if x == 0:
                _edge(graph,source,v,1)
            if x == dims.x-1:
                _edge(graph,v+1,sink,1)
            for direction in Rules.DIRECTIONS:
                var neighbor: Vector2i = cell+direction
                if _ground(terrain,neighbor):
                    _edge(graph,v+1,(neighbor.y*dims.x+neighbor.x)*2,2)
    var flow := 0
    while flow < 2:
        var parent := PackedInt32Array()
        parent.resize(sink+1)
        parent.fill(-1)
        parent[source] = source
        var queue: Array[int] = [source]
        var cursor := 0
        while cursor < queue.size() and parent[sink] < 0:
            var u: int = queue[cursor]
            cursor += 1
            for v in graph[u]:
                if parent[v] < 0 and int(graph[u][v]) > 0:
                    parent[v] = u
                    queue.append(v)
        if parent[sink] < 0:
            break
        var v: int = sink
        while v != source:
            var u: int = parent[v]
            var forward: Dictionary = graph[u]
            var reverse: Dictionary = graph[v]
            forward[v] = int(forward[v])-1
            reverse[u] = int(reverse.get(u,0))+1
            v = u
        flow += 1
    return flow

func _plain() -> Array:
    var terrain: Array = []
    for y in range(8):
        var row: Array = []
        for x in range(10):
            row.append("plain")
        terrain.append(row)
    return terrain

func _graph_contract() -> void:
    var terrain: Array = _plain()
    assert(_disjoint_crossings(terrain) == 2)
    for y in range(8):
        terrain[y][4] = "water"
    assert(_disjoint_crossings(terrain) == 0)
    terrain[2][4] = "road"
    assert(_disjoint_crossings(terrain) == 1)
    terrain[5][4] = "road"
    assert(_disjoint_crossings(terrain) == 2)
    # Two separated middle crossings do not imply disjoint routes if both
    # must pass through a single bottleneck elsewhere in the terrain.
    for y in range(8):
        terrain[y][2] = "water"
    terrain[3][2] = "road"
    assert(_disjoint_crossings(terrain) == 1)
    print("PASS live map graph contract: disconnected, single, double and shared bottleneck")

func _audit(seed: int,dims: Vector2i) -> Dictionary:
    var terrain: Array = Scenarios.seeded_terrain(seed,dims)
    assert(Rules.valid_terrain(terrain))
    assert(terrain == Scenarios.seeded_terrain(seed,dims))
    for y in range(dims.y):
        for x in range(dims.x):
            assert(terrain[y][x] == terrain[y][dims.x-1-x])
    var army: Array = Roles.modern_armies(true)
    for unit in army:
        var old: Vector2i = unit["pos"]
        unit["pos"] = Vector2i(Scenarios.scale_x(old.x,dims),Scenarios.scale_y(old.y,dims))
        var pos: Vector2i = unit["pos"]
        assert(Rules.movement_cost_for(str(terrain[pos.y][pos.x]),Domains.domain(unit)) >= 0)
    var state: Dictionary = Session.start(army,terrain,0,false,true,true,true,true)
    assert(state.has("economy") and state.has("control") and state.has("opening"))
    var economy: Dictionary = state["economy"]
    var control: Dictionary = state["control"]
    assert(Economy.valid(economy,terrain) and Relays.valid(control,terrain))
    assert(economy["credits"][0] == economy["credits"][1])
    assert(Economy.income_for(economy,0) == Economy.income_for(economy,1))
    var sites: Dictionary = {}
    var home: Array[Vector2i] = [Vector2i(-1,-1),Vector2i(-1,-1)]
    var docks: Array[Vector2i] = []
    var goals: Array[Vector2i] = []
    for site in economy["sites"]:
        var cell: Vector2i = site["pos"]
        assert(not sites.has(cell))
        sites[cell] = site
        if site["kind"] == "factory" and site["owner"] in [0,1]:
            home[int(site["owner"])] = cell
        if site["kind"] == "shipyard":
            docks.append(cell)
        else:
            goals.append(cell)
    assert(home[0].x >= 0 and home[1] == _mirror(home[0],dims))
    for cell in sites:
        var site: Dictionary = sites[cell]
        var peer: Dictionary = sites.get(_mirror(cell,dims),{})
        assert(not peer.is_empty() and peer["kind"] == site["kind"])
        assert(peer["owner"] == (1-int(site["owner"]) if site["owner"] in [0,1] else -1))
    var nodes: Dictionary = {}
    for node in control["nodes"]:
        assert(node["owner"] == -1)
        nodes[node["pos"]] = true
        goals.append(node["pos"])
    assert(nodes.size() == 4)
    for cell in nodes:
        assert(nodes.has(_mirror(cell,dims)))
    assert(_disjoint_crossings(terrain) == 2)
    var routes: Array = []
    var empty: Array[Vector2i] = []
    # An intentionally generous budget covers every reachable cell without
    # the special one-mountain movement shortcut ever being needed.
    var budget: int = dims.x*dims.y*8
    for weather in ["clear","rain","snow"]:
        for traction in ["foot","tracked","wheeled"]:
            var motorized: bool = traction != "foot"
            var west: Dictionary = Rules.reachable(home[0],budget,terrain,empty,"ground",motorized,empty,weather,traction)
            var east: Dictionary = Rules.reachable(home[1],budget,terrain,empty,"ground",motorized,empty,weather,traction)
            assert(west.size() == east.size())
            for cell in west:
                var peer: Vector2i = _mirror(cell,dims)
                assert(east.has(peer) and east[peer] == west[cell])
            var nearest_relay := budget
            var farthest := 0
            for goal in goals:
                assert(west.has(goal) and east.has(goal))
                farthest = maxi(farthest,int(west[goal]))
                if nodes.has(goal):
                    nearest_relay = mini(nearest_relay,int(west[goal]))
            routes.append({"weather":weather,"traction":traction,"reachable":west.size(),
                "nearest_relay_cost":nearest_relay,"farthest_objective_cost":farthest})
    var naval_access := 0
    if not docks.is_empty():
        assert(docks.size() == 2 and docks[1] == _mirror(docks[0],dims))
        var west_sea: Dictionary = Rules.reachable(docks[0],budget,terrain,empty,"naval",false,empty,"clear","naval")
        var east_sea: Dictionary = Rules.reachable(docks[1],budget,terrain,empty,"naval",false,empty,"clear","naval")
        assert(west_sea.size() == east_sea.size() and west_sea.has(docks[1]) and east_sea.has(docks[0]))
        for cell in west_sea:
            assert(east_sea.has(_mirror(cell,dims)) and east_sea[_mirror(cell,dims)] == west_sea[cell])
        naval_access = west_sea.size()
    var encoded: String = Save.encode(state)
    assert(not encoded.is_empty() and Save.decode(encoded) == state)
    assert(state["terrain"] == terrain)
    return {"seed":seed,"template":Scenarios.seeded_template(seed),"map":"%dx%d" % [dims.x,dims.y],
        "terrain_sha256":JSON.stringify(terrain).sha256_text(),"initial_sha256":encoded.sha256_text(),
        "sites":sites.size(),"relays":nodes.size(),"income_each":Economy.income_for(economy,0),
        "disjoint_crossings_at_least":2,"naval_reachable":naval_access,"routes":routes}

func _initialize() -> void:
    _graph_contract()
    var count := 0
    var naval := 0
    for dims in [Vector2i(10,8),Vector2i(24,18),Vector2i(40,30)]:
        # Three predeclared seed quartets; each covers all four families.
        # Not cherry-picked by certificate result or by match outcome.
        for start_seed in [81140,92840,96000]:
            for offset in range(4):
                var result: Dictionary = _audit(start_seed+offset,dims)
                print("LIVE_MAP_CERTIFICATE "+JSON.stringify(result))
                count += 1
                naval += int(result["naval_reachable"] > 0)
    assert(count == 36)
    print("PASS live map certificate: %d actual seeded layouts, %d weather/chassis route pairs, %d naval layouts" % [count,count*9,naval])
    quit(0)
