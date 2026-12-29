/** 
 * Welcome to the Glome!
 */

// Global constants
// Written by the Glome Mapper: the PixLite address and where every pixel is
final static String CONFIG_FILE = "./data/glome-config.json";
final static boolean DOES_TOM_LOVE_CATS = true;

// Static reference to applet
static PApplet applet;

// Internals
heronarts.lx.studio.LXStudio lx;
LXModel glome;

void setup() {
  // Processing setup, constructs the window and the LX instance
  size(1000, 800, P3D);
  applet = this;
  pixelDensity(1);
  glome = buildGlome();

  lx = new heronarts.lx.studio.LXStudio(this, glome, MULTITHREADED);
  lx.ui.setResizable(RESIZABLE);
}

// https://github.com/heronarts/LXStudio/wiki/Mapping-Outputs
void initialize(final heronarts.lx.studio.LXStudio lx, heronarts.lx.studio.LXStudio.UI ui) {
  try {
    // Construct a new DatagramOutput object
    LXDatagramOutput output = new GlomeOutput(lx);

    // manually send each panel to the pixlite
    //   each panel is either 468 or 390 pixels
    //   DMX takes 512 bytes per universe
    //   512/3 = RGB 170 pixels
    // so split each panel into groups of 170 or fewer pixels, and send their colors on a single universe
    // we do this by computing which pixels to send on each universe and creating a Datagram object, which will pull the colors for us
    //
    // every panel gets three universes; the panel sizes come from the configuration, so hexagons and pentagons can be in any order
    int currentPixelIndex = 0;
    for (int universeIndex = 0; universeIndex < Glome.panelSizes.size() * 3; ++universeIndex) {
      int count = min(170, Glome.panelSizes.get(universeIndex / 3) - 170 * (universeIndex % 3));

      // generate an array of length count with the pixel indices to send on this universe
      int[] pixelIndices = new int[count];
      for (int i = 0; i < count; ++i) {
        pixelIndices[i] = i + currentPixelIndex;
      }
      ArtNetDatagram strip = new ArtNetDatagram(pixelIndices, universeIndex);
      strip.setAddress(Glome.host);
      output.addDatagram(strip);

      applet.println("[ArtNet] sending pixels " + currentPixelIndex + " through " + (currentPixelIndex + count) + " on universe " + universeIndex);
      currentPixelIndex += count;
    }

    // Add the datagram output to the LX engine
    lx.addOutput(output);
  } catch (Exception x) {
    x.printStackTrace();
  }}

// Darkens broken LEDs just before the colors are sent: one goes off whenever it is given any of a color that doesn't work
static class GlomeOutput extends LXDatagramOutput {
  GlomeOutput(LX lx) throws java.net.SocketException {
    super(lx);
  }

  @Override
  protected void beforeSend(int[] colors) {
    for (int[] led : Glome.broken) {
      if ((colors[led[0]] & led[1]) != 0) colors[led[0]] = LXColor.BLACK;
    }
  }
}

void onUIReady(heronarts.lx.studio.LXStudio lx, heronarts.lx.studio.LXStudio.UI ui) {
  // Add custom UI components here
}

void draw() {
  // All is handled by LX Studio
}

// Configuration flags
final static boolean MULTITHREADED = true;
final static boolean RESIZABLE = true;

// Helpful global constants
final static float INCHES = 1;
final static float IN = INCHES;
final static float FEET = 12 * INCHES;
final static float FT = FEET;
final static float CM = IN / 2.54;
final static float MM = CM * .1;
final static float M = CM * 100;
final static float METER = M;
