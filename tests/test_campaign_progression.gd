extends SceneTree

# Written for the first map of the chapters, which old saves keep; the maps of
# today are in test_campaign_new_maps.
const StoryMaps = preload("res://scripts/core/CampaignMaps.gd")

const Progression = preload("res://scripts/core/CampaignProgression.gd")

func _initialize() -> void:
    StoryMaps.edition = StoryMaps.FIRST
    # Independent fixture for all planned family and profile introductions.
    var expected_families := ["G01","G03","G05","G04","G16","M01","G06","G11",
        "G07","M07","A01","G13","M03","G15","A02","A06","A05","A04",
        "A07","M06","A08","M05","M08"]
    var expected_family_chapters := [1,2,3,4,6,7,8,9,11,15,17,18,20,21,22,23,25,29,32,33,38,39,40]
    var expected_profiles := ["G02","G08","G09","G10","G12","M02","G14","A03","M04"]
    var expected_profile_chapters := [5,12,13,14,16,20,24,26,37]
    var seen := {}
    var previous := Progression.planned_through(0)
    assert(previous == {"families":[],"profiles":[],"conditional":[]})
    for chapter in range(1,51):
        var step: Dictionary = Progression.introductions(chapter)
        assert(step["chapter"] == chapter and Progression.chapter_valid(chapter))
        var family_index: int = expected_family_chapters.find(chapter)
        var profile_index: int = expected_profile_chapters.find(chapter)
        assert(step["families"] == ([] if family_index < 0 else [expected_families[family_index]]))
        assert(step["profiles"] == ([] if profile_index < 0 else [expected_profiles[profile_index]]))
        assert(step["conditional"] == (["M09"] if chapter == 27 else []))
        for key in ["families","profiles","conditional"]:
            for code in step[key]:
                assert(not seen.has(code))
                seen[code] = true
            previous[key].append_array(step[key])
        var snapshot: Dictionary = Progression.planned_through(chapter)
        assert(snapshot == previous)
        if chapter in [10,20,30,40,50]:
            var expected_counts := {10:8,20:13,30:18,40:23,50:23}
            assert(snapshot["families"].size() == expected_counts[chapter])
        assert(not "M09" in snapshot["families"] and not "M09" in snapshot["profiles"])
        # Return values are caller-owned: never mutate the chapter catalogue.
        step["families"].append("FORGED")
        snapshot["profiles"].clear()
        assert(Progression.planned_through(chapter) == previous)
    assert(seen.size() == 33)
    assert(previous["families"] == expected_families and previous["profiles"] == expected_profiles)
    assert(previous["conditional"] == ["M09"])
    for invalid in [-1,0,51,9999]:
        assert(not Progression.chapter_valid(invalid) and Progression.introductions(invalid).is_empty())
        if invalid != 0:
            assert(Progression.planned_through(invalid).is_empty())
    print("PASS campaign progression: 50 chapters, 23 families, 9 profiles, 1 conditional proposal")
    quit(0)
