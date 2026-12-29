"""A life, told by Langlomiers: creatures made of light that live on the dome.

Script CHOP callbacks. `film(t)` gives everything on the dome at a moment, and creatures.glsl draws it. Each scene is a
function of its own time in seconds, so any moment can be looked at without playing what came before. A scene should start
with everyone where the one before left them, because there's no cut in between.

How they work. Nothing explains this to the viewer, but it never changes, so it can be learned by watching:

  Body    A drop of liquid light. It has no up or down. It stretches when it moves, and two of them can flow together.
  Eye     A ball that floats beside the body. It goes first and the body pours after it. Hurt, asleep or dead, it sinks in.
  Pulse   Waves inside the body. Outwards is giving: joy, love, anger. Inwards is needing: fear, sorrow, longing.
          The color of the waves is what they feel, and someone in love pulses in the color of the one they love.
          The edge always keeps its own color.
  Call    A ring that leaves the body and crosses the dome. Two calls is hello.
  Hug     The body opens up and closes around someone.
  Life    Drops come together, and one day they go their own way again.

People lie on the floor facing every which way, so there is no up, down, left or right in the story. Everything reads from
how the creatures move relative to each other: towards, away, around, touching. Only the edge of the dome is special: that's
where the world ends, and where tears run to.

Places are (x, y) in degrees from the top of the dome. Its edge is around 80.
It has to work for someone who sees every LED as a soft disc, so nothing that matters is smaller than about 5 degrees.
"""

import math

HIM = (1.0, 0.42, 0.0)
HER = (0.8, 0.0, 1.0)
FRIEND = (0.0, 1.0, 0.1)
CHILD = (1.0, 0.0, 0.16)     # what his color and hers make together
STRANGER = (0.0, 0.75, 1.0)

WARM = (1.0, 0.9, 0.7)
SORROW = (0.0, 0.06, 1.0)
ANGER = (1.0, 0.0, 0.0)

GROWN = 10.8                 # radius of a grown body
SPEED = 55.0                 # how fast a call travels, in degrees a second
AWAY = 105.0                 # out of sight

# The panels. Between them is a pipe and a dark gap, wider on the real dome than in its file. Whatever stands across a gap
# looks broken, so whoever stands still does it in the middle of a panel, well away from its edges, and gaps are only
# crossed on the move. A body and its eye fit in one of the six big ones up to size 0.95, and in one of the four small
# ones, at the front, back and sides, up to 0.65.
LEFT, RIGHT = (-20.9, 0.0), (20.9, 0.0)
FRONT_LEFT, FRONT_RIGHT, BACK_LEFT, BACK_RIGHT = (-38.7, -38.7), (38.7, -38.7), (-38.7, 38.7), (38.7, 38.7)
FRONT, BACK, SIDE_LEFT, SIDE_RIGHT = (0.0, -31.7), (0.0, 31.7), (-58.3, 0.0), (58.3, 0.0)  # the small ones
AROUND = [SIDE_RIGHT, BACK_RIGHT, BACK, BACK_LEFT, SIDE_LEFT, FRONT_LEFT, FRONT, FRONT_RIGHT]

# Two that live together share a big one, side by side, at this size and with both eyes on the same side.
SHARED = 0.67
NEXT_TO = 7.4
ONE, OTHER = (0.0, -NEXT_TO), (0.0, NEXT_TO)

BEINGS, RINGS, DROPS = 4, 8, 24  # the same numbers are in creatures.glsl


# Time and movement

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


def bump(t, at, lasts):
    """Up to 1 at `at` and back to 0, `lasts` seconds to either side."""
    return ease(t, at - lasts, at) - ease(t, at, at + lasts)


def mix(a, b, x):
    return tuple(p + (q - p) * x for p, q in zip(a, b))


def joy(color):
    """Joy has no color of its own: it's ripples of light and dark in whatever color you are."""
    return mix((0.0, 0.0, 0.0), color, 0.12)


def plus(place, offset):
    """Moves a place by some degrees along the surface, which takes more on the flat map further out."""
    far = math.hypot(*place)
    if far < 0.01:
        return offset
    x, y = place[0] / far, place[1] / far
    outwards, around = offset[0] * x + offset[1] * y, offset[1] * x - offset[0] * y
    around *= math.radians(far) / max(math.sin(math.radians(far)), 0.3)
    return place[0] + outwards * x - around * y, place[1] + outwards * y + around * x


def polar(turn, far):
    return far * math.cos(turn), far * math.sin(turn)


def still(x, y):
    return lambda t: (x, y)


def moves(place, *steps):
    """A path: starts at `place`, then (from second, to second, new place), ..."""
    def path(t):
        at = place
        for start, end, to in steps:
            if t > start:
                at = mix(at, to, ease(t, start, end))
        return at
    return path


def total(t, *points):
    """How far something has gone at `t` when its speed goes in straight lines through (time, speed), ..."""
    points = [(-1e3, points[0][1]), *points, (1e3, points[-1][1])]
    gone = 0.0
    for (a, u), (b, v) in zip(points, points[1:]):
        end = min(max(t, a), b)
        if end > a and b > 0.0:
            start = max(a, 0.0)
            at = lambda x: u + (v - u) * (x - a) / (b - a)
            gone += (at(start) + at(end)) / 2.0 * max(end - start, 0.0)
    return gone


