"""One page per building of the mountain map from the pictures of tools/banaue_bld_shots.gd: the four facings, outside
above and inside below. Usage: python tools/banaue_bld_shots.py [id ...]   (from the project root)"""
import os
import sys

from PIL import Image, ImageDraw, ImageFont

IDS = ["bale", "granary", "lodge", "view_deck", "trail_shed", "town_hall", "ranger_station", "carving_workshop",
       "sawmill_shed"]
CELL = (480, 360)

for name in sys.argv[1:] or IDS:
    page = Image.new("RGB", (4 * CELL[0], 2 * CELL[1] + 40), "white")
    draw = ImageDraw.Draw(page)
    draw.text((8, 4), "%s   front: south, east, north, west   (top outside, bottom inside)" % name, fill="black",
              font=ImageFont.load_default(26))
    for i, side in enumerate("senw"):
        for k, view in enumerate(("out", "in")):
            shot = Image.open("build/screenshots/sheet/%s_%s_%s.png" % (name, side, view)).convert("RGB")
            page.paste(shot.resize(CELL, Image.LANCZOS), (i * CELL[0], 40 + k * CELL[1]))
    path = "build/screenshots/banaue_bld_%s.png" % name
    page.save(path)
    print("wrote", path)
