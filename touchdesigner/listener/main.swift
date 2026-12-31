// Passes the sound this Mac is playing on to TouchDesigner.
//
// macOS gives an app a copy of everything that is being played if the user allows it, and only if the app says why it wants
// it. TouchDesigner doesn't, so this small app does it instead. It never saves any sound, and it can only be reached
// from this Mac.
//
// TouchDesigner says hello to port 4681 once in a while and gets the sound back: the sample rate, how many seconds late the
// speakers play it and how many channels there are, then one sample for each channel, over and over. All of it is 32-bit
// floats. Usually that's left and right.
//
// When the Mac plays to something with more channels, such as BlackHole, it's all of them, up to the 12 of Dolby Atmos 7.1.4.
// Nobody can hear BlackHole, so this app also plays it in stereo from the Mac's headphone jack, or from its speakers when
// nothing is plugged in. It then keeps running until the Mac plays to something else. When the hellos stop, so does this app.

import CoreAudio
import Foundation

let PORT: UInt16 = 4681
let PATIENCE = 10.0 // seconds without a hello before quitting
let MOST = 2048     // samples in one message, all channels together
let CHANNELS = 12   // at most

func check(_ status: OSStatus, _ doing: String) {
	if status != noErr {
		NSLog("Glome Listener: %@ failed (%d)", doing, status)
		exit(1)
	}
}

// Where to send the sound

let connection = socket(AF_INET, SOCK_DGRAM, 0)
var here = sockaddr_in()
here.sin_family = sa_family_t(AF_INET)
here.sin_port = PORT.bigEndian
here.sin_addr.s_addr = inet_addr("127.0.0.1")
let bound = withUnsafePointer(to: &here) {
	$0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(connection, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
}
if bound != 0 { exit(0) } // another one is already running

let queue = DispatchQueue(label: "sound", qos: .userInteractive)
var listener: sockaddr_in?
var lastHello = Date()
var rate: Float = 48000
var late: Float = 0

let hellos = DispatchSource.makeReadSource(fileDescriptor: connection, queue: queue)
hellos.setEventHandler {
	var sender = sockaddr_in()
	var size = socklen_t(MemoryLayout<sockaddr_in>.size)
	var message = [UInt8](repeating: 0, count: 16)
	let got = withUnsafeMutablePointer(to: &sender) {
		$0.withMemoryRebound(to: sockaddr.self, capacity: 1) { recvfrom(connection, &message, message.count, 0, $0, &size) }
	}
	if got > 0 {
		listener = sender
		lastHello = Date()
		send([], channels: 2) // some outputs send nothing at all while they're silent
	}
}
hellos.resume()

let patience = DispatchSource.makeTimerSource(queue: queue)
patience.schedule(deadline: .now() + 1, repeating: 1)
patience.setEventHandler { if many == nil && Date().timeIntervalSince(lastHello) > PATIENCE { exit(0) } }

// How late the speakers play. AirPlay speakers wait about two seconds so they can all play together. The user can change
// speakers at any time, so keep asking.

func read<Value: BitwiseCopyable>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope,
	_ fallback: Value) -> Value {
	var address = AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
	var value = fallback
	var size = UInt32(MemoryLayout<Value>.size)
	return AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value) == noErr ? value : fallback
}

func lateness(of speakers: AudioObjectID) -> Float {
	let output = kAudioObjectPropertyScopeOutput
	var address = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreams, mScope: output,
		mElement: kAudioObjectPropertyElementMain)
	var size: UInt32 = 0
	AudioObjectGetPropertyDataSize(speakers, &address, 0, nil, &size)
	var streams = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
	AudioObjectGetPropertyData(speakers, &address, 0, nil, &size, &streams)
	let samples = read(speakers, kAudioDevicePropertyLatency, output, UInt32(0))
		+ read(speakers, kAudioDevicePropertySafetyOffset, output, UInt32(0))
		+ (streams.map { read($0, kAudioStreamPropertyLatency, kAudioObjectPropertyScopeGlobal, UInt32(0)) }.max() ?? 0)
	return Float(samples) / Float(max(read(speakers, kAudioDevicePropertyNominalSampleRate, output, 48000.0), 1))
}

func send(_ samples: [Float], channels: Int) {
	guard var to = listener else { return }
	for start in stride(from: 0, to: max(samples.count, 1), by: MOST / channels * channels) {
		let message = [rate, late, Float(channels)] + samples[start ..< min(start + MOST / channels * channels, samples.count)]
		_ = message.withUnsafeBytes { bytes in
			withUnsafePointer(to: &to) {
				$0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
					sendto(connection, bytes.baseAddress, bytes.count, Int32(MSG_DONTWAIT), $0, socklen_t(MemoryLayout<sockaddr_in>.size))
				}
			}
		}
	}
}

// Where the sound comes from: a tap on everything being played, whichever speakers it goes to.

