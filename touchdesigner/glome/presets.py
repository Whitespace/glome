# Named settings for each pattern, kept in presets.json:
#
#   {pattern: {preset: {parameter: value}}}
#
# This is the text of presets in /project1/patterns. parexec_presets watches the parameters there and calls it. It can't hold
# this itself: the Preset menu needs names() while the project opens, and that stops parexec_presets from ever starting.
# Each pattern remembers which preset it is on, so going back to one doesn't touch its sliders.

import json
import os

DEFAULT = 'default'


def path():
	return os.path.join(project.folder, 'presets.json')


def read():
	if not os.path.exists(path()):
		return {}
	with open(path()) as file:
		return json.load(file)


def write(presets):
	# Written to the side first, so a crash can't leave half a file.
	with open(path() + '.tmp', 'w') as file:
		json.dump(presets, file, indent=2, sort_keys=True)
		file.write('\n')
	os.replace(path() + '.tmp', path())


def names(pattern):
	"""The presets of a pattern, with the default first."""
	return sorted(read().get(pattern.name, {}), key=lambda name: (name != DEFAULT, name.lower()))


def settings(pattern):
	"""The parameters that a preset holds: not the buttons, nor anything driven by an expression."""
	return [par for par in pattern.customPars
		if not par.isPulse and not par.isMomentary and par.style != 'Header' and par.mode == ParMode.CONSTANT]


def save(pattern, name):
	presets = read()
	presets.setdefault(pattern.name, {})[name] = {
		par.name: round(par.eval(), 6) if par.isFloat else par.eval() for par in settings(pattern)}
	write(presets)
	pattern.store('preset', name)


def load(pattern, name):
	values = read()[pattern.name][name]
	for par in settings(pattern):
		value = values.get(par.name)
		if value is not None and not (par.style == 'Menu' and value not in par.menuNames):
			par.val = value
	pattern.store('preset', name)


def delete(pattern, name):
	presets = read()
	del presets[pattern.name][name]
	write(presets)


def show(patterns, pattern):
	"""Names the preset a pattern is on, without loading it."""
	existing = names(pattern)
	if DEFAULT not in existing:
		save(pattern, DEFAULT)
	elif pattern.fetch('preset', DEFAULT, search=False) not in existing:
		pattern.store('preset', DEFAULT)
	patterns.par.Preset = pattern.fetch('preset', DEFAULT, search=False)


def onValueChange(par, prev):
	patterns = par.owner
	pattern = patterns.op(patterns.par.Pattern.eval())
	if par.name == 'Pattern':
		show(patterns, pattern)
	elif par.name == 'Preset':
		# A name that doesn't exist yet is one being typed for Save.
		name = par.eval().strip()
		if name != pattern.fetch('preset', DEFAULT, search=False) and name in names(pattern):
			load(pattern, name)


def onPulse(par):
	patterns = par.owner
	pattern = patterns.op(patterns.par.Pattern.eval())
	name = patterns.par.Preset.eval().strip()
	if par.name == 'Savepreset' and name:
		save(pattern, name)
		patterns.par.Preset = name
	elif par.name == 'Loadpreset' and name in names(pattern):
		load(pattern, name)
	elif par.name == 'Deletepreset' and name != DEFAULT and name in names(pattern):
		delete(pattern, name)
		load(pattern, DEFAULT)
		patterns.par.Preset = DEFAULT
