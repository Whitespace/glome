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

void settings() {
  size(1000, 800, P3D);
  pixelDensity(displayDensity());
}

void setup() {
  applet = this;
  glome = buildGlome();

  heronarts.lx.studio.LXStudio.Flags flags = new heronarts.lx.studio.LXStudio.Flags(this);
  flags.useGLPointCloud = true;
  flags.startMultiThreaded = true;
  flags.resizable = true;
  lx = new heronarts.lx.studio.LXStudio(this, flags, glome);
}

// https://github.com/heronarts/LXStudio/wiki/Mapping-Outputs
void initialize(LX lx) {
  try {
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
      ArtNetDatagram strip = new ArtNetDatagram(lx, pixelIndices, universeIndex);
      strip.setAddress(java.net.InetAddress.getByName(Glome.host));
      lx.addOutput(strip);

      applet.println("[ArtNet] sending pixels " + currentPixelIndex + " through " + (currentPixelIndex + count) + " on universe " + universeIndex);
      currentPixelIndex += count;
    }
  } catch (Exception x) {
    x.printStackTrace();
  }
}

void initializeUI(final heronarts.lx.studio.LXStudio lx, heronarts.lx.studio.LXStudio.UI ui) {
}

void onUIReady(heronarts.lx.studio.LXStudio lx, heronarts.lx.studio.LXStudio.UI ui) {
  // Add custom UI components here
}

void draw() {
  // All is handled by LX Studio
}

// Helpful global constants
final static float INCHES = 1;
final static float IN = INCHES;
final static float FEET = 12 * INCHES;
final static float FT = FEET;
final static float CM = IN / 2.54;
final static float MM = CM * .1;
final static float M = CM * 100;
final static float METER = M;
