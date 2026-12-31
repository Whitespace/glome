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

  public Glome() {
    super(loadPoints());
  }
  
  private static List<LXPoint> loadPoints() {
      List<LXPoint> points = new java.util.ArrayList<LXPoint>();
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
              points.add(new LXPoint(x, y, z));
            }
        }
      } catch (NullPointerException x) {
        println("Fuck my life");
      }
      return points;
  }
}
