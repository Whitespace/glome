package glome;

import heronarts.lx.LX;
import heronarts.lx.LXCategory;
import heronarts.lx.color.LXColor;
import heronarts.lx.model.LXPoint;
import heronarts.lx.parameter.CompoundParameter;
import heronarts.lx.pattern.LXPattern;

/** Random LEDs at random brightness, new ones every frame */
@LXCategory("Glome")
public class Sparkle extends LXPattern {

  public final CompoundParameter rate = new CompoundParameter("Rate", 10, 0, 100)
    .setUnits(CompoundParameter.Units.PERCENT)
    .setDescription("How many LEDs are lit");

  public Sparkle(LX lx) {
    super(lx);
    addParameter("rate", this.rate);
  }

  @Override
  protected void run(double deltaMs) {
    double rate = this.rate.getValue() / 100;
    for (LXPoint p : model.points) {
      colors[p.index] = Math.random() < rate ? LXColor.gray(Math.random() * 100) : LXColor.BLACK;
    }
  }
}
