// Passes the sound this Mac is playing on to TouchDesigner.
//
// macOS gives an app a copy of everything that is being played if the user allows it, and only if the app says why it wants
// it. TouchDesigner doesn't, so this small app does it instead. It never changes, saves or plays any sound, and it can only
// be reached from this Mac.
//
// TouchDesigner says hello to port 4681 once in a while and gets the sound back: the sample rate, how many seconds late the
// speakers play it, then mono samples, all as 32-bit floats. When the hellos stop, so does this app.

import CoreAudio
import Foundation

let PORT: UInt16 = 4681
let PATIENCE = 10.0 // seconds without a hello before quitting
let MOST = 1024     // samples in one message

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
	}
}
hellos.resume()

let patience = DispatchSource.makeTimerSource(queue: queue)
patience.schedule(deadline: .now() + 1, repeating: 1)
patience.setEventHandler { if Date().timeIntervalSince(lastHello) > PATIENCE { exit(0) } }
patience.resume()

// How late the speakers play. AirPlay speakers wait about two seconds so they can all play together. The user can change
// speakers at any time, so keep asking.

var rate: Float = 48000
var late: Float = 0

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

func send(_ samples: [Float]) {
	guard var to = listener else { return }
	for start in stride(from: 0, to: samples.count, by: MOST) {
		let message = [rate, late] + samples[start ..< min(start + MOST, samples.count)]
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

let description = CATapDescription(monoGlobalTapButExcludeProcesses: [])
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

var reader: AudioDeviceIOProcID?
check(AudioDeviceCreateIOProcIDWithBlock(&reader, device, queue) { _, input, _, _, _ in
	let buffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
	guard let buffer = buffers.first, let data = buffer.mData else { return }
	let channels = max(Int(buffer.mNumberChannels), 1)
	let all = UnsafeBufferPointer(start: data.assumingMemoryBound(to: Float.self), count: Int(buffer.mDataByteSize) / 4)
	let mono = channels == 1 ? Array(all) : stride(from: 0, to: all.count - channels + 1, by: channels).map { start in
		(0 ..< channels).reduce(Float(0)) { $0 + all[start + $1] } / Float(channels)
	}
	send(mono)
}, "reading the sound")
check(AudioDeviceStart(device, reader), "starting")

let speakers = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "speakers"))
speakers.schedule(deadline: .now(), repeating: 0.5)
speakers.setEventHandler {
	let everything = AudioObjectID(kAudioObjectSystemObject), global = kAudioObjectPropertyScopeGlobal
	let now = lateness(of: read(everything, kAudioHardwarePropertyDefaultOutputDevice, global, AudioObjectID(0)))
	let hz = Float(read(tap, kAudioTapPropertyFormat, global, format).mSampleRate)
	queue.async { (late, rate) = (now, hz) }
}
speakers.resume()

// If macOS restarts its sound system, the tap is gone. TouchDesigner opens this app again when the sound stops.
var restarted = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyServiceRestarted,
	mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
check(AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &restarted, queue) { _, _ in exit(0) },
	"watching for restarts")

NSLog("Glome Listener: %.0f Hz, %d channels", format.mSampleRate, format.mChannelsPerFrame)

dispatchMain()
