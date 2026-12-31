// Sends TouchDesigner's colors to the PixLite, with smoother fades than 8 bits allow.
//
// An LED only takes whole numbers from 0 to 255, and 1 is already plainly visible. TouchDesigner sends 16-bit colors here.
// This program shows the in-between ones by switching quickly between the two nearest whole numbers. It also sends more
// often than TouchDesigner draws, blending from each of its frames to the next. Both ideas come from Fadecandy, by Micah
// Elizabeth Scott.
//
// Fadecandy refreshed about 400 times a second. The Glome can't: a WS2801 at 1 MHz takes 24 microseconds per LED, so a panel
// of 468 takes 11.7 ms, about 85 times a second. That is slow enough to see an LED blink if it is only lit once in a while.
// So there are only as many steps between two whole numbers as fit in the slowest blink allowed, and neighbours take those
// steps, and blink, at different moments.
//
// Everything arrives on port 4682, and only from this Mac:
//   Art-Net     16-bit colors, high byte first, six universes for each PixLite output, then an ArtSync
//   settings    text, once in a while: "address rate slowest", such as "192.168.133.7 80 20". The answer is how many frames
//               were sent in the last second.
//
// TouchDesigner sends no colors while they stay the same, so the last ones stay on. When the settings stop, the dome fades to
// black, and then this program quits.

#include <arpa/inet.h>
#include <mach/mach.h>
#include <mach/mach_time.h>
#include <mach/thread_policy.h>
#include <math.h>
#include <pthread.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

enum {
	PORT = 4682,
	ARTNET = 6454,
	OUTPUTS = 16,
	WIDE = 6,       // universes in, for each output
	NARROW = 3,     // universes out, for each output
	UNIVERSE = 510, // channels in each
	CHANNELS = NARROW * UNIVERSE,
	HEADER = 18,
};

const double PATIENCE = 10;  // seconds without settings before quitting
const double STALL = 1;      // seconds without settings before fading out
const double FADE = 1;       // seconds
const double LONGEST = 0.1;  // seconds to blend between two frames, at most
const double QUIET = 0.005;   // seconds after which a frame is complete, even without an ArtSync
const float FAINT = 0.2;     // colors weaker than this, next to the strongest one, aren't missed

typedef float Colors[OUTPUTS][CHANNELS]; // 0 to 255

static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
static Colors arriving, from, to;
static bool used[OUTPUTS];
static bool unfinished;
static double heard, arrived = -1e9, interval = 1.0 / 60, settled;
static struct sockaddr_in pixlite;
static double rate = 80, slowest = 20;
static int sentLastSecond;

static double now(void) {
	return clock_gettime_nsec_np(CLOCK_UPTIME_RAW) / 1e9;
}

static float progress(double time) {
	return fmin(1, (time - arrived) / interval);
}

// All of a frame is here. Start from what the dome shows now, so an early or late frame doesn't make it jump.
static void finishFrame(double time) {
	unfinished = false;
	float done = progress(time);
	for (int o = 0; o < OUTPUTS; o++)
		for (int c = 0; c < CHANNELS; c++)
			from[o][c] += (to[o][c] - from[o][c]) * done;
	memcpy(to, arriving, sizeof to);
	double since = time - arrived;
	if (since < LONGEST)
		interval += (since - interval) * 0.1;
	arrived = time;
}

static void receive(const uint8_t *message, ssize_t size, double time) {
	int kind = message[8] | message[9] << 8;
	if (kind == 0x5200)
		finishFrame(time);
	if (kind != 0x5000 || size < HEADER)
		return;
	int universe = message[14] | message[15] << 8, output = universe / WIDE, first = universe % WIDE * UNIVERSE / 2;
	int count = (message[16] << 8 | message[17]) / 2;
	if (output >= OUTPUTS)
		return;
	used[output] = unfinished = true;
	heard = time;
	for (int i = 0; i < count && i < UNIVERSE / 2 && HEADER + 2 * i + 1 < size; i++)
		arriving[output][first + i] = (message[HEADER + 2 * i] << 8 | message[HEADER + 2 * i + 1]) / 257.0f;
}

static void *listen_(void *connection) {
	int in = *(int *)connection;
	uint8_t message[2048];
	while (true) {
		struct sockaddr_in sender;
		socklen_t length = sizeof sender;
		ssize_t size = recvfrom(in, message, sizeof message - 1, 0, (struct sockaddr *)&sender, &length);
		if (size <= 0)
			continue;
		double time = now();
		pthread_mutex_lock(&lock);
		if (size >= 10 && !memcmp(message, "Art-Net", 8)) {
			receive(message, size, time);
		} else {
			char address[64];
			double newRate, newSlowest;
			struct in_addr parsed;
			message[size] = 0;
			if (sscanf((char *)message, "%63s %lf %lf", address, &newRate, &newSlowest) == 3 && inet_aton(address, &parsed)
				&& newRate >= 1 && newSlowest > 0) {
				pixlite.sin_addr = parsed;
				rate = newRate;
				slowest = newSlowest;
				settled = time;
				char answer[16];
				int written = snprintf(answer, sizeof answer, "%d", sentLastSecond);
				sendto(in, answer, written, 0, (struct sockaddr *)&sender, length);
			}
		}
		pthread_mutex_unlock(&lock);
	}
	return NULL;
}

static float fraction(double x) {
	return x - floor(x);
}

