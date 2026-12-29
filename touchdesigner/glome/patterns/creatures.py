"""A life, told by creatures made of light that live on the dome.

Script CHOP callbacks. `film(t)` gives everything on the dome at a moment, and creatures.glsl draws it. Each scene is a
function of its own time in seconds, so any moment can be looked at without playing what came before.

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

GROWN = 11.0                 # radius of a grown body
SPEED = 55.0                 # how fast a call travels, in degrees a second
AWAY = 105.0                 # out of sight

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
        x, y = self.path(self.t)
        size = GROWN * self.size
        drift = [0.9 * math.sin(0.9 * self.t + self.color[1] * 5.0), 0.9 * math.sin(0.7 * self.t + self.color[2] * 4.0)]
        head = (x + drift[0], y + drift[1])
        back = self.tail or self.path(self.t - 0.2)
        back = (back[0] + drift[0], back[1] + drift[1])

        # The same amount of liquid, however long it gets.
        length = math.dist(head, back)
        thin = (math.sqrt(length * length + (math.pi * size) ** 2) - length) / math.pi
        front, rear = min(thin * (1.0 + 0.012 * length), size), thin * (1.0 - min(0.012 * length, 0.5))

        ahead = self.path(self.t + self.lead)
        ahead = (ahead[0] - x, ahead[1] - y)
        far = math.hypot(*ahead)
        going = ease(far, 0.5, 7.0)
        reach = size + 5.5 + self.hole
        eye = [self.look[i] * reach * (1.0 - going) + (ahead[i] / far * (reach + 0.35 * far) * going if far else 0.0) for i in (0, 1)]
        out = min(self.eye, 1.0)
        eye = (head[0] + eye[0] * out, head[1] + eye[1] * out)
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
        self.fade = 1.0
        self.turn = 0.0   # which way the scene lies on the dome

    def ring(self, age, place, color, strength=1.0, reach=150.0):
        far = SPEED * age
        if 0.0 < far < reach:
            left = (1.0 - far / reach) * min(age / 0.12, 1.0)
            self.rings.append((place, far, [c * strength * left for c in color], 3.0 + far * 0.03))

    def drop(self, place, radius, color):
        if radius > 0.05:
            self.drops.append((place, radius, color))

    def rows(self, view):
        none = [0.0] * 4
        beings = [r for b in self.beings[:BEINGS] for r in b.rows(view)]
        rings = [r for at, far, color, wide in self.rings[-RINGS:] for r in ([*view.place(*at), far * view.size], [*color, wide * view.size])]
        drops = [r for at, radius, color in self.drops[:DROPS] for r in ([*view.place(*at), radius * view.size], [*color, 0.0])]
        rows = beings + [none] * (7 * BEINGS - len(beings))
        rows += rings + [none] * (2 * RINGS - len(rings))
        rows += drops + [none] * (2 * DROPS - len(drops))
        return rows + [[self.cling * view.size, self.fade, 0.0, 0.0]]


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
            s.drop(polar(2.4 * i + 1.3 * (1.0 - u), 82.0 * (1.0 - u * u)), 3.6, HIM)
    path = moves((0.0, 0.0), (10.6, 11.2, (15.0, 6.0)), (11.9, 12.5, (-20.0, -14.0)), (12.9, 13.5, (-34.0, 30.0)),
                 (13.6, 14.2, (30.0, 38.0)), (14.3, 14.9, (42.0, -24.0)), (15.0, 15.6, (-10.0, -40.0)), (15.7, 16.4, (0.0, 0.0)))
    him = Being(t, HIM, path, 0.62 * math.sqrt(came / many))
    him.beat(*(0.6 + 0.3 * i + 1.75 for i in range(many)), much=0.16)
    him.wobble = 0.22 - 0.14 * ease(t, 6.0, 8.0)
    him.pulse(joy(HIM), 0.75 * ease(t, 6.0, 7.0), (6.0, 0.5), (10.0, 0.7), (13.0, 1.8))
    him.eye = 0.0
    him.wake(7.6).glance((0.0, 1.0), (8.5, (-1.0, 0.1)), (9.2, (1.0, 0.2)), (9.8, (0.2, -1.0)))
    him.call(s, 6.8, strength=0.6)
    s.beings = [him]
    s.cling = 2.5
    return s


def alone(t, s):
    """He goes to both ends of the world and calls. Nobody calls back."""
    path = moves((0.0, 0.0), (0.9, 1.6, (-28.0, 14.0)), (1.8, 2.6, (-54.0, 4.0)), (7.6, 8.4, (-10.0, -16.0)), (8.6, 9.6, (54.0, 0.0)),
                 (14.0, 16.0, (0.0, 0.0)))
    him = Being(t, HIM, path, keys(t, (0.0, 0.62), (9.0, 1.0)))
    sad = ease(t, 12.2, 14.0)
    him.pulse(mix(joy(HIM), SORROW, sad), 0.7 + 0.2 * sad, (0.0, 1.0), (4.5, 0.8), (11.5, 0.6), (13.5, -0.5))
    him.glance((-1.0, 0.0), (5.2, (0.0, 1.0)), (5.9, (0.0, -1.0)), (6.6, (1.0, 0.0)), (11.6, (0.3, 1.0)), (12.3, (0.3, -1.0)), (13.0, (-1.0, 0.0)))
    him.call(s, 3.4, 4.0).call(s, 10.4, 11.0)
    him.eye = 1.0 - ease(t, 16.2, 17.4)
    him.size *= 1.0 - 0.2 * ease(t, 15.6, 17.4)
    him.light = 1.0 - 0.3 * sad - 0.25 * ease(t, 15.6, 17.4)
    # And then, from somewhere past the edge of the world:
    for at in (18.0, 18.6):
        s.ring(t - at, (0.0, -88.0), HER)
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
    him = Being(t, HIM, moves((-22.0, 0.0), (2.2, 2.6, (-32.0, 7.0)), (7.6, 8.4, (-22.0, 0.0)), (17.2, 18.4, (-11.5, 0.0))))
    her = Being(t, HER, moves((0.0, -AWAY), (0.8, 1.9, (34.0, -44.0)), (3.0, 3.8, (22.0, 0.0)), (17.2, 18.4, (11.5, 0.0))))
    # He's scared of what he wished for.
    shy = ease(t, 2.0, 2.5) - ease(t, 7.0, 8.4)
    him.size = 1.0 - 0.3 * shy
    him.wobble += 0.12 * shy
    him.eye = 1.0 - 0.65 * shy
    love = ease(t, 15.4, 16.2)
    him.pulse(mix(mix(joy(HIM), SORROW, shy), HER, love), 0.7 + 0.3 * love, (1.8, 0.6), (2.4, -1.8), (6.6, -1.0), (8.0, 0.8), (22.0, 1.3))
    her.pulse(mix(joy(HER), HIM, love), 0.6 + 0.4 * love, (0.0, 0.7), (22.0, 1.3))
    him.glance((0.4, -1.0), (2.8, (1.0, 0.0)))
    her.glance((-1.0, 0.0), (5.0, (-0.5, 0.9)), (5.6, (-1.0, 0.0)))
    # Two calls. Two back. And then both at once.
    her.call(s, 6.0, 6.6)
    him.beat(6.0 + 50.0 / SPEED, 6.6 + 50.0 / SPEED, much=0.15)
    him.call(s, 9.4, 10.0)
    her.beat(10.2, 10.8, much=0.15)
    her.call(s, 12.3, 12.9)
    him.call(s, 12.3, 12.9)
    # Their eyes reach out until they touch.
    reach = 1.0 + 0.07 * ease(t, 14.2, 15.3) - 0.4 * ease(t, 17.2, 18.2)
    if t > 14.0:
        him.look, her.look = (reach, 0.0), (-reach, 0.0)
        turned = ease(t, 17.0, 18.0)
        him.look = mix(him.look, (0.15, 1.0), turned)
        her.look = mix(her.look, (-0.15, 1.0), turned)
    s.ring(t - 15.4, (0.0, 0.0), HIM)
    s.ring(t - 15.6, (0.0, 0.0), HER)
    him.beat(15.4, 19.0, 19.8, 20.6)
    her.beat(15.4, 19.4, 20.2, 21.0)
    s.beings = [him, her]
    return s


def together(t, s):
    """They fall around each other, faster and faster, until there's no telling who is who."""
    turn = math.pi + 0.22 * min(t, 11.0) ** 1.75
    def orbit(late):
        def path(t):
            a = math.pi + 0.22 * min(max(t, 0.0), 11.0) ** 1.75 + late
            return polar(a, keys(t, (0.0, 12.0), (5.0, 38.0), (7.0, 38.0), (11.0, 0.0)))
        return path
    one = ease(t, 9.6, 11.4)
    him, her = Being(t, HIM, orbit(0.0)), Being(t, HER, orbit(math.pi))
    him.pulse(HER, 1.0, (0.0, 1.0), (11.0, 1.6), (18.0, 1.0))
    her.pulse(HIM, 1.0, (0.0, 1.0), (11.0, 1.6), (18.0, 1.0))
    her.phase += 0.5 * one  # so the waves of both are the same waves
    for i, q in enumerate((him, her)):
        q.size = 1.0 + 1.3 * ease(t, 10.6, 13.0)
        q.waves = 0.8 + 0.5 * one
        q.rim = 1.0 - one
        q.lead = 0.2
        q.beat(*(11.6 + 0.8 * n for n in range(8)), much=0.12)
        q.glance(polar(turn + math.pi * (1 + i), 1.0)) if t < 9.0 else q.glance(polar(0.9 * t + math.pi * i, 1.0))
        q.eye = 1.0 - ease(t, 8.0, 9.0) + ease(t, 12.0, 12.8)
    for n in range(8):
        s.ring(t - 11.6 - 0.8 * n, (0.0, 0.0), (HIM, HER)[n % 2])
    s.beings = [him, her]
    s.cling = 1.0 + 3.0 * ease(t, 8.0, 10.0)
    return s


