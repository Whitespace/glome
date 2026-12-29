"""The life of a square, told in snapshots.

Script CHOP callbacks. `film(t)` gives everything on stage at a moment, and square_life.glsl draws it. Each scene is a
function of its own time in seconds, so any moment can be looked at without playing what came before.

Places are in degrees on a flat picture with the top of the dome in the middle: x to the right, y up, and the ground at
y = 0. The two panels at the very top are the stage: x from -42 to -2, and from 2 to 42. The dark seam between them is
what keeps him and her apart. They say hello with two little hops. The heart always hangs in the panel above them.

It has to work for someone who sees every LED as a soft disc. So everything is told with big shapes, strong colors and
movement, and nothing that matters is smaller than about 5 degrees. There is no scenery: only a line for the ground, and
whatever a scene can't be understood without. When someone travels, it's them that moves.
"""

import math

HIM = (1.0, 0.45, 0.0)
HER = (0.85, 0.0, 0.9)
FRIEND = (0.0, 1.0, 0.12)
SIDE = 16.0  # how wide a grown square is

LEFT, RIGHT = -22.0, 22.0      # alone in the middle of a panel
NEAR, FAR = 12.0, 32.0         # side by side on the right one
SKY = (0.0, 41.0)              # the panel above the stage, where the heart lives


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

    def hop(self, t, at, height=12.0, lasts=0.5):
        """Crouches, jumps and lands."""
        x = t - at
        if -0.14 < x < 0.0:
            self.squash += 0.22 * math.sin((x + 0.14) / 0.14 * math.pi / 2)
        elif 0.0 <= x < lasts:
            u = x / lasts
            self.y += 2.8 * height * u * (1.0 - u)
            self.squash -= 0.16 * abs(1.0 - 2.0 * u)
        elif lasts <= x < lasts + 0.5:
            x -= lasts
            self.squash += 0.28 * math.exp(-9.0 * x) * math.cos(16.0 * x)
        return self

    def hello(self, t, at, height=10.0):
        """Two little hops."""
        return self.hop(t, at, height, 0.42).hop(t, at + 0.62, height, 0.42)

    def walk(self, t, amount=1.0, pace=2.4):
        self.y += amount * 3.0 * abs(math.sin(math.pi * pace * t))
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


class Heart:
    def __init__(self, light=1.0, half=0, apart=0.0, size=18.0):
        self.x, self.y = SKY[0] + half * apart, SKY[1]
        self.size = size    # how wide, in degrees
        self.half = half    # -1 for only the left half, 1 for only the right
        self.light = light

    def beat(self, t, *times):
        for at in times:
            self.size *= 1.0 + 0.4 * max(0.0, 1.0 - abs(t - at) / 0.28)
        return self


class Stage:
    def __init__(self):
        self.squares = []
        self.hearts = []
        self.ground = (0.0, 0.0, 0.0)
        self.rain = 0.0
        self.orb = [0.0, 0.0, 0.0, 0.0]  # sun or moon: x, y, light, and 1 for the sun
        self.burst = -1.0                # seconds since a ring of light went out
        self.burst_at = (0.0, 9.0)
        self.fade = 1.0

    def rows(self):
        gone = [[0.0] * 4] * 3
        squares = [s.rows() for s in self.squares] + [gone] * (3 - len(self.squares))
        hearts = self.hearts + [Heart(light=0.0)] * (3 - len(self.hearts))
        return [r for s in squares for r in s] + [[h.x, h.y, h.size, h.half] for h in hearts] + [
            [h.light for h in hearts] + [self.rain],
            [*self.ground, self.burst],
            [*self.burst_at, self.fade, 0.0],
            self.orb,
        ]


# The ground line carries the mood.

NIGHT = (0.01, 0.04, 0.26)
DAY = (0.0, 0.26, 0.17)
LOVE = (0.34, 0.0, 0.13)
ANGER = (0.5, 0.0, 0.0)
GLOOM = (0.025, 0.045, 0.085)
DUSK = (0.38, 0.09, 0.0)


def cross(u):
    """The sun or moon on its way over, from one side at 0 to the other at 1."""
    return -70.0 + 140.0 * u, 16.0 + 40.0 * math.sin(math.pi * min(max(u, 0.0), 1.0))


