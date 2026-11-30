extends SceneTree

const Models = preload("res://scripts/ui/UnitModels3D.gd")
var failures: int = 0

func check(ok: bool, message: String) -> void:
    if not ok:
        failures += 1
        push_error("A07 QA: "+message)

func _initialize() -> void:
    call_deferred("_run")

func _closed_clockwise(mesh: Mesh) -> bool:
    var vertices: PackedVector3Array = mesh.get_faces()
    if vertices.size()<12 or vertices.size()%3!=0:
        return false
    var edges: Dictionary = {}
    var volume: float = 0.0
    for i in range(0,vertices.size(),3):
        var a: Vector3 = vertices[i]
        var b: Vector3 = vertices[i+1]
        var c: Vector3 = vertices[i+2]
        if (b-a).cross(c-a).length_squared()<0.000000000001:
            return false
        volume += a.dot(b.cross(c))/6.0
        for pair in [[a,b],[b,c],[c,a]]:
            var u: Vector3 = pair[0]
            var v: Vector3 = pair[1]
            var su: String = str(u.snapped(Vector3.ONE*0.00001))
            var sv: String = str(v.snapped(Vector3.ONE*0.00001))
            var key: String = su+"|"+sv if su<sv else sv+"|"+su
            edges[key] = int(edges.get(key,0))+1
    if volume>=-0.000001:
        return false
    for count in edges.values():
        if count!=2:
            return false
    return true

func _run() -> void:
    for faction in range(8):
        var counts: Array[int] = []
        for lod in [8,13]:
            var model: Node3D = Models.build("fighter",faction,true,lod)
            check(model!=null,"factory must return a model")
            if model==null:
                continue
            check(model.get_meta("fighter_art_revision","")=="V1 candidate","native candidate selected")
            var paint: int = 0
            var triangles: int = 0
            for node in model.find_children("*","MeshInstance3D",true,false):
                var part := node as MeshInstance3D
                if part.mesh==null:
                    check(false,"missing mesh "+str(part.name))
                    continue
                triangles += int(part.mesh.get_faces().size()/3.0)
                var mat := part.material_override as StandardMaterial3D
                check(mat!=null and mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,"opaque material "+str(part.name))
                if part.mesh is ArrayMesh:
                    check(_closed_clockwise(part.mesh),"closed exterior "+str(part.name))
                if str(part.name).begins_with("Faccion"):
                    paint += 1
                    if mat!=null:
                        check(mat.albedo_color.is_equal_approx(Models.faction_paint_color(faction).darkened(0.31)),"faction pigment")
            check(paint==2,"two faction panels")
            check(triangles>0 and triangles<3500,"bounded triangle count")
            counts.append(triangles)
            model.free()
        if counts.size()==2:
            check(counts[0]<counts[1],"mobile LOD reduces triangles")
    var legacy: Node3D = Models.build("fighter",0,false,8)
    check(legacy!=null and not legacy.has_meta("fighter_art_revision"),"legacy fallback preserved")
    if legacy!=null:
        legacy.free()
    if failures==0:
        print("PASS A07 fighter V1 native geometry")
    quit(0 if failures==0 else 1)