def fight(t, s):
    """It starts over nothing. Then they tear."""
    mad = ease(t, 1.8, 3.0) * (1.0 - ease(t, 9.4, 9.9))
    tore = 9.6
    him = Being(t, HIM, moves((-11.5, 0.0), (7.2, tore, (-30.0, 0.0)), (tore, tore + 0.3, (-40.0, 0.0)), (11.5, 13.5, (-24.0, 0.0))))
    her = Being(t, HER, moves((11.5, 0.0), (7.2, tore, (30.0, 0.0)), (tore, tore + 0.3, (42.0, 0.0)), (12.0, 14.0, (60.0, -92.0))))
    hurt = ease(t, tore, tore + 1.2)
    him.pulse(mix(mix(HER, ANGER, mad), SORROW, hurt), 1.0, (1.6, 0.9), (3.0, 3.2), (tore, 3.2), (tore + 1.0, -0.5))
    her.pulse(mix(mix(HIM, ANGER, mad), SORROW, hurt), 1.0, (1.6, 0.9), (3.0, 3.2), (tore, 3.2), (tore + 1.0, -0.5))
    for q, way, shouts in ((him, 1.0, (4.0, 5.5, 6.5)), (her, -1.0, (3.2, 4.8, 6.1))):
        lunge = sum(bump(t, at, 0.2) for at in shouts) - 0.7 * sum(bump(t, at + 0.15, 0.25) for at in ((3.2, 4.8, 6.1) if way > 0 else (4.0, 5.5, 6.5)))
        path = q.path
        q.path = lambda t, path=path, way=way, lunge=lunge: (path(t)[0] + 5.0 * way * lunge, path(t)[1])
        q.spikes = mad * (5.0 + 4.0 * max(lunge, 0.0))
        q.size = 1.0 + 0.15 * max(lunge, 0.0) - 0.15 * hurt
        q.look = mix((0.15 * way, 1.0), (0.0, 1.35), mad)
        q.eye = 1.0 - ease(t, tore, tore + 0.4)
        for at in shouts:
            s.ring(t - at, path(at), ANGER, 1.0, 75.0)
        # They're still stuck to each other when they pull away.
        if 7.2 < t:
            held = (-2.0 * way, 0.0)
            stuck = ease(t, 7.2, 8.2) * (1.0 - ease(t, tore, tore + 0.25))
            q.tail = mix(q.path(t - 0.2), held, stuck)
            q.pinch = 0.75 * ease(t, 7.4, tore) * (1.0 - ease(t, tore, tore + 0.25))
    him.light = 1.0 - 0.5 * ease(t, 11.0, 15.0)
    her.light = 1.0 - 0.3 * hurt
    him.eye += 0.8 * ease(t, 13.0, 13.8)
    him.glance((1.0, 0.0), (14.4, (0.75, -0.75)))
    # What was between them is lost.
    for i in range(6):
        age = t - tore
        if age > 0.0:
            out = polar(1.05 * i + 0.5, 5.0 + 60.0 * age)
            s.drop(out, 3.4, (HIM, HER)[i % 2])
    s.beings = [him, her]
    s.cling = 1.0 + 1.5 * ease(t, 7.0, 7.4)
    return s


