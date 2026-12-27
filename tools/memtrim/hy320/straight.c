/* Part of memtrim.so. Godot 4.3 (OpenGL) draws the last picture upside down into a texture of its own and then copies all of it, turned over,
 * into the window: 2 ms of a frame on a Mali-G31 at 1280x720. Here the last picture is drawn into the window at once, and clip control
 * (GL_EXT_clip_control) turns it over. The copy is left out.
 * Which picture is the last one is learned from the copies themselves. A frame goes straight only when it starts with clearing that picture.
 * Whoever wants to read the picture during the frame gets it copied back first, and the next two seconds go Godot's way again.
 * Reading it after the frame (a screenshot) finds an old picture the first time and the right one a few frames later.
 * STRAIGHT=0 turns it off, STRAIGHT=2 also prints what happens. */
typedef void (*bind_t)(unsigned, unsigned);
typedef void (*blit_t)(int, int, int, int, int, int, int, int, unsigned, unsigned);
typedef void (*clear_t)(unsigned);
typedef void (*box_t)(int, int, int, int);
typedef void (*attach_t)(unsigned, unsigned, unsigned, unsigned, int);
typedef void (*delete_t)(int, const unsigned *);
typedef unsigned (*swap_t)(void *, void *);
extern char *getenv(const char *);
extern int atoi(const char *), dprintf(int, const char *, ...);
extern void *gl_find(const char *); /* nodepth.c: the function that the program itself would get */
enum { READ = 0x8CA8, DRAW = 0x8CA9, BOTH = 0x8D40, COLOR = 0x4000, NEAREST = 0x2600, SCISSOR_TEST = 0x0C11 };
static bind_t next_bind, next_texture;
static blit_t next_blit;
static clear_t next_clear;
static box_t next_scissor;
static attach_t next_attach;
static delete_t next_delete;
static swap_t next_swap;
static bind_t clip_control;
static int on = -1, able = -1;
int st_off; /* tests set this to compare both ways */
#define PICTURES 1024
static unsigned holds[PICTURES];     /* framebuffer -> its colour texture */
static unsigned last, texture;       /* the last picture: Godot's framebuffer and its texture */
static int width, height, streak, copies, rest, turned, box[4];
static unsigned drawing, reading;    /* the framebuffers as Godot believes them to be */
static enum { UNTOUCHED, BOUND, STRAIGHT, GODOTS } frame; /* what became of the last picture in this frame */
static long went, repaired, asked, frames;
static int same(const char *a, const char *b) { while (*a && *a == *b) a++, b++; return *a == *b; }

