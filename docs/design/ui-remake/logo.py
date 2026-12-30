"""Draws the Dead Hours logo variants and icon as SVG symbols. Usage: python logo.py <Anton-Regular.ttf> <out dir>
Anton is under the SIL Open Font License; the letters become plain outlines, so the game needs no extra font for the logo."""
import math, random, sys
from fontTools.ttLib import TTFont
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen

BONE, INK, RED, DARK = "#ece5d6", "#141312", "#b9141f", "#6e0a11"


def pt(a, r, c=(0, 0)):
    return c[0] + r * math.cos(math.radians(a)), c[1] + r * math.sin(math.radians(a))


def poly(ps):
    return "M" + "L".join("%.1f %.1f" % p for p in ps) + "Z"


def blob(cx, cy, r, seed, n=14, jag=.32):
    """A splash: a closed smooth curve with uneven radius."""
    rnd = random.Random(seed)
    ps = [pt(360 / n * i, r * (1 + rnd.uniform(-jag, jag)), (cx, cy)) for i in range(n)]
    mid = [((ps[i][0] + ps[(i + 1) % n][0]) / 2, (ps[i][1] + ps[(i + 1) % n][1]) / 2) for i in range(n)]
    return "M%.1f %.1f" % mid[-1] + "".join("Q%.1f %.1f %.1f %.1f" % (*ps[i], *mid[i]) for i in range(n)) + "Z"


def drip(x, y, w, h):
    """A run of blood: wide at the top, thin, then a round drop."""
    return (f"M{x-w*1.5:.1f} {y:.1f}Q{x-w*.45:.1f} {y+w:.1f} {x-w*.4:.1f} {y+h*.5:.1f}L{x-w*.55:.1f} {y+h-w*.5:.1f}"
            f"A{w*.55:.1f} {w*.55:.1f} 0 0 0 {x+w*.55:.1f} {y+h-w*.5:.1f}L{x+w*.4:.1f} {y+h*.5:.1f}Q{x+w*.45:.1f} {y+w:.1f} {x+w*1.5:.1f} {y:.1f}Z")


def splat(seed, cx, cy, r):
    rnd = random.Random(seed)
    d = blob(cx, cy, r, seed)
    for _ in range(16):
        a, k = rnd.uniform(0, 360), rnd.uniform(1.2, 2.3)
        x, y = pt(a, r * k, (cx, cy))
        d += blob(x, y, r * rnd.uniform(.04, .15), rnd.random(), 8, .2)
    return d


# The clock: radius 100 round 0,0. An impact splits it into shards; one has slipped out.
HIT = (26, -24)
CUTS = [8, 47, 96, 141, 188, 229, 276, 322]


def shards(s):
    out = []
    rnd = random.Random(5)
    for i, a in enumerate(CUTS):
        b = CUTS[(i + 1) % len(CUTS)] + (360 if i == len(CUTS) - 1 else 0)
        edge = lambda t: [HIT, pt(t + 5, 38, HIT), pt(t - 4, 80, HIT), pt(t, 260, HIT)]
        arc = [pt(a + (b - a) * k / 4, 260, HIT) for k in (1, 2, 3)]
        path = poly(edge(a) + arc + edge(b)[:0:-1])
        push = 17 if i == 0 else rnd.uniform(1.6, 3.4)
        dx, dy = pt((a + b) / 2, push)
        turn = 9 if i == 0 else rnd.uniform(-1.4, 1.4)
        if i == 0:
            dy += 9
        out.append(f'<clipPath id="{s}{i}"><path d="{path}"/></clipPath>'
                   f'<g transform="translate({dx:.1f} {dy:.1f}) rotate({turn:.1f})"><use href="#{s}face" clip-path="url(#{s}{i})"/></g>')
    return "".join(out)


def ticks(w=5, long=14, r=74):
    return "".join('<path d="%s" stroke="%s" stroke-width="%s"/>' % (
        "M%.1f %.1fL%.1f %.1f" % (*pt(i * 30, r), *pt(i * 30, r - (long if i % 3 == 0 else long * .55))), INK, w if i % 3 == 0 else w * .6)
        for i in range(12))


def clock(s, rim, shade, runs):
    """s: id prefix. The hands stopped at three; the minute hand has snapped."""
    face = (f'<g id="{s}face"><circle r="100" fill="{rim}"/><path d="M-100 0A100 100 0 0 0 100 0A104 90 0 0 1 -100 0Z" fill="{shade}"/>'
            f'<circle r="81" fill="{INK}"/><circle r="78" fill="{BONE}"/>{ticks()}'
            f'<path d="{splat(3, -34, 34, 25)}" fill="{RED}"/><path d="{splat(11, 40, 44, 12)}" fill="{DARK}"/>'
            f'<path d="{drip(-44, 46, 7, 40)}{drip(-26, 50, 5, 26)}" fill="{RED}"/>'
            f'<path d="M-4 6L4 6L3 -36L-6 -33Z" fill="{INK}"/><path d="M0 -5L44 -2.5L52 0L44 3L0 5Z" fill="{INK}"/><circle r="9" fill="{INK}"/><circle r="4" fill="{RED}"/></g>')
    tip = f'<path d="M-5 -46L4 -50L1 -72L-3 -72Z" transform="translate(14 0) rotate(16 0 -50)" fill="{INK}"/>'
    blood = f'<path d="{drip(-38, 88, 8, 52)}{drip(-14, 95, 6, 30)}{drip(24, 93, 9, 74)}" fill="{RED}"/>' if runs else ""
    return f'<defs>{face}</defs>{blood}{shards(s)}{tip}'


