package glome;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

import com.google.gson.Gson;
import com.google.gson.JsonArray;
import com.google.gson.JsonObject;
import com.google.gson.JsonParser;
import heronarts.lx.LX;
import heronarts.lx.color.LXColor;
import heronarts.lx.model.LXModel;
import heronarts.lx.model.LXPoint;
import heronarts.lx.pattern.LXPattern;
import java.net.DatagramPacket;
import java.net.DatagramSocket;
import java.net.InetSocketAddress;
import java.net.SocketTimeoutException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.attribute.FileTime;
import java.util.Arrays;
import java.util.Map;
import java.util.TreeMap;
import org.junit.jupiter.api.AfterAll;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

/** Runs the real dome configuration, but sends to this computer instead of the PixLite */
class GlomeFixtureTest {

  @TempDir static Path media;
  private static Path file;
  private static LX lx;
  private JsonObject config;

  /** Gives every LED its own color */
  public static class Numbers extends LXPattern {
    static int color(int index) {
      int n = index + 1;
      return LXColor.rgb(n >> 8, n & 255, n * 7 & 255);
    }

    public Numbers(LX lx) {
      super(lx);
    }

    @Override
    protected void run(double deltaMs) {
      for (LXPoint p : model.points) colors[p.index] = color(p.index);
    }
  }

  // Only one per process: Java's MIDI setup can deadlock when two start together
  @BeforeAll
  static void startLX() throws Exception {
    LX.Flags flags = new LX.Flags();
    flags.mediaPath = media.toString();
    lx = new LX(flags);
    lx.engine.output.enabled.setValue(true);
    lx.engine.isNetworkMultithreaded.setValue(false);
    file = media.resolve("Data").resolve(GlomeFixture.CONFIG_FILE);
    Files.createDirectories(file.getParent());
  }

  @AfterAll
  static void stopLX() {
    lx.dispose();
  }

  @BeforeEach
  void start() throws Exception {
    config = JsonParser.parseString(Files.readString(Path.of("../LXStudio/data/glome-config.json"))).getAsJsonObject();
    config.addProperty("host", "127.0.0.1");
    config.add("broken", new JsonArray());
    save();
    GlomeFixture glome = new GlomeFixture(lx);
    glome.enabled.setValue(true);
    lx.structure.addFixture(glome);
    lx.engine.mixer.addChannel(new LXPattern[] { new Numbers(lx) });
    lx.engine.mixer.getChannel(0).fader.setValue(1);
  }

  @AfterEach
  void stop() {
    lx.structure.removeFixture(lx.structure.fixtures.get(0));
    lx.engine.mixer.removeChannel(lx.engine.mixer.getChannel(0));
  }

  private void save() throws Exception {
    Files.writeString(file, new Gson().toJson(config));
  }

  /** Saves the configuration and waits for the fixture to notice */
  private void reload() throws Exception {
    save();
    Files.setLastModifiedTime(file, FileTime.fromMillis(1));
    long until = System.currentTimeMillis() + 1300;
    while (System.currentTimeMillis() < until) {
      lx.engine.run();
      Thread.sleep(10);
    }
  }

  /** The last frame sent, by universe */
  private Map<Integer, byte[]> receive() throws Exception {
    Map<Integer, byte[]> universes = new TreeMap<>();
    try (DatagramSocket socket = new DatagramSocket(new InetSocketAddress("127.0.0.1", 6454))) {
      socket.setReceiveBufferSize(1 << 20);
      socket.setSoTimeout(200);
      for (int frame = 0; frame < 3; ++frame) {
        lx.engine.run();
        Thread.sleep(20);
      }
      byte[] data = new byte[1024];
      DatagramPacket packet = new DatagramPacket(data, data.length);
      while (true) {
        packet.setLength(data.length);
        socket.receive(packet);
        int universe = (data[14] & 255) | (data[15] & 255) << 8;
        int length = (data[16] & 255) << 8 | (data[17] & 255);
        universes.put(universe, Arrays.copyOfRange(data, 18, 18 + length));
      }
    } catch (SocketTimeoutException done) {
      return universes;
    }
  }

  private static int led(byte[] data, int i) {
    return LXColor.rgb(data[i * 3] & 255, data[i * 3 + 1] & 255, data[i * 3 + 2] & 255);
  }