def rise(square, u):
    """Floats up into the heart, getting smaller."""
    if u > 0.0:
        square.x += (SKY[0] - square.x) * u * u
        square.y += (SKY[1] - 4.0) * u
        square.size *= 1.0 - 0.6 * u
        square.squash *= 1.0 - u


# Scenes

def born(t, s):
    """He falls out of the sky, opens his eyes, and finds out he can jump."""
    him = Square(HIM, LEFT, 0.62)
    fall = min(max((t - 1.2) / 1.0, 0.0), 1.0)
    him.y = 75.0 * (1.0 - fall * fall)
    him.squash = -0.25 * fall if fall < 1.0 else 0.0
    if fall >= 1.0:
        him.hop(t, 2.2, 9.0, 0.45).hop(t, 2.75, 3.5, 0.3)
    him.breathe(t, 1.5)
    him.lids = keys(t, (4.0, 0.0), (4.5, 0.4), (4.9, 0.0), (5.4, 1.1))
    him.look = [keys(t, (6.0, 0.0), (6.3, -1.0), (7.4, -1.0), (7.7, 1.0), (8.8, 1.0), (9.1, 0.0)), 0.0]
    him.hop(t, 10.0, 6.0, 0.4).hop(t, 11.3, 12.0).hop(t, 12.0, 18.0, 0.6).hop(t, 12.8, 22.0, 0.7)
    s.squares = [him]
    up = ease(t, 5.0, 12.0)
    s.ground = mix(NIGHT, DAY, up)
    return s


def alone(t, s):
    """He goes to the end of the world to see who's there, and comes all the way back."""
    him = Square(HIM, 0.0, keys(t, (0.0, 0.62), (8.0, 1.0)))
    him.x = keys(t, (1.0, LEFT), (5.4, 60.0), (7.6, 60.0), (12.0, LEFT))
    for at in (1.2, 1.95, 2.7, 3.45, 4.2):
        him.hop(t, at, 19.0, 0.6)
    him.look = [keys(t, (0.0, 0.0), (0.6, 1.0), (6.9, 1.0), (7.3, -1.0), (12.6, -1.0), (13.0, 1.0), (14.2, 1.0), (14.8, 0.0)), -0.9 * ease(t, 14.4, 15.2)]
    him.walk(t, ease(t, 7.6, 8.4) - ease(t, 11.4, 12.0), 1.5).breathe(t)
    him.brow = -ease(t, 6.4, 7.2)
    him.squash += 0.10 * ease(t, 6.4, 7.2) + 0.16 * ease(t, 14.4, 15.6)
    him.light = 1.0 - 0.15 * ease(t, 6.4, 7.2) - 0.3 * ease(t, 14.0, 15.6)
    s.squares = [him]
    s.ground = mix(DAY, NIGHT, ease(t, 6.5, 12.0))
    return s


def hello(t, s):
    """Someone else!"""
    him, her = Square(HIM, LEFT), Square(HER)
    her.x = keys(t, (1.6, 70.0), (4.6, RIGHT))
    her.walk(t, 1.0 - ease(t, 4.3, 4.6))
    seen = ease(t, 2.8, 3.1)
    him.squash += 0.22 * (1.0 - seen)
    him.light = 0.6 + 0.4 * seen
    him.brow = -(1.0 - seen)
    him.look = [keys(t, (2.6, 0.0), (2.9, 1.0), (6.2, 1.0), (6.5, -1.0), (7.5, -1.0), (7.8, 1.0)), -0.9 * (1.0 - seen)]
    her.look = [-1.0, 0.0]
    him.hop(t, 3.1, 7.0, 0.4)
    # Two little hops. Two back. And then both at once.
    her.hello(t, 8.8)
    him.hello(t, 11.2)
    her.hello(t, 13.6)
    him.hello(t, 13.6)
    him.x = keys(t, (15.4, LEFT), (17.0, -13.0))
    her.x = her.x if t < 15.4 else keys(t, (15.4, RIGHT), (17.0, 13.0))
    for q in (him, her):
        q.walk(t, ease(t, 15.4, 15.6) - ease(t, 16.8, 17.0), 1.8).breathe(t)
    s.squares = [her, him]
    s.ground = NIGHT
    s.hearts = [Heart(size=18.0 * keys(t, (17.0, 0.0), (17.6, 1.2), (17.9, 1.0))).beat(t, 18.6)]
    return s