class Being:
    def __init__(self, t, color, path, size=1.0):
        self.t = t
        self.color = color
        self.path = path
        self.size = size
        self.light = 1.0
        self.tail = None           # where the back of the body is held, if something holds it
        self.pinch = 0.0           # how thin the middle is when stretched, 0 to 1
        self.hole = 0.0            # how far it has opened up for a hug, in degrees
        self.spikes = 0.0          # degrees
        self.wobble = 0.06
        self.feeling = joy(color)  # color of the waves
        self.depth = 0.0           # how strong the waves are
        self.phase = 0.0           # how many waves have gone out
        self.waves = 0.8           # how many fit between the middle and the edge
        self.look = (0.0, 1.0)     # direction of the eye. Longer reaches further.
        self.eye = 1.0             # 0 is sunk in
        self.rim = 1.0             # the edge keeps its own color, so you can tell who it is. 0 lets the waves have it.
        self.lead = 0.35           # how many seconds the eye is ahead of the body

    def pulse(self, feeling, depth, *rates):
        """Waves of `feeling`. Rates are (time, waves a second): above 0 goes out, below 0 comes in."""
        self.feeling, self.depth = feeling, depth
        self.phase = total(self.t, *rates)
        return self

    def glance(self, first, *darts):
        """Where the eye points: a direction, then (second, new direction), ..."""
        self.look = first
        for at, to in darts:
            self.look = mix(self.look, to, ease(self.t, at, at + 0.3))
        return self

    def wake(self, at, to=1.0):
        """The eye pops out."""
        self.eye = keys(self.t, (at, self.eye), (at + 0.22, to * 1.45), (at + 0.5, to * 0.9), (at + 0.7, to))
        return self

    def beat(self, *times, much=0.22):
        for at in times:
            self.size *= 1.0 + much * bump(self.t, at, 0.24)
        return self

    def call(self, stage, *times, strength=1.0, reach=150.0, color=None):
        """Draws in, swells, and sends a ring out over the dome."""
        for at in times:
            self.size *= 1.0 - 0.16 * bump(self.t, at - 0.16, 0.16) + 0.3 * strength * bump(self.t, at + 0.14, 0.2)
            stage.ring(self.t - at, self.path(at), color or self.color, strength, reach)
        return self

    def rows(self, view):
        place = self.path(self.t)
        size = GROWN * self.size
        ahead = self.path(self.t + self.lead)
        ahead = (ahead[0] - place[0], ahead[1] - place[1])
        far = math.hypot(*ahead)
        going = ease(far, 0.5, 7.0)
        out = min(self.eye, 1.0)

        # The body makes room for its own eye, so that both together are in the middle of the place.
        room = -4.5 * out * (1.0 - going)
        drift = (0.5 * math.sin(0.9 * self.t + self.color[1] * 5.0), 0.5 * math.sin(0.7 * self.t + self.color[2] * 4.0))
        drift = [drift[i] + room * self.look[i] for i in (0, 1)]
        head = plus(place, drift)
        back = plus(self.tail or self.path(self.t - 0.2), drift)

        # The same amount of liquid, however long it gets.
        length = math.dist(head, back)
        thin = (math.sqrt(length * length + (math.pi * size) ** 2) - length) / math.pi
        front, rear = min(thin * (1.0 + 0.012 * length), size), thin * (1.0 - min(0.012 * length, 0.5))

        reach = size + 5.0 + self.hole
        eye = [self.look[i] * reach * (1.0 - going) + (ahead[i] / far * (reach + 0.35 * far) * going if far else 0.0) for i in (0, 1)]
        eye = plus(head, (eye[0] * out, eye[1] * out))
        ball = 3.6 * max(self.eye, 0.0) * (0.5 + 0.5 * min(self.size, 1.0)) if self.light > 0.0 else 0.0

        return [
            [*view.place(*head), front * view.size],
            [*view.place(*back), rear * view.size],
            [*(c * self.light for c in self.color), self.hole * view.size],
            [*(c * self.light for c in self.feeling), self.depth],
            [self.phase % 1.0, self.waves, self.spikes * view.size, self.wobble],
            [*view.place(*eye), ball * view.size],
            [self.pinch, 0.3 + 0.7 * self.light, self.rim, 0.0],
        ]


class View:
    """Puts places on the dome, turned and resized."""
    def __init__(self, size=1.0, turn=0.0):
        self.size = size
        self.turn = math.radians(turn)

    def place(self, x, y):
        far = math.radians(math.hypot(x, y) * self.size)
        turn = math.atan2(y, x) + self.turn
        return math.sin(far) * math.cos(turn), math.cos(far), math.sin(far) * math.sin(turn)


class Stage:
    def __init__(self):
        self.beings = []
        self.rings = []
        self.drops = []
        self.cling = 1.0  # how much bodies that come close flow together, in degrees

    def ring(self, age, place, color, strength=1.0, reach=150.0):
        far = SPEED * age
        if 0.0 < far < reach:
            left = (1.0 - far / reach) * min(age / 0.12, 1.0)
            self.rings.append((place, far, [c * strength * left for c in color], 3.0 + far * 0.03))

    def drop(self, place, radius, color):
        if radius > 0.05 and math.hypot(*place) < 120.0:  # gone for good, not back around the other side
            self.drops.append((place, radius, color))



def weep(t, s, place, start, end):
    """Sorrow runs out of a body and down the sides of the dome."""
    x, y = place
    for i in range(int((end - start) / 0.75)):
        age = t - start - 0.75 * i
        if 0.0 < age < 4.0:
            # Mostly downhill, away from the top.
            turn = math.atan2(y, x) + 1.1 * math.sin(2.4 * i) if math.hypot(x, y) > 5.0 else 2.4 * i
            gone = 5.0 + 3.0 * age + 6.0 * age * age
            out = polar(turn, gone)
            s.drop((x + out[0], y + out[1]), 3.4 * ease(age, 0.0, 0.7), mix((0.0, 0.0, 0.0), (0.0, 0.2, 1.0), 0.8))


def scatter(t, s, place, color, many, start, spread=0.12, spin=0.5, first=0):
    """A body comes apart, and its drops wander off over the dome."""
    for i in range(many):
        age = t - start - spread * i
        if age > 0.0:
            turn = 2.4 * (i + first) + spin * age * 0.35
            out = polar(turn, 5.0 * ease(age, 0.0, 0.6) + 5.0 * age + 1.7 * age * age)
            s.drop((place[0] + out[0], place[1] + out[1]), 3.8 * ease(age, 0.0, 0.4), color)


# Scenes