def lost(t, s):
    """He calls to where she went. It doesn't carry."""
    place = (-24.0, 0.0)
    him = Being(t, HIM, still(*place), 0.85 - 0.15 * ease(t, 3.0, 14.0))
    hoping = ease(t, 6.6, 7.4) - ease(t, 10.0, 12.0)
    him.light = 0.5 + 0.35 * hoping
    him.pulse(SORROW, 1.0, (0.0, -0.45), (6.5, -0.45), (7.5, 0.4), (9.5, 0.2), (11.0, -0.35))
    him.eye = 0.75 + 0.25 * hoping - 0.75 * ease(t, 12.0, 13.8)
    him.glance((0.75, -0.75), (3.6, (0.2, -1.0)), (6.8, (0.75, -0.75)))
    him.call(s, 7.8, strength=0.7, reach=62.0).call(s, 8.5, strength=0.5, reach=48.0)
    weep(t, s, place, 0.2, 6.8)
    weep(t, s, place, 10.6, 16.0)
    s.beings = [him]
    s.cling = 1.6
    return s


def friend(t, s):
    """Nobody fixes it. Somebody closes around him, and stays."""
    better = ease(t, 11.6, 15.0)
    hug = ease(t, 8.6, 10.2) - ease(t, 15.4, 16.0)
    nudge = bump(t, 5.6, 0.25) + bump(t, 6.9, 0.25)
    def play(late):
        return lambda t: polar(2.4 * (t - 16.0) + late, 30.0 * ease(t, 15.8, 16.8))
    him = Being(t, HIM, lambda t: (play(0.0)(t)[0] - 4.0 * nudge, play(0.0)(t)[1]), 0.7 + 0.3 * better)
    way = moves((-AWAY, -30.0), (0.6, 1.2, (-52.0, 34.0)), (1.4, 1.9, (-30.0, -34.0)), (2.1, 2.6, (12.0, 40.0)), (2.8, 3.3, (40.0, -12.0)),
                (3.8, 4.4, (25.0, 0.0)), (8.2, 9.6, (0.0, 0.0)))
    pal = Being(t, FRIEND, lambda t: (way(t)[0] - 5.0 * nudge + play(math.pi)(t)[0], way(t)[1] + play(math.pi)(t)[1]), 0.85)
    him.light = 0.45 + 0.55 * better
    him.pulse(mix(SORROW, joy(HIM), better), 1.0 - 0.3 * better, (8.0, -0.4), (11.0, -0.2), (14.0, 0.8), (17.0, 1.6))
    him.eye = 0.0
    him.eye = 0.35 * ease(t, 5.6, 6.0) - 0.35 * ease(t, 7.4, 8.0) + ease(t, 12.6, 13.6)
    him.glance((1.0, 0.0), (14.4, (0.0, 1.0)))
    him.lead = pal.lead = 0.25
    pal.size = 0.85 + 0.95 * hug
    pal.hole = 11.8 * hug
    pal.wobble = 0.06 - 0.02 * hug
    pal.pulse(joy(FRIEND), 0.6 - 0.35 * hug, (0.0, 1.6), (4.0, 1.0), (8.0, 0.5), (15.0, 0.5), (17.0, 1.6))
    pal.glance((-1.0, 0.0), (7.8, (-0.7, 0.7)), (13.6, (0.0, -0.8)))
    pal.eye = 1.0 - ease(t, 9.2, 10.0) + ease(t, 15.4, 16.0)
    weep(t, s, (0.0, 0.0), 0.0, 7.6)
    pal.call(s, 17.4)
    him.call(s, 18.0)
    pal.call(s, 18.6)
    him.call(s, 18.6)
    s.beings = [him, pal]
    return s


