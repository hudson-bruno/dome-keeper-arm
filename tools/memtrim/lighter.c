/* Part of memtrim.so. Godot 4.3 draws everything in 2D with one general shader, which checks for every single pixel whether it belongs to a
 * letter of an "MSDF" or an "LCD" font. No font of this game is of these kinds, but the checks and what they guard are most of the work:
 * a plain picture takes a Mali-G31 7 cycles for a pixel with them and 2 without. This takes them out of the shader's text before the driver
 * compiles it. Godot keeps compiled shaders in user://shader_cache and knows nothing of this: empty it when this setting changes.
 * LIGHTER=0 turns it off, LIGHTER=2 also prints.
 * Built for the HY320 (-DHY320), it also adds the game's colour curve for canvases that stubs/hy320/PortCombine.gd draws straight onto the last
 * picture: those have a modulation with an alpha a little over 1. The texture read in there is never used, but makes the compiler skip the whole
 * block instead of doing it for all. And it repairs POINT_SIZE in 2D shaders: Godot 4.3 writes the assignment but forgets the switch for the
 * variable; PortSnow.gd needs it. DK_HUD_GRADE=1 and DK_POINTS=1 in the environment tell the game that these are in place. */
typedef unsigned long size_t;
typedef void (*source_t)(unsigned, int, const char *const *, const int *);
extern char *getenv(const char *), *strstr(const char *, const char *);
extern void *malloc(size_t), free(void *), *memcpy(void *, const void *, size_t);
extern size_t strlen(const char *);
extern int atoi(const char *), dprintf(int, const char *, ...);
static source_t next_source;
static int on = -1;
static const char *checks[] = {"bool(read_draw_data_flags & FLAGS_USE_MSDF)", "bool(read_draw_data_flags & FLAGS_USE_LCD)"};
#ifdef HY320
extern int setenv(const char *, const char *, int);
static const char point_switch[] = "#ifdef USE_POINT_SIZE", point_on[] = "#if 1                ";
static const char last_line[] = "\tfrag_color = color;";
static const char curve[] = "\tif (canvas_modulation.a > 1.001) {\n\t\tvec3 c = clamp(color.rgb, 0.0, 1.0);\n"
  "\t\tif (canvas_modulation.b < 0.5) c = textureLod(color_texture, uv, 0.0).rgb;\n"
  "\t\tcolor.rgb = clamp(((vec3(-0.41001, 0.17108, 1.23709) * c + vec3(0.47852, -0.28583, -1.80251)) * c + vec3(0.94216, 1.12668, 1.59859)) * c"
  " - vec3(0.01146, 0.01849, 0.04441), 0.0, 1.0);\n\t}\n";
#define EXTRA sizeof curve
#else
#define EXTRA 0
#endif
static void source(unsigned shader, int count, const char *const *text, const int *lengths) {
  size_t size = 1;
  for (int i = 0; i < count; i++) size += lengths && lengths[i] >= 0 ? (size_t)lengths[i] : strlen(text[i]);
  char *all = malloc(size + EXTRA), *end = all;
  if (!all) { next_source(shader, count, text, lengths); return; }
  for (int i = 0; i < count; i++) {
    size_t n = lengths && lengths[i] >= 0 ? (size_t)lengths[i] : strlen(text[i]);
    memcpy(end, text[i], n);
    end += n;
  }
  *end = 0;
  int found = 0;
  for (int i = 0; i < 2; i++)
    for (char *at = all; (at = strstr(at, checks[i])); found++) { /* the same length, so nothing moves */
      size_t n = strlen(checks[i]);
      memcpy(at, "false", 5);
      for (size_t k = 5; k < n; k++) at[k] = ' ';
    }
#ifdef HY320
  if (strstr(all, "\tpoint_size=")) /* only in the text that comes from a shader of the game or the port */
    for (char *p = all; (p = strstr(p, point_switch)); found++) memcpy(p, point_on, sizeof point_on - 1);
  char *at = strstr(all, "canvas_modulation") ? strstr(all, last_line) : 0;
  if (at) {
    size_t rest = strlen(at) + 1, n = sizeof curve - 1;
    for (size_t k = rest; k--;) at[k + n] = at[k];
    memcpy(at, curve, n);
    found++;
  }
#endif
  if (on > 1) dprintf(2, "[lighter] shader %u: %d checks taken out\n", shader, found);
  if (found) next_source(shader, 1, (const char *const *)&all, 0);
  else next_source(shader, count, text, lengths);
  free(all);
}
static int same(const char *a, const char *b) { while (*a && *a == *b) a++, b++; return *a == *b; }
void *li_wrap(const char *n, void *found) { /* like wrap() in nodepth.c: in front of the first one found */
  if (on < 0) { char *v = getenv("LIGHTER"); on = v && *v ? atoi(v) : 1; }
  if (!on || !found || !n || !same(n, "glShaderSource") || (next_source && next_source != (source_t)found)) return found;
  next_source = (source_t)found;
#ifdef HY320
  setenv("DK_HUD_GRADE", "1", 1);
  setenv("DK_POINTS", "1", 1);
#endif
  return (void *)source;
}
