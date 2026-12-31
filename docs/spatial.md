# Atmos on the Glome, sound on the Sonos

The dome gets all 12 channels of a Dolby Atmos song from Apple Music, each in its own place. The Sonos plays the same song in stereo, through a cable, and the dome waits for it.

```
Apple Music ── 12 channels ──> BlackHole 16ch
                                     │
                               Glome Listener
                                │          │
                     12 channels│          │stereo mix
                                v          v
                       TouchDesigner    headphone jack
                          waits 2 s        │ 3.5 mm to RCA cable
                                │          v
                                v       Sonos Amp line-in, 2 s late
                            the dome       │
                                           v
                                  Living Room, and any grouped rooms
```

## Play something

1. Plug the cable from the Mac's headphone jack into the Sonos Amp's line-in.
2. In the Sonos app, play Line-In on Living Room. Group other rooms with it there.
3. In Control Center, choose **BlackHole 16ch** as the Mac's sound output.
4. In Music's AirPlay menu, tick this Mac and nothing else.
5. Play a song marked Dolby Atmos.
6. In TouchDesigner, leave Source on This Mac. The Speakers pattern shows which channels are arriving.

To go back to normal, choose any other output in Control Center.

## Set up once

1. `brew install blackhole-16ch`
2. In Audio MIDI Setup, select BlackHole 16ch, choose Configure Speakers, and pick 7.1.4. Without this, Music doesn't know it can send Atmos.
3. In Music's settings, under Playback, set Dolby Atmos to Always On.
4. `mise run listener` builds Glome Listener. Allow it when macOS asks.
5. In the Sonos app, set the Amp's line-in delay. It's 2000 ms now.
6. In TouchDesigner, under Sound, set Line-in Delay. It's 2.03 now.

On this Mac, the 7.1.4 setting in step 2 was made by a script instead of Audio MIDI Setup. If a restart loses it, do step 2.

## Timing

**Line-in Delay is the Sonos app's line-in delay plus 0.03 seconds.** Change one and the other has to follow. A shorter delay on the Amp makes play, pause and skip reach the speakers sooner.

| Seconds after Music plays it | |
|---|---|
| 0.04 | Glome Listener sends it out of the headphone jack |
| 2.00 | TouchDesigner starts using it |
| 2.11 | The Amp plays it |
| about 2.11 | The dome lights up |

The second row is what macOS reports for the jack (0.04), plus Line-in Delay (2.03), minus the time the dome needs to light up (0.07).

Measured on December 30, 2026 with 16 thumps on all channels, using the laptop's camera and microphone together from the middle of the dome. The sound arrived at 2.112 seconds every time. The flashes were first seen between 2.107 and 2.141, and the camera takes a picture every 0.033. The 0.03 was only measured with the Amp at 2000 ms.

If it looks a little off, move Delay: up makes the dome later, down makes it earlier. Line-in Delay is only used while the Mac plays to BlackHole or something else with more than two channels. With AirPlay, macOS says how late the speakers are and the dome waits by itself.

## Where each channel goes

Panel 10 is the front, 9 the left and 7 the right. The mapper calls the panel 10 side the back entrance, but it's blocked.

| Channel | Speaker | Panel | Color in Speakers | Side of the stereo mix |
|---|---|---|---|---|
| 1 | Left | 3 | Red | Left |
| 2 | Right | 4 | Blue | Right |
| 3 | Center | 10 | White | Both |
| 4 | Subwoofer | 8 | Violet | Both |
| 5 | Left side | 9 | Orange | Left |
| 6 | Right side | 7 | Light blue | Right |
| 7 | Left back | 1 | Yellow | Left |
| 8 | Right back | 6 | Green | Right |
| 9 | Overhead left front | 2 | Pink | Left |
| 10 | Overhead right front | 5 | Mint | Right |
| 11 | Overhead left back | 2 | Amber | Left |
| 12 | Overhead right back | 5 | Purple | Right |

Channels 3 to 12 go into the stereo mix 3 dB quieter, and peaks are rounded off instead of cut.

In a pattern, `op('../../sound/null_sound')['speakers']` has the loudness of these channels, 0 to 1, in its first 12 samples and in this order.

Atmos songs are mixed with moving objects, but Music doesn't share where they are. The 12 speaker positions are all we get. They do carry real height: on "Favour" by FISHER and Tones And I, about 85% of the overhead sound was in no other channel.

## Making our own sound

Space Whale places a sound between the 12 speakers instead of listening to them. One position decides how much of the song each speaker gets, and where the light is once the speakers play it. TouchDesigner's own output takes about 0.17 seconds, so the light waits that long on top of the usual wait, which patterns get as `op('../../sound/null_sound')['wait']`. With BlackHole as the output all 12 channels are used, and otherwise just left and right.

Before a new sound goes to the speakers, look at what would be played with no Audio Device Out connected. When a Script CHOP fails, TouchDesigner plays its input instead and reports nothing, so that input has to be silent.

## What doesn't work

- **Atmos with AirPlay.** As soon as BlackHole is the output, macOS drops the AirPlay speakers. That's why there's a cable.
- **Ticking a Sonos in Music's AirPlay menu.** If this Mac is ticked too, the dome gets only left and right. If it isn't, the dome gets nothing.
- **Atmos on the Sonos this way.** The cable is stereo.

## When something's wrong

| | |
|---|---|
| No sound from the Sonos | Check that it's playing Line-In and that BlackHole is the output. Glome Listener only runs while TouchDesigner is open or BlackHole is the output, so open TouchDesigner once. |
| Sound comes from the Mac | Nothing is plugged into the headphone jack. |
| The dome only shows panels 3 and 4 | The song isn't Atmos, another speaker is ticked in Music's AirPlay menu, or BlackHole isn't set to 7.1.4. |
| The dome is dark but there's sound | Music is playing straight to an AirPlay speaker, or Glome Listener isn't allowed. Look in System Settings, under Privacy & Security, for Screen & System Audio Recording. |
| The dome is 2 seconds early | Line-in Delay is 0, or the Amp's delay went up. |
| The dome is late | Line-in Delay is higher than the Amp's delay plus 0.03. |
| macOS asks about Glome Listener again | It does after every rebuild that changed the code. Pressing the space bar says no. |

## Where it lives

- `touchdesigner/listener/main.swift`: Glome Listener. It hears the 12 channels, sends them to TouchDesigner and plays the stereo mix.
- `touchdesigner/glome/sound.py`: waits for the speakers and measures the loudness. Runs in `/project1/sound`.
- `touchdesigner/glome/patterns/speakers.glsl`: the Speakers pattern, with the place and color of each channel.
- `touchdesigner/glome/patterns/whale.py`: moves the whale's song between the speakers. `touchdesigner/whale/song.py` makes the song.
