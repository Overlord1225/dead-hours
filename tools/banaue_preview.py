"""Plan of the mountain map (Hagdang Ulap, on the real land of Banaue), for approval before anything is built (docs/superpowers/specs/2026-12-31-banaue-design.md).
Real roads, trails, rivers and houses from OpenStreetMap, real slopes from the public Terrain Tiles; the land use
patches are derived from them.
Run: python tools/banaue_preview.py  ->  build/screenshots/banaue_plan.png. Needs Pillow and numpy. Downloads go to
build/osm_banaue/ once.

Map data (c) OpenStreetMap contributors, ODbL. Heights: Terrain Tiles (AWS Open Data, SRTM and others)."""
import heapq
import json
import math
import os
import random
import urllib.parse
import urllib.request

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CACHE = os.path.join(ROOT, "build", "osm_banaue")
OUT = os.path.join(ROOT, "build", "screenshots", "banaue_plan.png")
AGENT = {"User-Agent": "dead-hours-map-tool"}

SIZE = 8000  # m, side of the map; world (0, 0) in the middle, -z is north
SCALE = 0.8  # game metres per real metre: 10 km of Banaue in 8 km, so that the town and Batad are both on it
CENTRE = (16.9135, 121.0960)  # lat, lon of world (0, 0)
CELL = 340  # m, about the width of a patch
GRID = 10  # m, one cell of the plan
N = SIZE // GRID
TOWN = (16.9118, 121.0614, 420)  # lat, lon, radius in game metres
HIGHWAY_HALF = 45  # m each side
QUERY = """[out:json][timeout:120][bbox:16.85,121.00,16.98,121.17];
(way["highway"];way["waterway"];way["natural"];relation["natural"];way["landuse"];relation["landuse"];way["building"];);
out geom;"""

# The geometry is real, the names are made up. The real place each one stands on is in the design document.
MAP_NAME = "Hagdang Ulap"
VILLAGES = (("Dungaw Ulap", 16.9271, 121.0558), ("Lapis Bato", 16.9150, 121.0668), ("Himig Pino", 16.9067, 121.0634),
            ("Tahan Sapa", 16.9038, 121.0753), ("Sibol Araw", 16.8887, 121.0600), ("Gitna Daan", 16.9116, 121.1039),
            ("Kuna Palay", 16.9107, 121.1268), ("Mangkok Palay", 16.9341, 121.1363), ("Dulo Ilog", 16.9518, 121.1278))
# Village centres added so that one is never farther than VILLAGE_REACH, named in the order they are placed.
VILLAGE_REACH = 1200  # m
ADDED = ("Lilim Pino", "Hangin Alto", "Ambon Dahan", "Bukal Puti", "Tuktok Hamog", "Palda Bundok", "Sanga Lima",
         "Kulog Bato", "Gabay Tala", "Usok Kahoy", "Pugad Maya", "Lambong Ulan", "Tagpo Landas", "Huni Gubat",
         "Balon Lumot", "Sinag Palay", "Yakap Ulop", "Duyan Hangin", "Tangkay Ligaw", "Luntian Dulo", "Apoy Uling",
         "Payong Dahon", "Bakas Usa", "Kubli Sapa", "Tulay Baging", "Damo Ginto", "Silong Kawayan", "Tinig Kuliglig",
         "Paa Bundok", "Hilera Bato", "Lusong Hamog", "Ahon Araw", "Butil Lupa", "Kumot Ulap", "Sulo Pino")
PLACES = (("Cloud View Deck", 16.9355, 121.0573), ("Old Village Museum", 16.9479, 121.0561),
          ("Malamig Pool", 16.9162, 121.0870), ("Fish hatchery", 16.9126, 121.0972),
          ("Belo Falls", 16.9392, 121.1365), ("Mangkok Trailhead", 16.9232, 121.1267),
          ("Fuel stop", 16.9026, 121.0543))
ROAD_NAMES = (("Ulap Highway", -3230, 1500), ("Palay Road", -1750, -45), ("Pino Road", -3890, -640),
              ("Mangkok Road", 2560, -640))
BRIDGE_GAP = 450  # m, the farthest a place on the river may be from a crossing

# What fills the land with no real place on it, one per patch in turn.
SMALL = ("trail shed", "granaries", "woodcutters' camp", "spring and weir", "evacuee camp", "hunters' hut",
         "landslide wreck", "lone farmhouse")

