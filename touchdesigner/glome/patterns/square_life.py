"""The life of a square, told in snapshots.

Script CHOP callbacks. `film(t)` gives everything on stage at a moment, and square_life.glsl draws it. Each scene is a
function of its own time in seconds, so any moment can be looked at without playing what came before.

Places are in degrees on a flat picture with the top of the dome in the middle: x to the right, y up, and the ground at
y = 0. The two panels at the very top are the stage. The dark seam between them, at x = 0, is what keeps him and her
apart. They say hello with two little hops.
"""

import math

HIM = (1.0, 0.42, 0.04)
HER = (1.0, 0.04, 0.30)
FRIEND = (0.05, 0.9, 0.25)
CHILD = (1.0, 0.2, 0.12)
SIDE = 12.0  # how wide a grown square is

HERS = (7.0, 42.0)  # where she ends up in the sky
HIS = (-7.0, 42.0)


# Movement

def ease(t, start, end):
    """0 before `start`, 1 after `end`, smooth in between."""
    x = min(max((t - start) / (end - start), 0.0), 1.0)
    return x * x * (3.0 - 2.0 * x)


def keys(t, *points):
    """Eases from value to value: (time, value), (time, value), ..."""
    value = points[0][1]
    for (a, _), (b, to) in zip(points, points[1:]):
        value += (to - value) * ease(t, a, b)
    return value


def mix(a, b, x):
    return tuple(p + (q - p) * x for p, q in zip(a, b))


def gray(color, x):
    """Drains the color out of something."""
    return mix(color, (0.33, 0.33, 0.38), x)


class Square:
    def __init__(self, color, x=0.0, size=1.0):
        self.color = color
        self.x, self.y = x, 0.0
        self.size = size
        self.squash = 0.0  # above 0 is flat, below 0 is stretched
        self.lean = 0.0    # to the right, in degrees at the top
        self.look = [0.0, 0.0]
        self.lids = 1.0    # 0 is closed
        self.brow = 0.0    # above 0 is angry, below 0 is sad
        self.light = 1.0

    def hop(self, t, at, height=9.0, lasts=0.45):
        """Crouches, jumps and lands."""
        x = t - at
        if -0.14 < x < 0.0:
            self.squash += 0.22 * math.sin((x + 0.14) / 0.14 * math.pi / 2)
        elif 0.0 <= x < lasts:
            u = x / lasts
            self.y += 4.0 * height * u * (1.0 - u)
            self.squash -= 0.16 * abs(1.0 - 2.0 * u)
        elif lasts <= x < lasts + 0.5:
            x -= lasts
            self.squash += 0.28 * math.exp(-9.0 * x) * math.cos(16.0 * x)
        return self

    def hello(self, t, at, height=8.0):
        """Two little hops."""
        return self.hop(t, at, height, 0.36).hop(t, at + 0.52, height, 0.36)

    def walk(self, t, amount=1.0, pace=2.4):
        self.y += amount * 1.6 * abs(math.sin(math.pi * pace * t))
        self.squash += amount * 0.06 * math.cos(2.0 * math.pi * pace * t)
        return self

    def breathe(self, t, deep=1.0):
        self.squash += 0.025 * deep * math.sin(1.7 * t)
        return self

    def blink(self, t, *times):
        for at in times:
            self.lids *= 1.0 - max(0.0, 1.0 - abs(t - at) / 0.11)
        return self

    def rows(self):
        wide = SIDE * self.size * (1.0 + 0.7 * self.squash)
        tall = SIDE * self.size * (1.0 - self.squash)
        color = [c * self.light for c in self.color]
        return [[self.x, self.y, wide, tall], [self.lean, self.look[0], self.look[1], self.lids], color + [self.brow]]


class Stage:
    def __init__(self):
        self.squares = []
        self.sky = (0.0, 0.0, 0.0)
        self.horizon = (0.0, 0.0, 0.0)
        self.ground = (0.02, 0.02, 0.03)
        self.stars = 0.0
        self.rain = 0.0
        self.travelled = 0.0          # how far the world has scrolled by
        self.glow = (0.0, 0.0, 0.0)   # light that spreads from a place
        self.glow_at = (0.0, 6.0)
        self.glow_reach = 40.0
        self.heart = 0.0
        self.heart_at = (0.0, 20.0)
        self.burst = -1.0             # seconds since a ring of light went out from the heart
        self.rising = 0.0             # 0 to 1: someone's light leaves for the sky
        self.rising_from = (0.0, 5.0)
        self.rising_to = HERS
        self.rising_color = HER
        self.her_star = 0.0
        self.his_star = 0.0
        self.fade = 1.0

    def rows(self):
        gone = [[0.0] * 4] * 3
        squares = [s.rows() for s in self.squares] + [gone] * (4 - len(self.squares))
        rows = [r for s in squares for r in s]
        return rows + [
            [*self.sky, self.stars],
            [*self.horizon, self.rain],
            [*self.ground, self.travelled],
            [*self.glow, self.glow_reach],
            [*self.glow_at, self.heart, self.burst],
            [*self.heart_at, self.her_star, self.his_star],
            [*self.rising_from, *self.rising_to],
            [*self.rising_color, self.rising],
            [self.fade, 0.0, 0.0, 0.0],
        ]


