package glome;

/** Four octaves of smooth noise between 0 and 1, with the same character as Processing's noise() */
final class Noise {

  private Noise() {}

  static double at(double x, double y, double z) {
    double sum = 0;
    double amount = 0.5;
    for (int octave = 0; octave < 4; ++octave) {
      sum += amount * smooth(x, y, z, octave);
      amount /= 2;
      x *= 2;
      y *= 2;
      z *= 2;
    }
    return sum;
  }

  private static double smooth(double x, double y, double z, int octave) {
    int ix = (int) Math.floor(x), iy = (int) Math.floor(y), iz = (int) Math.floor(z);
    double fx = ease(x - ix), fy = ease(y - iy), fz = ease(z - iz);
    double sum = 0;
    for (int corner = 0; corner < 8; ++corner) {
      int dx = corner & 1, dy = corner >> 1 & 1, dz = corner >> 2;
      sum += random(ix + dx, iy + dy, iz + dz, octave)
        * (dx == 0 ? 1 - fx : fx) * (dy == 0 ? 1 - fy : fy) * (dz == 0 ? 1 - fz : fz);
    }
    return sum;
  }

  private static double ease(double t) {
    return 0.5 * (1 - Math.cos(t * Math.PI));
  }

  private static double random(int x, int y, int z, int octave) {
    int h = x * 0x1b873593 ^ y * 0x5bd1e995 ^ z * 0x27d4eb2f ^ octave * 0x165667b1;
    h = (h ^ h >>> 16) * 0x85ebca6b;
    h = (h ^ h >>> 13) * 0xc2b2ae35;
    return ((h ^ h >>> 16) >>> 1) / (double) Integer.MAX_VALUE;
  }
}