COLORS = {"town": (226, 62, 58), "village": (190, 90, 230), "roadside": (255, 160, 40), "hamlet": (245, 222, 96),
          "terraces": (118, 206, 196), "old terraces": (170, 196, 92), "clearing": (214, 178, 122),
          "woodlot": (92, 158, 78), "deep forest": (26, 84, 50), "river and rock": (118, 124, 134)}
LABEL = {"town": "Town centre", "village": "Village centre", "roadside": "Mountain road, shops and lodges",
         "hamlet": "Hamlet, houses and gardens", "terraces": "Rice terraces, wet",
         "old terraces": "Old terraces, dry: farm and build", "clearing": "Clearing: farm and build",
         "woodlot": "Family woodlot (open forest)", "deep forest": "Deep pine forest", "river and rock": "River bank and rock"}
PER_LAT = 111132.92 - 559.82 * math.cos(2 * math.radians(CENTRE[0]))
PER_LON = 111412.84 * math.cos(math.radians(CENTRE[0])) - 93.5 * math.cos(3 * math.radians(CENTRE[0]))


def project(lat, lon):
    return (lon - CENTRE[1]) * PER_LON * SCALE, (CENTRE[0] - lat) * PER_LAT * SCALE


def _get(url, path, data=None):
    if not os.path.exists(path):
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with urllib.request.urlopen(urllib.request.Request(url, data=data, headers=AGENT), timeout=180) as answer:
            raw = answer.read()
        with open(path, "wb") as f:
            f.write(raw)
    return path


def elements():
    path = _get("https://overpass-api.de/api/interpreter", os.path.join(CACHE, "banaue.json"),
                urllib.parse.urlencode({"data": QUERY}).encode())
    with open(path, encoding="utf-8") as f:
        return json.load(f)["elements"]


def heights(zoom=13):
    """A function (game x array, game z array) -> real metres above the sea, smoothed over about 40 m."""
    n = 2 ** zoom

    def tile(lat, lon):
        return ((np.asarray(lon) + 180) / 360 * n, (1 - np.arcsinh(np.tan(np.radians(lat))) / math.pi) / 2 * n)

    half = SIZE / 2 / SCALE + 600
    x0, y0 = (int(v) for v in tile(CENTRE[0] + half / PER_LAT, CENTRE[1] - half / PER_LON))
    x1, y1 = (int(v) for v in tile(CENTRE[0] - half / PER_LAT, CENTRE[1] + half / PER_LON))
    big = np.zeros(((y1 - y0 + 1) * 256, (x1 - x0 + 1) * 256))
    for x in range(x0, x1 + 1):
        for y in range(y0, y1 + 1):
            path = _get("https://s3.amazonaws.com/elevation-tiles-prod/terrarium/%d/%d/%d.png" % (zoom, x, y),
                        os.path.join(CACHE, "dem", "%d_%d_%d.png" % (zoom, x, y)))
            p = np.asarray(Image.open(path).convert("RGB")).astype(float)
            big[(y - y0) * 256:(y - y0 + 1) * 256, (x - x0) * 256:(x - x0 + 1) * 256] = \
                p[..., 0] * 256 + p[..., 1] + p[..., 2] / 256 - 32768
    big = blur(big, 2)

    def at(x, z):
        u, v = tile(CENTRE[0] - np.asarray(z) / SCALE / PER_LAT, CENTRE[1] + np.asarray(x) / SCALE / PER_LON)
        u, v = (u - x0) * 256 - 0.5, (v - y0) * 256 - 0.5
        i, k = np.rint(u).astype(int), np.rint(v).astype(int)
        parts = lambda t: ((0.5 - t) ** 2 / 2, 0.75 - t * t, (0.5 + t) ** 2 / 2)  # quadratic B-spline: no kinks
        return sum(a * b * big[k + m - 1, i + n - 1] for n, a in enumerate(parts(u - i)) for m, b in enumerate(parts(v - k)))
    return at


def blur(a, r):
    """Three box blurs of radius r, close to a Gaussian."""
    for _ in range(3):
        for axis in (0, 1):
            pad = np.concatenate([np.repeat(a.take([0], axis), r + 1, axis), a, np.repeat(a.take([-1], axis), r, axis)], axis)
            c = np.cumsum(pad, axis)
            size = a.shape[axis]
            a = (c.take(range(2 * r + 1, 2 * r + 1 + size), axis) - c.take(range(size), axis)) / (2 * r + 1)
    return a