let everything = AudioObjectID(kAudioObjectSystemObject)

func output() -> AudioObjectID {
	read(everything, kAudioHardwarePropertyDefaultOutputDevice, kAudioObjectPropertyScopeGlobal, AudioObjectID(0))
}

/** The name macOS uses for the output if it has more than two channels. */
func surround() -> String? {
	var address = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreams, mScope: kAudioObjectPropertyScopeOutput,
		mElement: kAudioObjectPropertyElementMain)
	var stream = AudioObjectID(0)
	var size = UInt32(MemoryLayout<AudioObjectID>.size)
	guard AudioObjectGetPropertyData(output(), &address, 0, nil, &size, &stream) == noErr,
		read(stream, kAudioStreamPropertyVirtualFormat, kAudioObjectPropertyScopeGlobal, AudioStreamBasicDescription())
			.mChannelsPerFrame > 2
	else { return nil }
	address = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyDeviceUID, mScope: kAudioObjectPropertyScopeGlobal,
		mElement: kAudioObjectPropertyElementMain)
	var name: Unmanaged<CFString>?
	size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
	AudioObjectGetPropertyData(output(), &address, 0, nil, &size, &name)
	return name?.takeRetainedValue() as String?
}

/** The headphone jack if something is plugged in, or else the Mac's own speakers. */
func ownOutput() -> AudioObjectID? {
	var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices, mScope: kAudioObjectPropertyScopeGlobal,
		mElement: kAudioObjectPropertyElementMain)
	var size: UInt32 = 0
	AudioObjectGetPropertyDataSize(everything, &address, 0, nil, &size)
	var devices = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
	AudioObjectGetPropertyData(everything, &address, 0, nil, &size, &devices)
	let global = kAudioObjectPropertyScopeGlobal, output = kAudioObjectPropertyScopeOutput
	let own = devices.filter {
		var streams = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreams, mScope: output,
			mElement: kAudioObjectPropertyElementMain)
		var size: UInt32 = 0
		AudioObjectGetPropertyDataSize($0, &streams, 0, nil, &size)
		return size > 0 && read($0, kAudioDevicePropertyTransportType, global, UInt32(0)) == kAudioDeviceTransportTypeBuiltIn
	}
	let headphones: UInt32 = 0x6864_706E // 'hdpn'
	return own.first { read($0, kAudioDevicePropertyDataSource, output, UInt32(0)) == headphones } ?? own.first
}

/** Plays all the channels in stereo on another output, a moment later. */
final class Jack {
	let device: AudioObjectID
	let rates: Double // samples that come in for every one that goes out
	let cushion: Double // samples to keep waiting, so small delays can't be heard
	private var left = [Float](repeating: 0, count: 1 << 16), right = [Float](repeating: 0, count: 1 << 16)
	private var written = 0, position = 0.0, playing = false
	private(set) var gaps = 0
	private let lock = NSLock()
	private var player: AudioDeviceIOProcID?

	init(_ device: AudioObjectID, rate: Double) {
		self.device = device
		rates = rate / read(device, kAudioDevicePropertyNominalSampleRate, kAudioObjectPropertyScopeGlobal, rate)
		cushion = 0.04 * rate
		check(AudioDeviceCreateIOProcIDWithBlock(&player, device, DispatchQueue(label: "jack", qos: .userInteractive)) {
			[unowned self] _, _, _, output, _ in play(UnsafeMutableAudioBufferListPointer(output))
		}, "opening the headphone jack")
		check(AudioDeviceStart(device, player), "playing")
	}

	/** Left is everything on the left, plus the center and the subwoofer. The same goes for right. */
	func add(_ samples: UnsafeBufferPointer<Float>, channels: Int) {
		lock.lock()
		defer { lock.unlock() }
		for start in stride(from: 0, to: samples.count - channels + 1, by: channels) {
			var sides = (samples[start], samples[start + 1])
			for channel in 2 ..< min(channels, CHANNELS) {
				let sound = 0.707 * samples[start + channel]
				if channel < 4 || channel % 2 == 0 { sides.0 += sound }
				if channel < 4 || channel % 2 == 1 { sides.1 += sound }
			}
			left[written % left.count] = soften(sides.0)
			right[written % left.count] = soften(sides.1)
			written += 1
		}
	}

	/** Rounds off what would be too loud, instead of cutting it off. */
	private func soften(_ sound: Float) -> Float {
		let most: Float = 0.8
		guard abs(sound) > most else { return sound }
		return (most + (1 - most) * tanh((abs(sound) - most) / (1 - most))) * (sound < 0 ? -1 : 1)
	}