def reunion(t, s):
    """As far apart as the world allows. Two calls."""
    met = 11.6
    def side(way):
        def path(t):
            if t < met:
                return way * 54.0 * (1.0 - min(max((t - met + 0.9) / 0.9, 0.0), 1.0) ** 1.6), 0.0
            return polar((0.0 if way > 0 else math.pi) + 1.5 * (t - met), 15.0 * ease(t, 14.6, 16.6))
        return path
    him, her = Being(t, HIM, side(-1.0)), Being(t, HER, side(1.0))
    one = ease(t, met - 0.3, met) - ease(t, 14.6, 16.0)
    for i, (q, other, up) in enumerate(((him, HER, 6.5), (her, HIM, 3.4))):
        way = 1.0 - 2.0 * i
        hope = ease(t, up, up + 0.6)
        glad = ease(t, met - 0.6, met)
        q.light = 0.45 + 0.2 * hope + 0.35 * glad
        q.pulse(other, 0.75 + 0.25 * glad, (up, -0.35), (up + 0.8, 0.4), (10.4, 0.8), (met, 1.8), (20.0, 1.1))
        q.phase += 0.5 * i * ease(t, met - 0.2, met)
        q.eye = 0.0
        q.wake(up)
        q.glance((-0.5 * way, -0.8), (up + 0.3, (way, 0.0)))
        q.eye *= 1.0 - ease(t, met - 0.4, met - 0.05) + ease(t, met + 0.5, met + 1.0)
        if t > met:
            q.glance(polar((math.pi if i == 0 else 0.0) + 1.5 * (t - met), 1.0))
        q.size = 0.8 + 0.2 * hope + 1.1 * one
        q.waves = 0.8 + 0.4 * one
        q.rim = 1.0 - one
        q.beat(12.6, 13.4, 14.2, much=0.14)
    her.call(s, 4.6, 5.2, strength=0.8, reach=170.0)
    him.beat(6.6, 7.2, much=0.2)
    him.call(s, 8.2, 8.8, reach=170.0)
    her.beat(10.2, 10.8, much=0.2)
    for n in range(6):
        s.ring(t - met - 0.42 * n, (0.0, 0.0), (HIM, HER)[n % 2], 1.0, 130.0)
    him.call(s, 17.8)
    her.call(s, 17.8)
    s.beings = [him, her]
    s.cling = 1.0 + 3.0 * one
    return s


