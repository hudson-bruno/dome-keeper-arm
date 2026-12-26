/* Part of memtrim.so. Godot 4.3 draws everything in 2D with one general shader, which checks for every single pixel whether it belongs to a
 * letter of an "MSDF" or an "LCD" font. No font of this game is of these kinds, but the checks and what they guard are most of the work:
 * a plain picture takes a Mali-G31 7 cycles for a pixel with them and 2 without. This takes them out of the shader's text before the driver
 * compiles it. Godot keeps compiled shaders in user://shader_cache and knows nothing of this: empty it when this setting changes.
 * LIGHTER=0 turns it off, LIGHTER=2 also prints. */
typedef unsigned long size_t;
typedef void (*source_t)(unsigned, int, const char *const *, const int *);
extern char *getenv(const char *), *strstr(const char *, const char *);
extern void *malloc(size_t), free(void *), *memcpy(void *, const void *, size_t);
extern size_t strlen(const char *);
extern int atoi(const char *), dprintf(int, const char *, ...);
static source_t next_source;
static int on = -1;
static const char *checks[] = {"bool(read_draw_data_flags & FLAGS_USE_MSDF)", "bool(read_draw_data_flags & FLAGS_USE_LCD)"};
static void source(unsigned shader, int count, const char *const *text, const int *lengths) {
  size_t size = 1;
  for (int i = 0; i < count; i++) size += lengths && lengths[i] >= 0 ? (size_t)lengths[i] : strlen(text[i]);
  char *all = malloc(size), *end = all;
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
  return (void *)source;
}
