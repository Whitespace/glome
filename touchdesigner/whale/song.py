"""Makes the whale's song, glome/sounds/whale.wav. Run `mise run whale` after changing it.

Every call is a voice that glides from pitch to pitch, with harmonics that grow and fade, like a humpback's. The echo is the
sea: long, and darker the longer it lasts. It ends in silence and starts again without a click.
"""

import wave

import numpy as np

RATE = 48000
SECONDS = 40.0
random = np.random.default_rng(7)

# start, seconds, loudness, pitches in Hz from beginning to end, roughness
CALLS = [
    (0.5, 3.2, 0.9, (130, 175, 165, 240, 210), 0.15),   # a long moan that rises
    (4.4, 2.0, 0.8, (420, 520, 760, 640), 0.0),         # a question
    (7.0, 3.6, 1.0, (95, 110, 105, 80, 70), 0.5),       # a groan, deep down
    (11.2, 1.1, 0.6, (600, 980), 0.0),                  # two chirps
    (12.6, 1.3, 0.65, (560, 1100, 900), 0.0),
    (14.8, 4.2, 1.0, (180, 260, 250, 390, 300, 220), 0.1),  # the long one
    (20.0, 2.4, 0.9, (120, 90, 140, 85), 0.6),
    (23.2, 1.8, 0.75, (700, 540, 820, 500), 0.0),
    (25.8, 4.0, 1.0, (150, 210, 330, 310, 200), 0.15),
    (30.6, 1.0, 0.6, (650, 1050), 0.0),
    (32.0, 3.4, 0.9, (240, 190, 130, 90), 0.3),         # goodbye
]


def curve(points, count):
    """Smooth through all the points."""
    x = np.linspace(0, len(points) - 1, count)
    i = np.minimum(x.astype(int), len(points) - 2)
    part = x - i
    part = part * part * (3 - 2 * part)
    points = np.asarray(points, float)
    return points[i] * (1 - part) + points[i + 1] * part


def call(seconds, loudness, pitches, roughness):
    count = int(seconds * RATE)
    t = np.arange(count) / RATE
    pitch = np.exp(curve(np.log(pitches), count))
    pitch *= 1 + 0.012 * np.sin(2 * np.pi * (4.6 * t + 0.4 * np.sin(2 * np.pi * 0.7 * t))) * np.minimum(t / 0.6, 1)
    turns = np.cumsum(pitch) / RATE
    mouth = curve(random.uniform(500, 1500, 5), count)  # which harmonics are loudest moves around
    voice = np.zeros(count)
    for n in range(1, 13):
        hz = n * pitch
        strength = n ** -1.1 * (0.35 + np.exp(-((hz - mouth) / 450) ** 2)) / (1 + (hz / 4000) ** 4)
        voice += strength * np.sin(2 * np.pi * n * turns + random.uniform(0, 6.28))
    # Rough calls flutter, like a purr.
    voice *= 1 - roughness * 0.5 * (1 + np.sin(2 * np.pi * np.cumsum(curve((17, 26, 21), count)) / RATE))
    ends = np.minimum(1, np.minimum(t / 0.25, (seconds - t) / 0.6))
    swell = np.sin(np.pi * np.clip(t / seconds, 0, 1)) ** 0.5
    voice *= np.sin(ends * np.pi / 2) ** 2 * swell
    return loudness * voice / np.abs(voice).max()


def sea(dry):
    """An echo made of noise that dies away, the high notes first. It goes around the end, so the song can repeat."""
    t = np.arange(int(5 * RATE)) / RATE
    echo = np.zeros(len(t))
    hz = np.fft.rfftfreq(len(t), 1 / RATE)
    for low, high, fade in ((40, 400, 1.3), (400, 1200, 0.9), (1200, 5000, 0.45)):
        noise = np.fft.irfft(np.fft.rfft(random.normal(size=len(t))) * ((hz >= low) & (hz < high)), len(t))
        echo += noise * np.exp(-t / fade)
    echo *= np.minimum(t / 0.03, 1)
    echo /= np.sqrt((echo ** 2).sum())
    return np.fft.irfft(np.fft.rfft(dry) * np.fft.rfft(echo, len(dry)), len(dry))


song = np.zeros(int(SECONDS * RATE))
for start, seconds, *rest in CALLS:
    sound = call(seconds, *rest)
    i = int(start * RATE)
    song[i:i + len(sound)] += sound
song = song + 0.8 * sea(song)
song *= 0.7 / np.abs(song).max()

with wave.open('../glome/sounds/whale.wav', 'wb') as file:
    file.setnchannels(1)
    file.setsampwidth(2)
    file.setframerate(RATE)
    file.writeframes((song * 32767).astype('<i2').tobytes())
print(f'{SECONDS:.0f} seconds, average {20 * np.log10(np.sqrt((song ** 2).mean())):.1f} dB')
