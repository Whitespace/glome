# Script POP callbacks: turns the Glome Mapper's configuration into points.
#
# One point per LED, in wire order, measured from the centre of the dome with Z up.
# One line strip per panel, so the DMX Fixture POP treats each panel as a fixture.

import json

import numpy as np

UNIVERSES_PER_OUTPUT = 3  # each PixLite output starts on a new group of three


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


def host():
    """Address of the PixLite."""
    return json.loads(op('config').text)['host']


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
    data.createPointAttrib('on')
    data.createPrimAttrib('DMXFixtureUniverse', type=AttribDataType.UINT32)
    first = 0
    for entry, points in zip(entries, panels):
        data.appendPointAttribValues('P', [tuple(p) for p in (points - center).tolist()])
        data.appendPointAttribValues('on', [float(entry['on'])] * len(points))
        data.appendPrimLineStrip(tuple(range(first, first + len(points))))
        data.appendPrimAttribValue('DMXFixtureUniverse', (entry['output'] - 1) * UNIVERSES_PER_OUTPUT)
        first += len(points)
    scriptOp.buildGeometry(data)


def onGetCookLevel(scriptOp):
    return CookLevel.AUTOMATIC