def born(t, s):
    """Drops find each other, and then there is somebody."""
    many, came = 14, 0.0
    for i in range(many):
        start = 0.6 + 0.3 * i
        u = (t - start) / 1.7
        came += ease(u, 0.9, 1.15)
        if 0.0 < u < 1.0:
            s.drop(plus(LEFT, polar(2.4 * i + 1.3 * (1.0 - u), 82.0 * (1.0 - u * u))), 3.6, HIM)
    # He tries out one panel after another.
    path = moves(LEFT, (10.6, 11.1, RIGHT), (11.8, 12.3, BACK_RIGHT), (12.8, 13.2, BACK), (13.6, 14.0, BACK_LEFT),
                 (14.4, 14.8, SIDE_LEFT), (15.2, 15.6, FRONT_LEFT), (16.0, 16.5, LEFT))
    him = Being(t, HIM, path, 0.64 * math.sqrt(came / many))
    him.beat(*(0.6 + 0.3 * i + 1.75 for i in range(many)), much=0.16)
    him.wobble = 0.2 - 0.14 * ease(t, 6.0, 8.0)
    him.pulse(joy(HIM), 0.75 * ease(t, 6.0, 7.0), (6.0, 0.5), (10.0, 0.7), (13.0, 1.8))
    him.eye = 0.0
    him.wake(7.6).glance((0.0, 1.0), (8.5, (-1.0, 0.1)), (9.2, (0.2, -1.0)), (9.8, (1.0, 0.0)))
    him.call(s, 6.8, strength=0.6)
    s.beings = [him]
    s.cling = 2.5
    return s


def alone(t, s):
    """He goes to both ends of the world and calls. Nobody calls back."""
    path = moves(LEFT, (0.9, 1.5, BACK_LEFT), (1.9, 2.5, SIDE_LEFT), (7.4, 8.0, LEFT), (8.3, 8.8, RIGHT), (9.1, 9.7, FRONT_RIGHT),
                 (14.0, 14.9, RIGHT))
    him = Being(t, HIM, path, keys(t, (0.0, 0.64), (7.4, 0.64), (9.6, 0.95)))
    sad = ease(t, 12.2, 14.0)
    him.pulse(mix(joy(HIM), SORROW, sad), 0.7 + 0.2 * sad, (0.0, 1.0), (4.5, 0.8), (11.5, 0.6), (13.5, -0.5))
    him.glance((-1.0, 0.0), (5.2, (0.0, 1.0)), (5.9, (0.0, -1.0)), (6.6, (1.0, 0.0)), (8.8, (0.7, -0.7)), (11.6, (0.7, 0.7)),
               (12.3, (-0.7, -0.7)), (13.0, (-0.7, 0.7)))
    him.call(s, 3.4, 4.0).call(s, 10.4, 11.0)
    him.eye = 1.0 - ease(t, 16.4, 17.4)
    him.size *= 1.0 - 0.2 * ease(t, 15.8, 17.4)
    him.light = 1.0 - 0.3 * sad - 0.25 * ease(t, 15.6, 17.4)
    # And then, from somewhere past the edge of the world:
    for at in (18.0, 18.6):
        s.ring(t - at, (RIGHT[0], -88.0), HER)
        him.beat(at + 88.0 / SPEED, much=0.25)
    heard = 18.0 + 88.0 / SPEED
    him.wake(heard)
    him.light += 0.55 * ease(t, heard, heard + 0.3)
    if t > heard - 0.5:
        him.glance((0.0, -1.0))
    s.beings = [him]
    return s


def hello(t, s):
    """Someone else!"""
    him = Being(t, HIM, moves(LEFT, (2.2, 2.6, BACK_LEFT), (7.8, 8.5, LEFT), (14.2, 15.0, plus(LEFT, ONE))))
    her = Being(t, HER, moves((20.0, -AWAY), (0.8, 1.7, FRONT_RIGHT), (3.0, 3.7, RIGHT), (14.2, 15.0, plus(LEFT, OTHER))))
    # He's scared of what he wished for.
    shy = ease(t, 2.0, 2.5) - ease(t, 7.2, 8.4)
    home = ease(t, 14.2, 15.0)
    love = ease(t, 16.0, 16.8)
    him.size = 0.95 - 0.3 * shy - (0.95 - SHARED) * home
    her.size = 0.95 - (0.95 - SHARED) * home
    him.wobble += 0.08 * shy
    him.eye = 1.0 - 0.5 * shy
    him.pulse(mix(mix(joy(HIM), SORROW, shy), HER, love), 0.7 + 0.3 * love, (1.8, 0.6), (2.4, -1.8), (6.6, -1.0), (8.0, 0.8), (22.0, 1.3))
    her.pulse(mix(joy(HER), HIM, love), 0.6 + 0.4 * love, (0.0, 0.7), (22.0, 1.3))
    him.glance((0.7, -0.7), (8.4, (1.0, 0.0)))
    her.glance((-0.7, 0.7), (3.7, (-1.0, 0.0)), (4.6, (-0.5, 0.87)), (5.2, (-1.0, 0.0)), (14.4, (1.0, 0.0)))
    # Two calls. Two back. And then both at once.
    her.call(s, 6.0, 6.6)
    him.beat(7.3, 7.9, much=0.15)
    him.call(s, 9.4, 10.0)
    her.beat(10.2, 10.8, much=0.15)
    her.call(s, 12.0, 12.6)
    him.call(s, 12.0, 12.6)
    # They move in together, and their eyes touch.
    touch = ease(t, 15.4, 16.0) - ease(t, 17.4, 18.2)
    if t > 15.0:
        him.look, her.look = mix((1.0, 0.0), (0.9, 0.36), touch), mix((1.0, 0.0), (0.9, -0.36), touch)
    s.ring(t - 16.0, LEFT, HIM)
    s.ring(t - 16.3, LEFT, HER)
    him.beat(16.0, 19.0, 19.8, 20.6, much=0.12)
    her.beat(16.0, 19.4, 20.2, 21.0, much=0.12)
    s.beings = [him, her]
    return s


