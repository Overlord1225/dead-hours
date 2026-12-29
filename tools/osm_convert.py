#!/usr/bin/env python3
"""Turns OpenStreetMap data into the game's map format (scripts/map_data.gd). Standard library only.

Usage: python tools/osm_convert.py --size 6016 --centre 14.417 120.940

Map data (c) OpenStreetMap contributors, ODbL. The name, brand and operator tags are never read.
World x is metres east of the centre, z metres south. The download is kept in build/osm/.
"""

import argparse
import hashlib
import json
import math
import os
import random
import time
import urllib.error
import urllib.parse
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CENTRE = (14.417, 120.940)  # lat, lon of world (0, 0); --centre changes it
CHUNK = 32
REGION = 16  # chunks along each side of a region file

OVERPASS = "https://overpass-api.de/api/interpreter"
USER_AGENT = "dead-hours-map-tool"
TILE = 1500.0  # meters, the largest side of one download
PAUSE = 2  # seconds between requests
BACKOFF = (10, 20, 40, 80, 160)  # seconds, when the server is busy
BUSY = (429, 502, 503, 504)
# Everything the whole conversion needs, so the buildings come from the same copy.
QUERY = """[out:json][timeout:120][bbox:%s];
(
way["highway"];way["waterway"];way["barrier"="wall"];
way["natural"~"^(water|wood)$"];relation["natural"~"^(water|wood)$"];
way["landuse"];relation["landuse"];
way["building"];relation["building"];
nwr["amenity"];nwr["shop"="mall"];
);
out geom;"""

ROADS = {"trunk": 14, "primary": 14, "secondary": 10, "tertiary": 8, "residential": 5, "unclassified": 5,
         "living_street": 5, "service": 5}
WATERWAYS = {"river": 16, "canal": 6, "stream": 6}
SOIL = ("farmland", "farmyard")
PLANTED = ("orchard", "forest")  # landuse; natural=wood too
TREES_PLANTED = 6  # per chunk
TREE_SHARE = 0.5  # of the other chunks get one tree


def meters_per_degree(lat):
    """Metres in one degree of latitude and of longitude at `lat` (WGS 84)."""
    p = math.radians(lat)
    return (111132.92 - 559.82 * math.cos(2 * p) + 1.175 * math.cos(4 * p),
            111412.84 * math.cos(p) - 93.5 * math.cos(3 * p))


def project(lat, lon):
    """World (x, z) in metres of a place."""
    per_lat, per_lon = meters_per_degree(CENTRE[0])
    return (lon - CENTRE[1]) * per_lon, (CENTRE[0] - lat) * per_lat


def bbox_of(size, margin=20):
    """(south, west, north, east) of the map, a little wider so that wide ways just outside are there too."""
    per_lat, per_lon = meters_per_degree(CENTRE[0])
    half = size / 2 + margin
    return (CENTRE[0] - half / per_lat, CENTRE[1] - half / per_lon,
            CENTRE[0] + half / per_lat, CENTRE[1] + half / per_lon)


# ---------------------------------------------------------------- download

def _tiles(bbox):
    south, west, north, east = bbox
    per_lat, per_lon = meters_per_degree((south + north) / 2)
    rows = max(1, math.ceil((north - south) * per_lat / TILE))
    cols = max(1, math.ceil((east - west) * per_lon / TILE))
    lat = [south + (north - south) * i / rows for i in range(rows + 1)]
    lon = [west + (east - west) * i / cols for i in range(cols + 1)]
    return [(lat[r], lon[c], lat[r + 1], lon[c + 1]) for r in range(rows) for c in range(cols)]


def _download(query, get):
    """The complete reply to one query, as bytes and parsed. Waits and asks again while the server is busy."""
    request = urllib.request.Request(OVERPASS, data=urllib.parse.urlencode({"data": query}).encode(),
                                     headers={"User-Agent": USER_AGENT})
    for wait in BACKOFF + (None,):
        try:
            with get(request, timeout=180) as answer:
                raw = answer.read()
        except urllib.error.HTTPError as e:
            if e.code not in BUSY or wait is None:
                raise
            problem = "HTTP %d" % e.code
            e.close()
        else:
            parsed = json.loads(raw)  # a reply cut short raises here
            if not isinstance(parsed.get("elements"), list):
                raise ValueError("reply has no elements")
            problem = parsed.get("remark")  # Overpass reports a timeout or full memory here, with part of the data
            if not problem:
                return raw, parsed
            if wait is None:
                raise OSError(problem)
        print("server busy (%s), waiting %d s" % (problem, wait), flush=True)
        time.sleep(wait)


