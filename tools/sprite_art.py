"""Bomber's sprites. Every frame is a list of rows of equal width, a multiple of 4 pixels (one 16-bit word of the screen
holds 4 pixels). A letter is a palette index (KEY), '.' is transparent. The frames are drawn by the small toolkit below
(shapes with shading, an outline pass, wheels and flames that turn frame to frame), so a picture can be made larger or
redrawn without hand-placing every dot. The rules size their collision boxes from the frames' widths and heights."""

# Palette indices. 1 and 2 are the ground and its edge (they change with the colour scheme); 0 is the sky.
KEY = {'.': 0, 'G': 1, 'L': 2, 'w': 3, 's': 4, 'y': 5, 'c': 6, 'l': 7, 'r': 8, 'o': 9, 'd': 10, 'b': 11, 'R': 12,
       'n': 13, 'e': 14, 'k': 15}

# The palette of the game, $0RGB per entry. Entry 0 is the sky (each scan line has its own: see the sky gradient).
# Ramps: white, light grey, grey, dark grey, near black; yellow, orange, red, dark red, brown; cyan and blue; dark green.
PALETTE = [0x0000, 0x00A0, 0x0DF0, 0x0FFF, 0x0999, 0x0FE0, 0x00DD, 0x0CCD, 0x0F10, 0x0F80, 0x0556, 0x026F, 0x0A00,
           0x0850, 0x0070, 0x0112]


