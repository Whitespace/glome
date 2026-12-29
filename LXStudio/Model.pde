import heronarts.lx.model.*;
import java.util.Collections;
import java.util.List;

LXModel buildGlome() {
  return new Glome();
}

public static class Glome extends LXModel {
  
  // Address of the PixLite
  public static String host;

  // Number of LEDs on each panel, in output order
  public static final List<Integer> panelSizes = new java.util.ArrayList<Integer>();

  // Broken LEDs, each as its pixel index and a mask of the colors that don't work
  public static final List<int[]> broken = new java.util.ArrayList<int[]>();

  public Glome() {
    super(new Fixture());
  }
  
  public static class Fixture extends LXAbstractFixture {
    Fixture() {
      try {
        JSONObject file = applet.loadJSONObject(CONFIG_FILE);
        host = file.getString("host");
        JSONArray panels = file.getJSONArray("Pixels");
        for (int i = 0; i < panels.size(); ++i) {
          JSONArray panel = panels.getJSONArray(i);
          panelSizes.add(panel.size());
            for (int j = 0; j < panel.size(); ++j) {
              JSONObject pixel = panel.getJSONObject(j);
              float x = pixel.getFloat("x");
              float y = pixel.getFloat("y");
              float z = pixel.getFloat("z");
              addPoint(new LXPoint(x, y, z));
            }
        }
        loadBroken(file);
      } catch (NullPointerException x) {
        println("Fuck my life");
      }
    }

    private void loadBroken(JSONObject file) {
      if (!file.hasKey("broken")) return;
      JSONArray list = file.getJSONArray("broken");
      JSONArray mapping = file.getJSONArray("mapping");
      for (int i = 0; i < list.size(); ++i) {
        JSONObject led = list.getJSONObject(i);
        int output = 0;
        for (int j = 0; j < mapping.size(); ++j) {
          JSONObject entry = mapping.getJSONObject(j);
          if (entry.getInt("panel") == led.getInt("panel")) output = entry.getInt("output");
        }
        // Pixels are in output order, so skip the panels on lower outputs
        int index = led.getInt("led") - 1;
        int place = 0;
        for (int j = 0; j < mapping.size(); ++j) {
          if (mapping.getJSONObject(j).getInt("output") < output) index += panelSizes.get(place++);
        }
        int mask = 0;
        for (String name : led.getJSONArray("colors").getStringArray()) {
          mask |= name.equals("red") ? 0xff0000 : name.equals("green") ? 0x00ff00 : 0x0000ff;
        }
        broken.add(new int[] { index, mask });
      }
    }
  }
}
