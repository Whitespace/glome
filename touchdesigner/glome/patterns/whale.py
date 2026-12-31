"""A whale that sings while it swims over the dome, from the left to the right.

There is one position, and both the sound and the light come from it. script_song places the song between the 12 speakers of
Dolby Atmos 7.1.4 and plays it on whatever this Mac plays to. When that has only two channels, it's mixed to left and right.
script_light says where the whale should be seen: where it was when the sound that is heard now was made.

The position is an angle along a line over the top of the dome: -90 is the left horizon, 0 the top and 90 the right horizon.
"""

import math
import wave
from collections import deque

import numpy as np

AWAY = 112.0      # where it starts and ends, out of sight below the horizon
OUTPUT = 0.165    # seconds from making a sound to hearing it back in ../../sound
REMEMBER = 12.0   # seconds of positions to keep
LOUDEST = 0.5     # nothing gets louder than this, whatever goes wrong
FOCUS = 8.0       # how strongly the nearest speakers win over the others

# Where the speakers are, the same as in speakers.glsl. +X is left, +Y up and +Z the front. The subwoofer has no place.
SPEAKERS = np.array([
	(0.573, 0.577, 0.582), (-0.582, 0.577, 0.573), (-0.004, 0.851, 0.526), (0.0, 0.0, 0.0),
	(0.851, 0.526, 0.007), (-0.851, 0.526, -0.007), (0.582, 0.577, -0.573), (-0.573, 0.577, -0.582),
	(0.357, 0.920, 0.170), (-0.357, 0.920, 0.170), (0.357, 0.920, -0.170), (-0.357, 0.920, -0.170)])
NAMES = 'left right center sub leftside rightside leftback rightback topleft topright topleftback toprightback'.split()


def load():
	with wave.open(project.folder + '/sounds/whale.wav') as file:
		return np.frombuffer(file.readframes(file.getnframes()), '<i2').astype('float32') / 32768, file.getframerate()


song, RATE = load()
STEP = RATE // 100
loudness = np.sqrt((song[:len(song) // STEP * STEP].reshape(-1, STEP) ** 2).mean(1))
loudness = np.convolve(np.r_[loudness[-6:], loudness, loudness[:6]], np.ones(13) / 13, 'valid')
loudness = np.minimum(loudness / np.percentile(loudness, 97), 1)

played = 0              # samples of the song so far
passed = 0.0            # of this crossing and the rest after it, 0 to 1
gains = np.zeros(12)
past = deque()          # (seconds since the start, angle, loudness)


def place(angle):
	"""How much of the sound each speaker gets. Together they are always equally strong."""
	turn = math.radians(angle)
	near = np.exp(FOCUS * (SPEAKERS @ (-math.sin(turn), math.cos(turn), 0.0) - 1))
	near[3] = 0.0
	# It fades in and out below the horizon.
	x = min(max((AWAY - abs(angle)) / 45, 0.0), 1.0)
	return np.sqrt(near / near.sum()) * x * x * (3 - 2 * x)


def stereo(gains):
	"""What Glome Listener does for the headphone jack."""
	left = gains[0] + 0.707 * (gains[2] + gains[4::2].sum())
	right = gains[1] + 0.707 * (gains[2] + gains[5::2].sum())
	return np.r_[left, right, np.zeros(10)]


def onCook(scriptOp):
	if scriptOp.name == 'script_song':
		sing(scriptOp)
	else:
		shine(scriptOp)


def sing(scriptOp):
	global played, passed, gains
	clock = scriptOp.inputs[0]
	count = clock.numSamples
	whale = parent.Whale.par
	surround = op('../../sound/null_sound')['surround'].eval() > 0.5

	crossing = whale.Crossing.eval()
	passed = (passed + count / RATE / (crossing + whale.Rest.eval())) % 1
	angle = AWAY * min(2 * passed * (crossing + whale.Rest.eval()) / crossing - 1, 1)
	sound = np.take(song, np.arange(played, played + count), mode='wrap')
	loud = loudness[played // STEP % len(loudness)]
	played += count
	past.append((played / RATE, angle, loud))
	while past[0][0] < played / RATE - REMEMBER:
		past.popleft()

	before = gains
	gains = place(angle) * min(whale.Volume.eval(), 1)
	if not surround:
		gains = stereo(gains)
	fade = np.linspace(0, 1, count, dtype='float32')
	# This is the only way to get the length and rate of the sound right. If anything here fails, TouchDesigner plays the
	# clock instead without a word, so the clock has to stay silent.
	scriptOp.copy(clock)
	for i in range(12):
		channel = scriptOp[0] if i == 0 else scriptOp.appendChan(NAMES[i])
		channel.vals = np.clip(sound * (before[i] + (gains[i] - before[i]) * fade), -LOUDEST, LOUDEST).tolist()


def shine(scriptOp):
	late = OUTPUT + op('../../sound/null_sound')['wait'].eval()
	moment = played / RATE - late
	angle, loud = -AWAY, 0.0
	for (a, *old), (b, *new) in zip(past, list(past)[1:]):
		if a <= moment < b:
			part = (moment - a) / (b - a)
			# Between two crossings it jumps back to the left.
			angle, loud = new if new[0] < old[0] else [x + (y - x) * part for x, y in zip(old, new)]
			break
	scriptOp.clear()
	scriptOp.isTimeSlice = False
	scriptOp.numSamples = 1
	for name, value in (('angle', angle), ('loud', loud)):
		scriptOp.appendChan(name)[0] = float(value)
