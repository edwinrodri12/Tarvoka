extends RefCounted
class_name TarvokaCampaignProgression

# Planned introductions, from CAMPAIGN_UNIT_PROGRESSION.md. These are
# narrative availability metadata, not research completion or battle grants.
# Keep the mode libre completely independent of campaign learning.
const CHAPTER_COUNT := 50
const FAMILY_INTRODUCTIONS := {
    1:"G01",2:"G03",3:"G05",4:"G04",6:"G16",7:"M01",8:"G06",9:"G11",
    11:"G07",15:"M07",17:"A01",18:"G13",20:"M03",
    21:"G15",22:"A02",23:"A06",25:"A05",29:"A04",
    32:"A07",33:"M06",38:"A08",39:"M05",40:"M08"
}
const PROFILE_INTRODUCTIONS := {
    5:"G02",12:"G08",13:"G09",14:"G10",16:"G12",20:"M02",
    24:"G14",26:"A03",37:"M04"
}
const CONDITIONAL_INTRODUCTIONS := {27:"M09"}

static func chapter_valid(chapter: int) -> bool:
    return chapter >= 1 and chapter <= CHAPTER_COUNT

static func introductions(chapter: int) -> Dictionary:
    if not chapter_valid(chapter):
        return {}
    var families: Array = []
    var profiles: Array = []
    var conditional: Array = []
    if FAMILY_INTRODUCTIONS.has(chapter):
        families.append(FAMILY_INTRODUCTIONS[chapter])
    if PROFILE_INTRODUCTIONS.has(chapter):
        profiles.append(PROFILE_INTRODUCTIONS[chapter])
    if CONDITIONAL_INTRODUCTIONS.has(chapter):
        conditional.append(CONDITIONAL_INTRODUCTIONS[chapter])
    return {"chapter":chapter,"families":families,"profiles":profiles,"conditional":conditional}

# Query the design timeline, NOT the player's completed chapters.
# Conditional introductions never count as available equipment.
static func planned_through(chapter: int) -> Dictionary:
    if chapter < 0 or chapter > CHAPTER_COUNT:
        return {}
    var result := {"families":[],"profiles":[],"conditional":[]}
    for number in range(1,chapter+1):
        var step: Dictionary = introductions(number)
        for key in ["families","profiles","conditional"]:
            result[key].append_array(step[key])
    return result