def birth(t, s):
    """Some of him and some of her."""
    out = 11.2  # when it comes loose
    close = lambda t: keys(t, (0.0, 15.0), (4.5, 5.0), (9.5, 5.0), (11.6, 5.0), (12.8, 21.0))
    def side(late):
        return lambda t: polar(late + total(t, (0.0, 1.4), (6.0, 1.0), (9.0, 0.0)), close(t))
    # Ends with him on the left and her on the right.
    turned = total(20.0, (0.0, 1.4), (6.0, 1.0), (9.0, 0.0))
    him, her = Being(t, HIM, side(math.pi - turned + 0.35)), Being(t, HER, side(-turned - 0.35))
    beats = (2.6, 4.2, 5.6, 6.8, 7.8, 8.6, 9.2, 9.7, 10.1, 10.5, 10.9)
    carrying = ease(t, 2.0, 6.0) - ease(t, out, out + 0.6)
    for i, q in enumerate((him, her)):
        q.pulse((HER, HIM)[i], 1.0, (0.0, 1.0), (3.0, -0.6), (10.0, -2.0), (out, -2.0), (out + 0.5, 1.0))
        q.phase += 0.5 * i * carrying
        q.size = 1.0 + 0.55 * carrying
        q.rim = 1.0 - carrying
        q.wobble = 0.06 + 0.12 * ease(t, 6.0, 10.0) * carrying
        q.beat(*beats, much=0.13)
        q.eye = 1.0 - ease(t, 2.4, 3.6) + ease(t, 12.6, 13.4)
        way = 1.0 - 2.0 * i
        q.look = (0.35 * way, 0.95)
    nest = (0.0, 30.0)
    hops = moves((0.0, 0.0), (8.6, out, nest), (18.2, 18.7, (-23.0, 14.0)), (18.9, 19.4, (23.0, 14.0)), (19.6, 20.1, (0.0, -28.0)), (20.3, 20.9, nest))
    kid = Being(t, CHILD, hops, 0.55 * ease(t, 7.6, 10.0))
    kid.tail = mix((0.0, 6.0), hops(t - 0.2), ease(t, out, out + 0.25)) if t < out + 0.25 else None
    kid.pinch = 0.8 * ease(t, 9.4, out) * (1.0 - ease(t, out, out + 0.25))
    kid.wobble = 0.2 - 0.12 * ease(t, 12.0, 14.0)
    kid.pulse(joy(CHILD), 0.7 * ease(t, out, out + 0.8), (out, 0.8), (16.0, 1.0), (19.0, 2.2))
    kid.eye = 0.0
    kid.wake(13.6, 1.3).glance((0.0, 1.0), (14.3, (-0.7, -0.8)), (15.0, (0.7, -0.8)), (15.7, (0.0, 1.0)))
    s.ring(t - out, nest, CHILD)
    s.ring(t - out - 0.3, nest, WARM, 0.7)
    kid.call(s, 16.2, strength=0.6, reach=60.0)
    him.call(s, 17.1)
    her.call(s, 17.1)
    s.beings = [him, her, kid]
    s.cling = 1.0 + 2.5 * carrying
    return s


