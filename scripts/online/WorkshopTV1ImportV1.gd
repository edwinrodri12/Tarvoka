extends RefCounted
# TV1 is terrain-only. Import makes a NEW editable elimination draft, never
# a saved match or automatically approved/ranked community submission.
const Code = preload("res://scripts/ui/SkirmishMapCode.gd")
const Scenarios = preload("res://scripts/core/Scenarios.gd")
const Preview = preload("res://scripts/ui/BattlefieldPreview.gd")
const Rules = preload("res://scripts/core/Rules.gd")
const Domains = preload("res://scripts/core/Domains.gd")
const Maps = preload("res://scripts/online/CommunityMapV1.gd")
const STEPS := [Vector2i(1,0),Vector2i(-1,0),Vector2i(0,1),Vector2i(0,-1)]

static func make_draft(raw: String) -> Dictionary:
    var metadata := Code.decode(raw)
    if metadata.is_empty():
        return {}
    var size: Vector2i=Preview.SIZES[int(metadata["size"])]
    var terrain: Array=Scenarios.seeded_terrain(int(metadata["seed"]),size) if metadata.has("seed") else Scenarios.terrain(int(metadata["scenario"]),size)
    if not Rules.valid_terrain(terrain):
        return {}
    var pair := _initial_cells(terrain,size)
    if pair.size()!=2:
        return {}
    var draft := Maps.blank(size)
    draft["title"]="Mapa "+raw.strip_edges().to_upper()
    draft["terrain"]=terrain.duplicate(true)
    draft["units"]=[{"seat":0,"role":"line","x":pair[0].x,"y":pair[0].y},
        {"seat":1,"role":"line","x":pair[1].x,"y":pair[1].y}]
    # The existing authored schema has no visual biome field. Fog and initial
    # units are editor defaults; the TV1 biome is verified but not persisted.
    return draft if Maps.validate(draft) else {}

static func _initial_cells(terrain: Array,size: Vector2i) -> Array[Vector2i]:
    # Choose opposite ends of the largest connected passable ground component.
    # Deterministic bounded traversal; no fairness or competitive claim.
    var visited: Dictionary={}
    var best: Array[Vector2i]=[]
    var best_count:=1
    for y in range(size.y):
        for x in range(size.x):
            var origin:=Vector2i(x,y)
            if visited.has(origin) or Rules.movement_cost_for(terrain[y][x],Domains.GROUND)<=0:
                continue
            var cells: Array[Vector2i]=[origin]
            visited[origin]=true
            var low:=origin
            var high:=origin
            var cursor:=0
            while cursor<cells.size():
                var cell: Vector2i=cells[cursor]
                cursor+=1
                if cell.x+cell.y<low.x+low.y:
                    low=cell
                if cell.x+cell.y>high.x+high.y:
                    high=cell
                for step in STEPS:
                    var next: Vector2i=cell+step
                    if next.x<0 or next.y<0 or next.x>=size.x or next.y>=size.y or visited.has(next):
                        continue
                    if Rules.movement_cost_for(terrain[next.y][next.x],Domains.GROUND)<=0:
                        continue
                    visited[next]=true
                    cells.append(next)
            if cells.size()>best_count and low!=high:
                best_count=cells.size()
                best=[low,high]
    return best