  @Test
  void sendsEveryLedToItsPlaceOnTheWire() throws Exception {
    checkWire();
  }

  // The mapper sets up the PixLite this way
  @Test
  void skipsUnusedOutputs() throws Exception {
    for (var entry : config.getAsJsonArray("mapping")) {
      if (entry.getAsJsonObject().get("output").getAsInt() == 10) entry.getAsJsonObject().addProperty("output", 12);
    }
    reload();
    checkWire();
  }

  private void checkWire() throws Exception {
    Map<Integer, byte[]> universes = receive();
    assertEquals(30, universes.size());
    int index = 0;
    for (int output = 0; output < 10; ++output) {
      int size = config.getAsJsonArray("Pixels").get(output).getAsJsonArray().size();
      for (int i = 0; i < size; ++i, ++index) {
        assertEquals(Numbers.color(index), led(universes.get(output * 3 + i / 170), i % 170), "output " + (output + 1) + " LED " + (i + 1));
      }
    }
    assertEquals(4368, index);
  }

  @Test
  void keepsBrokenLedsDark() throws Exception {
    config.add("broken", JsonParser.parseString("""
      [{"panel": 2, "led": 342, "colors": ["green", "blue"]}, {"panel": 5, "led": 1, "colors": ["red"]}]"""));
    reload();
    Map<Integer, byte[]> universes = receive();
    int[] first = new int[11];
    for (int output = 0; output < 10; ++output) {
      first[output + 1] = first[output] + config.getAsJsonArray("Pixels").get(output).getAsJsonArray().size();
    }
    int two = output(2), five = output(5);
    assertEquals(LXColor.BLACK, led(universes.get((two - 1) * 3 + 2), 1));
    assertEquals(Numbers.color(first[two - 1] + 340), led(universes.get((two - 1) * 3 + 2), 0));
    assertEquals(Numbers.color(first[two - 1] + 342), led(universes.get((two - 1) * 3 + 2), 2));
    assertEquals(LXColor.BLACK, led(universes.get((five - 1) * 3), 0));
    assertEquals(Numbers.color(first[five - 1] + 1), led(universes.get((five - 1) * 3), 1));
  }

  private int output(int panel) {
    for (var entry : config.getAsJsonArray("mapping")) {
      if (entry.getAsJsonObject().get("panel").getAsInt() == panel) return entry.getAsJsonObject().get("output").getAsInt();
    }
    throw new AssertionError(panel);
  }

  @Test
  void hasYUpAndPanelsTagged() {
    lx.engine.run();
    LXModel model = lx.getModel();
    var leds = config.getAsJsonArray("Pixels").get(3).getAsJsonArray();
    var a = leds.get(0).getAsJsonObject();
    var b = leds.get(400).getAsJsonObject();
    LXPoint p = model.points[468 * 3];
    LXPoint q = model.points[468 * 3 + 400];
    assertEquals(b.get("x").getAsFloat() - a.get("x").getAsFloat(), q.x - p.x, 1e-3);
    assertEquals(b.get("y").getAsFloat() - a.get("y").getAsFloat(), q.z - p.z, 1e-3);
    assertEquals(b.get("z").getAsFloat(), q.y, 1e-3);
    assertEquals(0, model.cx, 1e-3);
    assertEquals(0, model.cz, 1e-3);
    assertEquals(10, model.sub("panel").size());
    assertEquals(6, model.sub("hexagon").size());
    assertEquals(4, model.sub("pentagon").size());
    assertEquals(1, model.sub("panel7").size());
  }

  @Test
  void patternsDraw() throws Exception {
    LXPattern[] patterns = { new Clouds(lx), new Ripple(lx), new Sparkle(lx) };
    for (LXPattern pattern : patterns) {
      lx.engine.mixer.removeChannel(lx.engine.mixer.getChannel(0));
      lx.engine.mixer.addChannel(new LXPattern[] { pattern });
      lx.engine.mixer.getChannel(0).fader.setValue(1);
      assertTrue(receive().values().stream().anyMatch(data -> {
        for (byte b : data) if (b != 0) return true;
        return false;
      }), pattern.getLabel());
    }
  }
}
