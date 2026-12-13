extends RefCounted

# Rebuild the five campaign indicators from the ledger's first outcomes.
# Missing chapters contribute nothing. The ledger remains the only source
# of player decisions and replaying a mission never adds another point.
const ARMISTICE := "armistice"
const IRON := "iron"
const BORDERS := "borders"
const NAMES := {ARMISTICE:"Armisticio",IRON:"Paz de Hierro",BORDERS:"Ocho Fronteras"}

static func indicators(records: Dictionary) -> Dictionary:
    var integrity := 0
    var trust := 0
    var transparency := 0
    var cost := 0
    var supremacy := 0
    for chapter in records:
        var decision: Dictionary = records[chapter]["decision"]
        var choice: String = decision.get("choice","")
        var results: Array = decision.get("results",[])
        match chapter:
            3:
                transparency += int(decision["archive_recovered"])
            5:
                cost += int(decision["road_lost"])
            11:
                integrity += int(decision["bridge_intact"])
                supremacy += int(not decision["bridge_intact"])
            21:
                transparency += int(decision["publication"] == "publish")
            22:
                supremacy += int(decision["fpv_used"])
                trust += int(not decision["fpv_used"])
            23:
                trust += int(decision["solar_agreement"])
            24:
                cost += int(not decision["rear_guard_saved"])
            26:
                trust += int(decision["ceasefire"])
                supremacy += int(not decision["ceasefire"])
            27:
                transparency += int(decision["manifest"])
            28:
                integrity += int(decision["infrastructure"] == "grid")
            29:
                transparency += int(decision["original_backup"])
            30:
                transparency += int("tape" in results)
            34,38,48:
                integrity += 1
            36:
                transparency += int(choice == "testify")
                supremacy += int(choice == "secure")
            37,41,44:
                trust += 1
            40:
                if choice == "transmit":
                    transparency += 2
                elif choice == "keep":
                    transparency += 1
                else:
                    trust -= 1
            42:
                integrity += int(choice == "clinic")
                supremacy += int(choice == "factory")
                cost += int(choice == "factory")
            45:
                trust += int(choice == "cede")
                supremacy += int(choice == "retain")
            46:
                integrity += 1
                transparency += int(choice == "survey")
                supremacy += int(choice == "cover")
            47:
                integrity += int("isolate" in results)
                supremacy += int(not "isolate" in results)
            49:
                trust += int(choice == "joint")
                supremacy += int(choice == "command")
                cost += int(not "relief" in results)
    return {"meridian_integrity":integrity,"coalition_trust":trust,"transparency":transparency,
        "civilian_cost":cost,"military_supremacy":supremacy}

static func coalition(records: Dictionary) -> String:
    var scores := indicators(records)
    if scores["military_supremacy"] >= 4:
        return "force"
    if scores["meridian_integrity"] >= 5 and scores["coalition_trust"] >= 4 and scores["transparency"] >= 3 and scores["civilian_cost"] <= 2:
        return "partners"
    return "local"

static func ending(records: Dictionary) -> String:
    var mandate: String = records.get(49,{}).get("decision",{}).get("choice","")
    if mandate == "command" and indicators(records)["military_supremacy"] >= 4:
        return IRON
    if mandate == "joint" and coalition(records) == "partners":
        return ARMISTICE
    return BORDERS

static func summary(records: Dictionary) -> String:
    var scores := indicators(records)
    return "Meridian %d · Confianza %d · Transparencia %d\nCoste civil %d · Supremacía %d" % [
        scores["meridian_integrity"],scores["coalition_trust"],scores["transparency"],
        scores["civilian_cost"],scores["military_supremacy"]]
