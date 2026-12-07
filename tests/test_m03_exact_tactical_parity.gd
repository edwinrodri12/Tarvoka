extends SceneTree
# Exact source-to-source parity, independent of screenshots and budgets.
# Baseline is a pinned already-published source, loaded as a separate
# script without registering its duplicate class_name.
const Art=preload("res://scripts/ui/M03CorvetteV1.gd")
const Style=preload("res://scripts/ui/VisualStyle.gd")
# Fixed swatches from the V1.14 baseline's VisualStyle, not the live
# dependency that both model scripts otherwise share.
const PINNED_COLORS:Array[String]=["#2375F3","#E52932","#34C742","#F3BE26","#A34BEC","#ED851D","#19BDD3","#AEB5C2"]
const MATERIAL_KEYS:Array[String]=["albedo_color","roughness","metallic","metallic_specular","transparency","shading_mode","cull_mode","depth_draw_mode","billboard_mode","billboard_keep_scale","vertex_color_use_as_albedo","uv1_triplanar","uv1_scale","uv1_triplanar_sharpness","normal_enabled","normal_scale","emission_enabled","emission","emission_energy_multiplier","texture_filter","texture_repeat","roughness_texture_channel","metallic_texture_channel"]
const TEXTURE_KEYS:Array[String]=["albedo_texture","roughness_texture","metallic_texture","normal_texture","emission_texture"]
var failures:int=0
var checks:int=0
var mesh_cache:Dictionary={}
var texture_cache:Dictionary={}
func _initialize()->void:
    call_deferred("_run")

func digest(value:Variant)->String:
    var hash:=HashingContext.new()
    hash.start(HashingContext.HASH_SHA256)
    hash.update(var_to_bytes(value))
    return hash.finish().hex_encode()

func mesh_signature(mesh:Mesh)->String:
    if mesh==null:
        return "none"
    var id:int=mesh.get_instance_id()
    if mesh_cache.has(id):
        return mesh_cache[id]
    var surfaces:Array=[]
    for i in range(mesh.get_surface_count()):
        surfaces.append(mesh.surface_get_arrays(i))
    var signature:String=digest([mesh.get_class(),mesh.get_aabb(),surfaces])
    mesh_cache[id]=signature
    return signature

func texture_signature(tex:Texture2D)->String:
    if tex==null:
        return "none"
    var id:int=tex.get_instance_id()
    if texture_cache.has(id):
        return texture_cache[id]
    var image:Image=tex.get_image()
    if image==null:
        return "unreadable"
    var signature:String=digest([image.get_width(),image.get_height(),image.get_format(),image.has_mipmaps(),image.get_data()])
    texture_cache[id]=signature
    return signature

func material_signature(mat:Material)->Dictionary:
    if mat==null:
        return {}
    if not mat is StandardMaterial3D:
        return {"class":mat.get_class()}
    var values:Dictionary={"class":mat.get_class()}
    for key in MATERIAL_KEYS:
        values[key]=mat.get(key)
    for key in TEXTURE_KEYS:
        values[key]=texture_signature(mat.get(key) as Texture2D)
    return values

func snapshot(model:Node3D)->Dictionary:
    var result:Dictionary={}
    for n in model.find_children("*","Node3D",true,false):
        var node:=n as Node3D
        var path:String=str(model.get_path_to(node))
        var data:Dictionary={"transform":node.transform,"visible":node.visible}
        if node is MeshInstance3D:
            var part:=node as MeshInstance3D
            data["mesh"]=mesh_signature(part.mesh)
            data["shadow"]=part.cast_shadow
            var materials:Array=[]
            for i in range(part.mesh.get_surface_count()):
                materials.append(material_signature(part.get_active_material(i)))
            data["materials"]=materials
        result[path]=data
    result["__root"]={"transform":model.transform,"visible":model.visible,"damage":model.get_meta("m03_damage",-1),"faction":model.get_meta("m03_faction",-2),"lod":model.get_meta("m03_lod",-1)}
    return result

func compare(a:Node3D,b:Node3D,label:String)->void:
    var before:Dictionary=snapshot(a)
    var after:Dictionary=snapshot(b)
    checks+=1
    if before==after:
        return
    failures+=1
    if failures<=12:
        for key in before:
            if not after.has(key) or before[key]!=after[key]:
                printerr("M03 parity mismatch ",label," ",key," old=",str(before[key]).left(450)," new=",str(after.get(key)).left(450))
                break
        if before.size()!=after.size():
            printerr("M03 parity node inventory ",label," ",before.size()," vs ",after.size())

func _run()->void:
    var args:PackedStringArray=OS.get_cmdline_user_args()
    if args.size()!=1 or not FileAccess.file_exists(args[0]):
        printerr("missing pinned baseline")
        quit(1)
        return
    var baseline:=GDScript.new()
    baseline.source_code=FileAccess.get_file_as_string(args[0]).replace("class_name TarvokaM03CorvetteV1\n","")
    if baseline.reload()!=OK:
        printerr("cannot compile pinned baseline")
        quit(1)
        return
    if Style.FACTIONS.size()!=PINNED_COLORS.size():
        printerr("M03 parity mismatch: faction catalog size")
        quit(1)
        return
    for faction in range(PINNED_COLORS.size()):
        if Style.faction_color(faction)!=Color.html(PINNED_COLORS[faction]):
            printerr("M03 parity mismatch: pinned faction swatch ",faction)
            quit(1)
            return
    for faction in range(-1,8):
        for lod in [6,8]:
            var old:Node3D=baseline.call("build",faction,lod)
            var current:Node3D=Art.build(faction,lod)
            root.add_child(old)
            root.add_child(current)
            for stage in range(5):
                baseline.call("set_damage",old,stage)
                Art.set_damage(current,stage)
                compare(old,current,"%d/%d/D%d"%[faction,lod,stage])
                if stage in [1,2,3]:
                    baseline.call("animate_damage",old,0.37)
                    Art.animate_damage(current,0.37)
                    compare(old,current,"%d/%d/damage%d"%[faction,lod,stage])
            baseline.call("set_damage",old,0)
            Art.set_damage(current,0)
            for action in ["move","attack","idle"]:
                for phase in [0.13,0.37,0.87]:
                    baseline.call("pose",old,action,phase)
                    Art.pose(current,action,phase)
                    compare(old,current,"%d/%d/%s/%s"%[faction,lod,action,str(phase)])
            for kind in ["bullet","explosive"]:
                for phase in [0.10,0.50,1.0]:
                    baseline.call("pose_impact",old,kind,phase)
                    Art.pose_impact(current,kind,phase)
                    compare(old,current,"%d/%d/%s/%s"%[faction,lod,kind,str(phase)])
            old.free()
            current.free()
    # 18 combinations times 23 independent state comparisons.
    print("M03 exact tactical parity: ",checks," snapshots, ",failures," mismatches")
    if failures==0 and checks==414:
        print("PASS M03 tactical exact source parity: 414 snapshots, all factions, LOD6/8")
        quit(0)
    else:
        quit(1)
