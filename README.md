Glome & LX Studio
==
A way to program the Glome with LX Studio!

![Glome V2 UI](https://user-images.githubusercontent.com/3590/55431153-ce1f7b80-555d-11e9-8047-1027fadf770c.png)

![Glome V1](https://user-images.githubusercontent.com/3590/55430532-5ac93a00-555c-11e9-8615-92f77e53ed16.jpeg)

LX Studio has been superceded by the [Chromatik](https://chromatik.co/) Digital Lighting Workstation, which uses the same underlying [LX](https://github.com/heronarts/LX) libraries with a new, modern UI layer. [Chromatik](https://chromatik.co/) continues in the tradition of LX Studio as an open and extensible framework for custom development. It is available for macOS, Windows, and Linux. More information can be found on the website.

**BY DOWNLOADING OR USING THE LX STUDIO SOFTWARE OR ANY PART THEREOF, YOU AGREE TO THE TERMS AND CONDITIONS OF THE [LX STUDIO SOFTWARE LICENSE AND DISTRIBUTION AGREEMENT](http://lx.studio/license).**

Please note that LX Studio is not open-source software. The license grants permission to use this software freely in non-commercial applications. Commercial use is subject to a total annual revenue limit of $25K on any and all projects associated with the software. If this licensing is obstructive to your needs or you are unclear as to whether your desired use case is compliant, contact me to discuss proprietary licensing: mark@heronarts.com

---

[LX Studio](http://lx.studio/) is a digital lighting workstation, bringing concepts from digital audio workstations and modular synthesis into the realm of LED lighting control. Generative patterns, interactive inputs, and flexible parameter-driven modulation — a rich environment for lighting composition and performance.

### Getting Started ###

LX Studio runs on top of Processing 4. [Download and install Processing 4 &rarr;](https://processing.org/download/)

```bash
brew install --cask processing
```

Clone this project:

```bash
git clone https://github.com/Whitespace/glome.git
```

Next, open the LXStudio.pde project in Processing 4 and click Run.

Documentation is available on the [LX Studio Wiki &rarr;](https://github.com/heronarts/LXStudio/wiki)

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
