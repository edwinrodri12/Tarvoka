extends RefCounted

# Curated TV1 deployments. Store no second copy of the terrain: previews,
# the battlefield and restored matches all use Scenarios.seeded_terrain.
# Rows are grouped by size, then in pairs per template, selecting distinct
# concentrations of woodland, open lanes and high ground.
const MAPS := [
    {"name":"Bosque de Bruma","seed":110428,"size":0,"biome":0},
    {"name":"Lomas de Escoria","seed":110628,"size":0,"biome":2},
    {"name":"Anillo Norte","seed":110845,"size":0,"biome":5},
    {"name":"Sendero Blanco","seed":110469,"size":0,"biome":1},
    {"name":"Vados de Mimbre","seed":110530,"size":0,"biome":3},
    {"name":"Garganta del Sol","seed":110706,"size":0,"biome":4},
    {"name":"Canal de Jade","seed":110447,"size":0,"biome":3},
    {"name":"Bahía Escarpada","seed":110643,"size":0,"biome":2},
    {"name":"Pinar de Medianoche","seed":110636,"size":1,"biome":1},
    {"name":"Llanos de Cobre","seed":110896,"size":1,"biome":4},
    {"name":"Calzada de Alisos","seed":110749,"size":1,"biome":0},
    {"name":"Distrito Alto","seed":110881,"size":1,"biome":5},
    {"name":"Riberas de Niebla","seed":110426,"size":1,"biome":0},
    {"name":"Doble Desfiladero","seed":110494,"size":1,"biome":2},
    {"name":"Puerto de Sal","seed":110619,"size":1,"biome":3},
    {"name":"Fiordo de Cristal","seed":110799,"size":1,"biome":1},
    {"name":"Mar de Pinos","seed":110636,"size":2,"biome":0},
    {"name":"Meseta de Ceniza","seed":110856,"size":2,"biome":4},
    {"name":"Corredor del Hielo","seed":110753,"size":2,"biome":1},
    {"name":"Cinturón Industrial","seed":110829,"size":2,"biome":5},
    {"name":"Puentes del Delta","seed":110426,"size":2,"biome":3},
    {"name":"Falla de Obsidiana","seed":110494,"size":2,"biome":2},
    {"name":"Muelle de Poniente","seed":110547,"size":2,"biome":5},
    {"name":"Costas de Ámbar","seed":110415,"size":2,"biome":4}
]

static func find_map(seed_value: int, size_id: int, biome_id: int) -> int:
    for i in range(MAPS.size()):
        var entry: Dictionary = MAPS[i]
        if entry.seed == seed_value and entry.size == size_id and entry.biome == biome_id:
            return i
    return -1
