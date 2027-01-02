#!/usr/bin/env python3
"""Does this picture of the emulator show a battle that can be played?

The END TURN button has to be in its corner and the ground has to be drawn:
a board in black keeps the button and fails here.
"""
import sys
from PIL import Image


def measure(path):
    im = Image.open(path).convert("RGB")
    w, h = im.size
    button = list(im.crop((int(w*.872), int(h*.905), int(w*.988), int(h*.975))).resize((120, 40)).getdata())
    ground = list(im.crop((int(w*.02), int(h*.12), int(w*.36), int(h*.90))).resize((200, 200)).getdata())
    brown = sum(1 for r, g, b in button if 50 < r < 110 and 35 < g < 85 and b < 50) / len(button)
    light = sum(1 for p in ground if max(p) > 70) / len(ground)
    return brown, light, len(set((r >> 4, g >> 4, b >> 4) for r, g, b in ground))


if __name__ == "__main__":
    brown, light, colours = measure(sys.argv[1])
    print("button %.2f ground %.2f colours %d" % (brown, light, colours))
    sys.exit(0 if brown > .5 and light > .6 and colours > 40 else 1)