# Skies

NIGHT = ((0.002, 0.004, 0.03), (0.004, 0.012, 0.06))
DAWN = ((0.01, 0.03, 0.12), (0.16, 0.05, 0.05))
DAY = ((0.0, 0.05, 0.16), (0.03, 0.12, 0.16))
LOVE = ((0.10, 0.01, 0.10), (0.22, 0.05, 0.05))
ANGER = ((0.03, 0.0, 0.0), (0.12, 0.004, 0.0))
GLOOM = ((0.004, 0.006, 0.014), (0.012, 0.016, 0.028))
DUSK = ((0.03, 0.008, 0.07), (0.20, 0.05, 0.01))


def sky(stage, a, b=None, x=0.0):
    b = b or a
    stage.sky, stage.horizon = mix(a[0], b[0], x), mix(a[1], b[1], x)
    stage.ground = mix((0.012, 0.012, 0.018), stage.horizon, 0.45)


# Scenes

def born(t, s):
    """He falls out of the sky, opens his eyes, and finds out he can jump."""
    him = Square(HIM, -17.0, 0.6)
    fall = min(max((t - 1.2) / 0.9, 0.0), 1.0)
    him.y = 75.0 * (1.0 - fall * fall)
    him.squash = -0.25 * fall if fall < 1.0 else 0.0
    if fall >= 1.0:
        him.hop(t, 2.1, 7.0, 0.4).hop(t, 2.6, 2.5, 0.25)
    him.breathe(t, 1.5)
    him.lids = keys(t, (4.0, 0.0), (4.5, 0.45), (4.9, 0.1), (5.4, 1.0))
    him.look = [keys(t, (6.0, 0.0), (6.3, -1.0), (7.2, -1.0), (7.5, 1.0), (8.5, 1.0), (8.8, 0.0)),
                keys(t, (8.5, 0.0), (8.8, 1.0), (9.8, 1.0), (10.0, 0.0))]
    him.blink(t, 7.35, 9.3)
    him.hop(t, 10.6, 3.0, 0.3)
    him.lids *= 1.0 + 0.35 * (ease(t, 10.9, 11.0) - ease(t, 11.7, 11.9))
    him.hop(t, 12.0, 9.0).hop(t, 12.6, 13.0, 0.52).hop(t, 13.3, 16.0, 0.6)
    s.squares = [him]
    sky(s, NIGHT, DAWN, ease(t, 4.8, 13.0))
    s.stars = 0.7 * (1.0 - ease(t, 5.0, 12.0))
    s.glow, s.glow_at, s.glow_reach = mix((0, 0, 0), (0.12, 0.05, 0.01), ease(t, 2.1, 5.5)), (him.x, 5.0), 26.0
    return s


def growing(t, s):
    """The world is big and bright, and there's nobody in it to show it to."""
    him = Square(HIM, -17.0, keys(t, (0.0, 0.6), (8.0, 1.0)))
    going = 1.0 - ease(t, 8.6, 9.6)
    him.walk(t, going).breathe(t)
    him.lean = 2.0 * going
    him.look = [keys(t, (0.0, 0.7), (9.8, 0.7), (10.2, -1.0), (11.4, -1.0), (11.8, 1.0), (13.6, 1.0), (14.2, 0.0)),
                keys(t, (14.0, 0.0), (14.8, -0.9))]
    for at, high in ((1.6, 11), (3.4, 15), (4.1, 9), (6.0, 18)):
        him.hop(t, at, high, 0.55)
    him.blink(t, 5.2, 10.0, 11.6, 13.0)
    him.brow = -ease(t, 12.5, 14.5)
    him.squash += 0.14 * ease(t, 13.8, 15.0)
    s.squares = [him]
    s.travelled = 26.0 * (min(t, 8.6) + 0.5 * min(max(t - 8.6, 0.0), 1.0))
    sky(s, DAWN, DAY, ease(t, 0.5, 4.0))
    if t > 7.0:
        sky(s, DAY, NIGHT, ease(t, 7.0, 12.0))
    s.stars = ease(t, 9.0, 13.0)
    return s


