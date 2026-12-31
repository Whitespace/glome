package glome;

import com.google.gson.Gson;
import com.google.gson.JsonArray;
import com.google.gson.JsonElement;
import com.google.gson.JsonObject;
import java.io.File;
import java.io.IOException;
import java.io.Reader;
import java.nio.file.Files;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/** The file the Glome Mapper saves: the PixLite's address, where every LED is, and which ones are broken */
record GlomeConfig(String host, List<Panel> panels) {

  record Led(float x, float y, float z) {}

  /** The LEDs on one PixLite output, in wire order. Broken ones map to a mask of the colors that don't work. */
  record Panel(int number, List<Led> leds, Map<Integer, Integer> broken) {}

  static final GlomeConfig EMPTY = new GlomeConfig("127.0.0.1", List.of());

  static GlomeConfig load(File file) throws IOException {
    JsonObject json;
    try (Reader reader = Files.newBufferedReader(file.toPath())) {
      json = new Gson().fromJson(reader, JsonObject.class);
    }

    // Pixels are listed in output order
    List<JsonObject> mapping = new ArrayList<>();
    for (JsonElement e : json.getAsJsonArray("mapping")) mapping.add(e.getAsJsonObject());
    mapping.sort(Comparator.comparingInt(entry -> entry.get("output").getAsInt()));

    List<Panel> panels = new ArrayList<>();
    for (JsonElement output : json.getAsJsonArray("Pixels")) {
      List<Led> leds = new ArrayList<>();
      for (JsonElement e : output.getAsJsonArray()) {
        JsonObject led = e.getAsJsonObject();
        leds.add(new Led(led.get("x").getAsFloat(), led.get("y").getAsFloat(), led.get("z").getAsFloat()));
      }
      JsonObject entry = mapping.get(panels.size());
      panels.add(new Panel(entry.get("panel").getAsInt(), leds, new HashMap<>()));
    }

    if (json.has("broken")) {
      for (JsonElement e : json.getAsJsonArray("broken")) {
        JsonObject led = e.getAsJsonObject();
        for (Panel panel : panels) {
          if (panel.number == led.get("panel").getAsInt()) {
            panel.broken.put(led.get("led").getAsInt() - 1, mask(led.getAsJsonArray("colors")));
          }
        }
      }
    }
    return new GlomeConfig(json.get("host").getAsString(), panels);
  }

  private static int mask(JsonArray colors) {
    int mask = 0;
    for (JsonElement color : colors) {
      mask |= switch (color.getAsString()) {
        case "red" -> 0xff0000;
        case "green" -> 0x00ff00;
        default -> 0x0000ff;
      };
    }
    return mask;
  }
}