def together(t, s):
    """They fall around each other, faster and faster, until there's no telling who is who."""
    def orbit(way, start):
        def path(t):
            a = way * math.pi / 2.0 + 1.1 * min(max(t - 0.6, 0.0), 10.4) + 0.12 * min(max(t - 0.6, 0.0), 10.4) ** 1.9
            round_ = polar(a, 46.0)
            return mix(mix(plus(LEFT, start), round_, ease(t, 0.6, 1.5)), LEFT, ease(t, 8.6, 11.0))
        return path
    one = ease(t, 9.8, 11.2)
    him, her = Being(t, HIM, orbit(-1.0, ONE)), Being(t, HER, orbit(1.0, OTHER))
    him.pulse(HER, 1.0, (0.0, 1.0), (11.0, 1.6), (18.0, 1.0))
    her.pulse(HIM, 1.0, (0.0, 1.0), (11.0, 1.6), (18.0, 1.0))
    her.phase += 0.5 * one  # so the waves of both are the same waves
    for q in (him, her):
        q.size = SHARED + (0.95 - SHARED) * ease(t, 0.6, 2.0) + 0.4 * one
        q.waves = 0.8 + 0.5 * one
        q.rim = 1.0 - one
        q.lead = 0.2
        q.beat(*(11.6 + 0.8 * n for n in range(8)), much=0.1)
        q.look = (1.0, 0.0)
        # There's only one of them now, and it doesn't need to look for anybody.
        q.eye = 1.0 - ease(t, 9.0, 10.0)
    # They fill one panel, and what they feel fills the rest of the dome.
    for n in range(16):
        s.ring(t - 11.4 - 0.4 * n, LEFT, (HIM, HER)[n % 2])
    s.beings = [him, her]
    s.cling = 1.0 + 3.0 * ease(t, 8.0, 10.0)
    return s


def fight(t, s):
    """It starts over nothing. She moves out, and he won't let go."""
    tore = 10.0
    mad = ease(t, 1.6, 2.8) * (1.0 - ease(t, tore - 0.2, tore + 0.3))
    held = RIGHT  # where they tear, in the middle of a panel
    him = Being(t, HIM, moves(plus(LEFT, ONE), (2.6, 3.1, LEFT)))
    her = Being(t, HER, moves(plus(LEFT, OTHER), (2.6, 3.1, RIGHT), (7.4, 7.9, FRONT_RIGHT),
                              (12.4, 14.0, (70.0, -96.0))))
    hurt = ease(t, tore, tore + 1.2)
    him.pulse(mix(mix(HER, ANGER, mad), SORROW, hurt), 1.0, (1.6, 0.9), (3.0, 3.2), (tore, 3.2), (tore + 1.0, -0.5))
    her.pulse(mix(mix(HIM, ANGER, mad), SORROW, hurt), 1.0, (1.6, 0.9), (3.0, 3.2), (tore, 3.2), (tore + 1.0, -0.5))
    his, hers = (4.6, 5.9, 6.8), (3.9, 5.3, 6.4)
    for q, way, shouts, hits in ((him, 1.0, his, hers), (her, -1.0, hers, his)):
        lunge = sum(bump(t, at, 0.2) for at in shouts) - 0.7 * sum(bump(t, at + 0.5, 0.25) for at in hits)
        path = q.path
        strain = 1.1 * way * ease(t, 7.9, tore) * (1.0 - ease(t, tore, tore + 0.2)) * math.sin(31.0 * t)
        q.path = lambda t, path=path, push=2.5 * way * lunge + strain: (path(t)[0] + push, path(t)[1])
        q.spikes = mad * (3.0 + 2.5 * max(lunge, 0.0))
        q.size = keys(t, (2.6, SHARED), (3.1, 0.8), (tore, 0.8), (tore + 1.0, 0.78)) + 0.1 * max(lunge, 0.0)
        q.look = mix((1.0, 0.0), (way, 0.0), ease(t, 2.6, 3.1))
        for at in shouts:
            s.ring(t - at, path(at), ANGER, 1.0, 75.0)
        # She pulls away, and what's between them stretches.
        stuck = ease(t, 7.0, 7.5) * (1.0 - ease(t, tore, tore + 0.25))
        q.tail = mix(q.path(t - 0.2), held, stuck)
        q.pinch = 0.7 * ease(t, 7.8, tore) * (1.0 - ease(t, tore, tore + 0.25))
    her.look = mix(her.look, (0.7, -0.7), ease(t, 7.2, 7.8))
    her.eye = 1.0 - ease(t, tore, tore + 0.4)
    him.eye = 1.0 - ease(t, tore, tore + 0.4) + ease(t, 12.6, 13.4)
    him.light = 1.0 - 0.5 * ease(t, 11.0, 15.0)
    her.light = 1.0 - 0.3 * hurt
    him.glance((1.0, 0.0), (13.6, (0.7, -0.7)))
    # What was between them is lost.
    for i in range(6):
        age = t - tore
        if age > 0.0:
            s.drop(plus(held, polar(1.05 * i + 0.5, 4.0 + 55.0 * age)), 3.4, (HIM, HER)[i % 2])
    s.beings = [him, her]
    s.cling = 1.0 + 1.5 * ease(t, 7.0, 7.4)
    return s


def lost(t, s):
    """He calls to where she went. It doesn't carry."""
    him = Being(t, HIM, still(*LEFT), 0.8 - 0.12 * ease(t, 3.0, 14.0))
    hoping = ease(t, 6.6, 7.4) - ease(t, 10.0, 12.0)
    him.light = 0.5 + 0.35 * hoping
    him.pulse(SORROW, 1.0, (0.0, -0.45), (6.5, -0.45), (7.5, 0.4), (9.5, 0.2), (11.0, -0.35))
    him.eye = 0.75 + 0.25 * hoping - 0.75 * ease(t, 12.0, 13.8)
    him.glance((0.7, -0.7), (3.6, (-0.2, -1.0)), (6.8, (0.7, -0.7)))
    him.call(s, 7.8, strength=0.7, reach=62.0).call(s, 8.5, strength=0.5, reach=48.0)
    weep(t, s, LEFT, 0.2, 6.8)
    weep(t, s, LEFT, 10.6, 16.0)
    s.beings = [him]
    s.cling = 1.6
    return s