def years(t, s):
    """Around and around the world, and every time a little slower. Then one of them is grown."""
    walked = lambda t: total(t, (0.0, 2.6), (3.0, 2.4), (11.0, 0.5), (12.5, 0.0))
    end = walked(20.0)
    old = ease(t, 3.0, 12.0)
    def train(late, last):
        # Ends with him and her side by side at the top.
        def path(t):
            return mix(polar(walked(t) - end + late, 45.0), last, ease(t, 11.2, 13.2))
        return path
    him, her = Being(t, HIM, train(0.95, (-10.5, 0.0))), Being(t, HER, train(0.0, (10.5, 0.0)))
    kid = Being(t, CHILD, moves((0.0, 0.0)), keys(t, (0.0, 0.5), (11.0, 0.95)))
    go = train(-0.95, (0.0, -34.0))
    kid.path = lambda t: mix(go(t), (8.0, -AWAY), ease(t, 16.6, 18.4))
    for i, q in enumerate((him, her)):
        q.size = 1.0 - 0.14 * old
        q.light = 1.0 - 0.25 * old
        q.pulse((HER, HIM)[i], 1.0, (0.0, 1.4), (12.0, 0.5))
        q.glance((0.0, -1.0))
        q.lead = 0.24
    kid.pulse(joy(CHILD), 0.7, (0.0, 1.8), (14.0, 1.0))
    kid.glance((0.0, 1.0), (16.0, (0.0, -1.0)))
    kid.call(s, 14.0, 14.6)
    him.call(s, 15.5, strength=0.8)
    her.call(s, 15.5, strength=0.8)
    s.beings = [him, her, kid]
    return s