def together(t, s):
    """He takes the leap, and the whole world changes color."""
    him, her = Square(HIM, -13.0), Square(HER, 13.0)
    leap = min(max((t - 1.6) / 0.75, 0.0), 1.0)
    him.x = -13.0 + (NEAR + 13.0) * leap
    her.x = keys(t, (1.5, 13.0), (2.1, FAR))
    him.hop(t, 1.6, 20.0, 0.75)
    him.look, her.look = [1.0, 0.0], [-1.0, 0.0]
    close = ease(t, 3.4, 3.9) - ease(t, 6.0, 6.4)
    him.lids, her.lids = 1.0 - close, 1.0 - close
    # They dance: he goes up as she comes down, then both together.
    for i in range(4):
        him.hop(t, 7.0 + 1.0 * i, 15.0, 0.5)
        her.hop(t, 7.5 + 1.0 * i, 15.0, 0.5)
    for i in range(4):
        him.hop(t, 11.5 + 0.85 * i, 19.0, 0.62)
        her.hop(t, 11.5 + 0.85 * i, 19.0, 0.62)
    him.breathe(t)
    her.breathe(t)
    s.squares = [her, him]
    joy = ease(t, 2.3, 3.4)
    s.ground = mix(NIGHT, LOVE, joy)
    s.hearts = [Heart(size=18.0 + 4.0 * joy).beat(t, 2.7, *(3.6 + 0.8 * i for i in range(15)))]
    s.burst, s.burst_at = t - 2.35, (RIGHT, 9.0)
    return s


def fight(t, s):
    """It starts over nothing. Then somebody says something they can't take back."""
    him, her = Square(HIM, NEAR), Square(HER, FAR)
    mad = ease(t, 1.4, 2.4)
    calm = ease(t, 7.4, 8.6)
    him.look = [keys(t, (0.0, 1.0), (7.4, 1.0), (7.8, -1.0), (11.6, -1.0), (12.0, 1.0)), -0.9 * ease(t, 14.0, 14.8)]
    her.look = [keys(t, (0.0, -1.0), (7.0, -1.0), (7.4, 1.0)), 0.0]
    him.brow = 1.2 * mad * (1.0 - calm) - ease(t, 12.2, 13.0)
    her.brow = 1.2 * mad * (1.0 - calm) - ease(t, 7.6, 8.6)
    shout = 0.0
    for q, way, times in ((her, -1.0, (2.6, 4.6, 6.2)), (him, 1.0, (3.6, 5.5, 6.5))):
        for at in times:
            u = max(0.0, 1.0 - abs(t - at - 0.12) / 0.3)
            q.x += way * 3.0 * u
            q.lean += way * 5.0 * u
            q.squash -= 0.28 * u
            shout = max(shout, u)
    tremble = mad * (1.0 - ease(t, 6.8, 7.4))
    him.x += 0.7 * tremble * math.sin(47.0 * t)
    her.x += 0.7 * tremble * math.sin(53.0 * t)
    if t > 9.0:
        her.x += 6.0 * (t - 9.0) + 1.6 * (t - 9.0) ** 2
        her.walk(t, ease(t, 9.0, 9.4), 1.7)
    him.x += (RIGHT - NEAR) * ease(t, 12.4, 13.6)
    him.squash += 0.24 * ease(t, 14.0, 15.2)
    him.light = 1.0 - 0.5 * ease(t, 10.0, 15.0)
    s.squares = [her, him]
    s.ground = mix(LOVE, ANGER, mad)
    if t > 7.0:
        s.ground = mix(ANGER, GLOOM, ease(t, 7.0, 10.0))
    s.ground = mix(s.ground, (1.0, 0.0, 0.0), 0.8 * shout)
    # The heart shakes, and breaks. Her half goes out when she does.
    if t < 6.8:
        s.hearts = [Heart()]
        s.hearts[0].x += 1.4 * tremble * math.sin(41.0 * t)
    else:
        apart = 7.0 * ease(t, 6.8, 7.2)
        s.hearts = [Heart(1.0 - 0.6 * ease(t, 10.0, 14.0), -1, apart), Heart(1.0 - ease(t, 10.4, 12.4), 1, apart)]
    return s


