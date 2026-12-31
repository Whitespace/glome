"""Listens to what this Mac is playing, or to a microphone, and turns it into channels that patterns can use.

    level, bass, mids, highs    how loud it is right now, 0 to 1
    beat                        jumps to 1 on every beat, then falls back to 0
    beats                       counts the beats. Loops at 1024.
    spectrum                    loudness of 48 notes from low to high, 0 to 1. This one has 48 samples.
    speakers                    loudness of each speaker, 0 to 1, in the first 12 of its 48 samples: left, right, center,
                                subwoofer, left side, right side, left back, right back, and then overhead: left front,
                                right front, left back, right back. Most music only has left and right.
    wait                        how many seconds the dome waits, so it matches speakers that play late
    surround                    1 when this Mac plays to something with more than two channels, or else 0

In a pattern, use them like this: op('../../sound/null_sound')['bass']

Everything adjusts itself to the volume of the music. Each note is compared with the loudest it has been lately, so quiet
songs move as much as loud ones, and a speaker with little bass still has bass. The channel called speakers adjusts much
more slowly, so it shows how loud the sound really is.

What this Mac is playing comes from Glome Listener, a small app in ../listener. It is started when it's needed and quits by
itself.
"""

import os
import socket
import subprocess
from collections import deque
from types import SimpleNamespace

import numpy as np

BANDS = 48
LOWEST, HIGHEST = 45.0, 12000.0  # Hz
WINDOW = 2048                    # samples in each measurement, about 1/23 of a second
RANGE = 22.0                     # dB from still to full
FORGET = 4.0                     # dB per second: how fast it gets used to quieter music
BASS, MIDS = 160.0, 2000.0       # Hz where bass and mids end
SUDDEN = 6.0                     # dB: how much a beat lifts the low notes, at least
SHORTEST = 0.22                  # seconds between two beats, at least

REMEMBER = 5.0                   # seconds of sound to keep, so it can wait for slow speakers
SPEAKERS = 12                    # at most
SPEAKER_FORGET = 0.2             # dB per second: how fast the speakers get used to quieter music. Slow, so quiet parts look quiet.
OWN_DELAY = 0.07                 # seconds from hearing something to showing it on the dome
MAC = 'mac'                      # the Source that is this Mac's own sound
APP = os.path.join(os.path.dirname(project.folder), 'listener', 'Glome Listener.app')

EDGES = np.geomspace(LOWEST, HIGHEST, BANDS + 1)
CENTERS = np.sqrt(EDGES[1:] * EDGES[:-1])


class Listener:
	def __init__(self, rate):
		self.rate = rate
		self.recent = np.zeros(WINDOW + int(REMEMBER * rate))
		self.shape = np.hanning(WINDOW)
		# How much each frequency counts toward each note. Low notes are narrower than one measurement, so they blend two.
		hz = np.fft.rfftfreq(WINDOW, 1 / rate)
		width = np.maximum(np.diff(EDGES), rate / WINDOW)
		self.notes = np.clip(1 - np.abs(hz[None] - CENTERS[:, None]) / width[:, None], 0, None)
		self.notes /= self.notes.sum(1, keepdims=True)
		self.peaks = np.full(BANDS, -200.0)
		self.spectrum = np.zeros(BANDS)
		self.before = None
		self.rises = np.zeros(90)  # the last second and a half
		self.since, self.beat, self.beats = 1.0, 0.0, 0
		self.heard = 0             # samples so far
		self.powers = deque()      # how loud each speaker was, and when: (heard, power of each)
		self.speakers = np.zeros(SPEAKERS)
		self.loudest = -20.0       # dB, a normal song

	def hear(self, samples, seconds, sensitivity, smoothness, quiet, delay=0.0):
		"""Samples has a row for each speaker."""
		self.hear_speakers(samples, seconds, smoothness, quiet, delay)
		samples = samples.sum(0) / 2
		self.recent = np.concatenate([self.recent[len(samples):], samples[-len(self.recent):]])
		end = len(self.recent) - int(np.clip(delay, 0, REMEMBER) * self.rate)
		power = np.abs(np.fft.rfft(self.recent[end - WINDOW:end] * self.shape) / (WINDOW / 4)) ** 2
		# Music gets weaker toward the high notes, about 4 dB for every octave. Even it out.
		with np.errstate(all='ignore'):  # numpy warns about nothing here on Macs
			heard = self.notes @ power
		loud = 10 * np.log10(heard + 1e-14) + 4 * np.log2(CENTERS / 1000)

		# Notes near the loudest lately are full, and anything below Quiet stays still.
		self.peaks = np.maximum(self.peaks - FORGET * seconds, loud)
		self.peaks = np.maximum(self.peaks, max(self.peaks.max() - 32, quiet))
		now = np.clip(1 + (loud - self.peaks) / RANGE, 0, 1) ** 1.3 * sensitivity
		now = np.minimum(now, 1)
		# Jump up at once, and fall back slowly.
		fall = np.exp(-seconds / max(smoothness, 1e-3))
		self.spectrum = np.maximum(now, self.spectrum * fall)

		self.find_beat(loud, seconds, quiet)

	def hear_speakers(self, samples, seconds, smoothness, quiet, delay):
		if samples.shape[1]:
			self.heard += samples.shape[1]
			power = np.zeros(SPEAKERS)
			power[:len(samples)] = (samples[:SPEAKERS] ** 2).mean(1)
			self.powers.append((self.heard, power))
		# The newest one that is old enough. Forget the ones before it.
		until = self.heard - delay * self.rate
		while len(self.powers) > 1 and self.powers[1][0] <= until:
			self.powers.popleft()
		while self.powers and self.powers[0][0] < self.heard - (REMEMBER + 1) * self.rate:
			self.powers.popleft()
		power = self.powers[0][1] if self.powers and self.powers[0][0] <= until else np.zeros(SPEAKERS)
		loud = 10 * np.log10(power + 1e-14)
		self.loudest = max(self.loudest - SPEAKER_FORGET * seconds, loud.max(), quiet)
		# The area of a circle this wide follows the strength of the sound.
		now = np.where(loud > quiet, 10 ** ((loud - self.loudest) / 40), 0)
		self.speakers = np.maximum(now, self.speakers * np.exp(-seconds / max(smoothness, 1e-3)))

	def find_beat(self, loud, seconds, quiet):
		"""A beat is when the low notes get louder much more suddenly than they have been lately."""
		low = np.maximum(loud[CENTERS < BASS], quiet)
		change = np.zeros(1) if self.before is None else low - self.before
		# Steady noise wobbles up in one note and down in another. A drum lifts most of them at once.
		rise = min(np.maximum(change, 0).mean(), 1.5 * max(change.mean(), 0))
		# Compare with a slightly older moment, since a drum takes a few frames to reach full loudness.
		self.before = low if self.before is None else self.before + (low - self.before) * (1 - np.exp(-seconds / 0.04))
		self.since += seconds
		self.beat *= np.exp(-seconds / 0.15)
		if self.since > SHORTEST and rise > SUDDEN and rise > self.rises.mean() + 1.8 * self.rises.std():
			self.since, self.beat, self.beats = 0.0, 1.0, (self.beats + 1) % 1024
		self.rises = np.append(self.rises[1:], rise)

	def channels(self):
		low, high = CENTERS < BASS, CENTERS > MIDS
		s = self.spectrum
		speakers = np.zeros(BANDS)
		speakers[:SPEAKERS] = self.speakers
		channels = {'level': s.mean(), 'bass': s[low].mean(), 'mids': s[~low & ~high].mean(), 'highs': s[high].mean(),
			'beat': self.beat, 'beats': self.beats, 'spectrum': s,
			'speakers': speakers}
		# Fading values get so close to 0 that TouchDesigner turns them into infinity.
		return {name: np.where(np.abs(value) < 1e-6, 0.0, value) for name, value in channels.items()}