	private func play(_ buffers: UnsafeMutableAudioBufferListPointer) {
		lock.lock()
		defer { lock.unlock() }
		guard let first = buffers.first, first.mNumberChannels > 0 else { return }
		let count = Int(first.mDataByteSize) / 4 / Int(first.mNumberChannels)
		let waiting = Double(written) - position
		if playing && (waiting < Double(count + 2) * rates || waiting > 6 * cushion) {
			playing = false
			gaps += 1
		}
		if !playing && waiting > cushion {
			position = Double(written) - cushion
			playing = true
		}
		// The two outputs never run at exactly the same speed. Hurry or slow down a tiny bit to keep the cushion full.
		let step = rates * (1 + max(-0.003, min(0.003, 0.002 * (waiting - cushion) / cushion)))
		var channel = 0
		for buffer in buffers {
			let samples = buffer.mData!.assumingMemoryBound(to: Float.self), channels = Int(buffer.mNumberChannels)
			for i in 0 ..< count {
				let at = position + Double(i) * step, whole = Int(at), part = Float(at - Double(whole))
				for j in 0 ..< channels {
					let side = channel + j
					let sound = side == 0 ? left : right
					samples[i * channels + j] = playing && side < 2
						? sound[whole % left.count] * (1 - part) + sound[(whole + 1) % left.count] * part : 0
				}
			}
			channel += channels
		}
		if playing { position += Double(count) * step }
	}
}

let many = surround()
patience.resume()
let description = many.map { CATapDescription(excludingProcesses: [], deviceUID: $0, stream: 0) }
	?? CATapDescription(stereoGlobalTapButExcludeProcesses: [])
description.name = "Glome Listener"
description.isPrivate = true
description.muteBehavior = .unmuted
var tap = AudioObjectID(kAudioObjectUnknown)
check(AudioHardwareCreateProcessTap(description, &tap), "listening to this Mac")

var address = AudioObjectPropertyAddress(mSelector: kAudioTapPropertyFormat, mScope: kAudioObjectPropertyScopeGlobal,
	mElement: kAudioObjectPropertyElementMain)
var format = AudioStreamBasicDescription()
var size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
check(AudioObjectGetPropertyData(tap, &address, 0, nil, &size, &format), "reading the format")

let settings: [String: Any] = [
	kAudioAggregateDeviceNameKey: "Glome Listener",
	kAudioAggregateDeviceUIDKey: UUID().uuidString,
	kAudioAggregateDeviceIsPrivateKey: true,
	kAudioAggregateDeviceTapAutoStartKey: true,
	kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: description.uuid.uuidString]],
]
var device = AudioObjectID(kAudioObjectUnknown)
check(AudioHardwareCreateAggregateDevice(settings as CFDictionary, &device), "making the input")

var jack: Jack?
var reader: AudioDeviceIOProcID?
check(AudioDeviceCreateIOProcIDWithBlock(&reader, device, queue) { _, input, _, _, _ in
	let buffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
	guard let buffer = buffers.first, let data = buffer.mData else { return }
	let channels = max(Int(buffer.mNumberChannels), 1)
	let all = UnsafeBufferPointer(start: data.assumingMemoryBound(to: Float.self), count: Int(buffer.mDataByteSize) / 4)
	jack?.add(all, channels: channels)
	let used = min(channels, CHANNELS)
	if used == channels {
		send(Array(all), channels: channels)
	} else {
		send(stride(from: 0, to: all.count - channels + 1, by: channels).flatMap { all[$0 ..< $0 + used] }, channels: used)
	}
}, "reading the sound")
check(AudioDeviceStart(device, reader), "starting")

// The tap first, and then the output that plays what it hears.
if many != nil, let own = ownOutput() {
	let opened = Jack(own, rate: format.mSampleRate)
	queue.sync { jack = opened }
}

var heardGaps = 0
let speakers = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "speakers"))
speakers.schedule(deadline: .now(), repeating: 0.5)
speakers.setEventHandler {
	// Listening to all channels or just two takes a different tap. TouchDesigner opens this app again.
	// So does plugging something in.
	if surround() != many || jack.map({ $0.device != ownOutput() }) == true { exit(0) }
	if let gaps = jack?.gaps, gaps != heardGaps {
		NSLog("Glome Listener: %d gaps in the sound", gaps)
		heardGaps = gaps
	}
	let global = kAudioObjectPropertyScopeGlobal
	let now = jack.map { lateness(of: $0.device) + Float($0.cushion / format.mSampleRate) } ?? lateness(of: output())
	let hz = Float(read(tap, kAudioTapPropertyFormat, global, format).mSampleRate)
	queue.async { (late, rate) = (now, hz) }
}
speakers.resume()

// If macOS restarts its sound system, the tap is gone. TouchDesigner opens this app again when the sound stops.
var restarted = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyServiceRestarted,
	mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
check(AudioObjectAddPropertyListenerBlock(everything, &restarted, queue) { _, _ in exit(0) },
	"watching for restarts")

NSLog("Glome Listener: %.0f Hz, %d channels", format.mSampleRate, format.mChannelsPerFrame)

dispatchMain()
