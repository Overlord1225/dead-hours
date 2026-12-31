"""Land use of Villa Sampaguita: many small irregular patches instead of a few big regions.
Run to draw the preview: python tools/villa_patches.py  ->  build/screenshots/villa_patches.png"""
import functools
import glob
import json
import math
import random

SIZE = 6000  # m, world (0, 0) in the middle, -z is north
CELL = 400  # m, about the width of a patch
# x, z, radius of the town centres, a triangle, each on a real hall in OpenStreetMap: the Old Imus City Hall,
# Bucandala II Barangay Hall (south-west) and Buhay na Tubig Barangay Hall (south-east)
TOWNS = ((-440, -1290, 650), (-1256, 1329, 650), (1778, 1102, 650))
MAJOR = ("trunk", "primary", "secondary")  # the real OpenStreetMap roads that serve as highways
HIGHWAY_HALF = 60  # m each side
ALLEY_STEP = 150  # m between alleys along a highway
ALLEY_LONG = 120  # m
SHARES = (("subdivision", 50), ("scattered", 20), ("farm", 22), ("grove", 8))


def _rng(*key):
    return random.Random("patch " + " ".join(map(str, key)))


@functools.lru_cache(maxsize=None)
def _seed(i, k):
    """The middle and use of the patch of grid cell (i, k)."""
    r = _rng(i, k)
    x, z = (i + r.uniform(0.15, 0.85)) * CELL, (k + r.uniform(0.15, 0.85)) * CELL
    # One cell of every 3 x 3 block is a civic cluster, so one is never far.
    block = _rng("block", i // 3, k // 3)
    if (i % 3, k % 3) == (block.randrange(3), block.randrange(3)):
        return x, z, "civic"
    roll = r.uniform(0, sum(n for _, n in SHARES))
    for use, n in SHARES:
        roll -= n
        if roll <= 0:
            break
    return x, z, use


def highways():
    """[[(x, z), ...]] of the major roads, from the OpenStreetMap copies that tools/osm_convert.py keeps."""
    from osm_convert import project
    ways = {}
    for path in glob.glob("build/osm/tile_*.json"):
        with open(path, encoding="utf-8") as f:
            for e in json.load(f).get("elements", []):
                if e.get("type") == "way" and e.get("tags", {}).get("highway") in MAJOR and e.get("geometry"):
                    ways[e["id"]] = [project(p["lat"], p["lon"]) for p in e["geometry"]]
    return [ways[i] for i in sorted(ways)]


def _cells(lines):
    """The segments of `lines` by 200 m cell, each in every cell it can matter to."""
    out = {}
    for line in lines:
        for (ax, az), (bx, bz) in zip(line, line[1:]):
            for i in range(int((min(ax, bx) - 100) // 200), int((max(ax, bx) + 100) // 200) + 1):
                for k in range(int((min(az, bz) - 100) // 200), int((max(az, bz) + 100) // 200) + 1):
                    out.setdefault((i, k), []).append((ax, az, bx, bz))
    return out


def _off_highway(x, z, cells):
    best = 1e9
    for ax, az, bx, bz in cells.get((int(x // 200), int(z // 200)), ()):
        dx, dz = bx - ax, bz - az
        t = max(0.0, min(1.0, ((x - ax) * dx + (z - az) * dz) / (dx * dx + dz * dz or 1.0)))
        best = min(best, math.hypot(x - ax - dx * t, z - az - dz * t))
    return best


def alleys(lines, cells):
    """[((x, z), (x, z))] narrow lanes that leave a highway, left and right in turn, into the homes beside it."""
    out, side, left = [], 1, ALLEY_STEP / 2
    for line in lines:
        for (ax, az), (bx, bz) in zip(line, line[1:]):
            length = math.hypot(bx - ax, bz - az)
            while left < length:
                px, pz = ax + (bx - ax) * left / length, az + (bz - az) * left / length
                nx, nz = -(bz - az) / length * side, (bx - ax) / length * side
                end = (px + nx * ALLEY_LONG, pz + nz * ALLEY_LONG)
                if use_at(*end, cells) in ("subdivision", "scattered"):
                    out.append(((px, pz), end))
                side = -side
                left += ALLEY_STEP
            left -= length
    return out


def patch_at(x, z, cells):
    """(use, id) of the patch at a place: use is 'town', 'highway', 'civic', 'subdivision', 'scattered', 'farm' or
    'grove', and id is the same everywhere in one patch."""
    wx = x + 70 * math.sin(z / 137) + 30 * math.sin(z / 41)  # ragged edges
    wz = z + 70 * math.sin(x / 151) + 30 * math.sin(x / 47)
    for n, (tx, tz, r) in enumerate(TOWNS):
        if math.hypot(wx - tx, wz - tz) < r:
            return "town", n
    if _off_highway(x, z, cells) < HIGHWAY_HALF:
        return "highway", 0
    i, k = math.floor(wx / CELL), math.floor(wz / CELL)
    near = [_seed(i + a, k + b) for a in (-1, 0, 1) for b in (-1, 0, 1)]
    seed = min(near, key=lambda s: (s[0] - wx) ** 2 + (s[1] - wz) ** 2)
    return seed[2], (seed[0], seed[1])


def use_at(x, z, cells):
    return patch_at(x, z, cells)[0]


def preview():
    from PIL import Image, ImageDraw, ImageFont
    colors = {"town": (230, 60, 60), "highway": (255, 160, 30), "civic": (190, 90, 230), "subdivision": (80, 160, 255),
              "scattered": (240, 220, 90), "farm": (80, 210, 90), "grove": (20, 110, 60)}
    n = 750
    over = Image.new("RGBA", (n, n))
    px = over.load()
    share = {}
    lines = highways()
    cells = _cells(lines)
    for u in range(n):
        for v in range(n):
            use = use_at((u + 0.5) / n * SIZE - SIZE / 2, (v + 0.5) / n * SIZE - SIZE / 2, cells)
            share[use] = share.get(use, 0) + 1
            px[u, v] = colors[use] + (115,)
    base = Image.open("assets/map/suburb_1e20f46b.png").convert("RGBA").resize((1500, 1500))
    out = Image.alpha_composite(base, over.resize((1500, 1500), Image.NEAREST))
    d = ImageDraw.Draw(out)
    f = ImageFont.truetype("arialbd.ttf", 28)
    def at(p):
        return ((p[0] + SIZE / 2) / SIZE * 1500, (p[1] + SIZE / 2) / SIZE * 1500)

    for line in lines:
        d.line([at(p) for p in line], fill=(255, 140, 0), width=6)
    lanes = alleys(lines, cells)
    for a, b in lanes:
        d.line([at(a), at(b)], fill="white", width=3)
    print("highway ways:", len(lines), "alleys:", len(lanes))
    for row, (use, color) in enumerate(colors.items()):
        d.rectangle((20, 20 + row * 40, 52, 52 + row * 40), fill=color, outline="black")
        d.text((64, 20 + row * 40), use, font=f, fill="white", stroke_width=4, stroke_fill="black")
    for (x, z, _), name in zip(TOWNS, ("Old Imus City Hall", "Bucandala II Hall", "Buhay na Tubig Hall")):
        u, v = at((x, z))
        d.ellipse((u - 12, v - 12, u + 12, v + 12), fill="white", outline="black", width=4)
        d.text((u + 18, v - 16), name, font=f, fill="white", stroke_width=4, stroke_fill="black")
    out.save("build/screenshots/villa_patches.png")
    print({u: "%d%%" % round(100 * c / (n * n)) for u, c in share.items()})


if __name__ == "__main__":
    preview()
