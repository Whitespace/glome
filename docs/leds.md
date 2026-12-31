# What the LEDs really look like

Notes for anyone, human or agent, writing patterns. Measured on 31 December 2026 with a MacBook camera inside the dome and black fabric over it. Raw values went straight to the PixLite, so "255" here is the number an LED receives.

## Rules for patterns

1. **Pick colors as you would for a screen, and don't correct them.** LED brightness follows the number sent, but screen colors don't work that way. `sample.glsl` corrects for it, by the amount set in `Color correction` on the Glome component: 1 is none, 2.2 is full.
2. **Keep vivid colors pure.** One channel at 0. If the smallest channel is a fifth of the largest, the color is already pastel; at half it is nearly white.
3. **Expect faint light to go black.** Glome Sender turns an LED off when one of the channels in a mixed color would be lost. Correction also darkens everything below the `Brightness` ceiling: half of it comes out at about a fifth. Make glows wider or brighter than looks right in the preview.
4. **Draw shapes at least 12" across, and gaps or stripes at least 8" wide.** Leave out anything finer.
5. **Use outlines and arms to tell shapes apart.** A star, a triangle and an A can be read. A square, a heart and a disc all look like blobs.
6. **Don't use brightness alone to carry meaning.** Which way a bulb points changes its brightness more than most fades do. Use color, movement or on and off.

## Position

![Panel 5: red circles are the config, green dots are the real bulbs](images/leds-positions.jpg)

Every bulb in view was matched to its number by blinking a code: 1,539 of them, including all 468 on panel 5. The wire order in the config is right on all six panels seen (4, 5, 6, 7, 8 and 10).

| | |
|---|---|
| Spacing in the config | 3.2" on the big panels, 2.8" on the small ones |
| Typical distance from the config position | 1" |
| One bulb in ten is further off than | 1.9" to 2.6", depending on the panel |
| Worst seen | 3.1" to 4.4", depending on the panel |
| Real gap to the nearest bulb | 1" to 3", usually 2" to 2.5" |
| Whole panels off by | under 1" |

- Between 15% and 31% of the bulbs, depending on the panel, sit closer to another bulb's place than to their own.
- Neighbours often lean the same way, so bulbs bunch up and leave holes, mostly at the corners of the spiral.
- These are positions as seen from one spot. A bulb hanging towards you looks shifted too. The bulbs move if the dome is knocked, so don't build a map from this.

## Wiring

![The dome at an even dim white](images/leds-white.jpg)
![Close up near the middle of panel 5](images/leds-close.jpg)

- Each panel is one wire in a hexagonal spiral. A circle drawn on it comes out as a hexagon.
- The lead to the middle of the spiral runs in from one corner. That line is a messy bundle with fewer, bunched bulbs. Keep important detail off it.
- Bulbs hang off the wire on short stems and point every way. Bulbs pointing at you look big and bright, those pointing away small and dim.
- Light spills onto the wires, stems, pipes and nearby fabric, and takes on the color of the pattern. Bulbs that are off next to bright ones glow faintly.

## Brightness

- 0 is properly black.
- 1 is plainly visible, even next to bulbs at 255. The last step of a fade to black is always a visible jump.
- From 1 to 8, the camera saw only about twice the brightness. The camera squashes brightness, so don't read this as exact.
- Between a dim and a bright bulb at the same value (5th and 95th percentile) the camera saw a 6 times difference. The same bulbs were dim every time.
- `Brightness` on the Glome component is a ceiling. At 0.32, the setting at the time, an LED gets at most 82, so fades had 82 steps.

![The same warm glow, without and with faint light cut to black](images/leds-edges.jpg)

A soft edge in a mixed color falls apart as each channel rounds to 0 in turn. On the left, warm white goes yellow-green and then red. On the right, bulbs whose brightest channel is below 4 are off. The red specks around Creatures were the same thing. Glome Sender now prevents this, by the same rule but in finer steps.

### Between the whole numbers

Everything above was measured with whole numbers. Since then, Glome Sender shows values in between by switching quickly between two of them, called temporal dithering. **This has only been tested on a stand-in for the PixLite, not on the dome.** Still to find out there:

- How often the PixLite really refreshes. On paper, 468 LEDs at 1 MHz allow about 85 times a second. If `Refresh rate` is higher than that, frames get lost and slow fades flicker.
- Which `Slowest blink` looks best. At 80 refreshes and 20 blinks a second there are 4 steps from one whole number to the next, so a fade has 4 times as many. Lower gives more steps that blink more slowly. At 80, dithering is off.

## Color

The numbers in this section are what the LED receives, after correction. The PixLite's own gamma sliders do nothing here: they only work for chips with more than 8 bits, and the WS2801 has 8.

![Color charts, labelled with the values sent](images/leds-colors.jpg)

Bottom left: the outer ring is screen colors sent as they are, the inner ring is the same colors corrected.

| You want | Send about | Not |
|---|---|---|
| Red | 255, 0, 0 (up to 10 of green or blue still looks red) | |
| Orange | 255, 40 to 90, 0 | 255, 165, 0 looks yellow |
| Yellow | 255, 128 to 180, 0 | 255, 255, 0 is a greenish lemon |
| Green | 0, 255, 0 | |
| Sky blue | 0, 128 to 255, 255 | |
| Blue | 0, 0, 255 | |
| Purple | 80 to 128, 0, 255 | |
| Pink | 255, 0, 25 to 128 | 255, 105, 180 is nearly white |
| Brown | doesn't exist; it is dim orange | 165, 82, 42 is pinkish white |

- Cyan, turquoise and sky blue are hard to tell apart. So are magenta and light purple. Red, orange, yellow, green, blue and purple are safe to use side by side.
- The middle of a bulb always looks white in photos. The color is in the glow around it.
- The camera picks its own white balance and can't be locked. Compare colors within one picture; check exact shades by eye.

## Shapes

![Test shapes, all on panel 5](images/leds-shapes.jpg)

In order: discs of 6, 12, 20 and 32"; lines 3, 6 and 10" wide; red and blue stripes 4, 8 and 12" wide; ring, triangle, square, heart, star, A; an even fade and a corrected fade.

- A 6" disc is five bulbs. 12" is the smallest that looks round.
- A 3" line works well when it follows the wire, and breaks into dots where it crosses the wire.
- 4" stripes turn to confetti. 8" can be read, 12" is clean.

## Movement

- TouchDesigner sends 60 frames a second to Glome Sender, which sends to the PixLite at `Refresh rate`. The pictures here were made at 30.
- Bulbs are about 3" apart, so anything faster than about 90" a second jumps over bulbs between frames. Give fast things a tail.
- This is arithmetic. Movement wasn't measured on film.

## Real patterns on film

These notes are from before color correction. With it at 2.2, Aurora shows separate greens and blues and covers less of the dome.

- Creatures, Briggs-Rauscher, Comet and Wormhole read best: few big shapes, black around them.
- Balloons are hard to make out. They are small and each has many colors.
- Hyperspace washes out to pale blue and white over most of the dome. Thunderstorm is one even blue between flashes.

## Faulty bulbs

- Panel 6 has a wiring fault and loses voltage: at full white its middle turns orange. Don't judge color or brightness on it until it is repaired. The brightness, color chart and shape results above come from panel 5.
- Panel 6, LED 418: red didn't work. Check again after the repair.
- Panel 5, LED 293: green doesn't work.

Panels 1, 2, 3 and 9 were out of the camera's view, as were parts of the others.
