extends RefCounted

const ROUTES := {
    30:["move:U:4:3","attack:U:P","move:G:5:4","task:bridge","move:A:5:2","attack:A:D",
        "move:R:6:6","end","move:R:7:6","task:customs","move:U:2:2","task:tape","end"],
    31:["move:D:3:2","task:north","move:R:4:6","task:south","end",
        "move:D:6:3","end",
        "move:D:7:3","task:east","move:R:1:5","task:compare"],
    32:["move:F:6:2","attack:F:X","move:R:5:4","end",
        "move:F:8:5","attack:F:Y","move:R:7:4","task:book","end",
        "move:R:3:4","end",
        "move:R:1:4","task:exit"],
    33:["move:S:2:4","task:buoy","move:I:7:4","task:safe","end",
        "move:S:4:3","task:channel","move:I:5:4","task:wreck","end",
        "move:S:2:4","task:return"],
    34:["move:I:3:2","task:north","end",
        "move:G:6:3","attack:G:N","move:I:3:4","task:south","end",
        "move:I:2:3","task:receipt","end",
        "attack:G:S","end",
        "end"],
    35:["move:R:1:2","task:west","move:D:4:1","move:G:5:4","end",
        "move:R:3:4","move:D:7:2","task:relay","end",
        "attack:G:N","move:R:7:4","task:east","end",
        "move:R:5:6","end",
        "move:R:3:6","task:return"]
}