static int is_able(void) {
  if (able >= 0) return able;
  able = 0;
  void (*integer)(unsigned, int *) = gl_find("glGetIntegerv");
  const char *(*string)(unsigned, unsigned) = gl_find("glGetStringi");
  clip_control = gl_find("glClipControlEXT");
  int n = 0;
  if (integer && string && clip_control && next_bind && next_texture && next_blit && next_clear && next_scissor && next_attach && next_delete && next_swap) {
    integer(0x821D, &n); /* GL_NUM_EXTENSIONS */
    for (int i = 0; i < n && !able; i++) { const char *e = string(0x1F03, i); able = e && same(e, "GL_EXT_clip_control"); }
  }
  dprintf(2, "[straight] %s\n", able ? "ready" : "not possible here");
  return able;
}
static int armed(void) { return last && streak >= 3 && !rest && !st_off && is_able(); }
static void turn(int over) {
  if (over == turned) return;
  clip_control(over ? 0x8CA2 : 0x8CA1, 0x935E); /* GL_UPPER_LEFT, GL_LOWER_LEFT; GL_NEGATIVE_ONE_TO_ONE */
  turned = over;
}
/* Somebody needs the last picture as Godot keeps it, in the middle of a frame that goes straight. */
static void repair(void) {
  unsigned char (*enabled)(unsigned) = gl_find("glIsEnabled");
  clear_t enable = gl_find("glEnable"), disable = gl_find("glDisable");
  int cut = enabled && enabled(SCISSOR_TEST);
  if (cut) disable(SCISSOR_TEST);
  turn(0);
  next_bind(READ, 0);
  next_bind(DRAW, last);
  next_blit(0, 0, width, height, 0, height, width, 0, COLOR, NEAREST);
  frame = GODOTS;
  next_bind(DRAW, drawing);
  next_bind(READ, reading);
  if (cut) { next_scissor(box[0], box[1], box[2], box[3]); enable(SCISSOR_TEST); }
  rest = 120;
  repaired++;
}
static void bind(unsigned target, unsigned buffer) {
  if (target == READ) {
    if (frame == STRAIGHT && buffer == last) repair();
    reading = buffer;
    next_bind(target, buffer);
    return;
  }
  drawing = buffer;
  if (target == BOTH) reading = buffer;
  if (buffer && buffer == last) {
    if (frame == STRAIGHT) { next_bind(target, 0); turn(1); return; }
    if (frame == UNTOUCHED && armed()) frame = BOUND;
  } else {
    if (frame == BOUND) frame = GODOTS; /* it was drawn on without clearing it first */
    if (turned) turn(0);
  }
  next_bind(target, buffer);
}
static void clear(unsigned what) {
  if (frame == BOUND && drawing == last && what & COLOR) {
    frame = STRAIGHT;
    next_bind(BOTH, 0);
    turn(1);
  }
  next_clear(turned ? COLOR : what); /* the window's depth is never used: do not make the GPU write it */
}
static void scissor(int x, int y, int w, int h) {
  box[0] = x, box[1] = y, box[2] = w, box[3] = h;
  next_scissor(x, turned ? height - y - h : y, w, h);
}
static void attach(unsigned target, unsigned where, unsigned kind, unsigned what, int level) {
  if (where == 0x8CE0) { /* GL_COLOR_ATTACHMENT0 */
    unsigned buffer = target == READ ? reading : drawing;
    if (target != READ) {
      if (frame == STRAIGHT && what && what == texture) repair();
      if (buffer && buffer == last && what != texture) last = streak = 0;
    }
    if (buffer < PICTURES) holds[buffer] = what;
  }
  next_attach(target, where, kind, what, level);
}
static void delete(int n, const unsigned *buffers) {
  for (int i = 0; i < n; i++) {
    if (!buffers[i]) continue;
    if (buffers[i] < PICTURES) holds[buffers[i]] = 0;
    if (buffers[i] == last) last = streak = 0;
    if (buffers[i] == drawing) drawing = 0;
    if (buffers[i] == reading) reading = 0;
  }
  next_delete(n, buffers);
}
static void bind_texture(unsigned kind, unsigned what) {
  if (what && what == texture && last) {
    if (frame == STRAIGHT) repair();
    else if (streak >= 3 && !rest) rest = 120, asked++;
  }
  next_texture(kind, what);
}
static void blit(int a, int b, int c, int d, int e, int f, int g, int h, unsigned what, unsigned how) {
  unsigned from = reading < PICTURES ? holds[reading] : 0;
  int whole = !drawing && from && what == COLOR && !a && !b && !e && !h && c == g && d == f;
  if (frame == STRAIGHT && from == texture) {
    if (whole && c == width && d == height) { went++; copies++; return; }
    repair();
  }
  if (!drawing) {
    if (!whole || copies++) streak = 0; /* a part, another size, or several pictures on the screen */
    else if (from == texture && last && c == width && d == height) streak++;
    else {
      texture = from, width = c, height = d, last = streak = 0;
      for (unsigned i = 1; i < PICTURES; i++) if (i != reading && holds[i] == from) last = i;
    }
  }
  next_blit(a, b, c, d, e, f, g, h, what, how);
}
static unsigned swap(void *display, void *surface) {
  if (turned) turn(0);
  frame = UNTOUCHED;
  copies = 0;
  if (rest) rest--;
  if (on > 1 && ++frames == 300) {
    dprintf(2, "[straight] of 300 frames %ld went straight; copied back %ld times, read afterwards %ld times\n", went, repaired, asked);
    frames = went = repaired = asked = 0;
  }
  return next_swap(display, surface);
}
int st_wants(const char *n) { return n && n[0] == 'e' && same(n, "eglSwapBuffers"); }
#define WRAP(name, next, kind, own) if (same(n, name)) { if (next && next != (kind)found) return found; next = (kind)found; return (void *)own; }
void *st_wrap(const char *n, void *found) { /* like wrap() in nodepth.c: in front of the first one found */
  if (on < 0) { char *v = getenv("STRAIGHT"); on = v && *v ? atoi(v) : 1; }
  if (!on || !found || !n) return found;
  WRAP("glBindFramebuffer", next_bind, bind_t, bind)
  WRAP("glBindTexture", next_texture, bind_t, bind_texture)
  WRAP("glBlitFramebuffer", next_blit, blit_t, blit)
  WRAP("glClear", next_clear, clear_t, clear)
  WRAP("glScissor", next_scissor, box_t, scissor)
  WRAP("glFramebufferTexture2D", next_attach, attach_t, attach)
  WRAP("glDeleteFramebuffers", next_delete, delete_t, delete)
  WRAP("eglSwapBuffers", next_swap, swap_t, swap)
  return found;
}