def hello(t, s):
    """Someone else!"""
    him, her = Square(HIM, -20.0), Square(HER)
    her.x = keys(t, (1.8, 62.0), (4.6, 24.0))
    her.walk(t, 1.0 - ease(t, 4.3, 4.6))
    him.brow = -0.8 * (1.0 - ease(t, 2.6, 3.0))
    him.squash += 0.12 * (1.0 - ease(t, 2.6, 2.9))
    him.look = [keys(t, (2.5, 0.0), (2.8, 1.0), (6.4, 1.0), (6.7, -1.0), (7.7, -1.0), (8.0, 1.0)),
                keys(t, (2.5, -0.8), (2.8, 0.0), (6.4, 0.0), (6.7, -0.7), (7.7, -0.7), (8.0, 0.0))]
    him.lids = 1.0 + 0.4 * (ease(t, 2.8, 3.0) - ease(t, 4.8, 5.2))
    her.look = [keys(t, (4.6, -0.6), (5.0, -1.0), (7.0, -1.0), (7.2, 0.6), (8.0, 0.6), (8.2, -1.0)), 0.0]
    him.hop(t, 3.0, 4.0, 0.3)
    her.hello(t, 9.2)
    him.lids += 0.35 * (ease(t, 10.2, 10.4) - ease(t, 12.5, 13.0))
    him.hello(t, 11.3)
    her.hello(t, 13.2)
    him.hello(t, 13.2)
    him.x = keys(t, (14.6, -20.0), (16.4, -11.5))
    her.x = her.x if t < 14.9 else keys(t, (14.9, 24.0), (16.7, 11.5))
    for q, a in ((him, 14.6), (her, 14.9)):
        q.walk(t, ease(t, a, a + 0.2) - ease(t, a + 1.6, a + 1.8), 1.8).breathe(t)
    him.lean, her.lean = 2.0 * ease(t, 17.0, 18.0), -2.0 * ease(t, 17.0, 18.0)
    him.blink(t, 5.5, 10.0, 17.4)
    her.blink(t, 5.8, 12.4, 17.7)
    s.squares = [her, him]
    sky(s, NIGHT, DAWN, ease(t, 2.6, 12.0))
    s.stars = 1.0 - 0.8 * ease(t, 3.0, 12.0)
    s.glow, s.glow_at, s.glow_reach = mix((0, 0, 0), (0.16, 0.03, 0.05), ease(t, 9.5, 17.0)), (0.0, 6.0), 40.0
    return s


def together(t, s):
    """He takes the leap, and the whole world changes color."""
    him, her = Square(HIM, -11.5), Square(HER, 12.0)
    leap = min(max((t - 1.6) / 0.7, 0.0), 1.0)
    her.x = keys(t, (1.6, 11.5), (2.2, 30.0), (2.6, 29.2))
    him.x = -11.5 + 27.2 * leap
    him.hop(t, 1.6, 17.0, 0.7)
    him.lean = keys(t, (0.0, 2.0), (1.4, -2.0), (1.6, 3.0), (2.2, 0.0), (3.2, 2.0))
    her.lean = keys(t, (0.0, -2.0), (2.0, 0.0), (3.2, -2.0))
    him.look, her.look = [1.0, 0.0], [-1.0, 0.0]
    close = ease(t, 3.4, 3.9) - ease(t, 5.4, 5.8)
    him.lids, her.lids = 1.0 - close, 1.0 - close
    # They dance: he goes up as she comes down, then both together.
    for i in range(4):
        him.hop(t, 6.4 + 0.9 * i, 11.0, 0.42)
        her.hop(t, 6.85 + 0.9 * i, 11.0, 0.42)
    for i in range(3):
        him.hop(t, 10.4 + 0.75 * i, 15.0, 0.55)
        her.hop(t, 10.4 + 0.75 * i, 15.0, 0.55)
    walking = ease(t, 13.2, 13.8)
    him.walk(t, walking).breathe(t)
    her.walk(t + 0.2, walking).breathe(t)
    him.look[0] = keys(t, (13.2, 1.0), (13.6, 0.4), (16.0, 0.4), (16.4, 1.0))
    her.look[0] = keys(t, (13.2, -1.0), (13.6, 0.8), (16.6, 0.8), (17.0, -1.0))
    him.blink(t, 9.0, 15.0)
    her.blink(t, 12.6, 15.6)
    s.squares = [her, him]
    s.travelled = 20.0 * max(t - 13.5, 0.0)
    sky(s, DAWN, LOVE, ease(t, 2.4, 4.0))
    if t > 13.0:
        sky(s, LOVE, DAY, ease(t, 13.0, 16.0))
    s.heart = keys(t, (3.2, 0.0), (3.7, 1.25), (4.0, 1.0), (5.6, 1.0), (6.1, 0.0)) * (1.0 + 0.10 * math.sin(7.0 * t))
    s.heart_at = (22.3, 22.0)
    s.burst = t - 2.4
    s.glow, s.glow_at = mix((0.16, 0.03, 0.05), (0.40, 0.10, 0.10), ease(t, 2.3, 3.0)), (keys(t, (1.6, 0.0), (2.4, 22.0)), 6.0)
    s.glow = mix(s.glow, (0.10, 0.06, 0.03), ease(t, 12.0, 15.0))
    s.glow_reach = keys(t, (2.2, 40.0), (3.4, 95.0), (13.0, 95.0), (16.0, 40.0))
    return s


