extends SceneTree

const Field = preload("res://scripts/ui/CampaignFieldScreen.gd")
const Contracts = preload("res://scripts/core/CampaignContractsMission.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    # Generic projection checks: no future branch events, no duplicate
    # copies, no ending before the terminal checkpoint, no mutation.
    var spec := {"opening":"Inicio","events":{"a":"Primero","b":"Segundo",
        "duplicate":"Primero","other":"Rama no elegida"}}
    var active := {"status":"active","events_seen":["a","unknown","duplicate","b"]}
    var snapshot: Dictionary = active.duplicate(true)
    assert(Field.communication_log(spec,active,"Final")=="Inicio\n\nPrimero\n\nSegundo")
    assert(active==snapshot)
    var won: Dictionary = active.duplicate(true)
    won["status"]="won"
    assert(Field.communication_log(spec,won,"Final")=="Inicio\n\nPrimero\n\nSegundo\n\nFinal")
    assert(Field.communication_log(spec,won,"Segundo")=="Inicio\n\nPrimero\n\nSegundo")
    var lost: Dictionary = active.duplicate(true)
    lost["status"]="lost"
    assert(not Field.communication_log(spec,lost,"Final").contains("Final"))
    assert(Field.communication_log(spec,{"events_seen":17})=="Inicio")

    # Real C21 action and replay state, not a second narrative system.
    var briefing := {"opening":"RADIO: comienza la escolta.","events":Contracts.EVENTS}
    var state: Dictionary = Contracts.start()
    var before: Dictionary = state.duplicate(true)
    assert(Field.communication_log(briefing,state)==briefing["opening"])
    var read: Dictionary = Contracts.act(state,"listen:north")
    assert(read["valid"] and state==before)
    state = read["state"]
    var observed: Dictionary = state.duplicate(true)
    var transcript: String = Field.communication_log(briefing,state)
    assert(transcript.contains(Contracts.EVENTS["north"]))
    assert(not transcript.contains(Contracts.EVENTS["south"]))
    assert(not transcript.contains(Contracts.EVENTS["publish"]))
    assert(state==observed)
    var restored: Dictionary = Contracts.decode(Contracts.encode(state))
    assert(restored==state and Field.communication_log(briefing,restored)==transcript)
    print("PASS campaign communications: chronological delivered events, no future branches, terminal ending and real checkpoint replay")
    quit(0)
