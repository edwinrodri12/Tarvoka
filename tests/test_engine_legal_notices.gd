extends SceneTree

const Notices=preload("res://scripts/ui/EngineLegalNotices.gd")
const CreditsUI=preload("res://scripts/ui/CreditsHomeScreen.gd")
var failures: int=0

func _initialize() -> void:
    call_deferred("_run")

func check(ok: bool,message: String) -> void:
    if not ok:
        failures+=1
        push_error("Engine notices: "+message)

func settle() -> void:
    for i in range(5):
        await process_frame

func _run() -> void:
    var fixture: Array=Notices.build("exact\nMIT\n",[
        {"name":"Example","parts":[{"copyright":["Owner A","Owner B"],"license":"Expat","files":["a/b.c","c.h"]}]}
    ],{"Z":"literal [tag]\n","A":"license A\n"})
    check(fixture.size()==3 and fixture[0][0]["body"]=="exact\nMIT\n","unmodified engine text")
    check(fixture[1][0]["body"]=="Example\n\nCopyright:\nOwner A\nOwner B\nLicense: Expat\nFiles:\na/b.c\nc.h","complete component data")
    check(fixture[2][0]["title"]=="A" and fixture[2][1]["body"]=="literal [tag]\n","deterministic licenses and exact text")
    check(Notices.build("",[],{}).all(func(group: Array): return group.is_empty()),"empty source handled")
    var groups: Array=Notices.from_engine()
    var components: Array=Engine.get_copyright_info()
    var licenses: Dictionary=Engine.get_license_info()
    check(not Engine.get_license_text().is_empty() and groups[0].size()==1,"actual engine license")
    check(not components.is_empty() and groups[1].size()==components.size(),"actual components")
    check(not licenses.is_empty() and groups[2].size()==licenses.size(),"actual licenses")
    for index in range(components.size()):
        var entry: Dictionary=components[index]
        var page: Dictionary=groups[1][index]
        check(page["title"]==entry["name"],"component identity")
        for part: Dictionary in entry["parts"]:
            check(page["body"].contains(str(part["license"])),"component license")
            for owner in part["copyright"]:
                check(page["body"].contains(str(owner)),"component owner")
            for path in part["files"]:
                check(page["body"].contains(str(path)),"component file")
    for page: Dictionary in groups[2]:
        check(licenses.has(page["title"]) and page["body"]==licenses[page["title"]],"exact third-party text")
    var viewport:=SubViewport.new()
    viewport.size=Vector2i(1280,720)
    root.add_child(viewport)
    var credits:=CreditsUI.new()
    viewport.add_child(credits)
    credits.open_for()
    await settle()
    check(credits.category_buttons.size()==4 and credits.crest_buttons.size()==8,"existing categories and crests")
    check(not credits.notices_button.visible and credits.notices_groups.is_empty(),"lazy load")
    credits.category_buttons[3].pressed.emit()
    await settle()
    check(credits.notices_button.visible and not credits.notices_panel.visible,"notices tab collapsed")
    check(credits.fact_values[0].text=="POR CONFIRMAR","project authors not invented")
    credits.notices_button.pressed.emit()
    await settle()
    check(credits.notices_panel.visible and credits.notices_text.text==Engine.get_license_text(),"real UI opens original license")
    for group in [1,2,0]:
        credits.notices_category.item_selected.emit(group)
        await settle()
        check(credits.notices_page.item_count==groups[group].size(),"category page count")
        if groups[group].is_empty():
            continue
        var index: int=groups[group].size()-1
        credits.notices_page.item_selected.emit(index)
        await settle()
        check(credits.notices_text.text==groups[group][index]["body"],"real selection renders exact page")
    for dimensions in [Vector2i(1280,720),Vector2i(915,412),Vector2i(780,360)]:
        viewport.size=dimensions
        await settle()
        var bounds:=Rect2(Vector2.ZERO,Vector2(dimensions))
        for button: Button in [credits.back_button,credits.done_button]:
            check(bounds.encloses(button.get_global_rect()),"navigation in bounds "+str(dimensions))
        check(credits.notices_scroll.get_v_scroll_bar().max_value>credits.notices_scroll.get_v_scroll_bar().page,"notice reachable by scrolling")
        credits.notices_scroll.scroll_vertical=int(credits.notices_scroll.get_v_scroll_bar().max_value)
        await settle()
        check(credits.notices_scroll.scroll_vertical>0,"scroll reaches notice body")
    credits.category_buttons[1].pressed.emit()
    await settle()
    check(not credits.notices_panel.visible and not credits.notices_button.visible and credits.notices_text.text.is_empty(),"tab exit clears text")
    credits.category_buttons[3].pressed.emit()
    credits.notices_button.pressed.emit()
    credits.notices_button.pressed.emit()
    check(not credits.notices_panel.visible,"close notice")
    credits.open_for()
    check(credits.selected_tab==0 and not credits.notices_panel.visible,"reopen credits restores project tab")
    viewport.free()
    if failures>0:
        quit(1)
        return
    print("PASS engine notices: exact embedded licenses, component attribution, lazy offline credits and compact navigation")
    quit(0)