def line_of(e):
    return [project(p["lat"], p["lon"]) for p in e.get("geometry") or []]


def paint(shapes, width=None):
    """Cells of the plan covered by lines of `width` m, or by closed areas."""
    img = Image.new("L", (N, N))
    d = ImageDraw.Draw(img)
    for line in shapes:
        pts = [((x + SIZE / 2) / GRID, (z + SIZE / 2) / GRID) for x, z in line]
        if width:
            d.line(pts, fill=255, width=max(1, round(width / GRID)))
        elif len(pts) > 2:
            d.polygon(pts, fill=255)
    return np.asarray(img) > 0


def spread(mask, m):
    """`mask` grown by m metres."""
    return np.asarray(Image.fromarray((mask * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(2 * round(m / GRID) + 1))) > 0


def cell(x, z):
    return min(max(int((z + SIZE / 2) // GRID), 0), N - 1), min(max(int((x + SIZE / 2) // GRID), 0), N - 1)


def plan():
    found = elements()
    ways = [e for e in found if e["type"] == "way" and e.get("geometry")]
    tag = lambda e, k: e.get("tags", {}).get(k)
    main = [line_of(e) for e in ways if tag(e, "highway") in ("primary", "secondary")]
    side = [line_of(e) for e in ways if tag(e, "highway") in ("tertiary", "unclassified", "residential", "service", "track")]
    trails = [line_of(e) for e in ways if tag(e, "highway") in ("path", "footway", "steps", "pedestrian")]
    rivers = [line_of(e) for e in ways if tag(e, "waterway") == "river"]
    streams = [line_of(e) for e in ways if tag(e, "waterway") == "stream"]
    fields = [line_of(e) for e in ways if tag(e, "landuse") == "farmland"]
    houses = []
    for e in ways:
        if tag(e, "building"):
            pts = line_of(e)
            x, z = sum(p[0] for p in pts) / len(pts), sum(p[1] for p in pts) / len(pts)
            if max(abs(x), abs(z)) < SIZE / 2:
                houses.append((x, z))

    axis = (np.arange(N) + 0.5) * GRID - SIZE / 2
    gx, gz = np.meshgrid(axis, axis)
    at = heights()
    h = at(gx, gz)
    dz, dx = np.gradient(h, GRID / SCALE)
    slope = np.hypot(dx, dz)
    ridge = h - blur(h, 25)  # above (+) or below (-) the land within some 700 m

    farm = paint(fields)
    town_x, town_z = project(*TOWN[:2])
    villages = [(name,) + project(lat, lon) for name, lat, lon in VILLAGES]
    count = np.zeros((N, N))
    for x, z in houses:
        count[cell(x, z)] += 1

    # The patches: ragged Voronoi cells, each with one use that follows from the real land under it.
    wx = gx + 60 * np.sin(gz / 137) + 25 * np.sin(gz / 41)
    wz = gz + 60 * np.sin(gx / 151) + 25 * np.sin(gx / 47)
    half = SIZE // 2 // CELL + 2
    seeds = []
    for i in range(-half, half):
        for k in range(-half, half):
            r = random.Random("banaue %d %d" % (i, k))
            seeds.append(((i + r.uniform(0.15, 0.85)) * CELL, (k + r.uniform(0.15, 0.85)) * CELL, i, k))
    best = np.full((N, N), 1e18)
    owner = np.zeros((N, N), int)
    for n, (sx, sz, _, _) in enumerate(seeds):
        d = (wx - sx) ** 2 + (wz - sz) ** 2
        near = d < best
        best[near], owner[near] = d[near], n
    use, facts = {}, {}
    for n in np.unique(owner):
        m = owner == n
        facts[n] = (farm[m].mean(), count[m].sum(), slope[m].mean(), ridge[m].mean(), h[m].mean(), m.sum())
        share, homes, steep, high, _, _ = facts[n]
        r = random.Random("banaue use %d %d" % seeds[n][2:])
        if homes >= 14:
            u = "hamlet"
        elif share > 0.22:
            u = "terraces"
        elif homes >= 5:
            u = r.choice(("hamlet", "terraces"))
        elif high > 45 or steep > 0.72:
            u = r.choices(("deep forest", "woodlot", "clearing"), (66, 24, 10))[0]
        else:
            u = r.choices(("deep forest", "woodlot", "clearing", "terraces"), (24, 38, 20, 18))[0]
        use[n] = u
    # In every block of 3 x 3 patches: somebody's houses, and open land to farm.
    blocks = {}
    for n in use:
        blocks.setdefault((seeds[n][2] // 3, seeds[n][3] // 3), []).append(n)
    for key, members in sorted(blocks.items()):
        flat = sorted((n for n in members if facts[n][5] > 300), key=lambda n: facts[n][2])
        if not flat:
            continue
        kinds = [use[n] for n in members]
        if "hamlet" not in kinds:
            use[flat[0]] = "hamlet"
        if not {"clearing", "terraces"} & {use[n] for n in members} and len(flat) > 1:
            use[flat[1]] = "clearing"
    for n in use:  # a third of the terraces are out of use, as in Banaue today
        if use[n] == "terraces" and random.Random("old %d %d" % seeds[n][2:]).random() < 0.34:
            use[n] = "old terraces"
    names = list(COLORS)
    land = np.vectorize(lambda n: names.index(use[n]))(owner)
    river = paint(rivers, 16)
    land[spread(river, 30)] = names.index("river and rock")
    land[(blur(slope, 3) > 1.0) & np.isin(land, [names.index(u) for u in ("deep forest", "woodlot", "clearing")])] = \
        names.index("river and rock")
    land[spread(paint(main, GRID), HIGHWAY_HALF)] = names.index("roadside")
    for _, x, z in villages:
        land[np.hypot(wx - x, wz - z) < 200] = names.index("village")
    land[np.hypot(wx - town_x, wz - town_z) < TOWN[2]] = names.index("town")
    land[paint(rivers, 14)] = names.index("river and rock")

    # More village centres: each on the gentlest ground near the place that is farthest from all others.
    flat = blur(slope, 8) + 9 * spread(river, 60) + 9 * (np.maximum(abs(gx), abs(gz)) > SIZE / 2 - 260)
    centres = [(town_x, town_z)] + [(x, z) for _, x, z in villages]
    added = []
    while True:
        far = np.min([np.hypot(gx - x, gz - z) for x, z in centres], axis=0)
        a, b = np.unravel_index(far.argmax(), far.shape)
        if far[a, b] <= VILLAGE_REACH:
            break
        near = np.hypot(gx - gx[a, b], gz - gz[a, b]) + 900 * flat + 4000.0 * (far < VILLAGE_REACH * 0.75)
        for _, lat, lon in PLACES:
            x, z = project(lat, lon)
            near += 4000 * (np.hypot(gx - x, gz - z) < 200)
        a, b = np.unravel_index(near.argmin(), near.shape)
        x, z = float(gx[a, b]), float(gz[a, b])
        added.append((ADDED[len(added)], x, z))
        centres.append((x, z))
        land[(np.hypot(wx - x, wz - z) < 150) & (land != names.index("river and rock"))] = names.index("village")
    first = villages
    villages = villages + added
    print("village centres: %d on real villages, %d added" % (len(first), len(added)))

    # Something small to find in the patches that have neither houses nor a real place.
    places = [(name,) + project(lat, lon) for name, lat, lon in PLACES]
    taken = [p[1:] for p in places + villages]
    small = []
    for n in sorted(use, key=lambda n: random.Random("small %d %d" % seeds[n][2:]).random()):
        x, z = seeds[n][:2]
        if use[n] in ("hamlet",) or max(abs(x), abs(z)) > SIZE / 2 - 150:
            continue
        if land[cell(x, z)] in [names.index(u) for u in ("town", "village", "roadside")]:
            continue
        if all(math.hypot(x - a, z - b) > 330 for a, b in taken):
            small.append((SMALL[len(small) % len(SMALL)], x, z))
            taken.append((x, z))

    # Trails to what the real roads and trails do not reach: the way with the least climbing.
    goals = [(x, z) for _, x, z in small + places + first] + [seeds[n][:2] for n in use if use[n] == "hamlet"]
    goals = [g for g in goals if max(abs(g[0]), abs(g[1])) < SIZE / 2 - 60]
    cost = 1 + 14 * slope ** 2 + 60 * spread(river, 5)

    def network(net):
        """lead(x, z): the easiest new way from the cells of `net` to a place, or None if there is one already."""
        dist, back, done = np.full((N, N), 1e18), {}, set()
        dist[net] = 0
        queue = [(0.0, int(a), int(b)) for a, b in np.argwhere(net)]
        heapq.heapify(queue)
        while queue:
            d, a, b = heapq.heappop(queue)
            if d > dist[a, b]:
                continue
            for i, k in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (1, -1), (-1, 1), (-1, -1)):
                p, q = a + i, b + k
                if 0 <= p < N and 0 <= q < N:
                    climb = abs(h[p, q] - h[a, b]) / (GRID / SCALE)
                    e = d + math.hypot(i, k) * cost[p, q] * (1 + 6 * climb)
                    if e < dist[p, q]:
                        dist[p, q] = e
                        back[p, q] = (a, b)
                        heapq.heappush(queue, (e, p, q))

        def lead(x, z):
            c, way = cell(x, z), []
            while c in back and c not in done:
                way.append(c)
                done.add(c)
                c = back[c]
            way.append(c)
            if len(way) <= 3:
                return None
            line = [((b + 0.5) * GRID - SIZE / 2, (a + 0.5) * GRID - SIZE / 2) for a, b in way]
            mid = [np.mean(line[max(0, n - 4):n + 5], axis=0).tolist() for n in range(4, len(line) - 4, 2)]
            return [line[0]] + [tuple(q) for q in mid] + [line[-1]]
        return lead

    def joined(lines):
        """The cells of `lines` that a car can reach from the town."""
        every = spread(paint(lines, GRID), GRID)
        a, b = min(np.argwhere(every), key=lambda c: math.dist(c, cell(town_x, town_z)))
        seen, todo = np.zeros((N, N), bool), [(int(a), int(b))]
        while todo:
            a, b = todo.pop()
            if 0 <= a < N and 0 <= b < N and every[a, b] and not seen[a, b]:
                seen[a, b] = True
                todo += [(a + i, b + k) for i in (-1, 0, 1) for k in (-1, 0, 1)]
        return seen & paint(lines, GRID)

    # Cars reach every village centre but Mangkok Palay, whose real road ends at the trailhead.
    drive = [(x, z) for name, x, z in added + first if name != "Mangkok Palay"]
    to_road = network(paint(main + side, GRID))
    tracks = [w for w in (to_road(x, z) for x, z in drive) if w]
    while True:
        reached = joined(main + side + tracks)
        near = spread(reached, 60)
        cut = [q for q in drive if not near[cell(*q)]]
        if not cut:
            break
        ends = np.argwhere(reached)
        tracks.append(network(reached)(*min(cut, key=lambda q: np.hypot(*(ends - cell(*q)).T).min())))
    lead = network(paint(main + side + trails + tracks, GRID))
    made = [w for w in (lead(x, z) for x, z in goals) if w]

    # Bridges: where a way crosses water, and footbridges where the river has no crossing for a long stretch.
    def crossings(lines, waters):
        out = []
        cells = {}
        for l in waters:
            for a, b in zip(l, l[1:]):
                for i in range(int(min(a[0], b[0]) // 100), int(max(a[0], b[0]) // 100) + 1):
                    for k in range(int(min(a[1], b[1]) // 100), int(max(a[1], b[1]) // 100) + 1):
                        cells.setdefault((i, k), []).append((a, b))
        for l in lines:
            for a, b in zip(l, l[1:]):
                for i in range(int(min(a[0], b[0]) // 100), int(max(a[0], b[0]) // 100) + 1):
                    for k in range(int(min(a[1], b[1]) // 100), int(max(a[1], b[1]) // 100) + 1):
                        for c, d in cells.get((i, k), ()):
                            q = (b[0] - a[0]) * (d[1] - c[1]) - (b[1] - a[1]) * (d[0] - c[0])
                            if q:
                                t = ((c[0] - a[0]) * (d[1] - c[1]) - (c[1] - a[1]) * (d[0] - c[0])) / q
                                u = ((c[0] - a[0]) * (b[1] - a[1]) - (c[1] - a[1]) * (b[0] - a[0])) / q
                                if 0 <= t <= 1 and 0 <= u <= 1:
                                    out.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t))
        return out

    bridges = []  # (kind, x, z)
    for kind, lines in (("road", main), ("road", side), ("road", tracks), ("foot", trails), ("foot", made)):
        for x, z in crossings(lines, rivers + streams):
            if max(abs(x), abs(z)) < SIZE / 2 - 20 and all(math.hypot(x - a, z - b) > 45 for _, a, b in bridges):
                bridges.append((kind, x, z))
    extra = []
    for l in rivers:
        for (ax, az), (bx, bz) in zip(l, l[1:]):
            if max(abs(ax), abs(az)) > SIZE / 2 - 150 or (ax, az) == (bx, bz):
                continue
            if all(math.hypot(ax - a, az - b) > BRIDGE_GAP for _, a, b in bridges):
                long = math.hypot(bx - ax, bz - az)
                nx, nz = -(bz - az) / long * 40, (bx - ax) / long * 40
                ends = [(ax + nx, az + nz), (ax - nx, az - nz)]
                made += [w for w in (lead(*q) for q in ends) if w]
                extra.append(ends)
                bridges.append(("new", ax, az))
    print("bridges: %s" % {k: sum(b[0] == k for b in bridges) for k in ("road", "foot", "new")})
    for m in (600, 800, 1000, 1100):
        print("within %d m of a village centre or the town: %.1f%%"
              % (m, 100 * (np.min([np.hypot(gx - x, gz - z) for x, z in centres], axis=0) <= m).mean()))

    # How far the nearest thing to do is: houses, a place or open land to farm.
    active = np.isin(land, [names.index(u) for u in ("town", "village", "roadside", "hamlet", "terraces", "old terraces", "clearing")])
    for _, x, z in small + places:
        active[cell(x, z)] = True
    for m in (100, 200, 300):
        print("within %d m of something to do: %.1f%%" % (m, 100 * spread(active, m).mean()))
    built = np.isin(land, [names.index(u) for u in ("town", "village", "roadside", "hamlet")])
    for _, x, z in small + places:
        built[cell(x, z)] = True
    for m in (200, 300, 400):
        print("within %d m of houses or a place: %.1f%%" % (m, 100 * spread(built, m).mean()))
    print({u: "%.1f%%" % (100 * (land == i).mean()) for i, u in enumerate(names)})
    inside = lambda lines: sum(math.dist(a, b) for l in lines for a, b in zip(l, l[1:])
                               if max(map(abs, a + b)) < SIZE / 2) / 1000
    print("real buildings in the area %d; km: main %.1f, side %.1f, real trails %.1f, new tracks %.1f, new trails %.1f, river %.1f, streams %.1f"
          % (len(houses), inside(main), inside(side), inside(trails), inside(tracks), inside(made), inside(rivers), inside(streams)))
    print("small places %d, hamlet patches %d; height %d-%d m, slope mean %.2f, on terraces %.2f"
          % (len(small), sum(u == "hamlet" for u in use.values()), h.min(), h.max(), slope.mean(),
             slope[land == names.index("terraces")].mean()))
    return locals()


def draw(p):
    side = 1900
    names, land, h, at = p["names"], p["land"], p["h"], p["at"]
    k = side / SIZE
    xy = lambda x, z: ((x + SIZE / 2) * k, (z + SIZE / 2) * k)
    rgb = np.array([COLORS[n] for n in names], float)[land]
    fine = (np.arange(side) + 0.5) / k - SIZE / 2
    fx, fz = np.meshgrid(fine, fine)
    hh = at(fx, fz)
    dz, dx = np.gradient(hh, 1 / k / SCALE)
    light = np.clip(0.80 - 0.42 * (dx + dz) / np.sqrt(1 + dx * dx + dz * dz) * -1, 0.42, 1.25)  # lit from the north-west
    base = np.asarray(Image.fromarray(rgb.astype(np.uint8)).resize((side, side), Image.NEAREST)).astype(float)
    use = np.asarray(Image.fromarray(land.astype(np.uint8)).resize((side, side), Image.NEAREST))
    step = np.floor(hh / 12)
    edge = (step != np.roll(step, 1, 0)) | (step != np.roll(step, 1, 1))
    on = np.isin(use, [names.index("terraces"), names.index("old terraces")])
    base[edge & on] *= 0.62
    img = Image.fromarray(np.clip(base * light[..., None], 0, 255).astype(np.uint8))
    d = ImageDraw.Draw(img)
    for lines, color, wide in ((p["streams"], (72, 134, 190), 2), (p["rivers"], (44, 104, 178), 6)):
        for l in lines:
            d.line([xy(*q) for q in l], fill=color, width=wide, joint="curve")
    for x, z in p["houses"]:
        u, v = xy(x, z)
        d.rectangle((u - 1, v - 1, u + 1, v + 1), fill=(70, 30, 20))
    for l in p["made"]:
        d.line([xy(*q) for q in l], fill=(250, 244, 214), width=2)
    for l in p["trails"]:
        d.line([xy(*q) for q in l], fill=(255, 255, 255), width=3)
    for ends in p["extra"]:
        d.line([xy(*q) for q in ends], fill=(250, 244, 214), width=2)
    for lines, wide in ((p["tracks"], 4), (p["side"], 5), (p["main"], 9)):
        for l in lines:
            d.line([xy(*q) for q in l], fill=(30, 30, 30), width=wide + 3, joint="curve")
        for l in lines:
            d.line([xy(*q) for q in l], fill={9: (255, 214, 70), 5: (236, 236, 236), 4: (240, 150, 110)}[wide], width=wide, joint="curve")
    for km in range(1, 8):
        for a, b in (((km * 1000 * k, 0), (km * 1000 * k, side)), ((0, km * 1000 * k), (side, km * 1000 * k))):
            d.line((a, b), fill=(0, 0, 0), width=1)
    font = lambda s: ImageFont.truetype("arialbd.ttf", s)
    for _, x, z in p["small"]:
        u, v = xy(x, z)
        d.polygon([(u, v - 9), (u + 9, v), (u, v + 9), (u - 9, v)], fill=(255, 255, 255), outline=(0, 0, 0))

    def label(name, x, z, size, fill, r):
        u, v = xy(x, z)
        d.ellipse((u - r, v - r, u + r, v + r), fill=fill, outline="black", width=3)
        wide = d.textlength(name, font=font(size))
        at_x = u + r + 6 if u + r + 8 + wide < side else u - r - 8 - wide
        d.text((at_x, v - size * 0.6), name, font=font(size), fill="white", stroke_width=4, stroke_fill="black")
    for kind, x, z in p["bridges"]:
        u, v = xy(x, z)
        q = 9 if kind == "road" else 7
        d.rectangle((u - q, v - q, u + q, v + q), fill=(255, 60, 170) if kind == "road" else (255, 170, 220), outline="black", width=2)
    for name, x, z in ROAD_NAMES:
        d.text(xy(x, z), name, font=font(22), fill=(255, 226, 120), stroke_width=4, stroke_fill="black")
    for name, x, z in p["places"]:
        label(name, x, z, 22, (90, 220, 255), 8)
    for name, x, z in p["added"]:
        label(name, x, z, 22, (225, 160, 255), 8)
    for name, x, z in p["first"]:
        label(name, x, z, 27, (225, 160, 255), 11)
    label("Ulap town", p["town_x"], p["town_z"], 34, (255, 90, 80), 14)

    panel = 760
    out = Image.new("RGB", (side + panel, side), (28, 30, 32))
    out.paste(img, (0, 0))
    d = ImageDraw.Draw(out)
    x0 = side + 34
    d.text((x0, 26), MAP_NAME + ", 8 x 8 km", font=font(48), fill="white")
    d.text((x0, 84), "North is up. One square is 1 km.", font=font(24), fill=(200, 200, 200))
    y = 134
    for i, n in enumerate(names):
        d.rectangle((x0, y, x0 + 36, y + 30), fill=COLORS[n], outline="black")
        d.text((x0 + 50, y + 1), "%s  %d%%" % (LABEL[n], round(100 * (land == i).mean())), font=font(24), fill="white")
        y += 41
    y += 8
    for color, wide, text in (((255, 214, 70), 9, "National road (real)"), ((236, 236, 236), 5, "Village road (real)"),
                              ((240, 150, 110), 5, "Jeep track we add"),
                              ((255, 255, 255), 3, "Trail (real)"), ((250, 244, 214), 2, "Trail we add"),
                              ((44, 104, 178), 7, "River")):
        d.line((x0, y + 14, x0 + 36, y + 14), fill=color, width=wide)
        d.text((x0 + 50, y), text, font=font(24), fill="white")
        y += 36
    d.polygon([(x0 + 18, y + 4), (x0 + 28, y + 14), (x0 + 18, y + 24), (x0 + 8, y + 14)], fill="white")
    d.text((x0 + 50, y), "Small place to find (%d)" % len(p["small"]), font=font(24), fill="white")
    d.rectangle((x0 + 14, y + 46, x0 + 21, y + 53), fill=(150, 70, 50))
    d.text((x0 + 50, y + 36), "Real house today", font=font(24), fill="white")
    y += 72
    for color, text in (((255, 60, 170), "Road bridge (%d)" % sum(b[0] == "road" for b in p["bridges"])),
                        ((255, 170, 220), "Footbridge (%d)" % sum(b[0] != "road" for b in p["bridges"]))):
        d.rectangle((x0 + 9, y + 4, x0 + 27, y + 22), fill=color, outline="black", width=2)
        d.text((x0 + 50, y), text, font=font(24), fill="white")
        y += 36
    y += 14
    close = closeup(p, 690)
    d.text((x0, y), "Terraces close up, 64 x 64 m (sketch)", font=font(28), fill="white")
    out.paste(close, (x0, y + 42))
    d.text((x0, y + 740), "Curves follow the real slope. Grey: stone wall.", font=font(22), fill=(200, 200, 200))
    d.text((x0, y + 768), "White: steps through it. Red: roof, for size.", font=font(22), fill=(200, 200, 200))
    d.text((x0, side - 28), "Map data (c) OpenStreetMap contributors, ODbL. Heights: Terrain Tiles", font=font(16), fill=(150, 150, 150))
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    out.save(OUT)
    print(OUT)


def closeup(p, px):
    """A 64 m square of the Viewpoint terraces from above: paddies between contour lines of the real slope."""
    cx, cz = project(16.9345, 121.0592)
    fine = (np.arange(px) + 0.5) / px * 64 - 32
    x, z = np.meshgrid(fine + cx, fine + cz)
    h = p["at"](x, z) + 0.5 * np.sin(x / 7) + 0.4 * np.sin(z / 9)
    dz, dx = np.gradient(h, 64 / px)
    rise = float(np.median(np.hypot(dx, dz))) * 6.5  # so that a paddy is about 6.5 m wide
    level = h / rise
    n = np.floor(level).astype(int)
    tones = np.array([(120, 160, 158), (96, 128, 88), (132, 146, 96), (122, 104, 78)], float)
    img = tones[[random.Random("tone %d" % v).randrange(4) for v in range(n.min(), n.max() + 1)]][n - n.min()]
    away = (level - n) * rise / np.maximum(np.hypot(dx, dz), 1e-6)  # m from the wall at the low side of the paddy
    img[away < 0.75] = (150, 146, 136)
    img[(away >= 0.75) & (away < 1.15)] = (92, 116, 56)
    gate = np.zeros_like(away, bool)
    along = -dz * (x - cx) + dx * (z - cz)
    along = along / np.maximum(np.hypot(dx, dz), 1e-6)
    for v in range(n.min(), n.max() + 1):
        off = random.Random("gate %d" % v).uniform(0, 18)
        gate |= (n == v) & (np.mod(along + off, 18) < 2.2) & (away < 0.95)
    img[gate] = (240, 236, 220)
    out = Image.fromarray(img.astype(np.uint8))
    d = ImageDraw.Draw(out)
    k = px / 64
    d.rectangle((44 * k, 8 * k, 50 * k, 14 * k), fill=(168, 74, 56), outline="black", width=3)
    d.line((44 * k, 8 * k, 50 * k, 14 * k), fill="black", width=2)
    d.line((50 * k, 8 * k, 44 * k, 14 * k), fill="black", width=2)
    d.line((3 * k, 61 * k, 13 * k, 61 * k), fill="white", width=6)
    d.text((3 * k, 57 * k), "10 m", font=ImageFont.truetype("arialbd.ttf", 26), fill="white", stroke_width=3, stroke_fill="black")
    return out


if __name__ == "__main__":
    draw(plan())
