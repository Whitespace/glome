# Glome

A dome of 10 panels and 4,368 LEDs, run by [Chromatik](https://chromatik.co/), the successor to LX Studio by Mark Slee and Heron Arts.

![Glome V1](https://user-images.githubusercontent.com/3590/55430532-5ac93a00-555c-11e9-8615-92f77e53ed16.jpeg)

## Chromatik

1. Install [Chromatik 1.2.2](https://github.com/heronarts/Chromatik/releases/tag/1.2.2), open it once and sign in. The free version sends to 1,000 LEDs, so the dome needs a license.
2. Install [mise](https://mise.jdx.dev/), then build the Glome package and install it in Chromatik:

   ```bash
   mise run chromatik
   ```

3. Restart Chromatik and open `Glome.lxp` from its projects.

The project sends to the PixLite as soon as it opens. The **Live** button stops it.

`Glome.lxp` in `~/Chromatik/Projects` is a link to [chromatik/Glome.lxp](chromatik/Glome.lxp), so saving in Chromatik changes the file in this repository.

### What's in the package

- **Glome** fixture: the LEDs and the PixLite, read from `LXStudio/data/glome-config.json`. Saving in the Glome Mapper updates it within a second. X goes right, Y goes up and Z goes from front to back. Views can pick panels by tag: `panel1` to `panel10`, `hexagon` and `pentagon`.
- **Clouds**, **Ripple** and **Sparkle** patterns.

To add a pattern, put a class that extends `LXPattern` in [chromatik/src/main/java/glome](chromatik/src/main/java/glome) and run `mise run chromatik` again. [Ripple.java](chromatik/src/main/java/glome/Ripple.java) is a short example, and the [LX API reference](https://chromatik.co/api/) covers the rest.

`mise run chromatik:test` checks that every LED's color goes to the right place on the wire. It sends only to this computer.

Chromatik and LX are not open source. Their terms are in [LICENSE](LICENSE) and on [chromatik.co](https://chromatik.co/license).

## Glome Mapper

A 3D tool for matching the pixel map to how the panels are really installed. Quit Chromatik and Advatek Assistant first, then:

```bash
mise run mapper
```

Open http://localhost:4680 and click **Send to Glome**.

1. **Find panels.** Outputs light up one at a time. Click the panel on the model that matches the one lit on the dome.
2. **Set the orientation.** With the **Edges** pattern, every edge has its own color and each LED takes the color of its nearest edge. Rotate and flip each panel until its colors carry on into the panels around it. Scroll out to step back from standing inside to seeing the whole interior.
3. **Trace a wire (optional).** The **Wiring** pattern lights only the start of each wire: white where the cable comes in, then green fading out along the wire.
4. **Save.** This writes `LXStudio/data/glome-config.json`: the PixLite's address, how each panel is installed, and the position of every pixel.
5. Click **Stop sending** and open Chromatik.

The mapper only reads the PixLite's config. Settings that need changing in Advatek Assistant appear under **PixLite**, such as "Output 7: Num Pixels 390 → 468".

Camera: scroll to step back or move in, drag to look around, right-drag or W A S D to walk. Keys for the selected panel: ← → rotate, F flips, Space turns it on or off.

Other patterns: **Outputs** gives each output one color, **Sweep** moves a band across the dome, **Chase** runs a dot along each wire, and **Solid** lights every LED (the most power).
