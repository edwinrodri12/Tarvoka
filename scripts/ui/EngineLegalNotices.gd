extends RefCounted

# Use the notice strings embedded in the actual engine. No network access,
# translation, assumed third-party attribution or TARVOKA license grant.
static func from_engine() -> Array:
    return build(Engine.get_license_text(),Engine.get_copyright_info(),
        Engine.get_license_info())

static func build(engine_text: String,components: Array,licenses: Dictionary) -> Array:
    var engine_pages: Array[Dictionary] = []
    var component_pages: Array[Dictionary] = []
    var license_pages: Array[Dictionary] = []
    if not engine_text.is_empty():
        engine_pages.append({"title":"Godot · licencia original","body":engine_text})
    for component: Dictionary in components:
        var lines := PackedStringArray()
        var component_name: String = str(component.get("name",""))
        lines.append(component_name)
        var parts: Array = component.get("parts",[])
        for part: Dictionary in parts:
            lines.append("")
            lines.append("Copyright:")
            for owner in part.get("copyright",[]):
                lines.append(str(owner))
            lines.append("License: " + str(part.get("license","")))
            lines.append("Files:")
            for path in part.get("files",[]):
                lines.append(str(path))
        component_pages.append({"title":component_name,"body":"\n".join(lines)})
    var names: Array = licenses.keys()
    names.sort()
    for name in names:
        license_pages.append({"title":str(name),"body":str(licenses[name])})
    return [engine_pages,component_pages,license_pages]