def rain(t, s):
    """He says hello to where she used to be."""
    him, ghost = Square(HIM, LEFT), Square(HER, RIGHT)
    hoping = ease(t, 6.4, 7.2) - ease(t, 11.8, 13.4)
    him.light = 0.42 + 0.3 * hoping
    him.squash = 0.26 - 0.2 * hoping
    him.breathe(t, 1.8)
    him.brow = -1.0
    him.lids = 0.7 + 0.3 * hoping
    him.look = [keys(t, (4.0, -0.2), (4.8, 1.0), (12.6, 1.0), (13.6, 0.0)), keys(t, (4.0, -1.0), (4.8, 0.0), (12.6, 0.0), (13.6, -1.0))]
    ghost.light = 0.16 * (ease(t, 5.0, 6.4) - ease(t, 9.0, 10.2))
    ghost.look = [-1.0, 0.0]
    him.hello(t, 7.6, 8.0)
    s.squares = [ghost, him]
    s.hearts = [Heart(0.4 + 0.25 * hoping, -1, 7.0)]
    s.ground = GLOOM
    s.rain = keys(t, (0.0, 0.4), (3.0, 1.0))
    return s


def friend(t, s):
    """Nobody fixes it. Somebody sits down next to him."""
    him, pal = Square(HIM, -12.0), Square(FRIEND, -80.0, 0.8)
    pal.x = keys(t, (0.8, -80.0), (3.8, -34.5))
    for i in range(5):
        pal.hop(t, 0.9 + 0.58 * i, 13.0, 0.5)
    better = ease(t, 10.5, 14.5)
    pal.look = [1.0, 0.2]
    # A nudge, another nudge, and then just being there.
    nudge = max(max(0.0, 1.0 - abs(t - at) / 0.25) for at in (5.0, 6.6))
    settled = ease(t, 8.0, 9.2)
    pal.x += 4.0 * nudge + 2.6 * settled
    pal.lean = 4.0 * nudge + 2.0 * settled
    pal.squash += 0.10 * settled * (1.0 - better)
    him.x += 2.0 * nudge
    him.lean = 3.0 * nudge
    him.light = 0.42 + 0.58 * better
    him.squash = 0.26 * (1.0 - better)
    him.brow = -1.0 + better
    him.lids = 0.7 + 0.3 * better
    him.look = [-ease(t, 9.6, 10.4), -1.0 + ease(t, 9.6, 10.4)]
    pal.hop(t, 13.2, 14.0)
    him.hop(t, 14.2, 6.0, 0.4)
    for at in (15.2, 16.0, 16.8):
        pal.hop(t, at, 17.0, 0.6)
        him.hop(t, at, 14.0, 0.6)
    him.breathe(t, 1.4)
    pal.breathe(t + 1.0)
    s.squares = [pal, him]
    s.hearts = [Heart(0.4 + 0.3 * better, -1, 7.0)]
    s.ground = mix(GLOOM, DAY, better)
    s.rain = 1.0 - ease(t, 8.5, 12.5)
    return s


def reunion(t, s):
    """Two little hops."""
    him, her = Square(HIM, LEFT), Square(HER, RIGHT)
    for q, way, up in ((him, 1.0, 2.6), (her, -1.0, 4.0)):
        q.look = [keys(t, (up, -0.7 * way), (up + 0.5, way)), keys(t, (up, -0.9), (up + 0.5, 0.0))]
        q.squash = 0.22 * (1.0 - ease(t, up, up + 0.6))
        q.brow = -1.0 + ease(t, 8.0, 10.6)
        q.light = keys(t, (4.0, 0.5), (10.6, 1.0))
    # Nobody moves for a very long time.
    her.hello(t, 7.8, 8.0)
    him.hello(t, 10.0, 12.0)
    # They run. He jumps the gap, she jumps to meet him, and they come down on the same side.
    for q in (him, her):
        q.walk(t, ease(t, 11.7, 12.0) - ease(t, 12.7, 12.8), 4.0)
        q.hop(t, 12.8, 21.0, 0.75)
        q.lids *= 1.0 - (ease(t, 13.6, 14.0) - ease(t, 16.8, 17.2))
        for i in range(5):
            q.hop(t, 17.6 + 0.8 * i, 18.0, 0.6)
        q.breathe(t)
    him.x = keys(t, (11.7, LEFT), (12.9, -14.0)) + (NEAR + 14.0) * min(max((t - 12.8) / 0.75, 0.0), 1.0)
    her.x = keys(t, (11.7, RIGHT), (12.7, 18.0), (13.5, FAR))
    s.squares = [her, him]
    if t > 15.4:
        pal = Square(FRIEND, keys(t, (15.4, -80.0), (17.6, LEFT)), 0.8)
        for i in range(10):
            pal.hop(t, 15.4 + 0.6 * i, 15.0, 0.5)
        pal.look = [1.0, 0.0]
        s.squares.insert(0, pal)
    joy = ease(t, 13.5, 14.6)
    s.ground = mix(NIGHT, LOVE, joy)
    # The halves find each other again.
    met = 13.55
    if t < met:
        apart = 7.0 * (1.0 - ease(t, 12.6, met))
        s.hearts = [Heart(0.6 + 0.4 * ease(t, 10.0, 12.6), -1, apart), Heart(keys(t, (4.0, 0.0), (8.6, 0.6), (12.6, 1.0)), 1, apart)]
    else:
        s.hearts = [Heart(size=18.0 + 5.0 * joy).beat(t, 13.75, *(14.6 + 0.8 * i for i in range(10)))]
    s.burst, s.burst_at = t - met, (RIGHT, 9.0)
    return s


