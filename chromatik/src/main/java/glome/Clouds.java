package glome;

import heronarts.lx.LX;
import heronarts.lx.LXCategory;
import heronarts.lx.color.LXColor;
import heronarts.lx.model.LXPoint;
import heronarts.lx.parameter.CompoundParameter;
import heronarts.lx.pattern.LXPattern;

// Drifting noise clouds, after Micah Scott's grid8x8_noise_simple
// https://github.com/scanlime/fadecandy/blob/master/examples/processing/grid8x8_noise_simple/grid8x8_noise_simple.pde
@LXCategory("Glome")
public class Clouds extends LXPattern {

  public final CompoundParameter speed = new CompoundParameter("Speed", 50, 1, 500)
    .setDescription("Speed of the clouds");

  public final CompoundParameter noisiness = new CompoundParameter("Noisiness", 500, 5, 1000)
    .setDescription("Brightness of the clouds");

  public final CompoundParameter level = new CompoundParameter("Level", 0.5, 0, 1)
    .setDescription("Scales Noisiness");

  public final CompoundParameter saturation = new CompoundParameter("Saturation", 100, 0, 100)
    .setDescription("Saturation of the clouds");

  public final CompoundParameter zoom = new CompoundParameter("Zoom", 10, 1, 100)
    .setDescription("Size of the clouds, from large to small");

  private double drift = 0;

  public Clouds(LX lx) {
    super(lx);
    addParameter("speed", this.speed);
    addParameter("noisiness", this.noisiness);
    addParameter("level", this.level);
    addParameter("saturation", this.saturation);
    addParameter("zoom", this.zoom);
  }

  @Override
  protected void run(double deltaMs) {
    this.drift += deltaMs * this.speed.getValue() / 1000000;
    double brightness = this.noisiness.getValue() * this.level.getValue();
    double saturation = this.saturation.getValue();
    double zoom = this.zoom.getValue() / 1000;
    double hue = Noise.at(this.drift, 0, 0) * 200;

    for (LXPoint p : model.points) {
      double n = Noise.at(this.drift + p.x * zoom, p.z * zoom, p.y * zoom);
      colors[p.index] = LXColor.hsb(hue, saturation, Math.min(100, brightness * n));
    }
  }
}
