Glome & LX Studio
==
A way to program the Glome with LX Studio!

![Glome V2 UI](https://user-images.githubusercontent.com/3590/55431153-ce1f7b80-555d-11e9-8047-1027fadf770c.png)

![Glome V1](https://user-images.githubusercontent.com/3590/55430532-5ac93a00-555c-11e9-8615-92f77e53ed16.jpeg)

**BY DOWNLOADING OR USING THE LX STUDIO SOFTWARE OR ANY PART THEREOF, YOU AGREE TO THE TERMS AND CONDITIONS OF THE [LX STUDIO SOFTWARE LICENSE AND DISTRIBUTION AGREEMENT](http://lx.studio/license).**

Please note that LX Studio is not open-source software. The license grants permission to use this software freely in non-commercial applications. Commercial use is subject to a total annual revenue limit of $25K on any and all projects associated with the software. If this licensing is obstructive to your needs or you are unclear as to whether your desired use case is compliant, contact me to discuss proprietary licensing: mark@heronarts.com

---

![LX Studio](https://raw.github.com/heronarts/LXStudio/master/assets/screenshot.jpg)

[LX Studio](http://lx.studio/) is a digital lighting workstation, bringing concepts from digital audio workstations and modular synthesis into the realm of LED lighting control. Generative patterns, interactive inputs, and flexible parameter-driven modulation — a rich environment for lighting composition and performance.

### Getting Started ###

LX Studio runs on top of Processing. [Download and install Processing &rarr;](https://processing.org/download/). 

If you're on macOS:

```sh
$ brew cask install processing
```

Next, clone this project and open the LXStudio.pde project in Processing:
```
$ cd ~/Documents/Processing
$ git clone https://github.com/heronarts/LXStudio.git
```

Consult the [LX Studio API reference &rarr;](http://lx.studio/api/)

More and better documentation is coming soon!

### Contact and Collaboration ###

Building a big cool project? I'm probably interested in hearing about it! Want to solicit some help, request new framework features, or just ask a random question? Open an issue on the project or drop me a line: mark@heronarts.com

---

HERON ARTS MAKES NO WARRANTY, EXPRESS, IMPLIED, STATUTORY, OR OTHERWISE, AND SPECIFICALLY DISCLAIMS ANY WARRANTY OF MERCHANTABILITY, NON-INFRINGEMENT, OR FITNESS FOR A PARTICULAR PURPOSE, WITH RESPECT TO THE SOFTWARE.

## Glome Mapper

A 3D tool for matching the pixel map to how the panels are really installed. Quit LX Studio and Advatek Assistant first, then:

```bash
mise run mapper
```

Open http://localhost:4680 and click **Send to Glome**.

1. **Find panels.** Outputs light up one at a time. Click the panel on the model that matches the one lit on the dome.
2. **Set the orientation.** With the **Edges** pattern, every edge has its own color and each LED takes the color of its nearest edge. Rotate and flip each panel until its colors carry on into the panels around it. Scroll out to step back from standing inside to seeing the whole interior.
3. **Trace a wire (optional).** The **Wiring** pattern lights only the start of each wire: white where the cable comes in, then green fading out along the wire.
4. **Save.** This writes `LXStudio/data/glome-config.json`: the PixLite's address, how each panel is installed, and the position of every pixel.
5. Click **Stop sending** and start LX Studio. It loads the configuration at startup, so restart it after saving changes.

The mapper only reads the PixLite's config. Settings that need changing in Advatek Assistant appear under **PixLite**, such as "Output 7: Num Pixels 390 → 468".

Camera: scroll to step back or move in, drag to look around, right-drag or W A S D to walk. Keys for the selected panel: ← → rotate, F flips, Space turns it on or off.

Other patterns: **Outputs** gives each output one color, **Sweep** moves a band across the dome, **Chase** runs a dot along each wire, and **Solid** lights every LED (the most power).

### Broken LEDs

The **Broken LEDs** screen lights the dome in one color at a time so faults stand out.

1. Click roughly where the bad LED is on the model. On the dome, the LEDs around the selected one go dark. Use the arrow keys to move until they surround the bad one.
2. Choose **Turn off**, or mark the colors that don't work. An LED with broken red goes dark whenever it is asked for any red, and otherwise works normally.
3. After a repair, choose **Broken** to light only the LEDs on the list, and click **Works** on the ones that are fixed.
4. **Save**, then restart LX Studio. In TouchDesigner, press Reload on the Glome.

This screen shows faults as they are. **Apply fixes** shows what everything else will show.

Keys: arrows move to the next LED, [ ] follow the wire, R G B mark a broken color, X turns the LED off.

The list is `broken` in `glome-config.json`. LEDs count from 1 along the panel's wire, so it stays right if the panel moves to another output. The mapper, LX Studio and TouchDesigner each apply it as the last step before sending, so patterns don't need to know about it. Leave the PixLite's own Null Pixels at 0: it would shift every LED on that output along by one.


## TouchDesigner

Open `touchdesigner/glome/glome.toe` and press F1 for the controls: choose a pattern, change its settings, and turn on "Send to dome". Esc goes back to the network.

Preset holds named settings for the pattern that's playing. To make one, type a name and click "Save Preset"; to change one, pick it, move the sliders and save again. Picking a preset loads it, and "Load Preset" puts the sliders back to how it was saved. Every pattern has a `default`, which can be changed but not deleted. They are all in `touchdesigner/glome/presets.json`, which is written as soon as you click, without saving the project.

To add a pattern, copy one of the components inside `/project1/patterns` and rename it; it appears in the Pattern menu under that name. The copy still uses the original's shader file, so duplicate that file in `patterns/` and point the File parameter of the copy's `glsl_..._pixel` at the duplicate before editing.

The Wormhole pattern pours bands of color and shadow down from near the top of the dome at a tempo that climbs forever. It is a Risset rhythm, like the one in "Troy" from *The Odyssey*: two colors take turns, one band to a beat, and while the tempo doubles, one of them fades out. The beats that are left come at the tempo it all began with, and a third color fades into every other one of them, ready for the next doubling. It fools the eye best with many beats to a doubling: a high Tempo or a low Climb. The point they come from drifts around the top four panels in a level circle, slowly enough to follow while lying on the floor. Tempo, Climb (how quickly the tempo rises), Speed (how fast the bands fall), Width and Drift are logarithmic: each step up doubles them, and each step down halves them.

Creatures is a short film, about four and a half minutes long, about the lives of a few Langlomiers, creatures made of light who look a lot like they're playing soccer. They live on the dome itself, so there is no right way up and it works from anywhere on the floor. Scene plays one part over and over. `patterns/creatures.py` is the story: it starts with how the creatures work, and each scene is a short function that says where everyone is and how they feel at each second. `patterns/creatures.glsl` draws them.

Aurora hangs curtains of light all around the dome, with their rays pointing to the top. Speed and Curtains (how close together they are) are logarithmic, Height sets how far up the light reaches, and Shimmer breaks it up into rays.

Thunderstorm is mostly shadow. Glows light up the clouds from the inside, and bolts fork across the panels at full power. Click "Strike" to make one land right now. Cloud Speed is logarithmic.

Murmuration is a flock of up to 2,048 birds. Each one stays out of its neighbours' way, flies the way they fly and stays near them, and all the shapes come out of that. An invisible falcon hunts them; Falcon sets how much it scares them, and Togetherness how tightly they flock. A bird's color is the direction it flies in, so a turn runs through the flock as a wave of color. Speed is logarithmic.

Hyperspace tears open a wormhole that pulls the whole dome through hyperspace for 10 seconds, over and over, each time from somewhere else. Click "Open Wormhole" to start a new trip right away. The sliders set how small the cells inside it are, how fast you fly, how close together the stripes are, how much motion blurs, and how hard it shakes. None of them are capped at what is supposed to be visible, so the fast end flashes hard.

Briggs Rauscher is the chemical reaction that flips between blue and amber over and over, spreading in circles from a few points. Each run starts in the dark with one circle. More points join in, it goes faster and faster, and then it rests in the dark before it starts again; "Start Over" does that right away. Everything between the rings is black, where the real liquid would be clear or amber. Speed (how fast it starts) and Spread (how far apart the rings are) are logarithmic. Acceleration is how many times the speed doubles during a run, and Run Length is in seconds.

Cell is a zoom that never ends. It goes from living tissue into one cell, past its nucleus (purple), mitochondria (orange), Golgi (pink), lysosomes (green) and the vesicles (white) that are carried around. Then it goes into a mitochondrion, up to the little motors on its folds that make ATP, and those turn out to be made of living tissue. View stays with one part of the trip instead. Zoom Speed and Life Speed (how fast everything in the cell moves) are logarithmic.

You Are Bugs is the message from *The Three-Body Problem*, one letter to a panel: YOU and ARE in front, then BUGS right across the top. Every other time it comes from the other side. "Say It" starts it right away. Speed is logarithmic.

The Garden is what goes on under the ground, where no one else sees it. One seed wakes in the dark and sends out roots, more seeds wake around it, and where roots meet they start sending each other light. Then one plant falls ill, and all the others send it what they have until it recovers. In the end all the light gathers in that plant, which becomes the seed of the next garden. Each garden takes just under three minutes, and there are ten. "Start Over" goes to the start of the next one. Speed is logarithmic, and Root Width is in degrees.

Duck is a giant mallard drake, spinning overhead as if it stood on a turntable. The dome has no right way up, so the turntable slowly rolls around too, by Roll degrees for every spin; at 0 it stays put, with its feet to the back. Speed is logarithmic, and Size is the length of the duck in degrees.

Balloons are hot air balloons at night, seen from far off. They lift off along the horizon, drift farther and farther away, and fade into the dark, and the top of the dome stays empty. Speed is logarithmic, and Wind carries them along the horizon.

Squiggle is a ring around the top of the dome that music pulls out of shape. Low notes push out the front and back, high notes the sides, and beats flash white. Size is how big the ring is when it's quiet, and Reach how far the loudest notes push it, both in degrees.

Speakers shows how loud each channel of the music is, as a circle where that speaker would be: panel 10 is the front, panel 9 the left and panel 7 the right. The four overhead speakers of Dolby Atmos share panels 2 and 5, and the subwoofer is on panel 8. Most music only lights up left and right, on panels 3 and 4.

Space Whale swims over the top of the dome from left to right, singing, and glows when it sings. It makes its own sound, which moves across the speakers together with the light and plays along with whatever else is on. At Volume 0 it's silent. Crossing is how long it takes, and Rest how long the dome stays dark in between. The song is made by `mise run whale`.

### Sound

Patterns can react to whatever this Mac is playing, on any speakers. Run `mise run listener` once to build Glome Listener, the small app that lets TouchDesigner hear it. TouchDesigner starts it when a pattern needs it, macOS asks for permission the first time and after every rebuild, and it quits by itself. The sound never leaves this Mac and isn't saved. Source can also be a microphone, for music that doesn't come from this Mac, such as when Spotify plays straight to the speakers.

AirPlay speakers play about two seconds late. The dome asks macOS how late the current speakers are and waits for them. If it's still a little off, Delay moves it: up to make the dome wait longer, down to make it earlier. Quiet is the loudness below which nothing moves.

Music's own AirPlay menu sends the sound straight to the speakers, where the dome can't hear it. Choose this Mac there, and the AirPlay speakers in Control Center instead.

For all 12 channels of Dolby Atmos on the dome while a Sonos plays the music through its line-in, see [docs/spatial.md](docs/spatial.md).

Glome Sender is the small program that sends TouchDesigner's colors to the PixLite. Run `mise run sender` once to build it. TouchDesigner starts it while "Send to dome" is on, and it quits by itself. It blends from each of TouchDesigner's frames to the next. "Refresh rate" is how often it sends, per second. If TouchDesigner stops, the dome fades to black.

Before writing a pattern, read [docs/leds.md](docs/leds.md): what colors, shapes and fades look like on the real LEDs.

`/project1/sound` does the listening, in `sound.py`. It gives patterns `level`, `bass`, `mids`, `highs`, `beat`, `beats`, `spectrum` and `speakers`, all adjusted to how loud the music is. For example, `op('../../sound/null_sound')['bass']` in a pattern's uniform.

### Writing patterns

In a pattern, 1 is an LED at full power, which is very bright. Keep steady light around 0.2 to 0.4 and save the rest for moments that should stand out. "Maximum brightness" dims only the LEDs that go over it.

`touchdesigner/glome/glome.toe` includes [TDMCP](https://github.com/TouchDesigner/TDMCP) by Derivative Inc., under the [TDMCP License](https://github.com/TouchDesigner/TDMCP/blob/2025.30000/LICENSE.md).
