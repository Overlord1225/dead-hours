"""Puts the pictures tools/template_sheet.gd took on labelled contact sheets in build/screenshots/.
Usage: python tools/template_sheet.py   (from the project root)"""
import os

from PIL import Image, ImageDraw, ImageFont

from suburb_templates import TEMPLATES, hall

SHOTS = "build/screenshots/sheet"
SHEETS = {"homes": ("house", "rowhouse", "farm", "shed"), "shops": ("store", "market", "gas", "warehouse"),
          "public": ("school", "clinic", "civic", "police", "church")}
CELL = (720, 540)
PER_PAGE = 4
BAR = 44


def main():
    all_types = {n: t for n, t in TEMPLATES.items() if not n.endswith("_m")}
    all_types["hall_20x16"] = hall(20, 16)
    font = ImageFont.load_default(30)
    for sheet, kinds in SHEETS.items():
        names = [n for n, t in all_types.items() if t["kind"] in kinds]
        for part in range(0, len(names), PER_PAGE):  # a few to a page, so that a room can be made out on a phone
            page_names = names[part:part + PER_PAGE]
            page = Image.new("RGB", (2 * CELL[0], len(page_names) * (CELL[1] + BAR)), "white")
            draw = ImageDraw.Draw(page)
            for i, name in enumerate(page_names):
                y = i * (CELL[1] + BAR)
                w, d = all_types[name]["size"]
                floors = 1 + len(all_types[name].get("floors", []))
                draw.text((8, y + 6), "%s  %d x %d m%s   (outside | inside)"
                          % (name, w, d, ", 2 floors, inside shows the ground floor" if floors > 1 else ""),
                          fill="black", font=font)
                for k, view in enumerate(("out", "in")):
                    shot = Image.open(os.path.join(SHOTS, "%s_%s.png" % (name, view))).convert("RGB")
                    page.paste(shot.resize(CELL, Image.LANCZOS), (k * CELL[0], y + BAR))
            path = "build/screenshots/buildings_%s_%d.png" % (sheet, part // PER_PAGE + 1)
            page.save(path)
            print("wrote", path, len(page_names), "buildings")


if __name__ == "__main__":
    main()