def flat():
    """One flat ring, no face: for small sizes and stamps."""
    ring = f'<circle r="86" fill="none" stroke="{RED}" stroke-width="27" stroke-dasharray="478 62.4" transform="rotate(52)"/>'
    lost = f'<g transform="translate(15 17) rotate(12)"><circle r="86" fill="none" stroke="{RED}" stroke-width="27" stroke-dasharray="44 496.4" transform="rotate(16)"/></g>'
    hands = f'<path d="M0 -50V0H36" fill="none" stroke="{BONE}" stroke-width="15"/><path d="M-6 -56L8 -61L4 -72L-6 -70Z" fill="{BONE}"/>'
    return ring + lost + hands


class Face:
    def __init__(self, path):
        self.f = TTFont(path)
        self.g, self.c = self.f.getGlyphSet(), self.f.getBestCmap()
        self.cap = self.f["glyf"][self.c[ord("H")]].yMax

    def word(self, text, x, base, h, gap=6):
        """Outline of text with capitals h high on the line base. Returns (path, end x)."""
        s, d = h / self.cap, ""
        for ch in text:
            g = self.g[self.c[ord(ch)]]
            p = SVGPathPen(self.g, lambda v: "%.1f" % v)
            g.draw(TransformPen(p, (s, 0, 0, -s, x, base)))
            d += p.getCommands()
            x += g.width * s + gap
        return d, x - gap


def build(font):
    f = Face(font)
    sym = lambda n, box, body: f'<symbol id="{n}" viewBox="{box}">{body}</symbol>'
    p = lambda d, c: f'<path d="{d}" fill="{c}"/>'
    use = lambda s, x, y, k: f'<g transform="translate({x:.1f} {y:.1f}) scale({k:.3f})"><use href="#{s}"/></g>'
    out = f'<defs><g id="clock">{clock("k", RED, DARK, True)}</g><g id="bone">{clock("b", INK, "#000", False)}</g><g id="flat">{flat()}</g></defs>'
    # A: one line, the clock at letter height
    dead, x = f.word("DEAD", 10, 220, 200)
    h, x = f.word("H", x + 58, 220, 200)
    cx = x + 6 + 103
    urs, x = f.word("URS", cx + 113, 220, 200)
    out += sym("logoA", f"0 0 {x+12:.0f} 310", p(dead, BONE) + p(h + urs, RED) + p(drip(cx + 150, 214, 8, 58) + drip(x - 40, 214, 7, 38), RED) + use("clock", cx, 120, 1.03))
    # B: two lines of one width, the clock breaks out of the lower one
    h, x = f.word("H", 10, 0, 200)
    cx = x + 118
    urs, end = f.word("URS", cx + 124, 0, 200)
    unit = f.word("DEAD", 0, 0, 200)[1]
    tall = 200 * (end - 10) / unit
    dead, _ = f.word("DEAD", 10, -238, tall)
    top = -250 - tall
    out += sym("logoB", f"0 {top:.0f} {end+12:.0f} {130-top:.0f}", p(dead, BONE) + p(h + urs, RED) + p(drip(end - 44, -6, 8, 70) + drip(50, -6, 7, 44), RED) + use("clock", cx, -98, 1.2))
    # C: cut through and shifted, flat clock
    dead, x = f.word("DEAD", 22, 220, 200)
    h, x = f.word("H", x + 58, 220, 200)
    cx = x + 110
    urs, x = f.word("URS", cx + 110, 220, 200)
    w = x + 34
    out += (f'<defs><clipPath id="up"><path d="M0 0H{w:.0f}V88L{w*.62:.0f} 112L{w*.6:.0f} 100L{w*.3:.0f} 128L{w*.28:.0f} 118L0 146Z"/></clipPath>'
            f'<clipPath id="dn"><path d="M0 260H{w:.0f}V94L{w*.62:.0f} 118L{w*.6:.0f} 106L{w*.3:.0f} 134L{w*.28:.0f} 124L0 152Z"/></clipPath>'
            f'<g id="cut">{p(dead, BONE)}{p(h + urs, RED)}{use("flat", cx, 120, 1)}</g></defs>')
    out += sym("logoC", f"0 0 {w:.0f} 250", '<use href="#cut" clip-path="url(#up)"/><g transform="translate(13 2)"><use href="#cut" clip-path="url(#dn)"/></g>')
    # Icons: the clock stays inside Android's round mask
    ground = lambda c: f'<rect x="-150" y="-150" width="300" height="300" fill="{c}"/>'
    out += sym("iconA", "-150 -150 300 300", ground(INK) + use("clock", 0, -20, .95))
    out += sym("iconB", "-150 -150 300 300", ground(RED) + p(splat(8, 70, 78, 48), DARK) + use("bone", 0, 0, 1.08))
    return out


if __name__ == "__main__":
    with open(sys.argv[2] + "/logo-symbols.svg", "w") as o:
        o.write('<svg xmlns="http://www.w3.org/2000/svg" width="0" height="0" style="position:absolute" aria-hidden="true">' + build(sys.argv[1]) + "</svg>")