def fight(t, s):
    """It starts over nothing. Then somebody says something they can't take back."""
    him, her = Square(HIM, 12.0), Square(HER, 30.0)
    mad = ease(t, 1.6, 2.6)
    calm = ease(t, 7.6, 9.0)
    him.look = [keys(t, (0.0, 1.0), (7.4, 1.0), (7.8, -1.0), (11.6, -1.0), (12.0, 1.0)), 0.0]
    her.look = [keys(t, (0.0, -1.0), (7.0, -1.0), (7.4, 1.0)), 0.0]
    him.brow = mad - calm - 0.9 * ease(t, 12.2, 13.0)
    her.brow = mad - calm - 0.9 * ease(t, 7.6, 8.6)
    shout = 0.0
    for q, way, times in ((her, -1.0, (2.6, 4.4, 5.9)), (him, 1.0, (3.5, 5.2, 6.3))):
        for at in times:
            u = max(0.0, 1.0 - abs(t - at - 0.12) / 0.28)
            q.x += way * 2.8 * u
            q.lean += way * 3.5 * u
            q.squash -= 0.16 * u
            shout = max(shout, u)
    tremble = mad * (1.0 - ease(t, 6.6, 7.4))
    him.x += 0.5 * tremble * math.sin(47.0 * t)
    her.x += 0.5 * tremble * math.sin(53.0 * t)
    going = ease(t, 8.6, 9.0)
    if t > 8.6:
        her.x += 7.0 * (t - 8.6) + 2.2 * (t - 8.6) ** 2 * 0.5
    her.walk(t, 0.7 * going, 1.7)
    her.squash += 0.10 * going
    him.x += 5.0 * ease(t, 12.6, 13.6)
    him.squash += 0.16 * ease(t, 14.0, 15.2)
    him.look[1] = -0.9 * ease(t, 14.0, 14.8)
    him.blink(t, 9.6, 13.8)
    drained = 0.65 * ease(t, 9.0, 15.0)
    him.color = gray(HIM, drained)
    him.light = 1.0 - 0.45 * ease(t, 10.0, 15.0)
    s.squares = [her, him]
    sky(s, DAY, ANGER, mad)
    if t > 7.0:
        sky(s, ANGER, GLOOM, ease(t, 7.0, 12.0))
    s.glow, s.glow_at, s.glow_reach = tuple(shout * c for c in (0.6, 0.02, 0.0)), (21.0, 8.0), 75.0
    return s


def rain(t, s):
    """He says hello to where she used to be."""
    him, ghost = Square(gray(HIM, 0.65), -17.0), Square(HER, 24.0)
    him.light = 0.5
    him.squash = 0.20
    him.breathe(t, 1.8)
    him.brow = -1.0
    him.lids = 0.62
    him.look = [keys(t, (4.0, -0.2), (4.8, 1.0), (12.4, 1.0), (13.6, 0.0)), keys(t, (4.0, -1.0), (4.8, 0.0), (12.4, 0.0), (13.6, -1.0))]
    here = ease(t, 5.0, 6.4) - ease(t, 8.6, 9.4)
    ghost.light = 0.13 * here * (0.8 + 0.2 * math.sin(9.0 * t))
    ghost.look = [-1.0, 0.0]
    him.squash -= 0.14 * (ease(t, 6.6, 7.2) - ease(t, 11.6, 13.4))
    him.lids += 0.35 * (ease(t, 6.0, 6.6) - ease(t, 11.0, 13.0))
    him.hello(t, 7.4, 4.5)
    him.blink(t, 3.0, 9.9, 11.0)
    him.squash += 0.08 * ease(t, 12.6, 14.0)
    s.squares = [ghost, him]
    sky(s, GLOOM)
    s.rain = keys(t, (0.0, 0.4), (3.0, 1.0))
    return s


