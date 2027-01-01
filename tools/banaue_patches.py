"""The land of Hagdang Ulap for tools/osm_convert.py: the approved plan (tools/banaue_preview.py) turned into 1 m masks
of ways and water, bridges, terrace walls and forest height lines. Needs numpy and Pillow, as the preview does.

World x is metres east of the middle, z metres south; the masks are indexed [z + HALF, x + HALF]."""
import math
import random
import zlib

import numpy as np

import banaue_preview as preview

SIZE = preview.SIZE
HALF = SIZE // 2
CHUNK = 32
GRID = 4  # m, the step of the height grid that walls and height lines are traced on
WIDTH = {"main": 8, "side": 5, "tracks": 4, "trails": 3}
KEY = {"main": "roads", "side": "roads", "tracks": "tracks", "trails": "trails"}  # the chunk key each is painted as
RIVER, STREAM = 14, 4  # m wide
LONG_CROSSING = 40  # m along a way: longer is a way beside or in the water, not over it
WALL_PIECE = 8.0  # m, the longest piece of a terrace wall
STEP_EVERY, STEP_WIDE = 18.0, 1.5


def plan():
    """The plan of the preview, with the helpers the converter needs."""
    return preview.plan()


def use_at(p, x, z):
    return p["names"][p["land"][preview.cell(x, z)]]


def clip(x0, z0, x1, z1):
    """Mask slices of the world rect [x0, x1) x [z0, z1), kept inside the map."""
    return (slice(min(max(z0 + HALF, 0), SIZE), min(max(z1 + HALF, 0), SIZE)),
            slice(min(max(x0 + HALF, 0), SIZE), min(max(x1 + HALF, 0), SIZE)))


def paint(mask, osm, line, width, value=True):
    for x, z, w, d in osm.rasterize(line, width):
        mask[clip(x, z, x + w, z + d)] = value


def walk(line, step=0.5):
    """(x, z, tx, tz) every `step` m along a polyline, t the unit direction there."""
    left = 0.0
    for (x0, z0), (x1, z1) in zip(line, line[1:]):
        length = math.hypot(x1 - x0, z1 - z0)
        if not length:
            continue
        tx, tz = (x1 - x0) / length, (z1 - z0) / length
        while left < length:
            yield x0 + tx * left, z0 + tz * left, tx, tz
            left += step
        left -= length


def inside(x, z, margin=2):
    return max(abs(x), abs(z)) < HALF - margin


def _dry(line, wet):
    """A lane [end, middle, end] with each half cut 6 m before the first water, or None if its middle is wet."""
    end0, middle, end1 = line
    if wet(*middle):
        return None
    out = []
    for end in (end0, end1):
        far = None
        for x, z, _, _ in walk([middle, end], 1.0):
            if wet(x, z):
                far = math.hypot(x - middle[0], z - middle[1]) - 6.0
                break
        if far is not None:
            length = math.hypot(end[0] - middle[0], end[1] - middle[1])
            t = max(far, 0.0) / length
            end = (middle[0] + (end[0] - middle[0]) * t, middle[1] + (end[1] - middle[1]) * t)
        out.append(end)
    return [out[0], middle, out[1]]