def friend(t, s):
    """Nobody fixes it. Somebody closes around him, and stays."""
    better = ease(t, 11.6, 14.6)
    hug = ease(t, 8.6, 10.0) - ease(t, 15.0, 15.6)
    nudge = bump(t, 6.0, 0.22) + bump(t, 7.2, 0.22)
    # Makes room, gets nudged, gets held. Then they chase each other over the panels.
    his = moves(LEFT, (4.6, 5.2, plus(LEFT, ONE)), (8.2, 9.4, LEFT), (15.8, 16.2, BACK), (16.4, 16.8, BACK_RIGHT), (17.0, 17.4, RIGHT), (17.6, 18.0, FRONT), (18.2, 18.7, LEFT))
    pals = moves((-60.0, AWAY), (0.6, 1.1, BACK_LEFT), (1.5, 2.0, BACK), (2.4, 2.9, BACK_RIGHT), (3.4, 3.9, RIGHT), (4.6, 5.2, plus(LEFT, OTHER)), (8.2, 9.4, LEFT),
                 (16.1, 16.5, BACK), (16.7, 17.1, BACK_RIGHT), (17.3, 17.7, RIGHT))
    him = Being(t, HIM, lambda t: plus(his(t), (0.0, -2.0 * nudge)), 0.64 - 0.05 * hug)
    pal = Being(t, FRIEND, lambda t: plus(pals(t), (0.0, -3.0 * nudge)), 0.65)
    him.light = 0.45 + 0.55 * better
    him.pulse(mix(SORROW, joy(HIM), better), 1.0 - 0.3 * better, (8.0, -0.4), (11.0, -0.2), (14.0, 0.8), (17.0, 1.6))
    him.eye = 0.55 * ease(t, 6.0, 6.3) - 0.55 * ease(t, 7.8, 8.4) + ease(t, 15.3, 15.8)
    him.glance((1.0, 0.0), (18.6, (1.0, 0.0)))
    him.lead = pal.lead = 0.25
    pal.size = 0.65 + 0.77 * hug
    pal.hole = 9.8 * hug
    pal.wobble = 0.05 - 0.03 * hug
    pal.pulse(joy(FRIEND), 0.6 - 0.35 * hug, (0.0, 1.6), (4.0, 1.0), (8.0, 0.5), (15.0, 0.5), (17.0, 1.6))
    pal.glance((-1.0, 0.0), (4.7, (1.0, 0.0)), (5.6, (0.9, -0.36)), (15.2, (-1.0, 0.0)))
    pal.eye = 1.0 - ease(t, 8.2, 8.9) + ease(t, 15.3, 15.8)
    weep(t, s, LEFT, 0.0, 7.6)
    pal.call(s, 18.4)
    him.call(s, 19.0)
    pal.call(s, 19.6)
    him.call(s, 19.6)
    s.beings = [him, pal]
    return s


def pair_turn(t, *rates):
    """The angle he's at when two turn around each other in one panel. She's across from him."""
    return -math.pi / 2.0 + total(t, *rates)


def reunion(t, s):
    """As far apart as the world allows. Two calls."""
    met = 11.6
    rates = (14.0, 0.0), (15.0, 1.6), (17.0, 1.6), (18.0, 0.0)
    whole = total(20.0, *rates)
    angle = pair_turn(t, *rates) - whole
    def side(way):
        def path(t):
            if t < met:
                u = min(max((t - met + 0.9) / 0.9, 0.0), 1.0) ** 1.6
                return mix(SIDE_LEFT if way < 0.0 else SIDE_RIGHT, LEFT, u)
            return plus(LEFT, polar(pair_turn(t, *rates) - whole + (math.pi if way > 0.0 else 0.0), NEXT_TO * ease(t, 14.2, 15.6)))
        return path
    him, her = Being(t, HIM, side(-1.0)), Being(t, HER, side(1.0))
    one = ease(t, met - 0.3, met) - ease(t, 14.0, 15.4)
    for i, (q, other, up) in enumerate(((him, HER, 6.9), (her, HIM, 3.4))):
        way = 1.0 - 2.0 * i
        hope = ease(t, up, up + 0.6)
        glad = ease(t, met - 0.6, met)
        q.light = 0.45 + 0.2 * hope + 0.35 * glad
        q.pulse(other, 0.75 + 0.25 * glad, (up, -0.35), (up + 0.8, 0.4), (10.4, 0.8), (met, 1.8), (20.0, 1.1))
        q.phase += 0.5 * i * ease(t, met - 0.2, met)
        q.eye = 0.0
        q.wake(up)
        q.glance((-0.5 * way, -0.8), (up + 0.3, (way, 0.0)))
        q.eye *= 1.0 - ease(t, met - 0.4, met - 0.05) + ease(t, 15.2, 15.8)
        if t > met:
            # Each looks after the other as they turn, and then the same way.
            q.look = mix(polar(angle + math.pi * i + math.pi / 2.0, 1.0), (1.0, 0.0), ease(t, 17.2, 18.0))
        q.size = 0.64 + 0.03 * ease(t, met - 0.2, met) + 0.72 * one
        q.waves = 0.8 + 0.4 * one
        q.rim = 1.0 - one
        q.beat(12.6, 13.4, 14.2, much=0.12)
    her.call(s, 4.6, 5.2, strength=0.8, reach=170.0)
    him.beat(6.9, 7.5, much=0.18)
    him.call(s, 8.2, 8.8, reach=170.0)
    her.beat(10.3, 10.9, much=0.15)
    for n in range(6):
        s.ring(t - met - 0.42 * n, LEFT, (HIM, HER)[n % 2], 1.0, 130.0)
    him.call(s, 18.4, strength=0.5)
    her.call(s, 18.4, strength=0.5)
    s.beings = [him, her]
    s.cling = 1.0 + 3.0 * one
    return s