def friend(t, s):
    """Nobody fixes it. Somebody sits down next to him."""
    him, pal = Square(gray(HIM, 0.65), -14.0), Square(FRIEND, -70.0, 0.68)
    pal.x = keys(t, (1.0, -72.0), (3.6, -30.0))
    for i in range(5):
        pal.hop(t, 1.0 + 0.52 * i, 8.0, 0.40)
    better = ease(t, 11.0, 15.0)
    pal.look = [keys(t, (0.0, 1.0), (9.8, 1.0), (10.2, 0.0), (12.0, 0.0), (12.4, 1.0)), keys(t, (3.8, 0.0), (4.2, 0.4), (9.8, 0.4), (10.2, 0.0))]
    # A nudge, another nudge, and then just being there.
    nudge = 0.0
    for at in (4.9, 6.3):
        u = max(0.0, 1.0 - abs(t - at) / 0.22)
        nudge = max(nudge, u)
    settled = ease(t, 7.8, 9.0)
    pal.x += 5.0 * nudge + 5.6 * settled
    pal.lean = 3.0 * nudge + 1.8 * settled
    pal.squash = pal.squash + 0.08 * settled
    pal.brow = -0.7 * (ease(t, 6.8, 7.4) - ease(t, 12.0, 13.0))
    him.x += 1.6 * nudge
    him.lean = 2.0 * nudge - 1.5 * ease(t, 10.4, 11.4)
    him.light = 0.5 + 0.5 * better
    him.color = gray(HIM, 0.65 * (1.0 - better))
    him.squash = 0.24 - 0.22 * better
    him.brow = -1.0 + 0.9 * better
    him.lids = 0.6 + 0.4 * better
    him.look = [keys(t, (9.6, 0.0), (10.4, -1.0)), keys(t, (9.6, -1.0), (10.4, -0.2))]
    pal.hop(t, 13.4, 10.0)
    him.hop(t, 14.4, 4.0, 0.34)
    pal.hop(t, 15.4, 12.0).hop(t, 16.0, 12.0)
    him.hop(t, 15.4, 9.0).hop(t, 16.0, 11.0)
    him.breathe(t, 1.4)
    pal.breathe(t + 1.0)
    him.blink(t, 2.6, 8.4, 11.6)
    pal.blink(t, 4.4, 8.0, 11.0)
    s.squares = [pal, him]
    sky(s, GLOOM, DAWN, better)
    s.rain = 1.0 - ease(t, 8.5, 13.0)
    s.glow, s.glow_at, s.glow_reach = mix((0, 0, 0), (0.10, 0.09, 0.03), better), (-20.0, 6.0), 40.0
    return s


