extends RefCounted

const AI = preload("res://scripts/core/BasicAI.gd")

# Transient planner for a single computer phase. The authoritative state,
# rules, action budget and save checkpoint remain owned by the caller.
var _side := -1
var _economy_phase := -1
var _confirmed_objectives := false
var _commitments: Dictionary = {}

func begin(state: Dictionary, confirmed_objectives: bool = false) -> void:
    reset()
    _side = int(state.get("faction",-1))
    _economy_phase = int(state.get("economy",{}).get("turn",-1))
    _confirmed_objectives = confirmed_objectives

func reset() -> void:
    _side = -1
    _economy_phase = -1
    _confirmed_objectives = false
    _commitments.clear()

func next_action(state: Dictionary) -> Dictionary:
    if _side not in [0,1] or int(state.get("faction",-1)) != _side or int(state.get("economy",{}).get("turn",-1)) != _economy_phase or int(state.get("winner",-1)) != -1:
        reset()
        return {"valid":false,"state":state.duplicate(true),"action":"none"}
    # Keep exact existing defaults. The experimental caller does not
    # acquire extra actions, hidden information or a persistent save field.
    var options: Dictionary = {}
    if _confirmed_objectives:
        options = {"confirmed_objectives":true,"objective_plan":_commitments}
    var result: Dictionary = AI.step(state,options)
    if result.get("valid",false) and _confirmed_objectives and result.get("objective_plan") is Dictionary:
        _commitments = result["objective_plan"].duplicate(true)
    # Keep strategic intentions out of the board's presentation and
    # campaign action signal, even if a future listener displays it.
    result.erase("objective_plan")
    result.erase("objective_target")
    return result

func commitment_count() -> int:
    return _commitments.size()