def goodbye(t, s):
    """She says it one more time."""
    here = (10.5, 0.0)
    him, her = Being(t, HIM, still(-10.5, 0.0), 0.86), Being(t, HER, still(*here), 0.86)
    weak = ease(t, 1.5, 7.0)
    gone = 17.0
    him.light = 0.75 - 0.3 * ease(t, gone, gone + 3.0)
    him.pulse(mix(HER, SORROW, 0.0), 1.0, (0.0, 0.5), (6.0, 0.3), (gone, 0.0), (gone + 2.0, -0.35))
    her.light = 0.75 - 0.4 * weak + 0.4 * bump(t, 9.6, 1.2) - 0.1 * ease(t, 13.0, 15.5)
    her.pulse(HIM, 1.0 - 0.6 * ease(t, 11.0, 15.0), (0.0, 0.5), (7.0, 0.15), (15.0, 0.0))
    her.beat(0.8, 1.9, 3.3, 5.0, 7.0, 12.4, 15.2, much=0.14)
    # Two calls, no further than him. He answers.
    her.call(s, 9.2, 10.0, strength=0.6, reach=32.0)
    him.call(s, 11.2, 11.9, strength=0.7, reach=45.0)
    her.eye = keys(t, (2.0, 1.0), (5.5, 0.35), (8.0, 0.35), (8.8, 1.0), (13.6, 1.0), (15.4, 0.0))
    her.look = mix((-0.1, 1.0), (-0.55, 0.9), ease(t, 8.0, 9.0))
    him.look = mix((0.2, 1.0), (0.5, 0.95), ease(t, 8.0, 9.0))
    # She comes apart. One drop goes to him.
    apart = ease(t, gone, gone + 2.4)
    her.size *= math.sqrt(1.0 - apart)
    her.wobble += 0.2 * ease(t, gone - 1.0, gone + 1.0)
    dim = mix((0.0, 0.0, 0.0), HER, 0.9)
    scatter(t, s, here, dim, 15, gone, 0.15)
    late = ease(t, 19.6, 21.8)
    if 19.4 < t < 21.8:
        s.drop(mix(here, (-10.5, 0.0), late), 4.2 * ease(t, 19.4, 19.7), HER)
    him.beat(21.8, much=0.25)
    him.glance(him.look, (gone + 0.4, (0.9, 0.4)), (22.4, (0.9, -0.3)))
    if apart >= 1.0:
        her.light = her.eye = her.size = 0.0
    s.beings = [him, her]
    s.cling = 1.6
    return s


def grief(t, s):
    """He holds the place where she was."""
    here = (10.5, 0.0)
    him = Being(t, HIM, moves((-10.5, 0.0), (2.0, 4.6, here)), 0.8)
    holding = ease(t, 3.4, 5.6) - ease(t, 13.4, 15.0)
    him.size = 0.8 + 0.75 * holding
    him.hole = 11.0 * holding
    warm = ease(t, 13.0, 15.0)
    him.light = 0.45 + 0.25 * warm
    him.pulse(mix(SORROW, HER, warm), 1.0, (0.0, -0.35), (12.0, -0.25), (14.0, 0.4), (20.0, 0.7))
    him.eye = 0.8 - 0.8 * ease(t, 4.0, 5.4)
    him.glance((0.9, -0.3))
    # He calls her the way she called him. Nothing. Then he feels her, in there with him.
    him.beat(9.0, 9.7, much=0.08)
    s.ring(t - 9.0, here, HIM, 0.6, 120.0)
    s.ring(t - 9.7, here, HIM, 0.45, 100.0)
    weep(t, s, (24.0, 0.0), 5.4, 8.4)
    weep(t, s, (0.0, -8.0), 5.8, 8.8)
    him.beat(15.0, 15.8, 16.8, much=0.18)
    # Two calls, from past the edge of the world.
    for at in (17.0, 17.6):
        s.ring(t - at, (8.0, -88.0), CHILD)
        him.beat(at + 1.6, much=0.18)
    him.wake(18.6)
    him.light += 0.25 * ease(t, 18.6, 19.0)
    if t > 18.0:
        him.glance((0.0, -1.0))
    s.beings = [him]
    s.cling = 1.6
    return s