def reunion(t, s):
    """Two little hops."""
    him, her = Square(HIM, -25.0), Square(HER, 25.0)
    for q, way, up in ((him, 1.0, 3.0), (her, -1.0, 4.2)):
        q.look = [keys(t, (up, -0.7 * way), (up + 0.5, way)), keys(t, (up, -0.9), (up + 0.5, 0.0))]
        q.squash = 0.14 * (1.0 - ease(t, up, up + 0.6))
        q.brow = -1.0 + 0.5 * ease(t, up, up + 1.0)
        q.color = gray(q.color, 0.45 * (1.0 - ease(t, 8.0, 11.0)))
        q.light = keys(t, (4.0, 0.6), (11.0, 1.0))
    him.lids = 1.0 + 0.35 * (ease(t, 3.4, 3.7) - ease(t, 5.0, 6.0))
    # Nobody moves for a very long time.
    him.look[1] -= 0.8 * (ease(t, 6.0, 6.4) - ease(t, 7.8, 8.1))
    her.hello(t, 8.2, 5.0)
    him.lids += 0.45 * (ease(t, 8.9, 9.1) - ease(t, 11.0, 12.0))
    him.brow += 0.5 * ease(t, 9.0, 9.6)
    her.brow += 0.5 * ease(t, 10.6, 11.2)
    him.hello(t, 10.1, 9.0)
    # They run. He jumps the gap, she jumps to meet him, and they come down on the same side.
    for q, way in ((him, 1.0), (her, -1.0)):
        run = ease(t, 11.6, 11.9) - ease(t, 12.7, 12.8)
        q.walk(t, run, 4.0)
        q.lean = way * (3.0 * run + 1.5 * ease(t, 13.6, 14.4))
        q.hop(t, 12.8, 19.0, 0.65)
        shut = ease(t, 13.3, 13.7) - ease(t, 16.6, 17.0)
        q.lids *= 1.0 - shut
        for i in range(4):
            q.hop(t, 17.4 + 0.7 * i, 14.0, 0.5)
        q.breathe(t)
    him.x = keys(t, (11.6, -25.0), (12.9, -13.0)) + 24.0 * min(max((t - 12.8) / 0.65, 0.0), 1.0) + 2.5 * ease(t, 13.4, 13.9)
    her.x = keys(t, (11.6, 25.0), (12.8, 18.0), (13.4, 24.0), (13.9, 26.6))
    him.blink(t, 5.4, 7.0)
    her.blink(t, 6.1, 7.4)
    s.squares = [her, him]
    if t > 15.0:
        pal = Square(FRIEND, keys(t, (15.0, -60.0), (17.0, -31.0)), 0.68)
        for i in range(10):
            pal.hop(t, 15.0 + 0.5 * i, 9.0, 0.4)
        pal.look = [1.0, 0.0]
        s.squares.insert(0, pal)
    joy = ease(t, 13.3, 14.4)
    sky(s, NIGHT, LOVE, joy)
    s.stars = 0.5 * (1.0 - joy)
    s.heart = keys(t, (14.0, 0.0), (14.5, 1.5), (14.8, 1.2), (17.0, 1.2), (17.6, 0.0)) * (1.0 + 0.10 * math.sin(7.0 * t))
    s.heart_at = (19.5, 23.0)
    s.glow_at = (19.5, 6.0)
    s.burst = t - 13.4
    s.glow = mix((0.0, 0.0, 0.0), (0.55, 0.16, 0.10), joy)
    s.glow_reach = keys(t, (13.3, 10.0), (15.0, 110.0))
    return s


def years(t, s):
    """The days go by faster than anyone tells you."""
    him, her, kid = Square(HIM, 8.5), Square(HER, 30.5), Square(CHILD, 19.5, 0.0)
    old = ease(t, 9.0, 19.0)
    walking = 1.0 - ease(t, 11.6, 12.4) + 0.6 * (ease(t, 15.6, 16.2) - ease(t, 18.6, 19.4))
    him.walk(t, walking, 2.2 - 0.7 * old)
    her.walk(t + 0.2, walking, 2.2 - 0.7 * old)
    kid.size = keys(t, (0.8, 0.0), (1.4, 0.42), (4.0, 0.42), (10.5, 0.85))
    him.look = [keys(t, (0.6, 0.8), (1.2, 1.0), (15.0, 1.0)), keys(t, (0.6, 0.0), (1.2, -0.7), (6.0, -0.4), (10.0, 0.0))]
    her.look = [keys(t, (0.6, -0.6), (1.2, -1.0), (11.5, -1.0), (12.0, -1.0)), him.look[1]]
    for i in range(9):
        kid.hop(t, 1.7 + 1.05 * i, 9.0 + 5.0 * (i % 3), 0.5)
    # The little one isn't little anymore, says hello for goodbye, and goes.
    kid.hello(t, 12.0)
    kid.look = [keys(t, (11.0, 0.5), (11.4, -1.0), (12.4, -1.0), (12.6, 1.0), (13.0, 1.0), (13.3, -1.0)), 0.0]
    kid.x = keys(t, (13.2, 19.5), (16.0, -95.0))
    if t > 13.2:
        kid.walk(t, 1.0, 3.0)
        kid.hop(t, 13.3, 20.0, 0.7)
        him.hello(t, 14.2, 5.0)
        her.hello(t, 14.4, 5.0)
        him.look[0] = her.look[0] = keys(t, (13.2, 1.0), (13.7, -1.0), (16.0, -1.0), (16.6, 1.0))
    him.x = keys(t, (15.6, 8.5), (17.6, 16.0))
    her.x = keys(t, (15.6, 30.5), (17.6, 29.0))
    her.look[0] = her.look[0] if t < 16.0 else keys(t, (16.0, -1.0), (16.6, -1.0))
    for q in (him, her):
        q.color = gray(q.color, 0.45 * old)
        q.squash += 0.10 * old
        q.breathe(t)
        q.lids = 1.0 - 0.2 * old
    him.blink(t, 5.0, 11.0, 17.0)
    her.blink(t, 3.6, 10.2, 16.4)
    s.squares = [kid, her, him]
    s.travelled = 22.0 * min(t, 12.0) + 9.0 * max(min(t, 19.0) - 15.8, 0.0)
    day = 0.5 - 0.5 * math.cos(2.0 * math.pi * min(t, 12.0) / 3.0)
    sky(s, DAY, NIGHT, day)
    s.stars = 0.8 * day * day
    if t > 12.0:
        sky(s, DAY, DUSK, ease(t, 12.0, 18.0))
        s.stars = 0.0
    s.glow, s.glow_at, s.glow_reach = (0.14, 0.06, 0.03), (22.0, 6.0), 45.0
    return s