def birth(t, s):
    """Some of him and some of her."""
    out = 11.2  # when it comes loose
    rates = (0.0, 0.0), (1.0, 1.11), (6.0, 0.74), (9.0, 0.0)
    whole = total(20.0, *rates) - 2.0 * math.pi
    angle = pair_turn(t, *rates) - whole
    def side(late):
        return lambda t: plus(LEFT, polar(pair_turn(t, *rates) - whole + late, keys(t, (0.0, NEXT_TO), (4.5, 4.2), (11.4, 4.2), (12.4, NEXT_TO))))
    him, her = Being(t, HIM, side(0.0)), Being(t, HER, side(math.pi))
    beats = (2.6, 4.2, 5.6, 6.8, 7.8, 8.6, 9.2, 9.7, 10.1, 10.5, 10.9)
    carrying = ease(t, 2.0, 6.0) - ease(t, out, out + 0.8)
    for i, q in enumerate((him, her)):
        q.pulse((HER, HIM)[i], 1.0, (0.0, 1.0), (3.0, -0.6), (10.0, -2.0), (out, -2.0), (out + 0.5, 1.0))
        q.phase += 0.5 * i * carrying
        q.size = SHARED + 0.26 * carrying
        q.rim = 1.0 - carrying
        q.wobble = 0.05 + 0.06 * ease(t, 6.0, 10.0) * carrying
        q.beat(*beats, much=0.1)
        q.eye = 1.0 - ease(t, 2.0, 3.0) + ease(t, 12.6, 13.4)
        q.look = polar(angle + math.pi * i + math.pi / 2.0, 1.0) if t < 5.0 else (1.0, 0.0)
    # It gets a panel of its own.
    hops = moves(LEFT, (8.8, out, RIGHT), (18.0, 18.4, BACK), (18.7, 19.1, BACK_RIGHT), (19.4, 19.8, RIGHT), (20.1, 20.5, FRONT), (20.8, 21.3, RIGHT))
    kid = Being(t, CHILD, hops, 0.5 * ease(t, 7.6, 10.0))
    kid.tail = mix(plus(LEFT, (8.0, 0.0)), hops(t - 0.2), ease(t, out, out + 0.25)) if t < out + 0.25 else None
    kid.pinch = 0.7 * ease(t, 9.4, out) * (1.0 - ease(t, out, out + 0.25))
    kid.wobble = 0.16 - 0.1 * ease(t, 12.0, 14.0)
    kid.pulse(joy(CHILD), 0.7 * ease(t, out, out + 0.8), (out, 0.8), (16.0, 1.0), (19.0, 2.2))
    kid.eye = 0.0
    kid.wake(13.6, 1.25).glance((1.0, 0.0), (14.3, (0.0, 1.0)), (15.0, (0.0, -1.0)), (15.7, (-1.0, 0.0)))
    s.ring(t - out, RIGHT, CHILD)
    s.ring(t - out - 0.3, RIGHT, WARM, 0.7)
    kid.call(s, 16.3, strength=0.6, reach=60.0)
    him.call(s, 17.2, strength=0.5)
    her.call(s, 17.2, strength=0.5)
    s.beings = [him, her, kid]
    s.cling = 1.0 + 2.5 * carrying
    return s


def years(t, s):
    """Around and around the world, and every time a little slower. Then one of them is grown."""
    # From panel to panel, all three at once, and every step takes longer than the one before.
    steps, at = [], 1.0
    for n in range(15):
        lasts = 0.42 + 0.045 * n
        steps.append((at, at + 0.62 * lasts))
        at += lasts
    old = ease(t, 2.0, 11.0)
    def walk(ahead, home, start):
        def path(t):
            gone = sum(ease(t, a, b) for a, b in steps) + ahead
            n = int(gone)
            here = mix(AROUND[n % 8], AROUND[(n + 1) % 8], gone - n)
            return mix(mix(home, here, ease(t, 0.2, 0.8)), home, ease(t, start, start + 1.0))
        return path
    him, her = Being(t, HIM, walk(3, plus(LEFT, ONE), at + 0.2)), Being(t, HER, walk(2, plus(LEFT, OTHER), at + 0.4))
    kid = Being(t, CHILD, moves(LEFT), keys(t, (0.0, 0.5), (at, 0.64), (at + 1.6, 0.92)))
    go = walk(1, RIGHT, at + 0.6)
    kid.path = lambda t: mix(go(t), (50.0, -AWAY), ease(t, 17.0, 18.4))
    for i, q in enumerate((him, her)):
        q.size = SHARED - 0.02 * old
        q.light = 1.0 - 0.25 * old
        q.pulse((HER, HIM)[i], 1.0, (0.0, 1.4), (12.0, 0.5))
        q.glance((1.0, 0.0))
        q.lead = 0.2
    kid.pulse(joy(CHILD), 0.7, (0.0, 1.8), (14.0, 1.0))
    kid.glance((-1.0, 0.0), (16.4, (0.5, -0.87)))
    kid.lead = 0.2
    kid.call(s, 14.4, 15.0)
    him.call(s, 15.8, strength=0.5)
    her.call(s, 15.8, strength=0.5)
    s.beings = [him, her, kid]
    return s


