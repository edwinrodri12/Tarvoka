extends RefCounted
## Read only the actual public tactical model, never a hidden unit or
## its private geometry. The receipt stores only a short-lived surface
## height, cell, side and exact identity; no Node is carried across rebuilds.

static func capture(scene:Node3D,id:String,cell:Vector2i,side:int,viewer:int) -> Dictionary:
    if not is_instance_valid(scene) or scene.is_queued_for_deletion() or not bool(scene.get_meta("visual_only",false)) or viewer not in [0,1] or side not in [0,1] or scene.get_meta("viewer",-1)!=viewer or id.is_empty() or not scene.is_inside_tree():
        return {}
    var cells:Variant=scene.get_meta("public_cells",{})
    if not cells is Dictionary:
        return {}
    var tile:Variant=cells.get(cell,{})
    if not tile is Dictionary or not bool(tile.get("seen",false)) or not bool(tile.get("visible",false)):
        return {}
    var model:=scene.get_node_or_null("Unidad3D_"+id) as Node3D
    if not is_instance_valid(model) or model.is_queued_for_deletion() or model.get_parent()!=scene or not model.is_visible_in_tree() or model.get_meta("cell")!=cell or model.get_meta("faction",-1)!=side or model.get_meta("visual_layer","")!="surface":
        return {}
    var top:float=-INF
    for node in model.find_children("*","MeshInstance3D",true,false):
        var mesh:=node as MeshInstance3D
        if mesh.is_queued_for_deletion() or not mesh.is_visible_in_tree() or mesh.mesh==null:
            continue
        var bounds:AABB=mesh.get_aabb()
        if not bounds.position.is_finite() or not bounds.size.is_finite():
            continue
        # Transform the eight corners, including rotation and scale.
        for k in range(8):
            var point:Vector3=scene.to_local(mesh.to_global(bounds.get_endpoint(k)))
            if point.is_finite():
                top=maxf(top,point.y)
    if not is_finite(top):
        return {}
    return {"id":id,"cell":cell,"side":side,"viewer":viewer,"top":top,"at":Vector2(model.position.x,model.position.z)}