class Mac:
	"""What this Mac is playing, as Glome Listener sends it."""

	def __init__(self):
		self.connection = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
		self.connection.bind(('127.0.0.1', 0))
		self.connection.setblocking(False)
		self.connection.setsockopt(socket.SOL_SOCKET, socket.SO_RCVBUF, 1 << 20)
		self.rate = 48000.0
		self.late = 0.0  # seconds from now until the speakers play this
		self.cable = False  # whether it comes out of the headphone jack, because the Mac plays to BlackHole
		self.hello, self.silence = 1.0, 2.0  # seconds since the last hello, and since any sound arrived

	def read(self, seconds):
		self.hello += seconds
		self.silence += seconds
		if self.hello > 1:
			self.hello = 0.0
			self.connection.sendto(b'hello', ('127.0.0.1', 4681))
		if self.silence > 3:
			self.silence = 0.0
			subprocess.Popen(['open', '-g', APP])
		parts = []
		while True:
			try:
				message = np.frombuffer(self.connection.recv(65536), 'float32')
			except BlockingIOError:
				break
			except ConnectionRefusedError:  # it isn't running yet
				continue
			self.rate, self.late, self.silence = float(message[0]), float(message[1]), 0.0
			if len(message) > 3:
				self.cable = message[2] > 2
				parts.append(message[3:].reshape(-1, int(message[2])).T)
		# Two kinds can only arrive together at the moment the speakers change. Keep the newer kind.
		parts = [part for part in parts if len(part) == len(parts[-1])]
		return np.concatenate(parts, 1) if parts else np.zeros((1, 0))


def sources():
	"""For the Source menu."""
	devices = op('audio_in').par.device
	return SimpleNamespace(menuNames=[MAC] + list(devices.menuNames), menuLabels=['This Mac'] + list(devices.menuLabels))


listener = None
mac = None


def onCook(scriptOp):
	global listener, mac
	settings = parent.Sound.par
	seconds = absTime.stepSeconds
	if settings.Source.eval() == MAC:
		mac = mac or Mac()
		samples, rate = mac.read(seconds), mac.rate
		wait = max(mac.late + (settings.Linein.eval() if mac.cable else 0) - OWN_DELAY, 0)
	else:
		mac = None
		sound = scriptOp.inputs[0]
		samples, rate = sound.numpyArray(), sound.rate
		if len(samples) == 1:
			samples = np.repeat(samples, 2, 0)
		wait = 0.0
	if listener is None or listener.rate != rate:
		listener = Listener(rate)
	listener.hear(samples, seconds, settings.Sensitivity.eval(), settings.Smoothness.eval(), settings.Quiet.eval(),
		wait + settings.Delay.eval())
	channels = listener.channels()
	channels['wait'] = max(wait + settings.Delay.eval(), 0)
	channels['surround'] = float(mac is not None and mac.cable)

	scriptOp.clear()
	scriptOp.isTimeSlice = False
	scriptOp.numSamples = BANDS
	for name, value in channels.items():
		scriptOp.appendChan(name).vals = np.broadcast_to(value, BANDS).astype(float).tolist()
