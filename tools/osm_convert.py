#!/usr/bin/env python3
"""Turns OpenStreetMap data into the game's map format (scripts/map_data.gd). Standard library only.

Usage: python tools/osm_convert.py --size 6016 --centre 14.417 120.940

Map data (c) OpenStreetMap contributors, ODbL. The name, brand and operator tags are never read.
World x is metres east of the centre, z metres south. The download is kept in build/osm/.
"""

import argparse
import bisect
import hashlib
import json
import math
import os
import random
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
import zlib

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from suburb_templates import TEMPLATES, hall, rotate  # noqa: E402
import villa_patches  # noqa: E402
import villa_settle  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CENTRE = (14.417, 120.940)  # lat, lon of world (0, 0); --centre changes it
CHUNK = 32
REGION = 16  # chunks along each side of a region file
REV = 19  # map.json "rev": raise it when a rebuilt map no longer fits old saves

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
# Asked for on its own, so that it did not replace the copy of everything else.
SHOP_QUERY = """[out:json][timeout:120][bbox:%s];
nwr["shop"];
out geom;"""

ROADS = {"trunk": 14, "primary": 14, "secondary": 10, "tertiary": 8, "residential": 8, "unclassified": 8,
         "living_street": 8, "service": 5}
ROADS.update({kind + "_link": 5 for kind in ("motorway", "trunk", "primary", "secondary", "tertiary")})  # ramps
ALLEY_WIDE = 3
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


def fetch(bbox, cache_dir, get=urllib.request.urlopen, ask=QUERY):
    """The OpenStreetMap elements in bbox (south, west, north, east), each once, sorted by type and id.
    Downloaded in tiles; a tile is cached only after a complete, readable reply."""
    os.makedirs(cache_dir, exist_ok=True)
    found = {}
    asked = False
    tiles = _tiles(bbox)
    for n, tile in enumerate(tiles):
        query = ask % ",".join("%.7f" % v for v in tile)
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