def onward(t, s):
    """What came together goes its own way again. And somebody calls."""
    top = (0.0, 0.0)
    him = Being(t, HIM, still(*top), 0.8)
    kid = Being(t, CHILD, moves((8.0, -AWAY), (0.5, 1.5, (20.0, -48.0)), (1.8, 2.7, (0.0, -25.0)), (5.2, 6.6, top), (16.4, 17.6, (0.0, -14.0))), 1.0)
    gone = 11.0
    hug = ease(t, 5.6, 7.0) - ease(t, 14.6, 16.2)
    him.light = 0.7 + 0.3 * ease(t, 6.6, 9.0)
    him.pulse(HER, 1.0, (0.0, 0.4), (7.0, 0.6), (gone, 0.3))
    him.glance((0.0, -1.0))
    him.eye = keys(t, (4.6, 1.0), (6.0, 0.0))
    apart = ease(t, gone, gone + 2.4)
    him.size *= math.sqrt(1.0 - apart)
    him.beat(7.6, 8.8, 10.2, much=0.14)
    if apart >= 1.0:
        him.light = him.eye = him.size = 0.0
    kid.call(s, 3.4, 4.0)
    him.call(s, 4.6, strength=0.6)
    kid.size *= 1.0 + 0.65 * hug
    kid.hole = 12.0 * hug
    low = ease(t, 12.0, 14.0) - ease(t, 24.2, 24.6)
    kid.light = 1.0 - 0.45 * low
    kid.pulse(mix(joy(CHILD), SORROW, low), 0.7 + 0.2 * low, (3.0, 1.0), (8.0, 0.4), (12.5, -0.35), (23.0, -0.3), (24.6, 1.4))
    kid.glance((0.0, 1.0), (17.4, (-0.8, 0.7)), (18.8, (0.8, 0.7)), (20.0, (0.0, 1.0)), (24.4, (0.0, 1.05)))
    kid.eye = 1.0 - ease(t, 5.4, 6.4) + 0.8 * ease(t, 16.6, 17.4)
    # He goes, and she's there. They leave together.
    for n, (color, lag) in enumerate(((HIM, 0.0), (HER, 0.35))):
        for i in range(10):
            age = t - gone - 0.18 * i - lag
            if age > 0.0:
                far = 24.0 * ease(age, 0.0, 1.0) + 3.0 * age + 0.75 * age * age
                turn = 0.628 * i + 0.314 * n + 0.75 * age
                s.drop(polar(turn, far), 3.6 * ease(age, 0.0, 0.4), color)
    # One call into the dark. And one back, in a color nobody has seen before.
    kid.call(s, 21.4, strength=0.8)
    for at in (22.8, 23.4):
        s.ring(t - at, (0.0, 88.0), STRANGER)
        kid.beat(at + 1.75, much=0.25)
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
    ('Friend', 20.5, 0, friend),
    ('Reunion', 20.0, 0, reunion),
    ('Birth', 22.0, 0, birth),
    ('Years', 19.5, 0, years),
    ('Goodbye', 24.5, 0, goodbye),
    ('Grief', 21.0, 0, grief),
    ('Onward', 27.0, 0, onward),
]
LENGTH = sum(seconds for _, seconds, _, _ in SCENES)


def film(t, only=None):
    """Everything on the dome at `t`. `only` plays one scene over and over, by its number."""
    if only is None:
        t %= LENGTH
        for _, seconds, turn, scene in SCENES:
            if t < seconds:
                break
            t -= seconds
    else:
        _, seconds, turn, scene = SCENES[only]
        t %= seconds
    stage = scene(t, Stage())
    stage.turn = turn
    stage.fade = ease(t, 0.0, 0.7) * (1.0 - ease(t, seconds - 0.8, seconds - 0.1))
    return stage


def onCook(scriptOp):
    t = scriptOp.inputs[0]['seconds'].eval()
    pars = parent.Creatures.par
    scene = pars.Scene.eval()
    if scene != me.fetch('scene', None, storeDefault=False):
        me.store('scene', scene)
        me.store('from', t)
    stage = film(t) if scene == 'All' else film(t - me.fetch('from', 0.0), [name for name, *_ in SCENES].index(scene))
    rows = stage.rows(View(pars.Size.eval(), stage.turn))
    scriptOp.clear()
    scriptOp.numSamples = len(rows)
    for i, name in enumerate('xyzw'):
        scriptOp.appendChan(name).vals = [row[i] for row in rows]