def goodbye(t, s):
    """She says it one more time."""
    him, her = Square(gray(HIM, 0.45), 16.0), Square(gray(HER, 0.45), 29.0)
    weak = ease(t, 3.0, 9.0)
    gone = ease(t, 15.0, 19.0)
    him.squash, her.squash = 0.10, 0.10 + 0.12 * weak
    him.breathe(t)
    her.breathe(0.7 * t, 1.5 * (1.0 - ease(t, 12.5, 14.5)))
    him.lean = 1.5 + 0.8 * ease(t, 6.0, 7.0)
    her.lean = -2.2
    him.lids = 0.85
    him.look = [keys(t, (0.0, 0.3), (4.4, 0.3), (5.0, 1.0)), keys(t, (0.0, 0.5), (4.4, 0.5), (5.0, 0.0), (19.0, 0.0), (21.5, 1.0))]
    her.look = [keys(t, (0.0, -0.3), (8.4, -0.3), (9.0, -1.0)), keys(t, (0.0, 0.5), (4.0, 0.5), (5.0, -0.3), (8.4, -0.3), (9.0, 0.0))]
    her.lids = keys(t, (0.0, 0.8), (3.0, 0.8), (6.0, 0.15), (8.0, 0.15), (8.8, 0.9), (11.8, 0.9), (14.0, 0.0))
    him.brow = -ease(t, 5.0, 7.0)
    # As high as she can manage.
    her.hello(t, 10.0, 2.2)
    him.hello(t, 11.7, 3.0)
    him.blink(t, 3.4, 9.4)
    her.light = (1.0 - 0.35 * weak) * (1.0 - gone)
    him.light = 1.0 - 0.4 * gone
    # He leans in to where she was, and there's nothing to lean on.
    him.lean += 3.5 * (ease(t, 19.4, 20.2) - ease(t, 20.3, 20.6)) - 1.5 * ease(t, 20.2, 20.6)
    him.squash += 0.12 * ease(t, 20.4, 21.4)
    s.squares = [her, him]
    sky(s, DUSK, NIGHT, ease(t, 5.0, 17.0))
    s.stars = 0.35 * ease(t, 14.0, 20.0)
    s.rising = ease(t, 15.0, 15.1) * min(max((t - 15.0) / 6.0, 0.0), 1.0)
    s.rising_from = (29.0, 5.0)
    s.her_star = ease(t, 19.5, 21.5)
    s.glow, s.glow_at, s.glow_reach = mix((0.14, 0.06, 0.03), (0.0, 0.0, 0.0), ease(t, 8.0, 17.0)), (22.0, 6.0), 45.0
    return s


def grief(t, s):
    """He says hello to a star. And waits."""
    him = Square(gray(HIM, 0.55), 16.0)
    him.light = 0.55
    him.squash = 0.24
    him.brow = -1.0
    him.lids = 0.6
    him.breathe(t, 1.8)
    him.look = [keys(t, (3.6, 0.8), (4.6, -0.3), (16.0, -0.3)), keys(t, (3.6, -1.0), (4.6, 1.0), (11.0, 1.0), (12.0, -0.8), (13.0, -0.8), (13.4, 1.0))]
    him.squash -= 0.16 * (ease(t, 5.6, 6.2) - ease(t, 10.6, 12.0))
    him.hello(t, 6.8, 5.5)
    him.blink(t, 2.6, 5.4, 9.4)
    him.lids -= 0.35 * (ease(t, 10.6, 11.8) - ease(t, 13.0, 13.3))
    # She answers.
    answer = sum(max(0.0, 1.0 - abs(t - at) / 0.24) for at in (12.8, 13.4))
    heard = ease(t, 13.3, 13.9)
    him.lids += 0.5 * heard - 0.3 * ease(t, 15.4, 16.4)
    him.brow += 0.9 * heard
    him.squash -= 0.18 * heard
    him.light += 0.35 * heard
    him.hello(t, 15.0, 9.0)
    s.squares = [him]
    sky(s, NIGHT)
    s.stars = 0.35 + 0.4 * heard
    s.her_star = 1.0 + 2.2 * answer + 0.5 * heard
    s.glow, s.glow_at = tuple(c * (0.6 * answer + 0.35 * heard) for c in (0.35, 0.03, 0.12)), HERS
    s.glow_reach = 34.0
    return s