def concrete(p, x, z):
    """True where a village road is concrete, else dirt: mostly concrete in the town and the villages near it, mostly
    dirt farther out. Decided by 200 m square, so that a stretch keeps one surface."""
    tx, tz = p["town_x"], p["town_z"]
    share = 20
    if math.hypot(x - tx, z - tz) < preview.TOWN[2] + 150:
        share = 90
    elif any(math.hypot(x - a, z - b) < 250 and math.hypot(a - tx, b - tz) < 1200 for _, a, b in p["first"] + p["added"]):
        share = 60
    return zlib.crc32(b"surface %d %d" % (int(x // 200), int(z // 200))) % 100 < share


def _bits(line, step=20.0):
    """The pieces of a polyline, none longer than `step` m."""
    for (x0, z0), (x1, z1) in zip(line, line[1:]):
        n = max(1, math.ceil(math.hypot(x1 - x0, z1 - z0) / step))
        for i in range(n):
            yield [(x0 + (x1 - x0) * i / n, z0 + (z1 - z0) * i / n),
                   (x0 + (x1 - x0) * (i + 1) / n, z0 + (z1 - z0) * (i + 1) / n)]


def ways(osm, p, extra):
    """({roads, tracks, trails, water: mask}, [bridge]). `extra`: {kind: [polyline]} of lanes the converter adds."""
    lines = {"main": list(p["main"]), "side": list(p["side"]), "tracks": list(p["tracks"]),
             "trails": list(p["trails"]) + list(p["made"]) + [list(ends) for ends in p["extra"]]}
    river = np.zeros((SIZE, SIZE), bool)
    water = np.zeros((SIZE, SIZE), bool)
    for line in p["rivers"]:
        paint(river, osm, line, RIVER)
    water |= river
    for line in p["streams"]:
        paint(water, osm, line, STREAM)
    wet = lambda x, z: inside(x, z, 0) and water[int(math.floor(z)) + HALF, int(math.floor(x)) + HALF]
    for kind, more in extra.items():  # the lanes the converter adds stop short of the water: no bridge for them
        more[:] = [cut for cut in (_dry(line, wet) for line in more) if cut]
        lines[kind] += more

    masks = {key: np.zeros((SIZE, SIZE), bool) for key in ("roads", "tracks", "trails")}
    bridges = []
    for kind in ("main", "side", "tracks", "trails"):
        for line in lines[kind]:
            if kind == "side":  # a village road is concrete in places, dirt (painted as a track) elsewhere
                for bit in _bits(line):
                    hard = concrete(p, (bit[0][0] + bit[1][0]) / 2, (bit[0][1] + bit[1][1]) / 2)
                    paint(masks["roads" if hard else "tracks"], osm, bit, WIDTH[kind])
            else:
                paint(masks[KEY[kind]], osm, line, WIDTH[kind])
            points = list(walk(line))
            i = 0
            while i < len(points):
                if not wet(*points[i][:2]):
                    i += 1
                    continue
                k = i
                while k < len(points) and wet(*points[k][:2]):
                    k += 1
                first, last = i - 3, k + 2  # about 1 m past each bank
                if first >= 0 and last < len(points) and (k - i) * 0.5 <= LONG_CROSSING:
                    a, b = points[first][:2], points[last][:2]
                    mx, mz = (a[0] + b[0]) / 2, (a[1] + b[1]) / 2
                    px, pz, tx, tz = points[(i + k) // 2]  # water on both sides: a way that grazes a bank has no deck
                    over = all(wet(px - tz * off, pz + tx * off) for off in (-2.0, 2.0))
                    if over and inside(mx, mz, 20) and inside(*a, 4) and inside(*b, 4) and \
                            all(math.hypot(mx - o["m"][0], mz - o["m"][1]) > 30 for o in bridges):
                        rc = river[int(math.floor(points[(i + k) // 2][1])) + HALF,
                                   int(math.floor(points[(i + k) // 2][0])) + HALF]
                        name, wide = (("concrete", 8) if kind == "main" else ("steel", 5) if kind != "trails"
                                      else ("hanging", 3) if rc else ("log", 3))
                        bridges.append({"a": [round(a[0], 1), round(a[1], 1)], "b": [round(b[0], 1), round(b[1], 1)],
                                        "w": wide, "kind": name, "m": (mx, mz)})
                i = k
    for br in bridges:  # the deck is straight, with at least 3 m clear when slanted
        deck = "trails" if br["kind"] in ("hanging", "log") else "roads"
        paint(masks[deck], osm, [br["a"], br["b"]], max(br["w"], 4))
    masks["tracks"] &= ~masks["roads"]
    masks["trails"] &= ~(masks["roads"] | masks["tracks"])
    water &= ~(masks["roads"] | masks["tracks"] | masks["trails"])
    for br in bridges:
        del br["m"]
    masks["water"] = water
    return masks, bridges


def pools(masks, discs, built):
    """Small still water: discs of (x, z, radius), not over a way or a cell of `built`."""
    taken = masks["roads"] | masks["tracks"] | masks["trails"] | built
    for x, z, r in discs:
        where = clip(int(x - r), int(z - r), int(x + r) + 1, int(z + r) + 1)
        gz, gx = np.mgrid[where[0].start:where[0].stop, where[1].start:where[1].stop] - HALF + 0.5
        masks["water"][where] |= (((gx - x) / r) ** 2 + ((gz - z) / (r * 0.7)) ** 2 < 1) & ~taken[where]


# ---------------------------------------------------------------- heights

def heights(p):
    """Real metres above the sea at every GRID m, node [iz, ix] at (ix * GRID - HALF, iz * GRID - HALF), a little
    wavy as real paddy walls are."""
    axis = np.arange(SIZE // GRID + 1) * GRID - HALF
    x, z = np.meshgrid(axis, axis)
    return p["at"](x, z) + 0.5 * np.sin(x / 7) + 0.4 * np.sin(z / 9)


def patches(p, uses):
    """[(patch number, use, bool grid of GRID cells)] of the land of `uses`."""
    cells = SIZE // GRID
    at = (np.arange(cells) * GRID + GRID // 2) // preview.GRID
    land = p["land"][np.ix_(at, at)]
    owner = p["owner"][np.ix_(at, at)]
    for use in uses:
        here = land == p["names"].index(use)
        for n in np.unique(owner[here]):
            yield int(n), use, here & (owner == n)


def contours(h, mask, rise):
    """The height lines every `rise` m through the cells of `mask`, as [(level, [(x, z), ...])] polylines with the
    high side on the left on a north-up map."""
    segments = {}  # level -> {start edge: (end edge, start point, end point)}
    for iz, ix in zip(*np.nonzero(mask)):
        corners = ((ix, iz), (ix + 1, iz), (ix + 1, iz + 1), (ix, iz + 1))  # clockwise on a north-up map
        values = [float(h[k, i]) for i, k in corners]
        for level in range(math.floor(min(values) / rise) + 1, math.floor(max(values) / rise) + 1):
            at = level * rise
            enter, leave = [], []
            for n in range(4):
                a, b = values[n], values[(n + 1) % 4]
                if (a >= at) == (b >= at):
                    continue
                (i0, k0), (i1, k1) = corners[n], corners[(n + 1) % 4]
                t = (at - a) / (b - a)
                point = ((i0 + (i1 - i0) * t) * GRID - HALF, (k0 + (k1 - k0) * t) * GRID - HALF)
                edge = (min(i0, i1), min(k0, k1), i0 == i1)
                # Going clockwise, a line that starts where the ring drops below keeps the high ground on its left.
                (enter if a >= at else leave).append((edge, point))
            for (e0, p0), (e1, p1) in zip(enter, leave):
                segments.setdefault(level, {})[e0] = (e1, p0, p1)
    for level, found in sorted(segments.items()):
        ends = {v[0] for v in found.values()}
        for start in sorted(found, key=lambda e: (e in ends, e)):  # open lines from their first piece
            if start not in found:
                continue
            line = [found[start][1]]
            edge = start
            while edge in found:
                edge, _, point = found.pop(edge)
                line.append(point)
            yield level, line


def _rise(slope, mask):
    """The height between two walls of a patch, so that most of its paddies are about 9 m wide."""
    return min(max(float(np.percentile(slope[:-1, :-1][mask], 65)) * 9.5, 1.5), 16.0)


def _high(ax, az, bx, bz):
    """The unit vector to the left of a to b on a north-up map."""
    length = math.hypot(bx - ax, bz - az) or 1.0
    return (bz - az) / length, -(bx - ax) / length


def walls(p, h, no_wall, trail):
    """({chunk: [[x0, z0, x1, z1]]}, {chunk: [[x, z, nx, nz]]}) the terrace walls with their steps. `no_wall`: cells a
    wall may not cross (ways, water, buildings), `trail`: the ones of them where a way through becomes a step."""
    pieces, steps = {}, {}
    gz, gx = np.gradient(h, GRID)
    slope = np.hypot(gx, gz)
    for n, use, mask in patches(p, ("terraces", "old terraces")):
        rise = _rise(slope, mask)
        for level, line in contours(h, mask, rise):
            _cut_line(line, no_wall, trail, random.Random("wall %d %d %d" % (n, level, int(line[0][0]))),
                      pieces, steps)
    return pieces, steps


def _cut_line(line, no_wall, trail, rng, pieces, steps):
    """Cuts one height line into wall pieces, with a gap and a step about every STEP_EVERY m and where a way crosses."""
    points = list(walk(line, 0.25))
    run = []
    since = STEP_EVERY - rng.uniform(1, 4)  # so that a short closed line has a way in too
    i = 0

    def blocked(x, z):
        return not inside(x, z, 2) or no_wall[int(math.floor(z)) + HALF, int(math.floor(x)) + HALF]

    def flush():
        if len(run) < 5:  # under 1 m
            run.clear()
            return
        count = max(1, math.ceil((len(run) - 1) * 0.25 / WALL_PIECE))
        for k in range(count):
            a = run[(len(run) - 1) * k // count]
            b = run[(len(run) - 1) * (k + 1) // count]
            ax, az, bx, bz = round(a[0], 1), round(a[1], 1), round(b[0], 1), round(b[1], 1)
            if math.hypot(bx - ax, bz - az) < 0.5:
                continue
            key = (math.floor((ax + bx) / 2 / CHUNK), math.floor((az + bz) / 2 / CHUNK))
            pieces.setdefault(key, []).append([ax, az, bx, bz])
        run.clear()

    gap = int(STEP_WIDE / 0.25)
    while i < len(points):
        x, z = points[i][:2]
        if blocked(x, z):
            k = i
            crossed = False
            while k < len(points) and blocked(*points[k][:2]):
                crossed = crossed or (inside(*points[k][:2]) and
                                      trail[int(math.floor(points[k][1])) + HALF, int(math.floor(points[k][0])) + HALF])
                k += 1
            flush()
            if crossed:
                since = 0.0
            i = k
            continue
        if since >= STEP_EVERY and i + gap < len(points):
            mx, mz, tx, tz = points[i + gap // 2]
            if 2.0 <= mx % CHUNK <= CHUNK - 2.0 and 2.0 <= mz % CHUNK <= CHUNK - 2.0 \
                    and not any(blocked(*q[:2]) for q in points[i:i + gap + 1]):
                run.append(points[i])
                flush()
                nx, nz = _high(mx, mz, mx + tx, mz + tz)
                steps.setdefault((math.floor(mx / CHUNK), math.floor(mz / CHUNK)), []).append(
                    [round(mx, 1), round(mz, 1), round(nx, 2), round(nz, 2)])
                i += gap
                since = 0.0
                continue
        run.append(points[i])
        since += 0.25
        i += 1
    flush()


def shading(p, h, ways_mask):
    """{chunk: [[x0, z0, x1, z1, steep]]} height lines across the forest floor and the rock by the river."""
    out = {}
    gz, gx = np.gradient(h, GRID)
    slope = np.hypot(gx, gz)
    for n, use, mask in patches(p, ("deep forest", "woodlot", "river and rock")):
        rise = min(max(float(np.median(slope[:-1, :-1][mask])) * 45.0, 10.0), 50.0)
        for level, line in contours(h, mask, rise):
            points = list(walk(line, 1.0))
            for i in range(0, len(points) - 2, 9):
                a, b = points[i], points[min(i + 9, len(points) - 1)]
                mx, mz = (a[0] + b[0]) / 2, (a[1] + b[1]) / 2
                if not inside(mx, mz, 10) or ways_mask[int(mz // 1) + HALF, int(mx // 1) + HALF]:
                    continue
                steep = int(use == "river and rock" or slope[int(mz + HALF) // GRID, int(mx + HALF) // GRID] > 1.0)
                out.setdefault((math.floor(mx / CHUNK), math.floor(mz / CHUNK)), []).append(
                    [round(a[0], 1), round(a[1], 1), round(b[0], 1), round(b[1], 1), steep])
    return out


def paddies(p, h, free):
    """A SIZE x SIZE int8 grid: the tone 0 to 3 of each paddy cell, -1 elsewhere. Painted in 2 m cells."""
    fine = np.full((SIZE // 2, SIZE // 2), -1, np.int8)
    gz, gx = np.gradient(h, GRID)
    slope = np.hypot(gx, gz)
    # heights at the middle of every 2 m cell
    wide = np.empty((SIZE // 2, SIZE // 2), np.float32)
    t = (np.arange(SIZE // 2) * 2 + 1) / GRID
    i = t.astype(int)
    f = (t - i).astype(np.float32)
    for row in range(SIZE // 2):
        k, v = i[row], f[row]
        line = h[k] * (1 - v) + h[k + 1] * v
        wide[row] = line[i] * (1 - f) + line[i + 1] * f
    for n, use, mask in patches(p, ("terraces", "old terraces")):
        rise = _rise(slope, mask)  # as in walls()
        rows, cols = np.nonzero(mask)
        r0, r1, c0, c1 = rows.min(), rows.max() + 1, cols.min(), cols.max() + 1
        big = np.repeat(np.repeat(mask[r0:r1, c0:c1], GRID // 2, 0), GRID // 2, 1)
        part = (slice(r0 * 2, r1 * 2), slice(c0 * 2, c1 * 2))
        level = np.floor(wide[part] / rise).astype(int)
        if use == "old terraces":
            tone = np.full(level.shape, 3, np.int8)
        else:
            low = level.min()
            pick = np.array([(0, 1, 1, 2)[zlib.crc32(b"tone %d %d" % (n, v)) % 4] for v in range(low, level.max() + 1)],
                            np.int8)
            tone = pick[level - low]
        fine[part][big] = tone[big]
    out = np.repeat(np.repeat(fine, 2, 0), 2, 1)
    out[~free] = -1
    return out
