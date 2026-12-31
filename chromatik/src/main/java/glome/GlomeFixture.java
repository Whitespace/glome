package glome;

import heronarts.lx.LX;
import heronarts.lx.LXCategory;
import heronarts.lx.LXComponent;
import heronarts.lx.LXLoopTask;
import heronarts.lx.model.LXPoint;
import heronarts.lx.output.ArtNetDatagram;
import heronarts.lx.output.KinetDatagram;
import heronarts.lx.output.LXBufferOutput;
import heronarts.lx.output.LXOutput.GammaTable;
import heronarts.lx.structure.LXFixture;
import heronarts.lx.transform.LXMatrix;
import java.io.File;
import java.net.InetAddress;
import java.net.UnknownHostException;
import java.util.ArrayList;
import java.util.DoubleSummaryStatistics;
import java.util.List;
import java.util.function.ToDoubleFunction;
import java.util.stream.Collectors;

/**
 * The dome and its PixLite, as the Glome Mapper saved them. Saving in the mapper updates it while Chromatik is running.
 * The points are in wire order, and each panel is tagged with its number and shape, such as "panel7" and "hexagon".
 */
@LXCategory("Glome")
@LXComponent.Name("Glome")
public class GlomeFixture extends LXFixture {

  static final String CONFIG_FILE = "Glome/glome-config.json";

  private static final int UNIVERSES_PER_OUTPUT = 3;
  private static final int LEDS_PER_UNIVERSE = 170;
  private static final int HEXAGON_LEDS = 468;

  private final File file;
  private long modified = -1;
  private double sinceCheck = 0;
  private GlomeConfig config = GlomeConfig.EMPTY;
  private final LXLoopTask watcher = this::watch;

  public GlomeFixture(LX lx) {
    super(lx, "Glome");
    this.file = lx.getMediaFile(LX.Media.DATA, CONFIG_FILE, false);
    reload();
    lx.engine.addLoopTask(this.watcher);
  }

  @Override
  public void dispose() {
    this.lx.engine.removeLoopTask(this.watcher);
    super.dispose();
  }

  private void watch(double deltaMs) {
    this.sinceCheck += deltaMs;
    if (this.sinceCheck < 1000) return;
    this.sinceCheck = 0;
    if (this.file.lastModified() != this.modified && reload()) regenerate();
  }

  private boolean reload() {
    this.modified = this.file.lastModified();
    try {
      this.config = GlomeConfig.load(this.file);
      return true;
    } catch (Exception x) {
      LX.error(x, "Could not read " + this.file);
      this.lx.pushError(x, "Could not read " + this.file);
      return false;
    }
  }

  @Override
  protected int size() {
    return this.config.panels().stream().mapToInt(panel -> panel.leds().size()).sum();
  }

  // The mapper has Z up and the front at -Y. LX has Y up and Z going away from the viewer, with the dome's middle at 0.
  @Override
  protected void computePointGeometry(LXMatrix transform, List<LXPoint> points) {
    LXMatrix at = new LXMatrix();
    float middleX = middle(GlomeConfig.Led::x);
    float middleY = middle(GlomeConfig.Led::y);
    int i = 0;
    for (GlomeConfig.Panel panel : this.config.panels()) {
      for (GlomeConfig.Led led : panel.leds()) {
        points.get(i++).set(at.set(transform).translate(led.x() - middleX, led.z(), led.y() - middleY));
      }
    }
  }

  private float middle(ToDoubleFunction<GlomeConfig.Led> axis) {
    DoubleSummaryStatistics range = this.config.panels().stream()
      .flatMap(panel -> panel.leds().stream())
      .collect(Collectors.summarizingDouble(axis));
    return range.getCount() == 0 ? 0 : (float) (range.getMin() + range.getMax()) / 2;
  }

  @Override
  protected Submodel[] toSubmodels() {
    List<Submodel> panels = new ArrayList<>();
    int start = 0;
    for (GlomeConfig.Panel panel : this.config.panels()) {
      int size = panel.leds().size();
      String shape = size == HEXAGON_LEDS ? "hexagon" : "pentagon";
      panels.add(new Submodel(start, size, "panel", "panel" + panel.number(), shape));
      start += size;
    }
    return panels.toArray(new Submodel[0]);
  }

  @Override
  protected String[] getDefaultTags() {
    return new String[] { "glome" };
  }

  @Override
  protected void buildOutputs() {
    InetAddress address;
    try {
      address = InetAddress.getByName(this.config.host());
    } catch (UnknownHostException x) {
      this.lx.pushError(x, "Unknown PixLite address: " + this.config.host());
      return;
    }

    // Each panel starts three universes after the last, even when an output between them is unused
    int start = 0;
    int universe = 0;
    for (GlomeConfig.Panel panel : this.config.panels()) {
      int size = panel.leds().size();
      for (int led = 0; led < size; led += LEDS_PER_UNIVERSE) {
        addOutputDefinition(new OutputDefinition(
          Protocol.ARTNET,
          Transport.UDP,
          address,
          ArtNetDatagram.ARTNET_PORT,
          universe + led / LEDS_PER_UNIVERSE,
          0,
          0,
          false,
          KinetDatagram.Version.PORTOUT,
          0,
          segments(panel, start, led, Math.min(size, led + LEDS_PER_UNIVERSE))
        ));
      }
      universe += UNIVERSES_PER_OUTPUT;
      start += size;
    }
  }

  /** A run of LEDs, split so that each broken one has its own encoder */
  private Segment[] segments(GlomeConfig.Panel panel, int start, int from, int to) {
    List<Segment> segments = new ArrayList<>();
    int run = from;
    for (int led = from; led < to; ++led) {
      Integer mask = panel.broken().get(led);
      if (mask == null) continue;
      if (led > run) segments.add(new Run(start + run, led - run, LXBufferOutput.ByteOrder.RGB));
      segments.add(new Run(start + led, 1, new BrokenLed(mask)));
      run = led + 1;
    }
    if (to > run) segments.add(new Run(start + run, to - run, LXBufferOutput.ByteOrder.RGB));
    return segments.toArray(new Segment[0]);
  }

  private class Run extends Segment {
    Run(int start, int count, LXBufferOutput.ByteEncoder encoder) {
      super(start, count, 1, 1, false, encoder);
    }
  }

  /** Goes dark whenever it is given any of a color that doesn't work */
  private record BrokenLed(int mask) implements LXBufferOutput.ByteEncoder {
    @Override
    public int getNumBytes() {
      return 3;
    }

    @Override
    public void writeBytes(int argb, GammaTable.Curve gamma, byte[] output, int offset) {
      LXBufferOutput.ByteOrder.RGB.writeBytes((argb & this.mask) == 0 ? argb : 0, gamma, output, offset);
    }
  }
}
