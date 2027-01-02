extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const RadioLog = preload("res://scripts/ui/CampaignRadioLog.gd")
const C01 = preload("res://scripts/core/CampaignMission.gd")
const Contracts = preload("res://scripts/core/CampaignContractsMission.gd")

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    call_deferred("_run")

func _run() -> void:
    # Generic projection checks: no future branch events, no duplicate
    # copies, no ending before the terminal checkpoint, no mutation.
    var spec := {"opening":"Inicio","events":{"a":"Primero","b":"Segundo",
        "duplicate":"Primero","other":"Rama no elegida"}}
    var active := {"status":"active","events_seen":["a","unknown","duplicate","b"]}
    var snapshot: Dictionary = active.duplicate(true)
    assert(RadioLog.transcript(spec,active,"Final")=="Inicio\n\nPrimero\n\nSegundo")
    assert(active==snapshot)
    var won: Dictionary = active.duplicate(true)
    won["status"]="won"
    assert(RadioLog.transcript(spec,won,"Final")=="Inicio\n\nPrimero\n\nSegundo\n\nFinal")
    assert(RadioLog.transcript(spec,won,"Segundo")=="Inicio\n\nPrimero\n\nSegundo")
    var lost: Dictionary = active.duplicate(true)
    lost["status"]="lost"
    assert(not RadioLog.transcript(spec,lost,"Final").contains("Final"))
    assert(RadioLog.transcript(spec,{"events_seen":17})=="Inicio")

    # C01 contains speaker-tagged arrays rather than plain strings.
    var exercise: Dictionary = C01.start_c01()
    var acknowledged: Dictionary = C01.acknowledge_event(exercise,"C01_START")
    assert(acknowledged["valid"])
    exercise=acknowledged["state"]
    var first_spec := {"opening":"Ejercicio","events":C01.EVENTS}
    var c01_text: String = RadioLog.transcript(first_spec,exercise)
    assert(c01_text.contains("ALIANZA NORTE:") and c01_text.contains("PACTO ESCARLATA:"))
    assert(not c01_text.contains("Nudo Siete") and not c01_text.contains("mantengamos abiertas"))
    var panel := RadioLog.new()
    root.add_child(panel)
    panel.configure("Ejercicio",C01.EVENTS)
    panel.sync_state({})
    assert(not panel.visible)
    panel.sync_state(exercise)
    assert(panel.visible and not panel.transcript_label.visible and panel.transcript_label.text==c01_text)
    panel.toggle.pressed.emit()
    assert(panel.transcript_label.visible and panel.toggle.text=="OCULTAR HISTORIAL")
    panel.sync_state(exercise)
    assert(panel.transcript_label.visible)
    panel.reset()
    assert(not panel.transcript_label.visible)
    panel.queue_free()
    # Real C21 action and replay state, not a second narrative system.
    var briefing := {"opening":"RADIO: comienza la escolta.","events":Contracts.EVENTS}
    var state: Dictionary = Contracts.start()
    var before: Dictionary = state.duplicate(true)
    assert(RadioLog.transcript(briefing,state)==briefing["opening"])
    var read: Dictionary = Contracts.act(state,"listen:north")
    assert(read["valid"] and state==before)
    state = read["state"]
    var observed: Dictionary = state.duplicate(true)
    var transcript: String = RadioLog.transcript(briefing,state)
    assert(transcript.contains(Contracts.EVENTS["north"]))
    assert(not transcript.contains(Contracts.EVENTS["south"]))
    assert(not transcript.contains(Contracts.EVENTS["publish"]))
    assert(state==observed)
    var restored: Dictionary = Contracts.decode(Contracts.encode(state))
    assert(restored==state and RadioLog.transcript(briefing,restored)==transcript)
    print("PASS campaign communications: chronological delivered events, no future branches, terminal ending and real checkpoint replay")
    quit(0)