def years(t, s):
    """The days go by faster than anyone tells you."""
    him, her = Square(HIM, NEAR), Square(HER, FAR)
    old = ease(t, 5.0, 15.5)
    walking = 1.0 - ease(t, 14.5, 15.5)
    # Slower and lower, and a little smaller, but not a different color.
    step = 2.4 * t - 0.035 * t * t
    for q, late in ((him, 0.0), (her, 0.25)):
        q.y += walking * (6.0 - 4.0 * old) * abs(math.sin(math.pi * (0.75 * step + late)))
        q.size = 1.0 - 0.14 * old
        q.squash += 0.12 * old
        q.lids = 1.0 - 0.25 * old
        q.light = 1.0 - 0.2 * old
        q.breathe(t)
    # They walk the length of the dome together.
    gone = min(t / 15.5, 1.0)
    walked = -68.0 + (NEAR + 68.0) * gone * (1.5 - 0.5 * gone)
    him.x = walked + 1.3 * old
    her.x = walked + FAR - NEAR - 1.3 * old
    him.look = [keys(t, (3.0, 0.7), (3.4, 1.0), (15.0, 1.0)), 0.0]
    her.look = [keys(t, (3.6, 0.7), (4.0, -1.0), (15.0, -1.0)), 0.0]
    s.squares = [her, him]
    # Sun, moon, sun, moon.
    turn = min(t, 14.0) / 3.5
    day = 0.5 + 0.5 * math.cos(math.pi * turn)
    night = ease(day, 0.65, 0.35)
    s.ground = mix(DAY, NIGHT, night)
    x, y = cross((turn + 0.5) % 1.0)
    s.orb = [x, y, 1.0, 1.0 if int(turn + 0.5) % 2 == 0 else 0.0]
    if t > 14.0:
        s.ground = mix(DAY, DUSK, ease(t, 14.0, 16.5))
        s.orb[:2] = cross(0.5 + 0.06 * (t - 14.0))
    return s


def goodbye(t, s):
    """She says it one more time."""
    him, her = Square(HIM, NEAR + 1.3, 0.86), Square(HER, FAR - 1.3, 0.86)
    weak = ease(t, 2.0, 7.0)
    leaving = ease(t, 15.4, 20.4)
    gone = ease(t, 19.4, 20.4)
    him.squash, her.squash = 0.12, 0.12 + 0.14 * weak
    him.breathe(t)
    her.breathe(0.7 * t, 1.8 * (1.0 - ease(t, 12.5, 14.0)))
    him.look = [1.0, keys(t, (17.5, 0.0), (20.0, 1.0))]
    her.look = [-1.0, 0.0]
    him.lids = 0.8
    her.lids = keys(t, (2.0, 0.75), (5.5, 0.0), (7.8, 0.0), (8.6, 0.9), (11.8, 0.9), (13.8, 0.0))
    him.brow = -ease(t, 4.0, 6.0)
    # As high as she can manage.
    her.hello(t, 9.4, 3.2)
    him.hello(t, 11.4, 5.0)
    her.light = (0.8 - 0.4 * weak + 0.6 * ease(t, 15.0, 16.5)) * (1.0 - gone)
    him.light = 0.8 - 0.35 * leaving
    rise(her, leaving)
    him.squash += 0.14 * ease(t, 18.4, 19.6)
    s.squares = [her, him]
    dark = ease(t, 4.0, 14.0)
    s.ground = mix(DUSK, NIGHT, dark)
    # The heart slows down, and stops. Then she goes up into it.
    s.hearts = [Heart(0.9 - 0.6 * weak + 0.7 * gone).beat(t, 0.8, 2.0, 3.4, 5.0, 6.8, 8.8, 11.0, 13.4, 20.6)]
    return s


