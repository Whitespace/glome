package glome;

import heronarts.lx.LX;
import heronarts.lx.LXCategory;
import heronarts.lx.color.LXColor;
import heronarts.lx.model.LXPoint;
import heronarts.lx.parameter.CompoundParameter;
import heronarts.lx.pattern.LXPattern;

/** A ring that spreads from a random LED and fades */
@LXCategory("Glome")
public class Ripple extends LXPattern {

  private static final double UNITS_PER_MS = 0.05;

  public final CompoundParameter duration = new CompoundParameter("Duration", 1000, 100, 5000)
    .setUnits(CompoundParameter.Units.MILLISECONDS)
    .setDescription("How long each ripple lasts");

  public final CompoundParameter thickness = new CompoundParameter("Thickness", 10, 1, 80)
    .setDescription("Thickness of the ring");

  private double age = Double.POSITIVE_INFINITY;
  private float x, y, z;

  public Ripple(LX lx) {
    super(lx);
    addParameter("duration", this.duration);
    addParameter("thickness", this.thickness);
  }

  @Override
  protected void run(double deltaMs) {
    if (model.size == 0) return;
    double duration = this.duration.getValue();
    double thickness = this.thickness.getValue();

    this.age += deltaMs;
    if (this.age >= duration) {
      this.age = 0;
      LXPoint center = model.points[(int) (Math.random() * model.size)];
      this.x = center.x;
      this.y = center.y;
      this.z = center.z;
    }

    double radius = this.age * UNITS_PER_MS;
    double brightness = 1 - Math.pow(this.age / duration, 3);

    for (LXPoint p : model.points) {
      double dx = p.x - this.x, dy = p.y - this.y, dz = p.z - this.z;
      double fromRing = Math.abs(Math.sqrt(dx * dx + dy * dy + dz * dz) - radius + thickness) / thickness;
      colors[p.index] = fromRing < 1
        ? LXColor.gray(100 * brightness * (1 - Math.pow(fromRing, 3)))
        : LXColor.BLACK;
    }
  }
}