// Turns one LED's color into whole numbers. `parts` is how many steps there are between two of them, `owed` what each color
// has built up toward its next whole number, and `offset` when this LED takes its steps, 0 to 1.
static void dither(const float *color, int *owed, float offset, int parts, uint8_t *out) {
	float strongest = fmaxf(color[0], fmaxf(color[1], color[2]));
	int steps[3];
	bool black = false;
	for (int c = 0; c < 3; c++) {
		steps[c] = color[c] * parts + offset;
		// Mixed colors fall apart when part of them is gone: warm white ends in red. Go to black first.
		black |= steps[c] == 0 && color[c] > FAINT * strongest;
	}
	for (int c = 0; c < 3; c++) {
		int total = owed[c] % parts + (black ? 0 : steps[c]);
		int whole = total / parts;
		out[c] = whole > 255 ? 255 : whole;
		owed[c] = total % parts;
	}
}

int main(void) {
	int in = socket(AF_INET, SOCK_DGRAM, 0), out = socket(AF_INET, SOCK_DGRAM, 0);
	int room = 1 << 20;
	setsockopt(in, SOL_SOCKET, SO_RCVBUF, &room, sizeof room);
	struct sockaddr_in here = {.sin_family = AF_INET, .sin_port = htons(PORT), .sin_addr.s_addr = htonl(INADDR_LOOPBACK)};
	if (bind(in, (struct sockaddr *)&here, sizeof here))
		return 0; // another one is already running
	pixlite = (struct sockaddr_in){.sin_family = AF_INET, .sin_port = htons(ARTNET)};
	settled = now();

	pthread_t listener;
	pthread_create(&listener, NULL, listen_, &in);

	// Spread evenly along the wire, so neighbours are far apart in both. Offsets stay clear of 0 and 1, or a rounding error in
	// the blending would make a whole number blink.
	static int owed[OUTPUTS][CHANNELS];
	static float offsets[OUTPUTS][CHANNELS / 3];
	static double phases[OUTPUTS][CHANNELS / 3];
	for (int o = 0; o < OUTPUTS; o++)
		for (int i = 0; i < CHANNELS / 3; i++) {
			offsets[o][i] = 0.005 + 0.99 * fraction(0.5 + (o * CHANNELS + i) * 0.7548776662);
			phases[o][i] = fraction(0.5 + (o * CHANNELS + i) * 0.5698402910);
		}

	mach_timebase_info_data_t clock;
	mach_timebase_info(&clock);
	uint64_t next = mach_absolute_time();
	// Ask to be on time even when the Mac is busy: 1 ms of work, done within 3 ms.
	uint32_t ms = 1e6 * clock.denom / clock.numer;
	thread_time_constraint_policy_data_t policy = {.computation = ms, .constraint = 3 * ms, .preemptible = true};
	thread_policy_set(pthread_mach_thread_np(pthread_self()), THREAD_TIME_CONSTRAINT_POLICY, (thread_policy_t)&policy,
		THREAD_TIME_CONSTRAINT_POLICY_COUNT);
	double second = now();
	int sent = 0, partsBefore = 0;
	static uint8_t frame[OUTPUTS][CHANNELS];

	while (true) {
		pthread_mutex_lock(&lock);
		double time = now();
		if (time - settled > PATIENCE)
			return 0;
		if (unfinished && time - heard > QUIET)
			finishFrame(time);
		int parts = fmax(1, fmin(256, floor(rate / slowest + 1e-6)));
		if (parts != partsBefore)
			for (int o = 0; o < OUTPUTS; o++)
				for (int c = 0; c < CHANNELS; c++)
					owed[o][c] = phases[o][c / 3] * parts;
		partsBefore = parts;

		double silent = time - settled - STALL;
		bool on = silent < FADE + 1 && pixlite.sin_addr.s_addr;
		if (!on) { // don't come back with an old picture
			memset(from, 0, sizeof from);
			memset(to, 0, sizeof to);
		}
		float done = progress(time), light = 1 - fmin(1, fmax(0, silent / FADE));
		for (int o = 0; on && o < OUTPUTS; o++)
			for (int i = 0; used[o] && i < CHANNELS; i += 3) {
				float color[3];
				for (int c = 0; c < 3; c++)
					color[c] = (from[o][i + c] + (to[o][i + c] - from[o][i + c]) * done) * light;
				dither(color, &owed[o][i], offsets[o][i / 3], parts, &frame[o][i]);
			}
		struct sockaddr_in address = pixlite;
		double wait = 1 / rate;
		if (time - second >= 1) {
			sentLastSecond = round(sent / (time - second));
			sent = 0;
			second = time;
		}
		pthread_mutex_unlock(&lock);

		for (int u = 0; on && u < OUTPUTS * NARROW; u++) {
			if (!used[u / NARROW])
				continue;
			uint8_t message[HEADER + UNIVERSE] = "Art-Net\0\0\x50\0\x0e";
			message[14] = u;
			message[16] = UNIVERSE >> 8;
			message[17] = UNIVERSE & 255;
			memcpy(message + HEADER, &frame[u / NARROW][u % NARROW * UNIVERSE], UNIVERSE);
			sendto(out, message, sizeof message, 0, (struct sockaddr *)&address, sizeof address);
		}
		sent += on;

		uint64_t ticks = wait * 1e9 * clock.denom / clock.numer;
		next += ticks;
		if (next < mach_absolute_time())
			next = mach_absolute_time(); // too late to catch up
		mach_wait_until(next);
	}
}
