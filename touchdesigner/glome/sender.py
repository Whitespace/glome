"""Execute DAT: runs Glome Sender while the dome is on, and tells it where the PixLite is and how to dither.

Glome Sender is a small program in ../sender. It takes 16-bit colors from the DMX Out POP next to this and sends them to
the PixLite. It quits by itself when this stops talking to it.
"""

import os
import socket
import subprocess

PROGRAM = os.path.join(os.path.dirname(project.folder), 'sender', 'glome-sender')
HERE = ('127.0.0.1', 4682)
EVERY = 0.25    # seconds between two messages
PATIENCE = 2.0  # seconds without an answer before starting it

connection = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
connection.setblocking(False)
since, silence = EVERY, PATIENCE
starting = True  # it has no picture yet
sent = 0        # frames sent to the PixLite in the last second


def onFrameStart(frame):
	global since, silence, starting, sent
	glome = parent.Glome
	if not glome.par.Active:
		silence, starting = PATIENCE, True
		return
	since += absTime.stepSeconds
	silence += absTime.stepSeconds
	if since < EVERY:
		return
	since = 0.0
	try:
		while True:
			sent = int(connection.recv(64))
			silence = 0.0
			if starting:  # still pictures are only sent once
				starting = False
				op('dmxout_pixlite').cook(force=True)
	except OSError:  # nothing more to read, or it isn't running
		pass
	if silence > PATIENCE:
		silence, starting = 0.0, True
		if not os.path.exists(PROGRAM):
			raise FileNotFoundError('Glome Sender is missing. Run "mise run sender" to build it.')
		subprocess.Popen([PROGRAM])
	host = op('script_leds_callbacks').module.host()
	settings = f'{host} {glome.par.Refreshrate.eval()} {glome.par.Slowestblink.eval()}'
	try:
		connection.sendto(settings.encode(), HERE)
	except OSError:
		pass