def fetch(bbox, cache_dir, get=urllib.request.urlopen):
    """The OpenStreetMap elements in bbox (south, west, north, east), each once, sorted by type and id.
    Downloaded in tiles; a tile is cached only after a complete, readable reply."""
    os.makedirs(cache_dir, exist_ok=True)
    found = {}
    asked = False
    tiles = _tiles(bbox)
    for n, tile in enumerate(tiles):
        query = QUERY % ",".join("%.7f" % v for v in tile)
        path = os.path.join(cache_dir, "tile_%s.json" % hashlib.sha256(query.encode()).hexdigest()[:16])
        if os.path.exists(path):
            with open(path, "rb") as f:
                parsed = json.loads(f.read())
        else:
            if asked:
                time.sleep(PAUSE)
            asked = True
            print("downloading tile %d of %d" % (n + 1, len(tiles)), flush=True)
            raw, parsed = _download(query, get)
            with open(path + ".part", "wb") as f:
                f.write(raw)
            os.replace(path + ".part", path)
        for e in parsed["elements"]:
            found[(e["type"], e["id"])] = e
    return [found[key] for key in sorted(found)]


# ---------------------------------------------------------------- shapes

def rasterize(points, width):
    """Axis-aligned rects [x, z, w, d] in whole metres that cover a line of `width` through `points` (world metres).
    A slanted line becomes steps small enough that each rect overlaps the next."""
    step = max(2, width // 3)  # the most a rect is offset from the next one, less than any width
    out = []
    for (x0, z0), (x1, z1) in zip(points, points[1:]):
        flip = abs(z1 - z0) > abs(x1 - x0)  # work along the longer axis
        a, c, b, d = (z0, x0, z1, x1) if flip else (x0, z0, x1, z1)
        if a > b:
            a, c, b, d = b, d, a, c
        pieces = max(1, math.ceil(abs(d - c) / step))
        for i in range(pieces):
            lo = a + (b - a) * i / pieces
            hi = a + (b - a) * (i + 1) / pieces
            mid = c + (d - c) * (i + 0.5) / pieces
            if i == 0:
                lo -= width / 2  # past the ends, so that bends have no notch
            if i == pieces - 1:
                hi += width / 2
            start = math.floor(lo)
            side = math.floor(mid - width / 2 + 0.5)
            rect = [start, side, math.ceil(hi) - start, width]
            out.append([rect[1], rect[0], rect[3], rect[2]] if flip else rect)
    return out


class _Cells:
    """A set of 1 m cells of the map, one bit each: {(cx, cz): [a row of 32 bits for every z]}."""

    def __init__(self, half):
        self.half = half
        self.chunks = {}

    def paint(self, x, z, w, d):
        x0, x1 = max(x, -self.half), min(x + w, self.half)
        if x1 <= x0:
            return
        for row in range(max(z, -self.half), min(z + d, self.half)):
            cz, i = divmod(row, CHUNK)
            for cx in range(x0 // CHUNK, (x1 - 1) // CHUNK + 1):
                a = max(x0 - cx * CHUNK, 0)
                b = min(x1 - cx * CHUNK, CHUNK)
                rows = self.chunks.get((cx, cz))
                if rows is None:
                    rows = self.chunks[(cx, cz)] = [0] * CHUNK
                rows[i] |= ((1 << (b - a)) - 1) << a

    def fill(self, segments):
        """Paints the cells whose centre is inside the closed rings that `segments` make (even-odd, so inner rings
        are holes)."""
        crossings = {}  # row -> where the edges cross its middle
        for (x0, z0), (x1, z1) in segments:
            if z0 == z1:
                continue
            if z0 > z1:
                x0, z0, x1, z1 = x1, z1, x0, z0
            for row in range(max(math.ceil(z0 - 0.5), -self.half), min(math.ceil(z1 - 0.5), self.half)):
                crossings.setdefault(row, []).append(x0 + (x1 - x0) * (row + 0.5 - z0) / (z1 - z0))
        for row, xs in crossings.items():
            xs.sort()
            for a, b in zip(xs[::2], xs[1::2]):
                left = math.ceil(a - 0.5)
                self.paint(left, row, math.ceil(b - 0.5) - left, 1)

    def has(self, x, z):
        rows = self.chunks.get((x // CHUNK, z // CHUNK))
        return rows is not None and bool(rows[z % CHUNK] >> (x % CHUNK) & 1)

    def subtract(self, other):
        for key, rows in self.chunks.items():
            cut = other.chunks.get(key)
            if cut:
                self.chunks[key] = [a & ~b for a, b in zip(rows, cut)]

    def rects(self):
        """[x, z, w, d] rects that cover the cells without overlapping, none across a chunk border."""
        out = []
        for cx, cz in sorted(self.chunks):
            growing = {}  # (from, to) of a run -> its first row
            for i, row in enumerate(self.chunks[(cx, cz)] + [0]):
                runs = set()
                while row:
                    a = (row & -row).bit_length() - 1
                    rest = row >> a
                    n = (~rest & (rest + 1)).bit_length() - 1
                    runs.add((a, a + n))
                    row &= ~(((1 << n) - 1) << a)
                for run in sorted(set(growing) - runs):
                    first = growing.pop(run)
                    out.append([cx * CHUNK + run[0], cz * CHUNK + first, run[1] - run[0], i - first])
                for run in runs:
                    growing.setdefault(run, i)
        return out


# ---------------------------------------------------------------- terrain

def _line(geometry):
    return [project(p["lat"], p["lon"]) for p in geometry]


def _area(element):
    """The edges of the rings of a closed way or a multipolygon relation, or [] if they do not close."""
    if element["type"] == "way":
        parts = [element.get("geometry")]
    else:
        parts = [m.get("geometry") for m in element.get("members", []) if m.get("type") == "way"]
    edges = []
    ends = set()  # points where an odd number of parts end
    for part in parts:
        if not part:
            return []
        for p in (part[0], part[-1]):
            ends ^= {(p["lat"], p["lon"])}
        points = _line(part)
        edges.extend(zip(points, points[1:]))
    return [] if ends else edges


def _wall_units(points):
    """The 1 m pieces (along x, x, z) of a wall through `points`; a slanted stretch becomes stair steps."""
    out = []
    corners = [(math.floor(x + 0.5), math.floor(z + 0.5)) for x, z in points]
    for (x, z), (x1, z1) in zip(corners, corners[1:]):
        nx, nz = abs(x1 - x), abs(z1 - z)
        sx, sz = 1 if x1 > x else -1, 1 if z1 > z else -1
        i = k = 0
        while i < nx or k < nz:
            if (2 * i + 1) * nz < (2 * k + 1) * nx:
                out.append((True, min(x, x + sx), z))
                x += sx
                i += 1
            else:
                out.append((False, x, min(z, z + sz)))
                z += sz
                k += 1
    return out


def _walls(lines, roads, water, half):
    """The 1 m pieces of all walls: cut where they run along the middle of a road or water, then thinned so that
    none are 1 m apart (GEOM.too_close) - two side by side on neighbouring lines, or a 1 m opening on one line."""
    def blocked(h, x, z):  # both cells beside it are road, or both water
        other = (x, z - 1) if h else (x - 1, z)
        return any(c.has(x, z) and c.has(*other) for c in (roads, water))

    def crowded(h, x, z):
        return any(((h, x, z + o) if h else (h, x + o, z)) in kept for o in (-1, 1))

    kept = set()
    for points in lines:
        for h, x, z in _wall_units(points):
            # A wall on the line of the east or south map edge would belong to a chunk outside the map.
            if -half <= x < half and -half <= z < half and not blocked(h, x, z) and not crowded(h, x, z):
                kept.add((h, x, z))
    for h, x, z in sorted(kept):
        def along(n):
            return (h, x + n, z) if h else (h, x, z + n)

        if (h, x, z) in kept and along(1) not in kept and along(2) in kept:  # a 1 m opening: close or widen it
            gap = along(1)
            if blocked(*gap) or crowded(*gap):
                kept.remove(along(2))
            else:
                kept.add(gap)
    return kept


def _segments(units):
    """[x0, z0, x1, z1] walls from 1 m pieces, joined, none across a chunk border."""
    out = []
    for h, line, at in sorted((h, z, x) if h else (h, x, z) for h, x, z in units):
        last = out[-1] if out else None
        if last and last[0] == h and last[1] == line and last[3] == at and at % CHUNK:
            last[3] = at + 1
        else:
            out.append([h, line, at, at + 1])
    return [[a, line, b, line] if h else [line, a, line, b] for h, line, a, b in out]


def _trees(planted, blocked, half):
    """Up to TREES_PLANTED trees in each chunk of planted land, elsewhere at most one, 2 m clear of everything in
    `blocked`. The choice depends only on the chunk, so the same data gives the same trees."""
    out = []
    for cx in range(-half // CHUNK, half // CHUNK):
        for cz in range(-half // CHUNK, half // CHUNK):
            rng = random.Random("trees %d %d" % (cx, cz))
            taken = blocked.chunks.get((cx, cz), [0] * CHUNK)
            rows = planted.chunks.get((cx, cz))
            if rows:
                spots = [(x, z) for z in range(2, CHUNK - 2) for x in range(2, CHUNK - 2) if rows[z] >> x & 1]
                rng.shuffle(spots)
                wanted = TREES_PLANTED
            elif rng.random() < TREE_SHARE:
                spots = [(rng.randrange(2, CHUNK - 2), rng.randrange(2, CHUNK - 2)) for _ in range(8)]
                wanted = 1
            else:
                continue
            chosen = []
            for x, z in spots:
                if len(chosen) == wanted:
                    break
                if any(taken[r] >> (x - 2) & 31 for r in range(z - 2, z + 3)):
                    continue
                if any(abs(x - a) < 3 and abs(z - b) < 3 for a, b in chosen):
                    continue
                chosen.append((x, z))
            out.extend([cx * CHUNK + x + 0.5, cz * CHUNK + z + 0.5] for x, z in chosen)
    return out


def terrain(elements, size):
    """{roads, water, soil: [[x, z, w, d]], walls: [[x0, z0, x1, z1]], trees: [[x, z]]} of a size x size map,
    everything inside it and cut to chunks. `size` is a multiple of two chunks."""
    half = size // 2
    roads, water, soil, planted = (_Cells(half) for _ in range(4))
    wall_lines = []
    skipped = 0
    for e in sorted(elements, key=lambda e: (e["type"], e["id"])):
        tags = e.get("tags", {})
        way = e["type"] == "way" and e.get("geometry")
        if way:
            width = ROADS.get(tags.get("highway"))
            if width:
                for rect in rasterize(_line(e["geometry"]), width):
                    roads.paint(*rect)
            width = WATERWAYS.get(tags.get("waterway"))
            if width and tags.get("tunnel", "no") == "no":  # a culvert or buried stream is not seen
                for rect in rasterize(_line(e["geometry"]), width):
                    water.paint(*rect)
            if tags.get("barrier") == "wall":
                wall_lines.append(_line(e["geometry"]))
        if not way and e["type"] != "relation":
            continue
        cells = None
        if tags.get("natural") == "water" or tags.get("waterway") == "riverbank":
            cells = water
        elif tags.get("landuse") in SOIL:
            cells = soil
        elif tags.get("landuse") in PLANTED or tags.get("natural") == "wood":
            cells = planted
        if cells:
            edges = _area(e)
            skipped += not edges
            cells.fill(edges)
    if skipped:
        print("skipped %d areas whose outline does not close" % skipped)

    water.subtract(roads)  # a road over water is a bridge
    soil.subtract(roads)
    soil.subtract(water)
    units = _walls(wall_lines, roads, water, half)

    blocked = _Cells(half)
    for cells in (roads, water, soil):
        for key, rows in cells.chunks.items():
            old = blocked.chunks.get(key, [0] * CHUNK)
            blocked.chunks[key] = [a | b for a, b in zip(old, rows)]
    for h, x, z in units:  # the cells on both sides of the wall
        blocked.paint(*((x, z - 1, 1, 2) if h else (x - 1, z, 2, 1)))

    return {"roads": roads.rects(), "water": water.rects(), "walls": _segments(units), "soil": soil.rects(),
            "trees": _trees(planted, blocked, half)}


# ---------------------------------------------------------------- writing

def chunk_terrain(land):
    """{(cx, cz): chunk dict} from what terrain() returns: each entry under the chunk of its min corner."""
    chunks = {}
    for key, entries in land.items():
        for entry in entries:
            c = (math.floor(entry[0] / CHUNK), math.floor(entry[1] / CHUNK))
            chunks.setdefault(c, {}).setdefault(key, []).append(entry)
    return chunks


def _write_json(path, value):
    """One line, sorted keys: the map's data_hash does not depend on git's line ending settings."""
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(json.dumps(value, sort_keys=True, separators=(",", ":"), ensure_ascii=False) + "\n")


def _reached(entry, template):
    """The chunks a large building reaches: its walls (the east and south ones lie on its end) and pumps."""
    x, z = entry["x"], entry["z"]
    w, d = template["size"]
    out = {(cx, cz) for cx in range(x // CHUNK, (x + w) // CHUNK + 1) for cz in range(z // CHUNK, (z + d) // CHUNK + 1)}
    out |= {(math.floor((x + px) / CHUNK), math.floor((z + pz) / CHUNK)) for px, pz in template.get("pumps", [])}
    return out


def write_map(out_dir, chunks, large, meta, templates):
    """Writes a map in the region format of scripts/map_data.gd. chunks: {(cx, cz): chunk dict}; large:
    [{template, x, z}] in id order; meta: map.json without format and region; templates: buildings.json."""
    regions = {}

    def region(cx, cz):
        return regions.setdefault((cx // REGION, cz // REGION), {"chunks": {}, "large": []})

    for (cx, cz), chunk in chunks.items():
        chunk = {key: value for key, value in chunk.items() if value}
        if chunk:
            region(cx, cz)["chunks"]["%d_%d" % (cx, cz)] = chunk
    for number, b in enumerate(large):
        entry = {"id": number, "template": b["template"], "x": b["x"], "z": b["z"]}
        reached = _reached(entry, templates[b["template"]])
        for key in sorted({(cx // REGION, cz // REGION) for cx, cz in reached}):
            region(key[0] * REGION, key[1] * REGION)["large"].append(entry)

    folder = os.path.join(out_dir, "regions")
    os.makedirs(folder, exist_ok=True)
    for name in os.listdir(folder):
        if name.endswith(".json"):
            os.remove(os.path.join(folder, name))  # left by an earlier run
    for (rx, rz), data in regions.items():
        _write_json(os.path.join(folder, "%d_%d.json" % (rx, rz)), data)
    _write_json(os.path.join(out_dir, "map.json"), dict(meta, format=1, region=REGION))
    _write_json(os.path.join(out_dir, "buildings.json"), templates)


# ---------------------------------------------------------------- command line

def _road_spawn(land):
    """The middle of the road rect nearest the centre that has room around it and no wall on it."""
    walls = {(x, z) for x0, z0, x1, z1 in land["walls"]
             for x in range(x0, max(x1, x0 + 1)) for z in range(z0, max(z1, z0 + 1))}
    for x, z, w, d in sorted(land["roads"], key=lambda r: (r[0] + r[2] / 2) ** 2 + (r[1] + r[3] / 2) ** 2):
        px, pz = x + w // 2, z + d // 2
        if w >= 3 and d >= 3 and not any((px + i, pz + k) in walls for i in (-1, 0, 1) for k in (-1, 0, 1)):
            return [px, pz]
    raise SystemExit("no road to spawn on")


def main():
    global CENTRE
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--size", type=int, default=6016, help="side of the map in metres, a multiple of 64")
    parser.add_argument("--centre", type=float, nargs=2, default=CENTRE, metavar=("LAT", "LON"))
    parser.add_argument("--cache", default=os.path.join(ROOT, "build", "osm"))
    parser.add_argument("--out", default=os.path.join(ROOT, "build", "osm_preview"), help="the map folder to write")
    args = parser.parse_args()
    if args.size <= 0 or args.size % (2 * CHUNK):
        parser.error("--size must be a multiple of %d" % (2 * CHUNK))
    CENTRE = tuple(args.centre)

    started = time.time()
    elements = fetch(bbox_of(args.size), args.cache)
    counts = {}
    for e in elements:
        tags = e.get("tags", {})
        for key in ("highway", "waterway", "natural", "barrier", "landuse", "building", "amenity"):
            if key in tags:
                counts[key] = counts.get(key, 0) + 1
    print("%d elements in %.1f s: %s" % (len(elements), time.time() - started, sorted(counts.items())))

    started = time.time()
    land = terrain(elements, args.size)
    print("terrain in %.1f s: %s" % (time.time() - started, {key: len(value) for key, value in land.items()}))

    half = args.size // 2
    meta = {"name": os.path.basename(args.out), "chunk_min": [-half // CHUNK] * 2,
            "chunk_max": [half // CHUNK - 1] * 2, "spawn_points": [_road_spawn(land)]}
    started = time.time()
    write_map(args.out, chunk_terrain(land), [], meta, {})
    print("wrote %s in %.1f s" % (args.out, time.time() - started))


if __name__ == "__main__":
    main()
