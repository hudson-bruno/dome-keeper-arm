/* Halve either axis of an RGBA8 image.
 * pick = 0: box filter on premultiplied colour, for painted images.
 * pick = 1: keep the most frequent pixel of each block. Needed for sprites whose red and blue values are indices
 *           into the game's palettes: a mean of two indices would be an unrelated colour. */
#include <stdint.h>
#include <string.h>
void halve(const unsigned char *s, int w, int h, int hx, int hy, int pick, unsigned char *d) {
  int nw = w >> hx, nh = h >> hy;
  for (int y = 0; y < nh; y++) for (int x = 0; x < nw; x++, d += 4) {
    const unsigned char *p[4]; int n = 0;
    for (int j = 0; j <= hy; j++) for (int i = 0; i <= hx; i++)
      p[n++] = s + 4 * ((size_t)((y << hy) + j) * w + (x << hx) + i);
    if (pick) {
      int best = 0, votes = -1;
      for (int i = 0; i < n; i++) {
        int v = 0;
        for (int j = 0; j < n; j++) v += (p[i][3] == 0 && p[j][3] == 0) || !memcmp(p[i], p[j], 4);
        /* on a tie a visible pixel wins, so thin lines survive */
        v = 2 * v + (p[i][3] != 0);
        if (v > votes) { votes = v; best = i; }
      }
      memcpy(d, p[best], 4);
    } else {
      unsigned a = 0, c[3] = {0, 0, 0};
      for (int i = 0; i < n; i++) { for (int k = 0; k < 3; k++) c[k] += p[i][k] * p[i][3]; a += p[i][3]; }
      for (int k = 0; k < 3; k++) d[k] = a ? (c[k] + a / 2) / a : 0;
      d[3] = (a + n / 2) / n;
    }
  }
}