def terrain(elements, size, lanes=()):
    """{roads, water, soil: [[x, z, w, d]], walls: [], trees: [[x, z]]} of a size x size map, everything inside it
    and cut to chunks. `size` is a multiple of two chunks. The walls are the yard fences that open_up() adds; the
    wall lines of OpenStreetMap are left out."""
    half = size // 2
    roads, water, soil, planted = (_Cells(half) for _ in range(4))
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

    for lane in lanes:  # alleys off the highways
        for rect in rasterize(lane, ALLEY_WIDE):
            roads.paint(*rect)
    water.subtract(roads)  # a road over water is a bridge
    soil.subtract(roads)
    soil.subtract(water)

    blocked = _Cells(half)
    for cells in (roads, water, soil):
        for key, rows in cells.chunks.items():
            old = blocked.chunks.get(key, [0] * CHUNK)
            blocked.chunks[key] = [a | b for a, b in zip(old, rows)]

    return {"roads": roads.rects(), "water": water.rects(), "walls": [], "soil": soil.rects(),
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


def _json_bytes(value):
    """One line, sorted keys: the map's data_hash does not depend on git's line ending settings."""
    return (json.dumps(value, sort_keys=True, separators=(",", ":"), ensure_ascii=False) + "\n").encode("utf-8")


def _write_json(path, value):
    with open(path, "wb") as f:
        f.write(_json_bytes(value))


def _reached(entry, template):
    """The chunks a large building reaches: its walls (the east and south ones lie on its end) and pumps."""
    x, z = entry["x"], entry["z"]
    w, d = template["size"]
    out = {(cx, cz) for cx in range(x // CHUNK, (x + w) // CHUNK + 1) for cz in range(z // CHUNK, (z + d) // CHUNK + 1)}
    out |= {(math.floor((x + px) / CHUNK), math.floor((z + pz) / CHUNK)) for px, pz in template.get("pumps", [])}
    return out


def write_map(out_dir, chunks, large, meta, templates, districts=None):
    """Writes a map in the region format of scripts/map_data.gd, read on demand. chunks: {(cx, cz): chunk dict};
    large: [{template, x, z}] in id order; meta: map.json without format, region and hash; templates:
    buildings.json; districts: {(cx, cz): id of one of meta's zones}."""
    regions = {}

    def region(cx, cz):
        return regions.setdefault((cx // REGION, cz // REGION), {"chunks": {}, "large": []})

    (x0, z0), (x1, z1) = meta["chunk_min"], meta["chunk_max"]
    for rx in range(x0 // REGION, x1 // REGION + 1):
        for rz in range(z0 // REGION, z1 // REGION + 1):
            region(rx * REGION, rz * REGION)  # every region of the map has a file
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
    mark = {zone["id"]: str(i) for i, zone in enumerate(meta.get("zones", []))}
    districts = districts or {}
    for (rx, rz), data in regions.items():
        data["zones"] = ["".join(mark.get(districts.get((rx * REGION + x, rz * REGION + z)), ".")
                                 for x in range(REGION)) for z in range(REGION)]
        _write_json(os.path.join(folder, "%d_%d.json" % (rx, rz)), data)
    _write_json(os.path.join(out_dir, "buildings.json"), templates)

    meta = dict(meta, format=1, region=REGION)
    digest = hashlib.sha256()
    names = sorted("%d_%d.json" % key for key in regions)
    for name, path in [("buildings.json", os.path.join(out_dir, "buildings.json"))] \
            + [(name, os.path.join(folder, name)) for name in names]:
        with open(path, "rb") as f:
            digest.update(name.encode() + f.read())
    digest.update(_json_bytes(meta))  # map.json as written, without the hash
    _write_json(os.path.join(out_dir, "map.json"), dict(meta, hash=digest.hexdigest()))


# ---------------------------------------------------------------- buildings: footprints

GROUNDS = {"school": "school", "kindergarten": "school", "college": "school", "university": "school",
           "clinic": "clinic", "doctors": "clinic", "dentist": "clinic", "hospital": "hospital",
           "place_of_worship": "worship", "fuel": "fuel", "marketplace": "market", "townhall": "civic",
           "pharmacy": "pharmacy", "police": "police", "restaurant": "eatery", "fast_food": "eatery"}
SHOP_KINDS = ("pharmacy", "eatery", "sari", "supermarket", "grocery", "hardware", "shop")  # fuel goes before these
# No template for a bank. Any other shop=* is a "shop".
SHOPS = {"mall": "mall", "chemist": "pharmacy", "pharmacy": "pharmacy", "medical_supply": "pharmacy",
         "convenience": "sari", "general": "sari", "kiosk": "sari", "variety_store": "sari",
         "supermarket": "supermarket", "grocery": "grocery", "greengrocer": "grocery",
         "hardware": "hardware", "doityourself": "hardware"}
BUILDING_KINDS = {"school": "school", "kindergarten": "school", "university": "school", "hospital": "hospital",
                  "church": "worship", "chapel": "worship", "cathedral": "worship", "mosque": "worship",
                  "mall": "mall"}
# The building types (the "look" of tools/suburb_templates.py) that serve a use found in OpenStreetMap.
KIND_TYPES = {"school": ("school_2f",), "clinic": ("health_station",), "hospital": ("health_station",),
              "worship": ("chapel",), "fuel": ("gas_station",), "market": ("public_market",), "mall": ("public_market",),
              "civic": ("barangay_hall",), "pharmacy": ("pharmacy",), "police": ("police_station",),
              "eatery": ("carinderia",), "sari": ("sari_sari_house",), "supermarket": ("sari_sari_house",),
              "grocery": ("sari_sari_house",), "hardware": ("hardware_store",),
              "shop": ("shophouse", "sari_sari_house", "carinderia", "pharmacy", "hardware_store")}
# What an unnamed footprint becomes, in parts of a thousand: mostly homes, the rest what a barangay has.
MIX = (("rowhouse_social", 90), ("rowhouse_econ", 100), ("duplex", 70), ("single_econ", 170), ("townhouse", 90),
       ("bungalow", 150), ("house_two", 110), ("farmhouse", 40), ("nipa_hut", 20), ("bahay_kubo", 10), ("shophouse", 15), ("sari_sari_house", 80), ("carinderia", 25),
       ("pharmacy", 10), ("hardware_store", 10), ("chapel", 6), ("health_station", 5), ("covered_court", 4),
       ("barangay_hall", 4), ("school_2f", 3), ("police_station", 2), ("public_market", 1))
HOUSE_KINDS = ("house", "shack", "rowhouse", "apartment")  # template kinds that serve as a house
SMALL_HOMES = ("rowhouse_social", "rowhouse_econ", "single_econ")  # where the pick does not fit
HALL_OVER = 600  # m2
HALL_MAX = (32, 24)
HALL_STEP = 8  # hall sides go in these steps: every size is a template that the game reads at load
MOVE = 6  # meters a building may move from its footprint, in steps of 2
OFFSETS = sorted(((dx, dz) for dx in range(-MOVE, MOVE + 1, 2) for dz in range(-MOVE, MOVE + 1, 2)),
                 key=lambda o: (o[0] * o[0] + o[1] * o[1], o))
PUBLIC = ("civic", "school", "hospital", "police", "clinic", "worship", "market")  # may move as far as fuel
FUEL_MOVE = 16  # a fuel station may move this far, to get its forecourt off the road
FUEL_OFFSETS = sorted(((dx, dz) for dx in range(-FUEL_MOVE, FUEL_MOVE + 1, 2) for dz in range(-FUEL_MOVE, FUEL_MOVE + 1, 2)),
                      key=lambda o: (o[0] * o[0] + o[1] * o[1], o))
WIDE_MOVE = 30  # meters a real school, shop or hall may move on the crowded map by patch
WIDE_OFFSETS = sorted(((dx, dz) for dx in range(-WIDE_MOVE, WIDE_MOVE + 1, 3) for dz in range(-WIDE_MOVE, WIDE_MOVE + 1, 3)),
                      key=lambda o: (o[0] * o[0] + o[1] * o[1], o))
# Meters of open ground a building keeps round itself; lots do not overlap, so two neighbours stand the sum apart.
LOT_MAIN = 4  # along the main roads
LOT_CENTRE = 5  # where the shops and public buildings are
LOT_TOWN = 7
LOT_EDGE = 11  # the outer EDGE meters stay open
EDGE = 500
MAIN_ROADS = ("trunk", "primary", "secondary", "tertiary")
MAIN_REACH = 2  # cells of 64 m each way from a main road
CENTRE_USES = 6  # buildings with a use in a cell of 256 m make it and the cells round it a centre
VERGE = 4  # meters between a building and a road or water


def _own_kind(tags):
    shop = tags.get("shop", "no")
    if shop == "mall":
        return "mall"
    kind = GROUNDS.get(tags.get("amenity")) or BUILDING_KINDS.get(tags.get("building"))
    return kind or (None if shop in ("no", "vacant") else SHOPS.get(shop, "shop"))


def _box(points):
    """(centre x, centre z, width, depth) of the axis-aligned box of a footprint turned to the grid: the angle of
    its walls (modulo 90 degrees, weighted by length) is taken out first."""
    sx = sz = 0.0
    for (x0, z0), (x1, z1) in zip(points, points[1:]):
        length = math.hypot(x1 - x0, z1 - z0)
        angle = 4 * math.atan2(z1 - z0, x1 - x0)
        sx += length * math.cos(angle)
        sz += length * math.sin(angle)
    turn = math.atan2(sz, sx) / 4  # -45 to 45 degrees
    cos, sin = math.cos(turn), math.sin(turn)
    us = [x * cos + z * sin for x, z in points]
    vs = [z * cos - x * sin for x, z in points]
    u, v = (min(us) + max(us)) / 2, (min(vs) + max(vs)) / 2
    return u * cos - v * sin, u * sin + v * cos, max(us) - min(us), max(vs) - min(vs)


def _inside(x, z, points):
    """True if (x, z) is inside the closed ring `points` (even-odd)."""
    hit = False
    for (x0, z0), (x1, z1) in zip(points, points[1:]):
        if (z0 > z) != (z1 > z) and x < x0 + (x1 - x0) * (z - z0) / (z1 - z0):
            hit = not hit
    return hit


def footprints(elements, size):
    """[{id, x, z, w, d, kind, levels}] of the buildings whose middle is on the map: the box of each footprint and
    its use (kind is None for a house). Amenities marked by a node or by grounds go to one building each."""
    half = size / 2
    out, marks = [], []
    buckets = {}
    for e in sorted(elements, key=lambda e: (e["type"], e["id"])):
        tags = e.get("tags", {})
        if tags.get("building", "no") == "no":
            kind = _own_kind(tags)
            if kind:
                marks.append((e, kind))
            continue
        if e["type"] == "way":
            points = _line(e.get("geometry") or [])
        else:
            points = [p for m in e.get("members", []) if m.get("role") == "outer" and m.get("geometry")
                      for p in _line(m["geometry"])]
        if len(points) < 3:
            continue
        x, z, w, d = _box(points)
        if not (-half < x < half and -half < z < half):
            continue
        try:
            levels = float(tags.get("building:levels", 1))
        except ValueError:
            levels = 1.0
        b = {"id": e["id"], "x": x, "z": z, "w": w, "d": d, "kind": _own_kind(tags), "levels": levels}
        buckets.setdefault((int(x // 64), int(z // 64)), []).append((len(out), points))
        out.append(b)

    for e, kind in sorted(marks, key=lambda m: m[1] != "fuel"):  # pumps first: a station's shop is not the station
        if e["type"] == "node":
            x, z = project(e["lat"], e["lon"])
            ring = None
            reach = [(x, z)]
        else:
            ring = _line(e.get("geometry") or [])
            if not ring:
                continue
            reach = ring
        xs, zs = [p[0] for p in reach], [p[1] for p in reach]
        near = [entry for i in range(int(min(xs) // 64) - 1, int(max(xs) // 64) + 2)
                for k in range(int(min(zs) // 64) - 1, int(max(zs) // 64) + 2) for entry in buckets.get((i, k), [])]
        if ring is None:
            found = [n for n, points in near if _inside(x, z, points)]
        else:
            found = [n for n, _ in near if _inside(out[n]["x"], out[n]["z"], ring)]
        if found:
            best = max(found, key=lambda n: (out[n]["w"] * out[n]["d"], -n))
            if out[best]["kind"] is None or kind == "fuel" and out[best]["kind"] in SHOP_KINDS:
                out[best]["kind"] = kind
        elif kind == "fuel":  # pumps matter to the game, so a station without a building gets one
            x, z = sum(xs) / len(xs), sum(zs) / len(zs)
            if -half < x < half and -half < z < half:
                out.append({"id": e["id"], "x": x, "z": z, "w": 12.0, "d": 8.0, "kind": "fuel", "levels": 1.0})
    return out


# ---------------------------------------------------------------- buildings: templates

def _ground_walls(t):
    """The ground floor wall segments of a template at (0, 0), as GEOM.wall_segments and stair_walls make them."""
    w, d = t["size"]
    doors = ([("s", t["door_x"])] if t["door_x"] >= 0 else []) + [(dr["side"], dr["at"]) for dr in t.get("doors", [])]
    out = []
    for side, line, length in (("n", 0, w), ("s", d, w), ("w", 0, d), ("e", w, d)):
        start = 0
        for at in sorted(a for s, a in doors if s == side) + [length + 1]:
            if at - 1 > start:
                end = min(at - 1, length)
                out.append([start, line, end, line] if side in "ns" else [line, start, line, end])
            start = max(start, at + 1)
    out += t.get("walls", [])
    for st in t.get("stairs", []):
        if st["floor"] == 0:
            x, z = st["at"]
            sw, sd = (3, 5) if st["dir"] in "ns" else (5, 3)
            ends = {"n": [x, z, x + sw, z], "s": [x, z + sd, x + sw, z + sd],
                    "w": [x, z, x, z + sd], "e": [x + sw, z, x + sw, z + sd]}
            sides = ([[x, z, x, z + sd], [x + sw, z, x + sw, z + sd]] if st["dir"] in "ns"
                     else [[x, z, x + sw, z], [x, z + sd, x + sw, z + sd]])
            out += sides + [ends[st["dir"]]]
    return out


def _doors(t):
    """(gap cells and the cell outside, the cell inside) of every door of a template at (0, 0)."""
    w, d = t["size"]
    doors = ([("s", t["door_x"])] if t["door_x"] >= 0 else []) + [(dr["side"], dr["at"]) for dr in t.get("doors", [])]
    out = []
    for side, at in doors:
        x, z = {"n": (at, 0), "s": (at, d), "w": (0, at), "e": (w, at)}[side]
        ox, oz = {"n": (0, -1), "s": (0, 1), "w": (-1, 0), "e": (1, 0)}[side]
        bx, bz = (0, 1) if side in "we" else (1, 0)
        out.append(([(x - bx, z - bz), (x, z), (x + ox, z + oz)], (x - ox, z - oz)))
    return out


class Catalog:
    """The templates by name ("<id>@<side>", halls "hall_<w>x<d>@<side>"), each made once."""

    def __init__(self):
        self.used = {}
        self._shapes = {}

    def template(self, name):
        t = self.used.get(name)
        if t is None:
            base, side = name.split("@")
            if base.startswith("hall_"):
                w, d = (int(v) for v in base[5:].split("x"))
                made = hall(w, d)
            else:
                made = TEMPLATES[base]
            t = self.used[name] = rotate(made, side)
        return t

    def shape(self, name):
        """What placing needs of a template: size, doors, pumps (cells) and ground containers (cells)."""
        s = self._shapes.get(name)
        if s is None:
            t = self.template(name)
            pumps = [(math.floor(x), math.floor(z)) for x, z in t.get("pumps", [])]
            boxes = [(math.floor(x), math.floor(z)) for x, z in (c["pos"] for c in t.get("containers", []))]
            s = self._shapes[name] = {"size": t["size"], "doors": _doors(t), "pumps": pumps,
                                      "containers": boxes + pumps, "walls": _ground_walls(t)}
        return s


def _candidates(catalog, fp, side):
    """Template names to try for a footprint turned with its front to `side`, the best first. The footprint's id picks
    the type, so neighbours differ."""
    def mixed(*types):
        names = [n for n, t in TEMPLATES.items() if t["look"] in types]
        names.sort(key=lambda n: (zlib.crc32(("%s %s" % (fp["id"], n)).encode()), n))
        return [n + "@" + side for n in names]

    w, d = fp["w"], fp["d"]
    roll = zlib.crc32(("type %s" % fp["id"]).encode())
    small = mixed(*SMALL_HOMES)[:3]
    kind = fp["kind"]
    if kind:
        types = KIND_TYPES[kind]
        first = types[roll % len(types)]
        return mixed(first)[:4] + mixed(*(t for t in types if t != first))[:4] + small
    if w * d > HALL_OVER:
        wide = (d, w) if side in "ew" else (w, d)
        sizes = [[max(8, min(int(v * scale), most) // HALL_STEP * HALL_STEP) for v, most in zip(wide, HALL_MAX)]
                 for scale in (1.0, 0.5)]
        return ["hall_%dx%d@%s" % (hw, hd, side) for hw, hd in sizes] + small
    left = roll % sum(n for _, n in MIX)
    for name, parts in MIX:
        left -= parts
        if left < 0:
            break
    return mixed(name)[:4] + small


def _floor_area(catalog, name):
    w, d = catalog.template(name)["size"]
    return w * d


# ---------------------------------------------------------------- buildings: placing

def _buckets_of(x0, z0, x1, z1):
    return [(i, k) for i in range(x0 // CHUNK, x1 // CHUNK + 1) for k in range(z0 // CHUNK, z1 // CHUNK + 1)]


class _Ground:
    """Where buildings may go: roads, water and what is placed already."""

    def __init__(self, land, size, lot=None, verge=None):
        self.verge = VERGE if verge is None else verge  # m kept from roads and water
        self.lot = lot or (lambda x, z: LOT_TOWN)  # (x, z) -> meters of open ground there
        self.half = size // 2
        self.taken = _Cells(self.half)  # road and water cells
        for x, z, w, d in land["roads"] + land["water"]:
            self.taken.paint(x, z, w, d)
        self.roads = {}
        for x, z, w, d in land["roads"]:
            self.roads.setdefault((x // CHUNK, z // CHUNK), []).append((x, z, x + w, z + d))
        self.near = {}  # bucket -> lots (x0, z0, x1, z1)

    def side_to_road(self, x, z, w, d):
        """The side of a box nearest a road; "s" if there is none within about 100 m."""
        cx, cz = int(x // CHUNK), int(z // CHUNK)
        rects = []
        for ring in range(4):
            rects = [r for i in range(cx - ring - 1, cx + ring + 2) for k in range(cz - ring - 1, cz + ring + 2)
                     for r in self.roads.get((i, k), ())]
            if rects:
                break
        best, side = None, "s"
        for name, px, pz in (("s", x, z + d / 2), ("n", x, z - d / 2), ("e", x + w / 2, z), ("w", x - w / 2, z)):
            for x0, z0, x1, z1 in rects:
                gap = max(x0 - px, 0, px - x1) ** 2 + max(z0 - pz, 0, pz - z1) ** 2
                if best is None or gap < best:
                    best, side = gap, name
        return side

    def _clear(self, x, z, w, d):
        """True if no cell of the rect is road or water."""
        chunks = self.taken.chunks
        for cx in range(x // CHUNK, (x + w - 1) // CHUNK + 1):
            a = max(x - cx * CHUNK, 0)
            mask = ((1 << (min(x + w - cx * CHUNK, CHUNK) - a)) - 1) << a
            for row in range(z, z + d):
                rows = chunks.get((cx, row // CHUNK))
                if rows is not None and rows[row % CHUNK] & mask:
                    return False
        return True

    def around(self, x0, z0, x1, z1):
        found = {}
        for key in _buckets_of(x0, z0, x1, z1):
            for r in self.near.get(key, ()):
                found[r] = True
        return list(found)

    def fits(self, shape, x, z, near):
        """None if a building of `shape` may stand at (x, z), else why not."""
        w, d = shape["size"]
        half = self.half
        x0, z0, x1, z1 = self._bounds(shape, x, z)
        if x0 < -half + 4 or z0 < -half + 4 or x1 > half - 4 or z1 > half - 4:  # inside the edge wall
            return "off_map"
        own = self.lot(x, z)
        a, b, c, e = x0 - own, z0 - own, x1 + own, z1 + own
        for r in near:
            if a < r[2] and r[0] < c and b < r[3] and r[1] < e:
                return "no_lot"
        if not self._clear(x0 - self.verge, z0 - self.verge, x1 - x0 + 2 * self.verge + 1, z1 - z0 + 2 * self.verge + 1):
            return "road_or_water"
        return None

    def _bounds(self, shape, x, z):
        """The rect of a building and its pumps."""
        w, d = shape["size"]
        xs = [x, x + w] + [x + p + i for p, _ in shape["pumps"] for i in (0, 1)]
        zs = [z, z + d] + [z + p + i for _, p in shape["pumps"] for i in (0, 1)]
        return min(xs), min(zs), max(xs), max(zs)

    def add(self, shape, x, z):
        x0, z0, x1, z1 = self._bounds(shape, x, z)
        own = self.lot(x, z)
        lot = (x0 - own, z0 - own, x1 + own, z1 + own)
        for key in _buckets_of(*lot):
            self.near.setdefault(key, []).append(lot)


def _one_chunk(shape, x, z):
    """True if a building of `shape` at (x, z), pumps and all, stays in one chunk, so it need not be listed as large."""
    w, d = shape["size"]
    cx, cz = x // CHUNK, z // CHUNK
    return (x + w - 1) // CHUNK == cx and (z + d - 1) // CHUNK == cz \
        and all((x + px) // CHUNK == cx and (z + pz) // CHUNK == cz for px, pz in shape["pumps"])


def lot_rule(elements, footprints, size):
    """(x, z) -> the open ground a building there keeps: tight along main roads and in centres, open at the edges."""
    main = set()
    for x, z, _, _ in _road_points(elements, 32, lambda tag: tag.split("_link")[0] in MAIN_ROADS):
        cx, cz = int(x // 64), int(z // 64)
        main.update((cx + i, cz + k) for i in range(-MAIN_REACH, MAIN_REACH + 1)
                    for k in range(-MAIN_REACH, MAIN_REACH + 1))
    uses = {}
    for f in footprints:
        if f["kind"]:
            key = (int(f["x"] // 256), int(f["z"] // 256))
            uses[key] = uses.get(key, 0) + 1
    centres = {(x + i, z + k) for (x, z), n in uses.items() if n >= CENTRE_USES for i in (-1, 0, 1) for k in (-1, 0, 1)}

    def lot(x, z):
        if max(abs(x), abs(z)) > size / 2 - EDGE:
            return LOT_EDGE
        if (int(x // 64), int(z // 64)) in main:
            return LOT_MAIN
        return LOT_CENTRE if (int(x // 256), int(z // 256)) in centres else LOT_TOWN

    return lot


def place(footprints, terrain, size=6016, lot=None, verge=None, wide=False):
    """([(template name, x, z)], {total, kept, dropped_by_reason}). Landmarks go first, then the biggest
    footprints. Each takes the nearest template that fits within MOVE of its place, at the nearest spot inside one
    chunk if there is one, since the game holds less for such a building."""
    catalog = Catalog()
    ground = _Ground(terrain, size, lot, verge)
    spots = []
    dropped = {}
    for fp in sorted(footprints, key=lambda f: (f["kind"] is None, -f["w"] * f["d"], f["id"])):
        side = ground.side_to_road(fp["x"], fp["z"], fp["w"], fp["d"])
        names = _candidates(catalog, fp, side)
        biggest = [max(catalog.shape(n)["size"][i] for n in names) for i in (0, 1)]
        public = fp["kind"] in PUBLIC
        reach = (WIDE_MOVE if wide else FUEL_MOVE if fp["kind"] == "fuel" or public else MOVE) + 20 + LOT_EDGE  # pumps stand up to 14 m out
        near = ground.around(int(fp["x"]) - biggest[0] // 2 - reach, int(fp["z"]) - biggest[1] // 2 - reach,
                             int(fp["x"]) + biggest[0] // 2 + reach, int(fp["z"]) + biggest[1] // 2 + reach)
        why = None
        for name in names:
            shape = catalog.shape(name)
            w, d = shape["size"]
            x, z = math.floor(fp["x"] - w / 2 + 0.5), math.floor(fp["z"] - d / 2 + 0.5)
            far = catalog.template(name)["kind"] == "gas" and fp["kind"] == "fuel"
            offsets = WIDE_OFFSETS if wide else FUEL_OFFSETS if far or public else OFFSETS
            for dx, dz in sorted(offsets, key=lambda o: not _one_chunk(shape, x + o[0], z + o[1])):  # a stable sort
                problem = ground.fits(shape, x + dx, z + dz, near)
                if problem is None:
                    ground.add(shape, x + dx, z + dz)
                    spots.append((name, x + dx, z + dz))
                    break
                why = why or problem  # the reason the best template could not stand in its own place
            else:
                continue
            break
        else:
            dropped[why] = dropped.get(why, 0) + 1
    spots.sort(key=lambda s: (s[2], s[1], s[0]))
    return spots, {"total": len(footprints), "kept": len(spots), "dropped_by_reason": dropped}


# ---------------------------------------------------------------- infill: houses along streets, camps on open land

STREETS = ("residential", "living_street", "unclassified", "tertiary", "secondary", "service")
STREET_STEP = 4  # meters between the places tried along a street
HOMES_MIX = tuple((name, parts) for name, parts in MIX if name in (
    "rowhouse_social", "rowhouse_econ", "duplex", "single_econ", "townhouse", "bungalow", "openmarket", "nipa_hut", "bahay_kubo",
    "shack", "house_two", "sari_sari_house", "sari_sari"))
CAMPS = ("camp_hut", "camp_hut", "tarp_tent", "tarp_tent2")
CAMP_CELL = 56  # meters, one camp at most in each
CAMP_SHARE = 0.75  # of the open cells get a camp, the rest a grove
CAMP_LOT = 3


def is_camp(name):
    return name.split("@")[0] in CAMPS


def _facing(dx, dz):
    """The side that looks along (dx, dz)."""
    if abs(dx) > abs(dz):
        return "e" if dx > 0 else "w"
    return "s" if dz > 0 else "n"


def infill(elements, land, spots, size, lot):
    """New [(template name, x, z)] of houses on the empty lots along the streets, never on farmland. Each keeps at
    least a town lot round itself."""
    catalog = Catalog()
    ground = _Ground(land, size, lambda x, z: max(lot(x, z), LOT_TOWN))
    for x, z, w, d in land["soil"]:
        ground.taken.paint(x, z, w, d)
    for name, x, z in spots:
        ground.add(catalog.shape(name), x, z)
    total = sum(n for _, n in HOMES_MIX)
    out = []
    for px, pz, heading, width in _road_points(elements, STREET_STEP, lambda tag: tag in STREETS):
        for sign in (1, -1):
            nx, nz = math.cos(heading) * sign, -math.sin(heading) * sign
            roll = zlib.crc32(("infill %d %d %d" % (px, pz, sign)).encode())
            left = roll % total
            for kind, parts in HOMES_MIX:
                left -= parts
                if left < 0:
                    break
            types = sorted(n for n, t in TEMPLATES.items() if t["look"] == kind)
            name = types[(roll >> 8) % len(types)] + "@" + _facing(-nx, -nz)
            shape = catalog.shape(name)
            w, d = shape["size"]
            deep = d if abs(nz) >= abs(nx) else w
            for extra in (1, 4):
                reach = width / 2 + VERGE + deep / 2 + extra
                x, z = math.floor(px + nx * reach - w / 2 + 0.5), math.floor(pz + nz * reach - d / 2 + 0.5)
                near = ground.around(x - 40, z - 40, x + w + 40, z + d + 40)
                if ground.fits(shape, x, z, near) is None:
                    ground.add(shape, x, z)
                    out.append((name, x, z))
                    break
    return out


def camps(land, spots, size, where=None):
    """(new spots, new trees): loose clusters of shelters with trees between on the land that has no street and no
    building, groves on the rest of it. Farmland and water stay clear."""
    catalog = Catalog()
    half = size // 2
    ground = _Ground(land, size, lambda x, z: CAMP_LOT)
    roads, soil, built = _Cells(half), _Cells(half), _Cells(half)
    for rect in land["roads"]:
        roads.paint(*rect)
    for rect in land["soil"]:
        soil.paint(*rect)
        ground.taken.paint(*rect)
    for name, x, z in spots:
        shape = catalog.shape(name)
        w, d = shape["size"]
        built.paint(x, z, w, d)
        ground.add(shape, x, z)
    out, trees = [], []

    def grow(rng, cx, cz, wanted, radius):
        chosen = []
        for _ in range(wanted * 4):
            if len(chosen) == wanted:
                break
            x, z = cx + rng.randint(-radius, radius), cz + rng.randint(-radius, radius)
            if not (-half + 6 < x < half - 6 and -half + 6 < z < half - 6):
                continue
            if not _free(ground.taken, x - 2, z - 2, x + 3, z + 3) or not _free(built, x - 2, z - 2, x + 3, z + 3):
                continue
            if any(abs(x - a) < 4 and abs(z - b) < 4 for a, b in chosen):
                continue
            chosen.append((x, z))
        trees.extend([x + 0.5, z + 0.5] for x, z in chosen)

    for gz in range(-half + 40, half - 40 - CAMP_CELL, CAMP_CELL):
        for gx in range(-half + 40, half - 40 - CAMP_CELL, CAMP_CELL):
            rng = random.Random("camp %d %d" % (gx, gz))
            if where and not where(gx + CAMP_CELL / 2, gz + CAMP_CELL / 2):
                continue
            for _ in range(3):  # a few places in the cell
                cx, cz = gx + rng.randrange(12, CAMP_CELL - 12), gz + rng.randrange(12, CAMP_CELL - 12)
                if _free(roads, cx - 16, cz - 16, cx + 16, cz + 16) and _free(built, cx - 22, cz - 22, cx + 22, cz + 22) \
                        and _free(ground.taken, cx - 8, cz - 8, cx + 8, cz + 8):
                    break
            else:
                continue
            if rng.random() >= CAMP_SHARE:
                grow(rng, cx, cz, rng.randint(8, 14), 22)
                continue
            wanted, placed = rng.randint(2, 4), 0
            for _ in range(12):
                if placed == wanted:
                    break
                angle, reach = rng.uniform(0, math.tau), rng.uniform(6, 18)
                dx, dz = math.cos(angle) * reach, math.sin(angle) * reach
                name = rng.choice(CAMPS) + "@" + _facing(-dx, -dz)
                shape = catalog.shape(name)
                w, d = shape["size"]
                x, z = math.floor(cx + dx - w / 2), math.floor(cz + dz - d / 2)
                if ground.fits(shape, x, z, ground.around(x - 30, z - 30, x + w + 30, z + d + 30)) is None:
                    ground.add(shape, x, z)
                    built.paint(x, z, w, d)
                    out.append((name, x, z))
                    placed += 1
            grow(rng, cx, cz, rng.randint(6, 10), 26)
    return out, trees


# ---------------------------------------------------------------- closed ground, yards and reachability

POCKET = 16  # cells: a smaller closed space is left alone
PASSES = 6
YARD_DEPTHS = (3, 2)  # meters from a house to its front fence, the deepest first
YARD_SIDE = 0  # meters round the three fences that hold nothing else
YARD_ROAD = 1  # the front fence may stand this near a road
YARD_REACH = 8  # meters: the yards this near a building that a fence shut in are taken away


def _wall_set(walls):
    """The 1 m pieces (along x, x, z) of wall segments."""
    out = set()
    for x0, z0, x1, z1 in walls:
        if z0 == z1:
            out.update((True, x, z0) for x in range(x0, x1))
        else:
            out.update((False, x0, z) for z in range(z0, z1))
    return out


class _Areas:
    """The connected open areas of the ground (4 directions), as runs of open cells per row."""

    def __init__(self, rows, size):
        self.half = size // 2
        self.starts, self.ends, self.ids = [], [], []
        parent = []

        def root(i):
            while parent[i] != i:
                parent[i] = parent[parent[i]]
                i = parent[i]
            return i

        above = ([], [], [])
        runs = re.compile(rb"\x00+")
        for row in rows:
            starts, ends, ids = [], [], []
            p = 0
            prev_starts, prev_ends, prev_ids = above
            for m in runs.finditer(row):
                a, b = m.span()
                mine = len(parent)
                parent.append(mine)
                while p < len(prev_ends) and prev_ends[p] <= a:
                    p += 1
                q = p
                while q < len(prev_starts) and prev_starts[q] < b:
                    other = root(prev_ids[q])
                    if other != mine:
                        parent[other] = mine
                    q += 1
                starts.append(a)
                ends.append(b)
                ids.append(mine)
            self.starts.append(starts)
            self.ends.append(ends)
            self.ids.append(ids)
            above = (starts, ends, ids)
        self.sizes = {}
        for starts, ends, ids in zip(self.starts, self.ends, self.ids):
            for k in range(len(ids)):
                ids[k] = r = root(ids[k])
                self.sizes[r] = self.sizes.get(r, 0) + ends[k] - starts[k]
        self.main = max(self.sizes, key=lambda r: (self.sizes[r], -r))

    def at(self, x, z):
        """The area of a cell, or None if it is solid or off the map."""
        i, k = x + self.half, z + self.half
        if not (0 <= k < len(self.starts)):
            return None
        n = bisect.bisect_right(self.starts[k], i) - 1
        return self.ids[k][n] if n >= 0 and i < self.ends[k][n] else None


def _solid_rows(land, units, catalog, spots, size):
    """One bytearray per row: 1 where water, a wall, a container or a tree stands."""
    half = size // 2
    rows = [bytearray(size) for _ in range(size)]

    def fill(x, z, w, d):
        a, b = max(x + half, 0), min(x + w + half, size)
        if b > a:
            for k in range(max(z + half, 0), min(z + d + half, size)):
                rows[k][a:b] = b"\x01" * (b - a)

    for x, z, w, d in land["water"]:
        fill(x, z, w, d)
    for h, x, z in units:
        fill(x, z, 1, 1)
    for x, z in land["trees"]:
        fill(math.floor(x), math.floor(z), 1, 1)
    for name, x, z in spots:
        shape = catalog.shape(name)
        for x0, z0, x1, z1 in shape["walls"]:
            fill(x + x0, z + z0, max(x1 - x0, 1), max(z1 - z0, 1))
        for cx, cz in shape["containers"]:
            fill(x + cx, z + cz, 1, 1)
    return rows


def _shut(areas, catalog, spot):
    """The cells of a building that cannot be reached: at its doors and pumps."""
    name, x, z = spot
    shape = catalog.shape(name)
    out = []
    for cells, inside in shape["doors"]:
        for cx, cz in cells + [inside]:
            if areas.at(x + cx, z + cz) != areas.main:
                out.append((x + cx, z + cz))
    for px, pz in shape["pumps"]:
        beside = [(x + px + i, z + pz + k) for i, k in ((1, 0), (-1, 0), (0, 1), (0, -1))]
        if all(areas.at(*c) != areas.main for c in beside):
            out += beside
    return out


def _openers(areas, catalog, spots):
    """The houses to drop so that closed ground opens: for each closed area of POCKET cells or more, the smallest
    house that borders both it and another area."""
    closed = {a for a, n in areas.sizes.items() if a != areas.main and n >= POCKET}
    best = {}  # area -> (rank, spot)
    for spot in spots if closed else ():
        name, x, z = spot
        t = catalog.template(name)
        if t["kind"] not in HOUSE_KINDS:
            continue
        w, d = t["size"]
        # The cells next to the house and its wall cells; walls on its south and east lines are the cells x + w, z + d.
        ring = [(i, k) for i in range(x, x + w + 1) for k in (z - 1, z + d + 1)]
        ring += [(i, k) for i in (x - 1, x + w + 1) for k in range(z, z + d + 1)]
        beside = {areas.at(*c) for c in ring} - {None}
        if len(beside) < 2:
            continue
        rank = (w * d, z, x, name)
        for area in beside & closed:
            if area not in best or rank < best[area][0]:
                best[area] = (rank, spot)
    return {spot for _, spot in best.values()}


def _free(cells, x0, z0, x1, z1):
    """True if `cells` (a _Cells) has no cell in the rect."""
    for cx in range(x0 // CHUNK, (x1 - 1) // CHUNK + 1):
        a = max(x0 - cx * CHUNK, 0)
        mask = ((1 << (min(x1 - cx * CHUNK, CHUNK) - a)) - 1) << a
        for row in range(z0, z1):
            rows = cells.chunks.get((cx, row // CHUNK))
            if rows is not None and rows[row % CHUNK] & mask:
                return False
    return True


def _meet(a, b):
    """True if two rects (x0, z0, x1, z1) overlap; a line counts as a rect of no width."""
    return a[0] < b[2] and b[0] < a[2] and a[1] < b[3] and b[1] < a[3]


class _Yard:
    """The front yard of a house, `depth` m deep. Its places are told as (u, v): u along the front of the house from
    its west or north end, v outwards from that wall."""

    def __init__(self, catalog, spot, depth):
        self.spot, self.depth = spot, depth
        name, x, z = spot
        t = catalog.template(name)
        w, d = t["size"]
        side = name.split("@")[1]
        self.wide = w if side in "ns" else d
        at = t["door_x"] if t["door_x"] >= 0 else t["doors"][0]["at"]

        def world(u, v):
            return {"s": (x + u, z + d + v), "n": (x + u, z - v), "e": (x + w + v, z + u), "w": (x - v, z + u)}[side]

        def rect(u0, v0, u1, v1):
            (a, b), (c, e) = world(u0, v0), world(u1, v1)
            return (min(a, c), min(b, e), max(a, c), max(b, e))

        self.rect = rect
        lines = [(0, 0, 0, depth), (self.wide, 0, self.wide, depth), (0, depth, at - 1, depth),
                 (at + 1, depth, self.wide, depth)]
        self.fences = [rect(*line) for line in lines if line[0] != line[2] or line[1] != line[3]]
        self.units = _wall_set(self.fences)
        self.posts = [world(at - 1, depth), world(at + 1, depth)]
        x0, z0, x1, z1 = rect(at - 1, depth, at + 1, depth + 1)
        self.gate = [(i, k) for i in range(x0, x1) for k in range(z0, z1)]  # the two cells outside it
        self.ahead = rect(at - 1, depth, at + 1, depth + 2)


def _yards(land, spots, size, catalog, refused=None):
    """The _Yard of every house that has room for one, the deepest that fits. Every kind in HOUSE_KINDS
    may get one. `refused`, if given, counts why the shallowest did not fit where none did."""
    half = size // 2
    roads, water = _Cells(half), _Cells(half)
    for cells, key in ((roads, "roads"), (water, "water")):
        for rect in land[key]:
            cells.paint(*rect)
    buildings, fences = {}, {}  # bucket -> rects

    def near(found, rect):
        return (r for key in _buckets_of(*rect) for r in found.get(key, ()))

    def keep(found, rect):
        for key in _buckets_of(*rect):
            found.setdefault(key, []).append(rect)

    for name, x, z in spots:
        shape = catalog.shape(name)
        w, d = shape["size"]
        keep(buildings, (x, z, x + w, z + d))
        for px, pz in shape["pumps"]:
            keep(buildings, (x + px, z + pz, x + px + 1, z + pz + 1))

    def problem(yard):
        wide, depth = yard.wide, yard.depth
        around = yard.rect(-YARD_SIDE, 0, wide + YARD_SIDE, depth + YARD_SIDE)
        wider = yard.rect(-YARD_SIDE, -YARD_SIDE, wide + YARD_SIDE, depth + YARD_SIDE)  # the fences' near ends too
        if around[0] < -half + 1 or around[1] < -half + 1 or around[2] > half - 1 or around[3] > half - 1:
            return "off_map"
        if not _free(roads, *yard.rect(-YARD_SIDE, 0, wide + YARD_SIDE, depth + YARD_ROAD)):
            return "road"
        if not _free(water, *around):
            return "water"
        name, x, z = yard.spot
        w, d = catalog.shape(name)["size"]
        own = (x, z, x + w, z + d)
        reached = (around[0] - 1, around[1] - 1, around[2] + 1, around[3] + 1)  # no 1 m slot beside a fence
        if any((_meet(wider, r) or _apart(around, r) == 1) and r != own for r in near(buildings, reached)):
            return "building"
        if any(_meet(yard.ahead, r) for r in near(buildings, yard.ahead)):  # the gate opens onto a wall
            return "building"
        if any(_meet(wider, r) or _apart(around, r) == 1 for r in near(fences, reached)):
            return "fence"
        return None

    out = []
    for spot in spots:
        if catalog.template(spot[0])["kind"] not in HOUSE_KINDS:
            continue
        for depth in YARD_DEPTHS:
            yard = _Yard(catalog, spot, depth)
            why = problem(yard)
            if why is None:
                out.append(yard)
                for rect in yard.fences:
                    keep(fences, rect)
                break
        else:
            if refused is not None:
                refused[why] = refused.get(why, 0) + 1
    return out


def yards(land, spots, size):
    """(units, posts): the 1 m pieces of the fences of all front yards, and [[x, z]] the two ends of each gate."""
    made = _yards(land, spots, size, Catalog())
    return (set().union(*(y.units for y in made)) if made else set(),
            [list(p) for y in made for p in y.posts])


def _clear_trees(trees, made):
    """`trees` without those within 1 m of a fence or in front of a gate."""
    taken = {}
    for yard in made:
        x0, z0, x1, z1 = yard.ahead
        for rect in [(a - 1, b - 1, c + 1, e + 1) for a, b, c, e in yard.fences] + [(x0, z0, x1, z1)]:
            for key in _buckets_of(*rect):
                taken.setdefault(key, []).append(rect)
    return [[x, z] for x, z in trees
            if not any(a <= x <= c and b <= z <= e
                       for a, b, c, e in taken.get((int(x // CHUNK), int(z // CHUNK)), ()))]


def _apart(a, b):
    """The wider of the gaps along x and z between two rects (x0, z0, x1, z1)."""
    return max(a[0] - b[2], b[0] - a[2], a[1] - b[3], b[1] - a[3])


def open_up(land, spots, stats, size=6016):
    """Fits the land to the placed buildings: trees next to them go, houses that shut ground in are dropped, so is a
    building that still cannot be entered, and then the houses get their front yards. Returns (land, spots)."""
    catalog = Catalog()
    clear = _Cells(size // 2)
    for name, x, z in spots:
        shape = catalog.shape(name)
        w, d = shape["size"]
        clear.paint(x - 2, z - 2, w + 5, d + 5)
        for px, pz in shape["pumps"]:
            clear.paint(x + px - 2, z + pz - 2, 5, 5)
    land = dict(land, trees=[t for t in land["trees"] if not clear.has(math.floor(t[0]), math.floor(t[1]))])

    def areas_of(units, buildings):
        return _Areas(_solid_rows(land, units, catalog, buildings, size), size)

    kept = list(spots)
    areas = areas_of(set(), kept)
    for n in range(PASSES):
        drop = _openers(areas, catalog, kept)
        if not drop:
            break
        kept = [s for s in kept if s not in drop]
        stats["dropped_by_reason"]["closed_ground"] = stats["dropped_by_reason"].get("closed_ground", 0) + len(drop)
        print("pass %d: dropped %d houses that shut ground in" % (n + 1, len(drop)))
        areas = areas_of(set(), kept)
    reachable = [s for s in kept if not _shut(areas, catalog, s)]
    if len(reachable) < len(kept):  # without their walls more is open, so nothing else gets shut in
        stats["dropped_by_reason"]["unreachable"] = len(kept) - len(reachable)
        kept = reachable
        areas = areas_of(set(), kept)
    stats["kept"] = len(kept)
    stats["closed"] = sum(a != areas.main and n >= POCKET for a, n in areas.sizes.items())

    refused = {}
    made = _yards(land, kept, size, catalog, refused)
    reach = YARD_REACH
    while made:
        areas = areas_of(set().union(*(y.units for y in made)), kept)
        lost = [s for s in kept if _shut(areas, catalog, s)]
        lost += [y.spot for y in made if any(areas.at(*c) != areas.main for c in y.gate)]
        if not lost:
            break
        boxes = []
        for name, x, z in lost:
            w, d = catalog.shape(name)["size"]
            boxes.append((x, z, x + w, z + d))
        left = []
        for yard in made:
            name, x, z = yard.spot
            w, d = catalog.shape(name)["size"]
            if all(_apart((x, z, x + w, z + d), box) > reach for box in boxes):
                left.append(yard)
        if len(left) == len(made):
            reach *= 2  # the fence that shuts it in stands farther off
        made = left
    stats["yards"] = len(made)
    stats["no_yard"] = refused
    land["trees"] = _clear_trees(land["trees"], made)
    land["walls"] = _segments(set().union(*(y.units for y in made)) if made else set())
    land["posts"] = [list(p) for p in sorted({p for y in made for p in y.posts})]
    return land, kept


# ---------------------------------------------------------------- fuel stations and place names

FUEL_STATIONS = 18  # on a map, spread evenly over its streets (--fuel changes it)
FUEL_APART = 500  # m, the least between two of them
FUEL_REAL = 300  # m: a station in the data this near its share of the streets is where it goes
# Made up for the game, the most central place first. No real place is named (the owner's rule).
PLACE_NAMES = ("Poblacion Sampaguita", "Malinawen", "Dalisay Heights", "Talahiban", "Kawayanihan", "Bituinan",
               "Amihanan Village", "Luntiang Lambak", "Silayan Homes", "Alapaapan", "Hinigawan", "Tanglawan",
               "Masiglahan", "Bukangliway")
PLACE_APART = 900  # m, the least between two names
PLACE_HOMES = 60  # buildings within PLACE_REACH that make a place worth a name
PLACE_REACH = 400


def _shares(points, count):
    """`count` middles that split `points` into even shares (k-means, started from points far from each other)."""
    middles = [min(points, key=lambda p: (p[0] * p[0] + p[1] * p[1], p))]
    far = [math.dist(p, middles[0]) for p in points]
    while len(middles) < min(count, len(points)):
        i = max(range(len(points)), key=lambda i: (far[i], points[i]))
        middles.append(points[i])
        far = [min(f, math.dist(p, points[i])) for f, p in zip(far, points)]
    for _ in range(12):
        sums = [[0.0, 0.0, 0] for _ in middles]
        for x, z in points:
            s = sums[min(range(len(middles)), key=lambda i: (x - middles[i][0]) ** 2 + (z - middles[i][1]) ** 2)]
            s[0] += x
            s[1] += z
            s[2] += 1
        middles = [(s[0] / s[2], s[1] / s[2]) if s[2] else m for s, m in zip(sums, middles)]
    return middles


def fuel_stations(elements, land, spots, size, count=FUEL_STATIONS, real=()):
    """`spots` with exactly `count` fuel stations (fewer only if the map has no room), each beside a street, its pumps
    towards it, spread evenly over the streets. `real` are (x, z) of stations in the data."""
    catalog = Catalog()
    spots = [s for s in spots if catalog.template(s[0])["kind"] != "gas"]
    ground = _Ground(land, size, lambda x, z: 1, verge=1)
    for name, x, z in spots:
        ground.add(catalog.shape(name), x, z)
    half = size // 2
    edge = min(100, size // 8)
    streets = [(x, z, heading, width) for x, z, heading, width
               in _road_points(elements, 20, lambda tag: tag in MAIN_ROADS + STREETS)
               if abs(x) < half - edge and abs(z) < half - edge]
    if not streets or count <= 0:
        return spots
    looks = sorted(n for n, t in TEMPLATES.items() if t["kind"] == "gas")
    built = []

    def stand(px, pz, heading, width):
        if any(math.dist((px, pz), b) < min(FUEL_APART, size / 8) for b in built):
            return False
        for sign in (1, -1):
            nx, nz = math.cos(heading) * sign, -math.sin(heading) * sign
            name = looks[0] + "@" + _facing(-nx, -nz)
            shape = catalog.shape(name)
            w, d = shape["size"]
            deep = d if abs(nz) >= abs(nx) else w
            for extra in (0, 2, 4, 6, 8, 12):
                reach = width / 2 + 1 + deep / 2 + extra
                x, z = math.floor(px + nx * reach - w / 2 + 0.5), math.floor(pz + nz * reach - d / 2 + 0.5)
                if ground.fits(shape, x, z, ground.around(x - 40, z - 40, x + w + 40, z + d + 40)) is None:
                    ground.add(shape, x, z)
                    spots.append((name, x, z))
                    built.append((px, pz))
                    return True
        return False

    for cx, cz in sorted(_shares([(x, z) for x, z, _, _ in streets], count)):
        near = lambda s: (math.dist((s[0], s[1]), (cx, cz)), s[0], s[1])
        here = sorted(streets, key=near)
        for rx, rz in sorted(real, key=lambda r: math.dist(r, (cx, cz))):
            if math.dist((rx, rz), (cx, cz)) <= FUEL_REAL:  # the street nearest the real one first
                here = sorted(streets, key=lambda s: math.dist((s[0], s[1]), (rx, rz)))[:12] + here
                break
        any(stand(*s) for s in here)
    # Shares with no room at all get theirs on whatever street is farthest from the stations so far.
    left = sorted(streets, key=lambda s: -min((math.dist((s[0], s[1]), b) for b in built), default=0.0))
    for s in left:
        if len(built) >= count:
            break
        stand(*s)
    return spots


def place_names(spots, size):
    """[{name, x, z}]: a made up name on every cluster of buildings, the most central first. map.json "places", which
    the big map shows."""
    homes = [(x, z) for name, x, z in spots if not is_camp(name)]
    buckets = {}
    for x, z in homes:
        buckets.setdefault((x // PLACE_REACH, z // PLACE_REACH), []).append((x, z))

    def around(p):
        bx, bz = int(p[0] // PLACE_REACH), int(p[1] // PLACE_REACH)
        return [q for i in (-1, 0, 1) for k in (-1, 0, 1) for q in buckets.get((bx + i, bz + k), ())
                if math.dist(p, q) <= PLACE_REACH]

    peaks = []  # (buildings around, x, z), the middle of each 200 m cell that has enough
    cells = sorted({(x // 200, z // 200) for x, z in homes})
    for cx, cz in cells:
        p = (cx * 200 + 100, cz * 200 + 100)
        near = around(p)
        if len(near) >= PLACE_HOMES:
            peaks.append((len(near), sum(q[0] for q in near) / len(near), sum(q[1] for q in near) / len(near)))
    chosen = []
    for _, x, z in sorted(peaks, reverse=True):
        if len(chosen) < len(PLACE_NAMES) and all(math.dist((x, z), c) >= PLACE_APART for c in chosen):
            chosen.append((x, z))
    chosen.sort(key=lambda c: (math.hypot(*c), c))
    return [{"name": name, "x": round(x), "z": round(z)} for name, (x, z) in zip(PLACE_NAMES, chosen)]


# ---------------------------------------------------------------- vehicles, zones, spawns

VEHICLES_PER_KM2 = 40
WIDEST = 14  # road width that carries the jeepneys
DISTRICT = {"dense": "cbd", "housing": "housing", "open": "outskirts", "farm": "outskirts"}
ZONES = {"dense": 1.0, "housing": 0.6, "open": 0.15, "farm": 0.05}  # zombies per chunk
DENSE, HOUSING = 4, 2  # buildings per chunk
SPAWNS = 8


def _vehicle_table():
    """SPAWN_WEIGHTS and the type hp values, read from scripts/vehicle_db.gd (as tools/author_city.py does)."""
    with open(os.path.join(ROOT, "scripts", "vehicle_db.gd"), encoding="utf-8") as f:
        src = f.read()
    block = src[src.index("const SPAWN_WEIGHTS"):]
    block = block[:block.index("\n}\n")]
    weights = {m.group(1): [(k, float(v)) for k, v in re.findall(r'"(\w+)": ([0-9.]+)', m.group(2))]
               for m in re.finditer(r'"(\w+)": \{([^}]*)\}', block)}
    hp = {m.group(1): float(m.group(2))
          for m in re.finditer(r'"(\w+)": \{\s*(?:"class": "\w+", )?"name": "[^"]+",.*?"hp": ([0-9.]+)', src, re.S)}
    return weights, hp


def chunk_districts(spots, soil, size):
    """{(cx, cz): zone id} of every chunk of the map."""
    count = {}
    for name, x, z in spots:
        if is_camp(name):  # the wilds stay as empty of the dead as before
            continue
        key = (x // CHUNK, z // CHUNK)
        count[key] = count.get(key, 0) + 1
    farmed = {(x // CHUNK, z // CHUNK) for x, z, _, _ in soil}
    out = {}
    lo = -size // 2 // CHUNK
    for cz in range(lo, -lo):
        for cx in range(lo, -lo):
            n = count.get((cx, cz), 0)
            out[(cx, cz)] = ("dense" if n >= DENSE else "housing" if n >= HOUSING
                             else "farm" if (cx, cz) in farmed else "open")
    return out


def _zones(districts):
    """map.json zones: the kinds that some chunk has. Which chunk has which is in the region files."""
    used = set(districts.values())
    return [{"id": kind, "density": density, "day": 0.7, "night": 1.4}
            for kind, density in ZONES.items() if kind in used]


class _Spots:
    """Open ground for vehicles and spawn points: reachable and clear of buildings."""

    def __init__(self, land, units, catalog, spots, size):
        self.areas = _Areas(_solid_rows(land, units, catalog, spots, size), size)
        self.roads = _Cells(size // 2)
        for rect in land["roads"]:
            self.roads.paint(*rect)
        self.buildings = {}
        for name, x, z in spots:
            w, d = catalog.shape(name)["size"]
            for key in _buckets_of(x, z, x + w, z + d):
                self.buildings.setdefault(key, []).append((x, z, x + w, z + d))

    def buildings_within(self, x, z, reach):
        found = set()
        for key in _buckets_of(x - reach, z - reach, x + reach, z + reach):
            for r in self.buildings.get(key, ()):
                if max(r[0] - x, 0, x - r[2]) ** 2 + max(r[1] - z, 0, z - r[3]) ** 2 <= reach * reach:
                    found.add(r)
        return found

    def clear(self, x, z, around):
        """True if (x, z) is on a road and every cell within `around` is reachable and outside buildings."""
        if not self.roads.has(x, z):
            return False
        for i in range(x - around, x + around + 1):
            for k in range(z - around, z + around + 1):
                if self.areas.at(i, k) != self.areas.main:
                    return False
        return all(max(r[0] - x, x - r[2]) > around or max(r[1] - z, z - r[3]) > around
                   for r in self.buildings_within(x, z, around * 2))


def _road_points(elements, step, wanted):
    """(x, z, heading, width) every `step` meters along the roads whose highway tag `wanted` accepts."""
    for e in sorted(elements, key=lambda e: (e["type"], e["id"])):
        tag = e.get("tags", {}).get("highway")
        if e["type"] != "way" or tag not in ROADS or not wanted(tag) or not e.get("geometry"):
            continue
        line = _line(e["geometry"])
        left = step / 2
        for (x0, z0), (x1, z1) in zip(line, line[1:]):
            length = math.hypot(x1 - x0, z1 - z0)
            while left < length:
                t = left / length
                yield x0 + (x1 - x0) * t, z0 + (z1 - z0) * t, math.atan2(x1 - x0, z1 - z0), ROADS[tag]
                left += step
            left -= length


def _vehicles(elements, ground, districts, size):
    weights, type_hp = _vehicle_table()
    rng = random.Random("vehicles")
    points = list(_road_points(elements, 12, lambda tag: True))
    rng.shuffle(points)
    wanted = round(VEHICLES_PER_KM2 * size * size / 1e6)
    out, near = [], {}
    half = size // 2
    for x, z, heading, width in points:
        if len(out) == wanted:
            break
        aside = width / 4  # in a lane, not on the middle of the road
        x, z = round(x + math.cos(heading) * aside, 1), round(z - math.sin(heading) * aside, 1)
        if not (-half + 4 < x < half - 4 and -half + 4 < z < half - 4):
            continue
        if not ground.clear(math.floor(x), math.floor(z), 2 if width < 8 else 3):
            continue
        key = (int(x // CHUNK), int(z // CHUNK))
        if any(math.hypot(x - a, z - b) < 10 for i in (-1, 0, 1) for k in (-1, 0, 1)
               for a, b in near.get((key[0] + i, key[1] + k), ())):
            continue
        near.setdefault(key, []).append((x, z))
        if width >= WIDEST:
            vtype = "jeepney"
        else:
            table = [p for p in weights[DISTRICT[districts[key]]] if p[0] != "jeepney"]
            vtype = rng.choices([k for k, _ in table], [w for _, w in table])[0]
        roll = rng.random()
        fuel = rng.uniform(0, 1) if roll < 0.70 else rng.uniform(1, 3) if roll < 0.94 else rng.uniform(4, 9)
        out.append({"x": x, "z": z, "rot": round(heading, 3), "type": vtype, "fuel": round(fuel, 1),
                    "hp": round(type_hp[vtype] * rng.uniform(0.6, 1.0), 1)})
    return out


def _spawns(elements, ground, land, size):
    """Up to SPAWNS points on residential roads among buildings, spread apart over the middle half of the map, so
    that players are not put in its corners, far from each other and from the crossroads."""
    trees = {}
    for x, z in land["trees"]:
        trees.setdefault((int(x // CHUNK), int(z // CHUNK)), []).append((x, z))
    found = {}
    half = size // 2
    for x, z, _, _ in _road_points(elements, 40, lambda tag: tag in ("residential", "living_street")):
        x, z = math.floor(x), math.floor(z)
        if not (abs(x) <= half // 2 and abs(z) <= half // 2) or not ground.clear(x, z, 1):
            continue
        count = len(ground.buildings_within(x, z, 49))  # one meter spare for the test's 50
        near = sum(math.hypot(a - x, b - z) <= 51 for key in _buckets_of(x - 51, z - 51, x + 51, z + 51)
                   for a, b in trees.get(key, ()))
        if count >= 6 and near < count:
            found[(x, z)] = count
    if not found:
        return []
    chosen = [min(found, key=lambda p: (p[0] ** 2 + p[1] ** 2, p))]
    apart = {p: math.dist(p, chosen[0]) for p in found}
    while len(chosen) < min(SPAWNS, len(found)):
        best = max(apart, key=lambda p: (apart[p], p))
        chosen.append(best)
        for p in apart:
            apart[p] = min(apart[p], math.dist(p, best))
    return [list(p) for p in chosen]


LICENSE = """Map data (c) OpenStreetMap contributors.
This map (the files of this folder) is made from OpenStreetMap data and is available under the Open Database
License (ODbL) 1.0: https://opendatacommons.org/licenses/odbl/1-0/
https://www.openstreetmap.org/copyright
"""


def _split(rect):
    """`rect` cut at the chunk borders, as terrain entries are."""
    x, z, w, d = rect
    return [[a, b, min(x + w, (a // CHUNK + 1) * CHUNK) - a, min(z + d, (b // CHUNK + 1) * CHUNK) - b]
            for a in [x] + list(range((x // CHUNK + 1) * CHUNK, x + w, CHUNK))
            for b in [z] + list(range((z // CHUNK + 1) * CHUNK, z + d, CHUNK))]


def build(elements, size, out_dir, fuel=FUEL_STATIONS):
    """Writes the whole map and returns the building stats."""
    started = time.time()

    def done(what):
        nonlocal started
        print("%s in %.1f s" % (what, time.time() - started), flush=True)
        started = time.time()

    lines = [_line(e["geometry"]) for e in elements if e["type"] == "way" and e.get("geometry")
             and e.get("tags", {}).get("highway") in villa_patches.MAJOR]
    lanes = villa_patches.alleys(lines, villa_patches._cells(lines))
    land = terrain(elements, size, lanes)
    print("terrain: %s" % {key: len(value) for key, value in land.items()})
    done("terrain")
    # The real schools, churches and halls stay where they are; homes and shops are laid out by patch.
    marked = footprints(elements, size)
    real_fuel = [(f["x"], f["z"]) for f in marked if f["kind"] == "fuel"]
    found = [f for f in marked if f["kind"] and f["kind"] not in ("mall", "fuel")]
    spots, stats = place(found, land, size, lambda x, z: villa_settle.LOT, verge=1, wide=True)
    done("placed %d of %d buildings with a use" % (len(spots), len(found)))
    public = len(spots)
    spots = fuel_stations(elements, land, spots, size, fuel, real_fuel)
    done("%d fuel stations" % (len(spots) - public))
    patch_cells = villa_patches._cells(lines)
    filled, planted, fields = villa_settle.settle(sys.modules[__name__], elements, land, spots, size, lanes)
    land["soil"] = land["soil"] + [r for f in fields for r in _split(f)]
    shelters, groves = camps(land, spots + filled, size, lambda x, z: villa_patches.use_at(x, z, patch_cells) == "grove"
                             or max(abs(x), abs(z)) > size / 2 - EDGE)
    ploughed = _Cells(size // 2)
    for f in fields:
        ploughed.paint(*f)
    land["trees"] = [t for t in land["trees"] + planted + groves
                     if not ploughed.has(math.floor(t[0]), math.floor(t[1]))]
    spots = sorted(spots + filled + shelters, key=lambda s: (s[2], s[1], s[0]))
    stats["infill"], stats["shelters"] = len(filled), len(shelters)
    done("%d buildings along streets, %d fields, %d camp shelters" % (len(filled), len(fields), len(shelters)))
    land, spots = open_up(land, spots, stats, size)
    done("walls and reachability")

    catalog = Catalog()
    ground = _Spots(land, _wall_set(land["walls"]), catalog, spots, size)
    districts = chunk_districts(spots, land["soil"], size)
    vehicles = _vehicles(elements, ground, districts, size)
    spawns = _spawns(elements, ground, land, size) or [_road_spawn(land)]
    done("%d vehicles, %d spawns" % (len(vehicles), len(spawns)))

    chunks = chunk_terrain(land)
    large = []
    for name, x, z in spots:
        entry = {"template": name, "x": x, "z": z}
        template = catalog.template(name)
        key = (x // CHUNK, z // CHUNK)
        if _one_chunk(catalog.shape(name), x, z):
            chunks.setdefault(key, {}).setdefault("buildings", []).append(entry)
        else:
            large.append(entry)
    for v in vehicles:
        key = (math.floor(v["x"] / CHUNK), math.floor(v["z"] / CHUNK))
        chunks.setdefault(key, {}).setdefault("vehicles", []).append(v)

    half = size // 2
    meta = {"name": os.path.basename(os.path.normpath(out_dir)), "chunk_min": [-half // CHUNK] * 2,
            "chunk_max": [half // CHUNK - 1] * 2, "spawn_points": spawns, "zones": _zones(districts), "rev": REV,
            "places": place_names(spots, size)}
    os.makedirs(out_dir, exist_ok=True)
    write_map(out_dir, chunks, large, meta, {name: catalog.template(name) for name, _, _ in spots}, districts)
    with open(os.path.join(out_dir, "LICENSE.txt"), "w", encoding="utf-8", newline="\n") as f:
        f.write(LICENSE)
    done("wrote " + out_dir)
    import more_vehicles  # noqa: E402  (it imports this module)
    more_vehicles.patch(out_dir)
    import high_value  # noqa: E402  (it imports this module)
    high_value.patch(out_dir)
    stats["large"] = len(large)
    stats["fuel"] = sum(catalog.template(name)["kind"] == "gas" for name, _, _ in spots)
    stats["places"] = [p["name"] for p in meta["places"]]
    return stats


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
    parser.add_argument("--fuel", type=int, default=FUEL_STATIONS, help="fuel stations on the map")
    parser.add_argument("--out", default=os.path.join(ROOT, "maps", "suburb"), help="the map folder to write")
    parser.add_argument("--map", choices=("ulap",), help="a mountain map with its own rules (tools/banaue_settle.py)")
    args = parser.parse_args()
    if args.map == "ulap":
        import banaue_settle  # noqa: E402  (needs numpy and Pillow, which the other maps do not)
        out = args.out if args.out != parser.get_default("out") else os.path.join(ROOT, "maps", "ulap")
        banaue_settle.build(sys.modules[__name__], out)
        return
    if args.size <= 0 or args.size % (2 * CHUNK):
        parser.error("--size must be a multiple of %d" % (2 * CHUNK))
    CENTRE = tuple(args.centre)

    started = time.time()
    elements = fetch(bbox_of(args.size), args.cache)
    shops = fetch(bbox_of(args.size), args.cache, ask=SHOP_QUERY)
    elements = list({(e["type"], e["id"]): e for e in elements + shops}.values())
    counts = {}
    for e in elements:
        tags = e.get("tags", {})
        for key in ("highway", "waterway", "natural", "barrier", "landuse", "building", "amenity"):
            if key in tags:
                counts[key] = counts.get(key, 0) + 1
    print("%d elements in %.1f s: %s" % (len(elements), time.time() - started, sorted(counts.items())))

    stats = build(elements, args.size, args.out, args.fuel)
    print("fuel stations %(fuel)d, places %(places)s" % stats)
    print("buildings: %(kept)d of %(total)d kept, %(large)d large entries, dropped %(dropped_by_reason)s" % stats)
    print("kept share %.3f" % (stats["kept"] / max(stats["total"], 1)))
    print("yards %(yards)d, closed areas %(closed)d, houses without a yard %(no_yard)s" % stats)


if __name__ == "__main__":
    main()
