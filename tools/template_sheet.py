"""Puts the pictures tools/template_sheet.gd took on three labelled contact sheets in build/screenshots/.
Usage: python tools/template_sheet.py   (from the project root)"""
import os

from PIL import Image, ImageDraw, ImageFont

from suburb_templates import TEMPLATES, hall

SHOTS = "build/screenshots/sheet"
SHEETS = {"homes": ("house", "rowhouse", "farm", "shed"), "shops": ("store", "market", "gas", "warehouse"),
          "public": ("school", "clinic", "civic", "police", "church")}
CELL = (480, 360)
BAR = 34


def main():
    all_types = {n: t for n, t in TEMPLATES.items() if not n.endswith("_m")}
    all_types["hall_20x16"] = hall(20, 16)
    font = ImageFont.load_default(24)
    for sheet, kinds in SHEETS.items():
        names = [n for n, t in all_types.items() if t["kind"] in kinds]
        columns = 2  # buildings side by side, each as outside + inside
        rows = (len(names) + 1) // columns
        page = Image.new("RGB", (columns * 2 * CELL[0] + 12, rows * (CELL[1] + BAR)), "white")
        draw = ImageDraw.Draw(page)
        for i, name in enumerate(names):
            x, y = (i % columns) * (2 * CELL[0] + 12), (i // columns) * (CELL[1] + BAR)
            w, d = all_types[name]["size"]
            floors = 1 + len(all_types[name].get("floors", []))
            draw.text((x + 8, y + 3), "%s  %d x %d m%s   (outside | inside)"
                      % (name, w, d, ", 2 floors" if floors > 1 else ""), fill="black", font=font)
            for k, view in enumerate(("out", "in")):
                shot = Image.open(os.path.join(SHOTS, "%s_%s.png" % (name, view))).convert("RGB")
                page.paste(shot.resize(CELL, Image.LANCZOS), (x + k * CELL[0], y + BAR))
        path = "build/screenshots/buildings_%s.png" % sheet
        page.save(path)
        print("wrote", path, len(names), "buildings")


if __name__ == "__main__":
    main()