def goodbye(t, s):
    """She says it one more time."""
    here, there = plus(LEFT, OTHER), plus(LEFT, ONE)
    him, her = Being(t, HIM, still(*there), SHARED - 0.02), Being(t, HER, still(*here), SHARED - 0.02)
    weak = ease(t, 1.5, 7.0)
    gone = 17.0
    him.light = 0.75 - 0.3 * ease(t, gone, gone + 3.0)
    him.pulse(HER, 1.0, (0.0, 0.5), (6.0, 0.3), (gone, 0.0), (gone + 2.0, -0.35))
    her.light = 0.75 - 0.4 * weak + 0.4 * bump(t, 9.6, 1.2) - 0.1 * ease(t, 13.0, 15.5)
    her.pulse(HIM, 1.0 - 0.6 * ease(t, 11.0, 15.0), (0.0, 0.5), (7.0, 0.15), (15.0, 0.0))
    her.beat(0.8, 1.9, 3.3, 5.0, 7.0, 12.4, 15.2, much=0.12)
    # Two calls, no further than him. He answers.
    her.call(s, 9.2, 10.0, strength=0.5, reach=32.0)
    him.call(s, 11.2, 11.9, strength=0.5, reach=45.0)
    her.eye = keys(t, (2.0, 1.0), (5.5, 0.45), (8.0, 0.45), (8.8, 1.0), (13.6, 1.0), (15.4, 0.0))
    # Their eyes touch, like the first time.
    touch = ease(t, 8.0, 9.0)
    her.look = mix((1.0, 0.0), (0.9, -0.36), touch)
    him.look = mix((1.0, 0.0), (0.9, 0.36), touch)
    # She comes apart. One drop goes to him.
    apart = ease(t, gone, gone + 2.4)
    her.size *= math.sqrt(1.0 - apart)
    her.wobble += 0.15 * ease(t, gone - 1.0, gone + 1.0)
    scatter(t, s, here, mix((0.0, 0.0, 0.0), HER, 0.9), 15, gone, 0.15)
    if 19.4 < t < 21.8:
        s.drop(mix(here, there, ease(t, 19.6, 21.8)), 4.2 * ease(t, 19.4, 19.7), HER)
    him.beat(21.8, much=0.2)
    him.glance(him.look, (gone + 0.4, (0.5, 0.87)))
    if apart >= 1.0:
        her.light = her.eye = her.size = 0.0
    s.beings = [him, her]
    s.cling = 1.6
    return s


def grief(t, s):
    """He holds the place where she was."""
    him = Being(t, HIM, moves(plus(LEFT, ONE), (2.0, 4.6, LEFT)), 0.65)
    holding = ease(t, 3.4, 5.6) - ease(t, 13.4, 15.0)
    him.size = 0.65 + 0.05 * ease(t, 3.4, 5.6) + 0.7 * holding
    him.hole = 9.8 * holding
    him.wobble = 0.06 - 0.04 * holding
    warm = ease(t, 13.0, 15.0)
    him.light = 0.45 + 0.25 * warm
    him.pulse(mix(SORROW, HER, warm), 1.0, (0.0, -0.35), (12.0, -0.25), (14.0, 0.4), (20.0, 0.7))
    him.eye = 0.8 - 0.8 * ease(t, 3.4, 4.4)
    him.glance((0.5, 0.87))
    # He calls her the way she called him. Nothing. Then he feels her, in there with him.
    him.beat(9.0, 9.7, much=0.06)
    s.ring(t - 9.0, LEFT, HIM, 0.6, 120.0)
    s.ring(t - 9.7, LEFT, HIM, 0.45, 100.0)
    weep(t, s, plus(LEFT, (-9.0, 9.0)), 5.4, 8.4)
    weep(t, s, plus(LEFT, (-9.0, -9.0)), 5.8, 8.8)
    him.beat(15.0, 15.8, 16.8, much=0.18)
    # Two calls, from past the edge of the world.
    for at in (17.0, 17.6):
        s.ring(t - at, (20.0, -88.0), CHILD)
        him.beat(at + 1.7, much=0.18)
    him.wake(18.7)
    him.light += 0.25 * ease(t, 18.7, 19.1)
    if t > 18.0:
        him.glance((0.5, -0.87))
    s.beings = [him]
    s.cling = 1.6
    return s


def onward(t, s):
    """What came together goes its own way again. And somebody calls."""
    him = Being(t, HIM, still(*LEFT), 0.7)
    kid = Being(t, CHILD, moves((50.0, -AWAY), (0.5, 1.3, FRONT_RIGHT), (1.8, 2.4, RIGHT), (5.2, 6.4, LEFT)), 0.92)
    gone = 11.0
    hug = ease(t, 5.4, 6.4) - ease(t, 14.6, 16.2)
    him.light = 0.7 + 0.3 * ease(t, 6.6, 9.0)
    him.pulse(HER, 1.0, (0.0, 0.4), (7.0, 0.6), (gone, 0.3))
    him.glance((0.5, -0.87), (2.4, (1.0, 0.0)))
    him.eye = keys(t, (5.0, 1.0), (5.9, 0.0))
    apart = ease(t, gone, gone + 2.4)
    him.size *= math.sqrt(1.0 - apart)
    him.beat(7.6, 8.8, 10.2, much=0.14)
    if apart >= 1.0:
        him.light = him.eye = him.size = 0.0
    kid.call(s, 3.4, 4.0)
    him.call(s, 4.6, strength=0.6)
    kid.size *= 1.0 + 0.5 * hug
    kid.hole = 9.8 * hug
    kid.wobble = 0.06 - 0.04 * hug
    low = ease(t, 12.0, 14.0) - ease(t, 24.2, 24.6)
    kid.light = 1.0 - 0.45 * low
    kid.pulse(mix(joy(CHILD), SORROW, low), 0.7 + 0.2 * low, (3.0, 1.0), (8.0, 0.4), (12.5, -0.35), (23.0, -0.3), (24.6, 1.4))
    kid.glance((-1.0, 0.0), (16.0, (-0.5, 0.87)), (18.0, (-0.5, -0.87)), (19.2, (1.0, 0.0)), (20.4, (0.0, 1.0)))
    kid.eye = 1.0 - ease(t, 5.0, 5.8) + 0.8 * ease(t, 16.4, 17.2)
    # He goes, and she's there. They leave together.
    for n, (color, lag) in enumerate(((HIM, 0.0), (HER, 0.35))):
        for i in range(10):
            age = t - gone - 0.18 * i - lag
            if age > 0.0:
                far = 24.0 * ease(age, 0.0, 1.0) + 3.0 * age + 0.75 * age * age
                turn = 0.628 * i + 0.314 * n + 0.75 * age
                s.drop(plus(mix(LEFT, (0.0, 0.0), ease(age, 0.0, 5.0)), polar(turn, far)), 3.6 * ease(age, 0.0, 0.4), color)
    # One call into the dark. And one back, in a color nobody has seen before.
    kid.call(s, 21.4, strength=0.8)
    for at in (22.8, 23.4):
        s.ring(t - at, (LEFT[0], 88.0), STRANGER)
        kid.beat(at + 1.7, much=0.15)
    kid.wake(24.5, 1.15)
    s.beings = [him, kid]
    s.cling = 1.4
    return s