class Canvas:
    def __init__(self, w, h):
        self.w, self.h = w, h
        self.g = [['.'] * w for _ in range(h)]

    def put(self, x, y, c):
        if 0 <= x < self.w and 0 <= y < self.h:
            self.g[y][x] = c

    def get(self, x, y):
        return self.g[y][x] if 0 <= x < self.w and 0 <= y < self.h else '.'

    def rect(self, x0, y0, x1, y1, c):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                self.put(x, y, c)

    def hline(self, x0, x1, y, c):
        for x in range(x0, x1 + 1):
            self.put(x, y, c)

    def line(self, x0, y0, x1, y1, c, thick=1):
        n = max(abs(x1 - x0), abs(y1 - y0), 1)
        for i in range(n + 1):
            x = round(x0 + (x1 - x0) * i / n)
            y = round(y0 + (y1 - y0) * i / n)
            for t in range(thick):
                self.put(x, y + t, c)

    def ell(self, cx, cy, rx, ry, shade):
        """A filled ellipse; `shade` is a function (dx, dy) in -1..1 giving the colour at that point."""
        for y in range(int(cy - ry - 1), int(cy + ry + 2)):
            for x in range(int(cx - rx - 1), int(cx + rx + 2)):
                dx, dy = (x + 0.5 - cx) / rx, (y + 0.5 - cy) / ry
                if dx * dx + dy * dy <= 1.0:
                    c = shade(dx, dy)
                    if c:
                        self.put(x, y, c)

    def poly_rows(self, rows, c):
        """rows: {y: (x0, x1)}"""
        for y, (x0, x1) in rows.items():
            self.hline(x0, x1, y, c)

    def outline(self, c='k'):
        """A one pixel border round everything that is drawn, where it meets the sky."""
        add = []
        for y in range(self.h):
            for x in range(self.w):
                if self.g[y][x] == '.':
                    if any(self.get(x + dx, y + dy) not in '.' and self.get(x + dx, y + dy) != c
                           for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                        add.append((x, y))
        for x, y in add:
            self.g[y][x] = c

    def rows(self):
        return [''.join(r) for r in self.g]

    def resample(self, w, h):
        """The picture at another size (nearest pixel at the centres), for drawing at the size that suits the game's budget."""
        n = Canvas(w, h)
        for y in range(h):
            for x in range(w):
                n.g[y][x] = self.g[min(self.h - 1, int((y + 0.5) * self.h / h))][min(self.w - 1, int((x + 0.5) * self.w / w))]
        return n


def ramp(*cols):
    """A shade that goes top to bottom through the colours."""
    def f(dx, dy):
        t = (dy + 1) / 2
        return cols[min(len(cols) - 1, int(t * len(cols)))]
    return f


def lit(light, mid, dark):
    """Light from the top left."""
    def f(dx, dy):
        v = -0.6 * dx - 0.8 * dy
        return light if v > 0.35 else (mid if v > -0.35 else dark)
    return f


# ---- the ship: faces right, 4 frames of exhaust ------------------------------------------------------------
def ship(frame):
    c = Canvas(40, 16)
    ox = 8                      # the body starts here; the flame is to the left
    # tail fin, swept
    c.poly_rows({1: (ox + 1, ox + 3), 2: (ox + 1, ox + 6), 3: (ox + 2, ox + 9), 4: (ox + 3, ox + 12), 5: (ox + 4, ox + 14)}, 'r')
    c.poly_rows({1: (ox + 1, ox + 1), 2: (ox + 1, ox + 2), 3: (ox + 2, ox + 3), 4: (ox + 3, ox + 4)}, 'o')
    c.poly_rows({4: (ox + 11, ox + 12), 5: (ox + 12, ox + 14)}, 'R')
    # fuselage: lit from above
    body = {5: (ox + 2, ox + 30), 6: (ox, ox + 31), 7: (ox, ox + 31), 8: (ox, ox + 31), 9: (ox + 1, ox + 30), 10: (ox + 4, ox + 26)}
    shade = {5: 'w', 6: 'w', 7: 'l', 8: 's', 9: 'd', 10: 'd'}
    for y, (x0, x1) in body.items():
        c.hline(x0, x1, y, shade[y])
    c.poly_rows({7: (ox + 28, ox + 31), 8: (ox + 29, ox + 31)}, 's')        # the nose
    c.hline(ox + 27, ox + 31, 6, 'l')
    c.put(ox + 31, 7, 'r')                                                   # a red nose tip
    c.put(ox + 31, 8, 'R')
    c.hline(ox + 7, ox + 25, 8, 'd')                                         # a panel line
    # canopy
    c.ell(ox + 20, 5, 6, 3.4, lambda dx, dy: 'w' if (dx < -0.3 and dy < -0.2) else ('c' if dy < 0.3 else 'b'))
    c.hline(ox + 14, ox + 26, 7, 'l')
    # the wing, under the body, swept back
    c.poly_rows({10: (ox + 8, ox + 24), 11: (ox + 10, ox + 23), 12: (ox + 12, ox + 21), 13: (ox + 14, ox + 19)}, 'R')
    c.poly_rows({10: (ox + 8, ox + 24), 11: (ox + 10, ox + 22)}, 'r')
    c.hline(ox + 10, ox + 20, 10, 'o')
    # a bomb under the wing
    c.rect(ox + 12, 13, ox + 17, 14, 'd')
    c.put(ox + 18, 13, 'l')
    c.hline(ox + 13, ox + 16, 13, 's')
    # the engine
    c.rect(ox - 2, 6, ox + 1, 9, 'k')
    c.rect(ox - 1, 7, ox, 8, 'd')
    # the flame: its length and colours change every frame
    lens = [7, 4, 6, 3][frame]
    for i in range(lens):
        x = ox - 3 - i
        core = 'w' if i < lens // 2 else 'y'
        c.put(x, 7, core)
        c.put(x, 8, core if i < lens - 1 else 'y')
        if i < lens - 1:
            c.put(x, 6 if frame % 2 else 9, 'o')
            if i < lens - 3:
                c.put(x, 9 if frame % 2 else 6, 'r')
    c.outline('k')
    return c.rows()


SHIP = [ship(f) for f in range(4)]


# ---- the tank: 4 frames of the wheels turning ---------------------------------------------------------------
def wheel(c, cx, cy, phase):
    c.ell(cx, cy, 2.6, 2.6, lambda dx, dy: 'l')
    c.ell(cx, cy, 1.9, 1.9, lambda dx, dy: 'd')
    spokes = [(0, -1), (1, 0), (0, 1), (-1, 0)]
    dx, dy = spokes[phase % 4]
    c.put(int(cx - 0.5) + dx + (1 if dx > 0 else 0), int(cy - 0.5) + dy + (1 if dy > 0 else 0), 'w')
    c.put(int(cx - 0.5) + (1 if dx <= 0 else 0), int(cy - 0.5) + (1 if dy <= 0 else 0), 'k')


def tank(frame):
    c = Canvas(28, 14)
    # the gun: it points up and forward, for shooting at aircraft
    c.line(15, 4, 21, 0, 'd', 2)
    c.line(15, 3, 21, -1, 's', 1)
    c.put(21, 0, 'k')
    # the turret
    c.ell(14, 6, 6, 3.4, lit('w', 'c', 'b'))
    c.hline(10, 18, 8, 'b')
    c.put(12, 4, 'w')
    # the hull
    c.poly_rows({7: (4, 24), 8: (3, 25), 9: (3, 25)}, 'c')
    c.hline(3, 25, 7, 'w')
    c.hline(4, 24, 9, 'b')
    c.hline(5, 23, 8, 'c')
    c.put(6, 8, 'w'); c.put(7, 8, 'w')
    # the tracks and wheels
    c.rect(1, 9, 26, 12, 'k')
    c.hline(2, 25, 9, 'd')
    for i, cx in enumerate((5, 10, 15, 20, 24)):
        wheel(c, cx, 10.5, frame + i)
    c = c.resample(24, 12)
    c.outline('k')
    return c.rows()


TANK = [tank(f) for f in range(4)]


# ---- the fuel depot: the beacon on its mast flashes -------------------------------------------------------------
def fuel(frame):
    c = Canvas(28, 18)
    # the mast and its beacon
    c.rect(13, 3, 14, 7, 'd')
    c.put(13, 3, 's')
    beacon = ['r', 'r', 'y', 'o'][frame]
    c.rect(12, 0, 15, 2, 'k')
    c.rect(13, 0, 14, 1, beacon)
    # the drum
    c.rect(2, 7, 25, 14, 'y')
    c.hline(3, 24, 6, 'y')
    c.hline(2, 25, 7, 'w')
    c.hline(2, 25, 8, 'y')
    c.hline(2, 25, 12, 'o')
    c.hline(2, 25, 13, 'o')
    c.hline(2, 25, 14, 'n')
    for x in (7, 13, 14, 20):
        c.rect(x, 8, x, 13, 'o')
    c.rect(1, 8, 1, 13, 'o'); c.rect(26, 8, 26, 13, 'n')
    # a red F stencilled on it
    for p in ["rrrr", "r...", "rrr.", "r...", "r..."]:
        pass
    glyph = ["rrrr", "r...", "rrr.", "r...", "r..."]
    for gy, row in enumerate(glyph):
        for gx, ch in enumerate(row):
            if ch != '.':
                c.put(9 + gx, 8 + gy, ch)
    # the base and its hazard stripe
    c.rect(0, 15, 27, 17, 'd')
    c.hline(0, 27, 15, 's')
    for x in range(0, 28, 4):
        c.rect(x, 16, x + 1, 16, 'y')
        c.rect(x + 2, 16, x + 3, 16, 'k')
    c = c.resample(24, 16)
    c.outline('k')
    return c.rows()


FUEL = [fuel(f) for f in range(4)]


# ---- the rocket on its pad: the beacon blinks and a little steam drifts ------------------------------------------
def rocket_body(c, ox, top, with_flame=0):
    # nose cone, red
    for i, (x0, x1) in enumerate([(5, 6), (4, 7), (4, 7), (3, 8), (3, 8), (3, 8)]):
        c.hline(ox + x0, ox + x1, top + i, 'r')
    c.put(ox + 4, top + 2, 'o'); c.put(ox + 4, top + 3, 'o'); c.put(ox + 4, top + 4, 'o'); c.put(ox + 4, top + 5, 'o')
    c.put(ox + 8, top + 3, 'R'); c.put(ox + 8, top + 4, 'R'); c.put(ox + 8, top + 5, 'R')
    # the body, lit from the left
    for y in range(top + 6, top + 20):
        c.hline(ox + 3, ox + 8, y, 'w')
        c.put(ox + 3, y, 'w'); c.put(ox + 4, y, 'w')
        c.put(ox + 6, y, 'l'); c.put(ox + 7, y, 's'); c.put(ox + 8, y, 'd')
    c.hline(ox + 3, ox + 8, top + 11, 'r'); c.hline(ox + 3, ox + 8, top + 12, 'r')
    c.put(ox + 8, top + 11, 'R'); c.put(ox + 8, top + 12, 'R')
    c.ell(ox + 5.5, top + 8.5, 1.6, 1.6, lambda dx, dy: 'w' if dx < 0 and dy < 0 else 'c')
    c.rect(ox + 3, top + 19, ox + 8, top + 19, 'd')
    # the fins
    c.poly_rows({top + 14: (ox + 2, ox + 2), top + 15: (ox + 1, ox + 2), top + 16: (ox + 1, ox + 2), top + 17: (ox, ox + 2),
                 top + 18: (ox, ox + 2), top + 19: (ox, ox + 2)}, 'r')
    c.poly_rows({top + 14: (ox + 9, ox + 9), top + 15: (ox + 9, ox + 10), top + 16: (ox + 9, ox + 10),
                 top + 17: (ox + 9, ox + 11), top + 18: (ox + 9, ox + 11), top + 19: (ox + 9, ox + 11)}, 'R')


def rocket_ground(frame):
    c = Canvas(12, 24)
    rocket_body(c, 0, 0)
    c.rect(0, 20, 11, 23, 'd')
    c.hline(0, 11, 20, 's')
    c.hline(0, 11, 23, 'k')
    c.rect(4, 20, 7, 21, 'k')
    c.put(5, 0, ['y', 'w', 'o', 'w'][frame]); c.put(6, 0, ['y', 'w', 'o', 'w'][frame])
    for i, (x, y) in enumerate([(2, 19), (9, 19), (1, 18), (10, 18)]):
        if (frame + i) % 4 < 2:
            c.put(x, y, 'l')
    c.outline('k')
    return c.rows()


ROCKET_GROUND = [rocket_ground(f) for f in range(4)]


def rocket_flying(frame):
    c = Canvas(12, 32)
    rocket_body(c, 0, 0)
    n = [10, 7, 9, 6][frame]
    for i in range(n):
        y = 20 + i
        w = 2 if i < n - 3 else 1
        col = 'w' if i < 3 else ('y' if i < n - 4 else 'o')
        for x in range(6 - w, 6 + w):
            c.put(x, y, col)
        if i < n - 5:
            c.put(6 - w - 1, y, 'o'); c.put(6 + w, y, 'o')
    c.outline('k')
    return c.rows()


ROCKET_FLYING = [rocket_flying(f) for f in range(4)]


# ---- the ACK-ACK dome: five aim angles ------------------------------------------------------------------------------
def dome(angle):
    c = Canvas(28, 18)
    pivot = (14, 9)
    ends = [(1, 9), (4, 1), (14, -2), (23, 1), (26, 9)][angle]
    ends = (ends[0], max(ends[1], 0))
    c.line(pivot[0], pivot[1], ends[0], ends[1], 'd', 3)
    c.line(pivot[0], pivot[1] - 1, ends[0], ends[1] - 1, 's', 1)
    c.rect(ends[0] - 1, ends[1] - 1, ends[0] + 1, ends[1] + 1, 'k') if ends[1] > 0 else None
    # the dome
    c.ell(14, 14, 10.5, 8, lambda dx, dy: ('w' if (dx < -0.35 and dy < -0.45) else
                                           'o' if (dx + dy < -0.7) else
                                           'r' if (dx + dy < 0.2) else 'R'))
    c.rect(0, 14, 27, 14, 'k')
    # a slit the gun comes out of
    c.hline(11, 17, 8, 'k')
    # the base
    c.rect(1, 15, 26, 17, 'd')
    c.hline(1, 26, 15, 's')
    c.hline(1, 26, 17, 'k')
    for x in (4, 10, 16, 22):
        c.put(x, 16, 'y')
    c = c.resample(24, 16)
    c.outline('k')
    return c.rows()


DOME = [dome(a) for a in range(5)]


# ---- the blimp: the propeller turns, the gondola's windows twinkle ---------------------------------------------------
def blimp(frame):
    c = Canvas(56, 24)
    # the envelope, nose to the left (it comes from the right) lit from above
    c.ell(27, 10, 24, 9, lambda dx, dy: ('w' if dy < -0.62 else 'l' if dy < -0.25 else 's' if dy < 0.25 else 'd' if dy < 0.65 else 'k'))
    # the ribs
    for x in range(8, 48, 7):
        for y in range(3, 18):
            if c.get(x, y) not in '.k':
                c.put(x, y, 'd' if y > 9 else 's')
    # the stripe
    for x in range(6, 50):
        if c.get(x, 10) != '.':
            c.put(x, 10, 'r')
            if c.get(x, 11) != '.':
                c.put(x, 11, 'R')
    # fins at the tail (right), red
    c.poly_rows({1: (46, 48), 2: (46, 50), 3: (47, 52), 4: (47, 52), 5: (48, 52)}, 'r')
    c.poly_rows({15: (48, 52), 16: (47, 52), 17: (47, 52), 18: (46, 50), 19: (46, 48)}, 'R')
    # the gondola
    c.rect(20, 19, 36, 22, 'd')
    c.hline(20, 36, 19, 's')
    c.hline(20, 36, 22, 'k')
    c.rect(24, 17, 25, 18, 'd'); c.rect(31, 17, 32, 18, 'd')
    for i, x in enumerate(range(22, 36, 3)):
        c.rect(x, 20, x + 1, 21, 'y' if (frame + i) % 4 else 'w')
    # the propeller at the tail
    cx, cy = 53, 10
    blades = [[(0, -3), (0, 3)], [(-1, -2), (1, 2)], [(-1, 0), (1, 0)], [(1, -2), (-1, 2)]][frame]
    for dx, dy in blades:
        c.line(cx, cy, cx + dx, cy + dy, 'l')
    c.put(cx, cy, 'k')
    c = c.resample(48, 20)
    c.outline('k')
    return c.rows()


BLIMP = [blimp(f) for f in range(4)]


# ---- the fighters: they face left (they come in from the right) ---------------------------------------------------------
def fighter1(frame):
    """A yellow and orange interceptor with a blunt nose, a blue canopy and twin tail fins: nothing like the player's white ship."""
    c = Canvas(36, 14)
    # the fuselage, nose to the left: yellow on top, orange below, a brown belly
    c.poly_rows({4: (6, 30), 5: (3, 33), 6: (1, 34)}, 'y')
    c.poly_rows({7: (1, 34), 8: (3, 33)}, 'o')
    c.poly_rows({9: (7, 30)}, 'n')
    c.hline(2, 33, 6, 'o')
    c.put(1, 6, 'k'); c.put(1, 7, 'k')                                                # a dark nose cone
    # the intake
    c.rect(6, 7, 9, 8, 'd')
    # the canopy
    c.ell(13, 4, 3.6, 2.2, lambda dx, dy: 'c' if dx < -0.1 and dy < 0 else 'b')
    # stripes
    c.rect(20, 4, 21, 8, 'r')
    c.rect(24, 4, 24, 8, 'k')
    # the wing seen from the side, flexing; the lower one and a tip
    flex = [0, 1, 2, 1][frame]
    c.poly_rows({9: (14, 27), 10: (17 + flex, 30 + flex), 11: (20 + flex, 33 + flex)}, 'n')
    c.hline(14, 27, 9, 'o')
    c.hline(20 + flex, 33 + flex, 11, 'r')
    # twin tail fins
    c.poly_rows({3: (27, 30), 2: (28, 32), 1: (29, 34), 0: (30, 35)}, 'o')
    c.poly_rows({3: (27, 28), 2: (28, 29), 1: (29, 30), 0: (30, 31)}, 'y')
    c.put(35, 0, 'r'); c.put(34, 1, 'r')
    # an exhaust
    c.put(35, 6, ['o', 'y', 'o', 'r'][frame])
    c.put(35, 7, ['y', 'o', 'y', 'o'][frame])
    c = c.resample(32, 12)
    c.outline('k')
    return c.rows()


FIGHTER1 = [fighter1(f) for f in range(4)]


def fighter2(frame):
    c = Canvas(36, 16)
    # a dark, sharp delta, nose to the left, with the wings back
    c.poly_rows({6: (2, 32), 7: (0, 34), 8: (0, 34), 9: (2, 32)}, 'd')
    c.poly_rows({6: (2, 32), 7: (0, 28)}, 's')
    c.hline(0, 6, 7, 'l'); c.hline(0, 3, 6, 'w')
    c.put(0, 7, 'r'); c.put(1, 7, 'r')
    wing = [0, 1, 2, 1][frame]
    c.poly_rows({5: (12, 24 + wing), 4: (15, 27 + wing), 3: (18, 29 + wing), 2: (21, 31 + wing), 1: (24, 33 + wing)}, 'd')
    c.poly_rows({5: (12, 24), 4: (15, 22), 3: (18, 20)}, 's')
    c.poly_rows({10: (12, 24 + wing), 11: (15, 27 + wing), 12: (18, 29 + wing), 13: (21, 31 + wing), 14: (24, 33 + wing)}, 'd')
    c.poly_rows({10: (12, 20), 11: (15, 20)}, 'R')
    c.ell(9, 6.5, 3, 1.6, lambda dx, dy: 'r' if dx < 0 else 'R')
    c.rect(16, 7, 19, 8, 'r')                                                       # a red band
    c.put(34, 7, ['y', 'o', 'w', 'o'][frame]); c.put(35, 7, ['o', 'y', 'o', 'r'][frame])
    c.put(34, 8, ['o', 'y', 'o', 'y'][frame])
    # a bomb on the belly
    c.rect(24, 10, 28, 10, 'k')
    c = c.resample(32, 14)
    c.outline('k')
    return c.rows()


FIGHTER2 = [fighter2(f) for f in range(4)]


# ---- shots ----------------------------------------------------------------------------------------------------------------------------
BULLET = [
    ["..wwwwww", "wwyyyyww", "..wwwwww"],
    ["..wwwwww", "wwoooyww", "..wwwwww"],
]
BULLET = [[r[::-1] for r in f] for f in BULLET]   # the point is on the right: the ship flies right


def bomb(frame):
    c = Canvas(12, 12)
    ang = frame * 45
    import math
    # a finned bomb that tumbles: an ellipse turned by `ang`, with its tail
    for y in range(12):
        for x in range(12):
            dx, dy = x + 0.5 - 6, y + 0.5 - 6
            a = math.radians(ang)
            u = dx * math.cos(a) + dy * math.sin(a)
            v = -dx * math.sin(a) + dy * math.cos(a)
            if (u / 4.4) ** 2 + (v / 2.4) ** 2 <= 1:
                c.put(x, y, 'w' if v < -0.9 else ('s' if v < 0.6 else 'd'))
            elif -5.5 < u < -3.5 and abs(v) < 3:
                c.put(x, y, 'r')
    c.outline('k')
    return c.rows()


BOMB = [bomb(f) for f in range(4)]

SHELL = [
    ["..yy..", ".yoyy.", "yowwoy", "yowwoy", ".yoyy.", "..yy.."][:6],
] 


def shell(frame):
    c = Canvas(8, 8)
    r = [2.6, 3.2, 2.6, 3.4][frame]
    c.ell(4, 4, r, r, lambda dx, dy: 'w' if abs(dx) < 0.4 and abs(dy) < 0.4 else ('y' if dx * dx + dy * dy < 0.5 else 'o'))
    if frame % 2:
        c.put(4, 0, 'r'); c.put(4, 7, 'r'); c.put(0, 4, 'r'); c.put(7, 4, 'r')
    return c.rows()


SHELL = [shell(f) for f in range(4)]


def burst(frame):
    """An ACK-ACK burst: a flak cloud with fire in it, growing, then breaking up."""
    c = Canvas(24, 24)
    r = [3, 5.5, 8.5, 10.5][frame]
    c.ell(12, 12, r, r, lambda dx, dy: ('w' if dx * dx + dy * dy < 0.12 else 'y' if dx * dx + dy * dy < 0.4 else 'o' if dx * dx + dy * dy < 0.72 else 'r'))
    if frame == 3:
        for i in range(0, 360, 36):
            import math
            c.put(round(12 + 11 * math.cos(math.radians(i))), round(12 + 11 * math.sin(math.radians(i))), 'R')
        c.ell(12, 12, 6, 6, lambda dx, dy: '.' if (dx * dx + dy * dy) < 0.45 else None) if False else None
    if frame >= 2:
        import math
        for i in range(8):
            a = math.radians(i * 45 + frame * 12)
            c.put(round(12 + (r - 1) * math.cos(a)), round(12 + (r - 1) * math.sin(a)), 'k')
    c = c.resample(20, 20)
    return c.rows()


BURST = [burst(f) for f in range(4)]


def boom(frame):
    """A target destroyed: a fireball that blooms, a smoke ring, and debris: eight frames."""
    import math
    c = Canvas(32, 28)
    cx, cy = 16, 18
    ball = [3, 6, 9, 11, 12, 11, 8, 5][frame]
    top = [0, 1, 2, 3, 4, 5, 6, 7][frame]
    def fire(dx, dy):
        d = dx * dx + dy * dy
        if frame >= 5:
            return 'd' if d > 0.5 else ('s' if d > 0.25 else None)
        return 'w' if d < 0.1 else 'y' if d < 0.35 else 'o' if d < 0.65 else 'r' if d < 0.9 else 'R'
    c.ell(cx, cy - frame * 0.5, ball, ball * 0.8, fire)
    if frame >= 2:
        for i in range(10):
            a = math.radians(i * 36 + 12)
            d = 5 + frame * 2.2
            c.put(round(cx + d * math.cos(a)), round(cy - frame * 0.5 + 0.7 * d * math.sin(a) - frame), 'o' if frame < 5 else 'd')
    if frame >= 4:
        c.ell(cx, cy - 8 - frame, 5, 3, lambda dx, dy: 's' if dy < 0 else 'd')
    c = c.resample(28, 24)
    c.outline('k') if frame < 5 else None
    return c.rows()


BOOM = [boom(f) for f in range(8)]

# ---- the points that float up where a blimp died: "300" in 3 x 5 digits of 2 x 2 dots, and a blank picture for the flashing --------------
DIGITS = {'0': ["111", "101", "101", "101", "111"], '1': ["010", "110", "010", "010", "111"], '2': ["111", "001", "111", "100", "111"],
          '3': ["111", "001", "111", "001", "111"], '4': ["101", "101", "111", "001", "001"], '5': ["111", "100", "111", "001", "111"],
          '6': ["111", "100", "111", "101", "111"], '7': ["111", "001", "001", "010", "010"], '8': ["111", "101", "111", "101", "111"],
          '9': ["111", "101", "111", "001", "111"]}


def points(text):
    c = Canvas(24, 12)
    for i, ch in enumerate(text):
        for r, row in enumerate(DIGITS[ch]):
            for q, bit in enumerate(row):
                if bit == '1':
                    x, y = 2 + i * 8 + q * 2, 1 + r * 2
                    c.rect(x, y, x + 1, y + 1, 'y')
    c.outline('k')
    return c.rows()


POINTS = [points('300'), Canvas(24, 12).rows()]

ALL = [("ship", SHIP), ("tank", TANK), ("fuel", FUEL), ("rocket_ground", ROCKET_GROUND), ("rocket_flying", ROCKET_FLYING),
       ("dome", DOME), ("blimp", BLIMP), ("fighter1", FIGHTER1), ("fighter2", FIGHTER2), ("bullet", BULLET), ("bomb", BOMB),
       ("shell", SHELL), ("burst", BURST), ("boom", BOOM), ("points", POINTS)]

# A 5 x 7 font for the HUD and the screens, each glyph drawn at 2 x 2 pixels a dot (10 x 14), digits and capitals and a few
# marks. Rows are bit strings, top to bottom.
FONT = {
    '0': ["01110", "10001", "10011", "10101", "11001", "10001", "01110"],
    '1': ["00100", "01100", "00100", "00100", "00100", "00100", "01110"],
    '2': ["01110", "10001", "00001", "00010", "00100", "01000", "11111"],
    '3': ["11110", "00001", "00001", "01110", "00001", "00001", "11110"],
    '4': ["00010", "00110", "01010", "10010", "11111", "00010", "00010"],
    '5': ["11111", "10000", "11110", "00001", "00001", "10001", "01110"],
    '6': ["00110", "01000", "10000", "11110", "10001", "10001", "01110"],
    '7': ["11111", "00001", "00010", "00100", "01000", "01000", "01000"],
    '8': ["01110", "10001", "10001", "01110", "10001", "10001", "01110"],
    '9': ["01110", "10001", "10001", "01111", "00001", "00010", "01100"],
    'A': ["01110", "10001", "10001", "11111", "10001", "10001", "10001"],
    'B': ["11110", "10001", "10001", "11110", "10001", "10001", "11110"],
    'C': ["01110", "10001", "10000", "10000", "10000", "10001", "01110"],
    'D': ["11110", "10001", "10001", "10001", "10001", "10001", "11110"],
    'E': ["11111", "10000", "10000", "11110", "10000", "10000", "11111"],
    'F': ["11111", "10000", "10000", "11110", "10000", "10000", "10000"],
    'G': ["01110", "10001", "10000", "10111", "10001", "10001", "01111"],
    'H': ["10001", "10001", "10001", "11111", "10001", "10001", "10001"],
    'I': ["01110", "00100", "00100", "00100", "00100", "00100", "01110"],
    'J': ["00111", "00010", "00010", "00010", "00010", "10010", "01100"],
    'K': ["10001", "10010", "10100", "11000", "10100", "10010", "10001"],
    'L': ["10000", "10000", "10000", "10000", "10000", "10000", "11111"],
    'M': ["10001", "11011", "10101", "10101", "10001", "10001", "10001"],
    'N': ["10001", "11001", "10101", "10011", "10001", "10001", "10001"],
    'O': ["01110", "10001", "10001", "10001", "10001", "10001", "01110"],
    'P': ["11110", "10001", "10001", "11110", "10000", "10000", "10000"],
    'Q': ["01110", "10001", "10001", "10001", "10101", "10010", "01101"],
    'R': ["11110", "10001", "10001", "11110", "10100", "10010", "10001"],
    'S': ["01111", "10000", "10000", "01110", "00001", "00001", "11110"],
    'T': ["11111", "00100", "00100", "00100", "00100", "00100", "00100"],
    'U': ["10001", "10001", "10001", "10001", "10001", "10001", "01110"],
    'V': ["10001", "10001", "10001", "10001", "10001", "01010", "00100"],
    'W': ["10001", "10001", "10001", "10101", "10101", "11011", "10001"],
    'X': ["10001", "10001", "01010", "00100", "01010", "10001", "10001"],
    'Y': ["10001", "10001", "01010", "00100", "00100", "00100", "00100"],
    'Z': ["11111", "00001", "00010", "00100", "01000", "10000", "11111"],
    ' ': ["00000"] * 7,
    '.': ["00000", "00000", "00000", "00000", "00000", "01100", "01100"],
    ':': ["00000", "01100", "01100", "00000", "01100", "01100", "00000"],
    '-': ["00000", "00000", "00000", "11111", "00000", "00000", "00000"],
    '/': ["00001", "00010", "00010", "00100", "01000", "01000", "10000"],
    '<': ["00010", "00100", "01000", "10000", "01000", "00100", "00010"],
    '>': ["01000", "00100", "00010", "00001", "00010", "00100", "01000"],
    '(': ["00010", "00100", "01000", "01000", "01000", "00100", "00010"],
    ')': ["01000", "00100", "00010", "00010", "00010", "00100", "01000"],
    '!': ["00100", "00100", "00100", "00100", "00100", "00000", "00100"],
    '?': ["01110", "10001", "00001", "00110", "00100", "00000", "00100"],
    ',': ["00000", "00000", "00000", "00000", "01100", "00100", "01000"],
    "'": ["00100", "00100", "01000", "00000", "00000", "00000", "00000"],
}