def onward(t, s):
    """Not alone at the end. And then not alone at all."""
    him, pal = Square(gray(HIM, 0.6), 19.0), Square(gray(FRIEND, 0.4), 6.5, 0.68)
    pal.x = keys(t, (0.5, -40.0), (4.0, 6.5))
    pal.walk(t, 1.0 - ease(t, 3.8, 4.1), 1.6)
    pal.look = [1.0, 0.3]
    pal.lean = 1.6 * ease(t, 4.2, 5.0)
    pal.brow = -0.6 * ease(t, 8.0, 10.0)
    gone = ease(t, 10.4, 13.6)
    him.light = 0.9 * (1.0 - gone)
    him.squash = 0.14 + 0.10 * ease(t, 6.0, 10.0)
    him.breathe(0.8 * t, 1.6 * (1.0 - ease(t, 9.0, 10.4)))
    him.look = [keys(t, (4.2, -0.3), (4.8, -1.0), (6.4, -1.0), (7.0, -0.3)), keys(t, (4.2, 1.0), (4.8, 0.0), (6.4, 0.0), (7.0, 1.0))]
    him.lids = keys(t, (7.4, 0.8), (9.8, 0.0))
    him.lean = -1.2 * ease(t, 5.0, 6.0)
    pal.look[1] = keys(t, (11.0, 0.3), (13.0, 1.0))
    pal.look[0] = keys(t, (11.0, 1.0), (13.0, -0.4))
    pal.light = 0.7 - 0.7 * ease(t, 19.0, 21.0)
    pal.hello(t, 17.0, 5.0)
    s.squares = [pal, him]
    sky(s, NIGHT)
    s.rising = min(max((t - 10.4) / 5.6, 0.0), 1.0)
    s.rising_from, s.rising_to, s.rising_color = (19.0, 5.0), HIS, HIM
    met = ease(t, 15.0, 16.4)
    # Two little hops, both of them, up there.
    hops = sum(max(0.0, 1.0 - abs(t - at) / 0.24) for at in (17.9, 18.5))
    s.her_star = 1.5 + 0.6 * met + 1.8 * hops
    s.his_star = met * 2.1 + 1.8 * hops
    s.stars = 0.75 + 1.2 * ease(t, 15.5, 19.0)
    s.burst = t - 16.0
    s.heart_at = (0.0, 42.0)
    s.glow, s.glow_at, s.glow_reach = mix((0, 0, 0), (0.22, 0.05, 0.08), met * (1.0 - 0.6 * ease(t, 19.0, 22.0))), (0.0, 42.0), 80.0
    return s


# Name, seconds, and what happens. The name is what the Scene menu shows.
SCENES = [
    ('Born', 15.0, born),
    ('Growing', 16.5, growing),
    ('Hello', 19.5, hello),
    ('Together', 19.0, together),
    ('Fight', 16.5, fight),
    ('Rain', 15.5, rain),
    ('Friend', 18.0, friend),
    ('Reunion', 21.5, reunion),
    ('Years', 20.5, years),
    ('Goodbye', 23.0, goodbye),
    ('Grief', 18.0, grief),
    ('Onward', 23.0, onward),
]
LENGTH = sum(seconds for _, seconds, _ in SCENES)


def film(t, only=None):
    """Everything on stage at `t`. `only` plays one scene over and over, by its number."""
    if only is None:
        t %= LENGTH
        for _, seconds, scene in SCENES:
            if t < seconds:
                break
            t -= seconds
    else:
        _, seconds, scene = SCENES[only]
        t %= seconds
    stage = scene(t, Stage())
    stage.fade = ease(t, 0.0, 0.9) * (1.0 - ease(t, seconds - 0.9, seconds - 0.1))
    return stage


def onCook(scriptOp):
    t = scriptOp.inputs[0]['seconds'].eval()
    scene = parent.Squarelife.par.Scene.eval()
    if scene != me.fetch('scene', None, storeDefault=False):
        me.store('scene', scene)
        me.store('from', t)
    rows = film(t) if scene == 'All' else film(t - me.fetch('from', 0.0), [name for name, _, _ in SCENES].index(scene))
    rows = rows.rows()
    scriptOp.clear()
    scriptOp.numSamples = len(rows)
    for i, name in enumerate('xyzw'):
        scriptOp.appendChan(name).vals = [row[i] for row in rows]
