# Script POP callbacks: turns the Glome Mapper's configuration into points.
#
# One point per LED, in wire order, and one line strip per panel, so the DMX Fixture POP treats each panel
# as a fixture. Each point has:
#   P          where the LED really is, on its flat panel
#   direction  the same LED at distance 1 from the centre of the dome, for sampling the sphere
#   spacing    angle to its nearest neighbour, in radians
#   on         0 if the panel is switched off
#   broken     1 for each of red, green and blue that doesn't work
#
# The mapper's Z is up and its front is -Y. Here Y is up and the front is -Z; see sphere.glsl.

import json

import numpy as np

COLORS = ['red', 'green', 'blue']
UNIVERSES_PER_OUTPUT = 6  # Glome Sender expects 16-bit colors in groups of six


def host():
    """Address of the PixLite."""
    return json.loads(op('config').text)['host']


def dome_center(panels):
    """The point closest to every panel's axis, as in mapper/lib/geometry.mjs."""
    m, v = np.zeros((3, 3)), np.zeros(3)
    for p in panels:
        c = p.mean(axis=0)
        normal = np.linalg.svd(p - c, full_matrices=False)[2][2]
        off_axis = np.eye(3) - np.outer(normal, normal)
        m += off_axis
        v += off_axis @ c
    return np.linalg.solve(m, v)


def nearest_neighbour(directions):
    """Angle from each LED to the one closest to it."""
    cosines = np.einsum('ik,jk->ij', directions, directions)
    np.fill_diagonal(cosines, -1)
    return np.arccos(np.clip(cosines.max(axis=1), -1, 1))


def onCook(scriptOp):
    config = json.loads(op('config').text)
    # Pixels has one list per output, lowest output first.
    entries = sorted(config['mapping'], key=lambda e: e['output'])
    panels = [np.array([[p['x'], p['y'], p['z']] for p in pixels]) for pixels in config['Pixels']]
    if len(panels) != len(entries):
        raise ValueError(f'{len(entries)} panels are mapped but {len(panels)} have pixels')
    center = dome_center(panels)

    data = scriptPOP.createGeometryStagingData()
    data.createPointAttrib('P', numComps=3)
    data.createPointAttrib('direction', numComps=3)
    data.createPointAttrib('spacing')
    data.createPointAttrib('on')
    data.createPointAttrib('broken', numComps=3)
    data.createPrimAttrib('DMXFixtureUniverse', type=AttribDataType.UINT32)
    first = 0
    for entry, points in zip(entries, panels):
        x, y, z = (points - center).T
        points = np.column_stack([-x, z, y])
        directions = points / np.linalg.norm(points, axis=1, keepdims=True)
        data.appendPointAttribValues('P', [tuple(p) for p in points.tolist()])
        data.appendPointAttribValues('direction', [tuple(d) for d in directions.tolist()])
        data.appendPointAttribValues('spacing', nearest_neighbour(directions).tolist())
        data.appendPointAttribValues('on', [float(entry['on'])] * len(points))
        broken = np.zeros((len(points), 3))
        for b in config.get('broken', []):
            if b['panel'] == entry['panel']:
                broken[b['led'] - 1] = [c in b['colors'] for c in COLORS]
        data.appendPointAttribValues('broken', [tuple(b) for b in broken.tolist()])
        data.appendPrimLineStrip(tuple(range(first, first + len(points))))
        data.appendPrimAttribValue('DMXFixtureUniverse', (entry['output'] - 1) * UNIVERSES_PER_OUTPUT)
        first += len(points)
    scriptOp.buildGeometry(data)


def onGetCookLevel(scriptOp):
    return CookLevel.AUTOMATIC