def grief(t, s):
    """He says hello to the sky. And waits."""
    him = Square(HIM, NEAR + 1.3, 0.86)
    heard = ease(t, 13.4, 14.2)
    hoping = ease(t, 5.4, 6.2) - ease(t, 10.0, 11.6) + heard
    him.light = 0.38 + 0.2 * hoping + 0.3 * heard
    him.squash = 0.28 - 0.18 * hoping
    him.brow = -1.0 + heard
    him.lids = 0.7 + 0.3 * hoping
    him.breathe(t, 1.8)
    him.look = [keys(t, (3.2, 0.8), (4.4, -0.4)), keys(t, (3.2, -1.0), (4.4, 1.0), (10.6, 1.0), (11.8, -1.0), (13.0, -1.0), (13.5, 1.0))]
    him.hello(t, 6.6, 8.0)
    him.hello(t, 15.4, 12.0)
    s.squares = [him]
    s.ground = NIGHT
    # She answers.
    answer = min(1.0, sum(max(0.0, 1.0 - abs(t - at) / 0.32) for at in (12.7, 13.4)))
    s.hearts = [Heart(0.5 + 0.5 * max(answer, heard)).beat(t, 12.7, 13.4, 17.3, 18.0)]
    return s


def onward(t, s):
    """Not alone at the end. And then not alone at all."""
    him, pal = Square(HIM, 31.0, 0.86), Square(FRIEND, 10.5, 0.8)
    pal.x = keys(t, (0.4, -80.0), (4.6, 12.5))
    pal.walk(t, 1.0 - ease(t, 4.4, 4.7), 1.6)
    pal.lean = 2.0 * ease(t, 5.0, 5.8)
    leaving = ease(t, 10.6, 15.8)
    him.light = (0.65 + 0.35 * ease(t, 10.0, 12.0)) * (1.0 - ease(t, 14.9, 15.8))
    him.squash = 0.20 + 0.10 * ease(t, 6.0, 9.6)
    him.breathe(0.8 * t, 1.8 * (1.0 - ease(t, 8.6, 10.0)))
    him.look = [keys(t, (4.6, -0.4), (5.2, -1.0), (6.8, -1.0), (7.4, -0.4)), keys(t, (4.6, 1.0), (5.2, 0.0), (6.8, 0.0), (7.4, 1.0))]
    him.lids = keys(t, (7.4, 0.8), (9.6, 0.0))
    pal.look = [keys(t, (10.8, 1.0), (13.0, -0.5)), keys(t, (10.8, 0.0), (13.0, 1.0))]
    pal.light = 0.8 - 0.8 * ease(t, 20.0, 21.6)
    pal.hello(t, 18.4, 10.0)
    rise(him, leaving)
    s.squares = [pal, him]
    s.ground = NIGHT
    met = 16.0
    joy = ease(t, met, met + 1.0)
    # She hears him coming, and then there are two in there.
    s.hearts = [Heart(0.7 + 0.3 * joy, size=18.0 + 6.0 * joy).beat(t, 11.6, 13.0, 14.2, 15.2, 16.0, 17.0, 19.9, 20.5)]
    s.burst, s.burst_at = t - met, SKY
    return s


# Name, seconds, and what happens. The name is what the Scene menu shows.
SCENES = [
    ('Born', 15.0, born),
    ('Alone', 17.0, alone),
    ('Hello', 20.0, hello),
    ('Together', 16.5, together),
    ('Fight', 17.0, fight),
    ('Rain', 15.5, rain),
    ('Friend', 18.5, friend),
    ('Reunion', 23.0, reunion),
    ('Years', 18.0, years),
    ('Goodbye', 22.5, goodbye),
    ('Grief', 19.5, grief),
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