# Name, seconds, which way it lies on the dome in degrees, and what happens. The name is what the Scene menu shows.
# Both ways along the two top panels, so the seam between those falls between two creatures and not through them.
SCENES = [
    ('Born', 17.5, 0, born),
    ('Alone', 21.5, 0, alone),
    ('Hello', 22.0, 180, hello),
    ('Together', 18.5, 180, together),
    ('Fight', 16.5, 180, fight),
    ('Lost', 15.5, 180, lost),
    ('Friend', 20.5, 180, friend),
    ('Reunion', 20.0, 0, reunion),
    ('Birth', 22.0, 0, birth),
    ('Years', 19.5, 0, years),
    ('Goodbye', 24.5, 0, goodbye),
    ('Grief', 21.0, 0, grief),
    ('Onward', 27.0, 0, onward),
]
LENGTH = sum(seconds for _, seconds, _, _ in SCENES)

# Scenes run on into each other. Anything that isn't quite the same on both sides flows from one to the other.
FLOW = 1.0
# These start somewhere else, so the two scenes are both there for a moment while one replaces the other.
CROSSFADES = {'Reunion': 2.0}
LEFTOVERS = 4.0  # calls and drops from the scene before get this long to finish


class Picture:
    """What the shader gets: a scene, placed on the dome."""
    def __init__(self, scene, t, size):
        name, seconds, turn, play = SCENES[scene]
        stage, view = play(t, Stage()), View(size, turn)
        self.beings = {b.color: b.rows(view) for b in stage.beings}
        self.rings = [[[*view.place(*at), far * size], [*color, wide * size]] for at, far, color, wide in stage.rings]
        self.drops = [[[*view.place(*at), radius * size], [*color, 0.0]] for at, radius, color in stage.drops]
        self.cling = stage.cling * size
        self.fade = 1.0

    def dim(self, x):
        """For cross-fades. Everything gets darker, but keeps its place."""
        for rows in self.beings.values():
            rows[2][:3] = [c * x for c in rows[2][:3]]
            rows[3][:3] = [c * x for c in rows[3][:3]]
            rows[6][1] *= x
        for thing in self.rings + self.drops:
            thing[1][:3] = [c * x for c in thing[1][:3]]

    def flow_from(self, before, ended, started, x):
        """Everybody goes from how they were to how they are. `ended` and `started` are both sides of the join itself."""
        for who, rows in before.beings.items():
            if who not in self.beings:
                if x < 1.0:
                    rows[2][:3] = [c * (1.0 - x) for c in rows[2][:3]]
                    rows[3][:3] = [c * (1.0 - x) for c in rows[3][:3]]
                    rows[6][1] *= 1.0 - x
                    self.beings[who] = rows
                continue
            now = self.beings[who]
            # Waves keep going from where they were, without a jump.
            jump = (ended.beings[who][4][0] - started.beings[who][4][0] + 0.5) % 1.0 - 0.5
            phase = (now[4][0] + jump * (1.0 - x)) % 1.0
            for i, row in enumerate(rows):
                now[i] = [a + (b - a) * x for a, b in zip(row, now[i])]
                if i in (0, 1, 5):  # these start with a direction
                    long = math.sqrt(sum(c * c for c in now[i][:3]))
                    now[i][:3] = [c / long for c in now[i][:3]]
            now[4][0] = phase
        self.cling = before.cling + (self.cling - before.cling) * x

    def rows(self):
        def fill(things, most, each):
            rows = [row for thing in things[:most] for row in thing]
            return rows + [[0.0] * 4] * (most * each - len(rows))
        return fill(list(self.beings.values()), BEINGS, 7) + fill(self.rings, RINGS, 2) + fill(self.drops, DROPS, 2) + [[self.cling, self.fade, 0.0, 0.0]]


def film(t, only=None, size=1.0):
    """Everything on the dome at `t`. `only` plays one scene over and over, by its number."""
    if only is not None:
        seconds = SCENES[only][1]
        t %= seconds
        picture = Picture(only, t, size)
        picture.fade = ease(t, 0.0, 0.5) * (1.0 - ease(t, seconds - 0.5, seconds))
        return picture
    t %= LENGTH
    scene = 0
    while t >= SCENES[scene][1]:
        t -= SCENES[scene][1]
        scene += 1
    name, seconds, *_ = SCENES[scene]
    picture = Picture(scene, t, size)
    if scene == len(SCENES) - 1:
        # Black only at the very end, before it all begins again.
        picture.fade = 1.0 - ease(t, seconds - 1.6, seconds - 0.2)
    if scene > 0 and t < LEFTOVERS:
        end = SCENES[scene - 1][1]
        before = Picture(scene - 1, end + t, size)
        if name in CROSSFADES:
            x = ease(t, 0.0, CROSSFADES[name])
            picture.dim(x)
            before.dim(1.0 - x)
            if x < 1.0:
                picture.beings.update({(who, 'before'): rows for who, rows in before.beings.items()})
        else:
            picture.flow_from(before, Picture(scene - 1, end, size), Picture(scene, 0.0, size), ease(t, 0.0, FLOW))
        picture.rings += before.rings
        picture.drops += before.drops
    return picture


def onCook(scriptOp):
    t = scriptOp.inputs[0]['seconds'].eval()
    pars = parent.Creatures.par
    scene = pars.Scene.eval()
    if scene != me.fetch('scene', None, storeDefault=False):
        me.store('scene', scene)
        me.store('from', t)
    only = None if scene == 'All' else [name for name, *_ in SCENES].index(scene)
    rows = film(t if only is None else t - me.fetch('from', 0.0), only, pars.Size.eval()).rows()
    scriptOp.clear()
    scriptOp.numSamples = len(rows)
    for i, name in enumerate('xyzw'):
        scriptOp.appendChan(name).vals = [row[i] for row in rows]
