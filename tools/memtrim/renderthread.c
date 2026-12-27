/* Part of memtrim.so. PORT_RENDER_THREAD=1 repairs "--render-thread separate" of Godot 4.3 (OpenGL), so that the game's scripts run on one
 * core while the last picture is drawn on another. Two things are wrong in 4.3:
 * 1. The drawing thread never gets the graphics context: EGLManager lets go of it on the main thread, but still believes it is current.
 * 2. The queue between the two threads stays locked while a picture is drawn, so the main thread stops at its next drawing command until
 *    the picture is done, and every command wakes the drawing thread. Godot allows a command to open the queue while it runs (its thread
 *    pool does so when a command waits); here the queue is open from the first canvas draw of a picture until it is shown, and the
 *    drawing thread collects commands for a moment instead of waking up for each one.
 * PortMaster's "crusty" (consoles without a window system) answers eglMakeCurrent with yes and does nothing: it holds the context through
 * SDL, which asks for the real eglMakeCurrent itself. There the context is handed over with SDL's own calls (crusty_make, rt_look).
 * PORT_RENDER_THREAD=2 also prints what happens. Without the variable every call goes through unchanged. */
typedef unsigned long size_t;
typedef int (*lock_t)(void *);
typedef int (*wait_t)(void *, void *);
typedef unsigned (*current_t)(void *, void *, void *, void *);
typedef unsigned (*swap_t)(void *, void *);
typedef void (*arrays_t)(unsigned, int, int, int);
typedef void (*elements_t)(unsigned, int, unsigned, const void *, int);
struct timespec { long s, ns; };
extern void *dlsym(void *, const char *), *dlvsym(void *, const char *, const char *);
#ifdef __aarch64__
#define COND_VERSION "GLIBC_2.17"
#else
#define COND_VERSION "GLIBC_2.3.2" /* plain dlsym finds an older one, for another kind of condition variable */
#endif
extern char *getenv(const char *);
extern int atoi(const char *), dprintf(int, const char *, ...), gettid(void), usleep(unsigned), clock_gettime(int, struct timespec *);
#define NEXT(kind, name) ((kind)dlsym((void *)-1l, name)) /* RTLD_NEXT */
int rt_on;
extern void *plain_dlsym(void *, const char *); /* nodepth.c */
static __thread int drawing_thread __attribute__((tls_model("initial-exec")));
static lock_t next_lock, next_unlock;
static wait_t next_wait;
static current_t next_current;
static swap_t next_swap;
static arrays_t next_arrays;
static elements_t next_elements;
static void *context[4];
static int free_from;                 /* the thread that let go of the context, or 0 */
static void *held[16], *likely;       /* only the drawing thread uses these: the locks it holds, in order */
static int depth, seen;
static void *volatile queue;          /* the lock of Godot's command queue, once known */
static volatile int opened, waiting, hurry; /* the queue is open for this picture; another thread waits for an answer; draw at once */
static int hold = 1;                  /* PORT_RENDER_HOLD: see show() */
static long waits, waited, shown, drawn, held_us, opened_at; /* only for PORT_RENDER_THREAD=2 */
static long now_us(void) { struct timespec t; clock_gettime(1, &t); return t.s * 1000000 + t.ns / 1000; }
static int same(const char *a, const char *b) { while (*a && *a == *b) a++, b++; return *a == *b; }

int pthread_mutex_lock(void *m) {
  if (!next_lock) next_lock = NEXT(lock_t, "pthread_mutex_lock");
  if (!drawing_thread) return next_lock(m);
  if (m == queue && !opened && !hurry) /* let commands gather for up to a millisecond, unless somebody waits for an answer */
    for (int i = 0; i < 8 && !waiting && !hurry; i++) usleep(60);
  int r = next_lock(m);
  if (m == queue) hurry = 0;
  if (depth < 16) held[depth] = m;
  depth++;
  return r;
}
int pthread_mutex_unlock(void *m) {
  if (!next_unlock) next_unlock = NEXT(lock_t, "pthread_mutex_unlock");
  if (!drawing_thread) return next_unlock(m);
  for (int i = depth < 16 ? depth - 1 : 15; i >= 0; i--)
    if (held[i] == m) { for (depth--; i < depth && i < 15; i++) held[i] = held[i + 1]; break; }
  if (opened && m == queue) { opened = 0; return 0; } /* a picture that was not shown: the queue is open already */
  return next_unlock(m);
}
#ifndef __aarch64__ /* a PC's C library still has the older kind: it stays as it is */
int old_wait(void *c, void *m) { return ((wait_t)dlvsym((void *)-1l, "pthread_cond_wait", "GLIBC_2.2.5"))(c, m); }
__asm__(".symver old_wait, pthread_cond_wait@GLIBC_2.2.5\n.symver new_wait, pthread_cond_wait@@GLIBC_2.3.2");
#define pthread_cond_wait new_wait
#endif
int pthread_cond_wait(void *c, void *m) {
  if (!next_wait) next_wait = (wait_t)dlvsym((void *)-1l, "pthread_cond_wait", COND_VERSION);
  if (!queue || m != queue || drawing_thread) return next_wait(c, m);
  __atomic_add_fetch(&waiting, 1, __ATOMIC_SEQ_CST);
  long t = now_us();
  int r = next_wait(c, m);
  waits++; waited += now_us() - t;
  __atomic_sub_fetch(&waiting, 1, __ATOMIC_SEQ_CST);
  hurry = 1; /* the main thread waits for the last picture just before it asks for the next one */
  return r;
}
static void open_queue(void) {
  if (opened || !queue || !drawing_thread || !depth || held[0] != queue) return;
  opened = 1;
  opened_at = now_us();
  next_unlock(queue);
}
static void arrays(unsigned mode, int first, int count, int instances) { open_queue(); next_arrays(mode, first, count, instances); }
static void elements(unsigned mode, int count, unsigned type, const void *at, int instances) { open_queue(); next_elements(mode, count, type, at, instances); }
static unsigned show(swap_t next, void *display, void *surface) {
  unsigned r = next(display, surface);
  if (opened) {
    long t = now_us();
    drawn += t - opened_at;
    /* Godot now tells the main thread that the picture is done. The game sometimes waits for that message and then reads a picture it has
     * just changed. So the message must not arrive in the middle of the main thread's next frame: stay here until that thread waits. */
    if (hold) while (!waiting && now_us() - t < 100000) usleep(50);
    held_us += now_us() - t;
    if (rt_on > 1 && ++shown == 300) {
      dprintf(2, "[render thread] per picture: draws %ld us, holds %ld us; the main thread waits %ld.%ld times, %ld us\n",
              drawn / shown, held_us / shown, waits / shown, waits * 10 / shown % 10, waited / shown);
      shown = drawn = held_us = waits = waited = 0;
    }
    next_lock(queue);
    opened = 0;
  }
  else if (!queue && drawing_thread && depth == 1) { /* the one lock held while a picture is shown is the queue's */
    seen = held[0] == likely ? seen + 1 : 0;
    likely = held[0];
    if (seen == 5) { queue = likely; if (rt_on > 1) dprintf(2, "[render thread] found the queue\n"); }
  }
  return r;
}
/* crusty: its eglMakeCurrent is a dummy, SDL has the window and the context. */
typedef int (*sdl_make_t)(void *, void *);
typedef void *(*sdl_get_t)(void);
static void *sdl_window, *sdl_context;
static sdl_make_t sdl_make;
static current_t crusty;   /* its eglMakeCurrent, once Godot has asked for it */
static void *sdl_library;  /* the SDL that crusty uses */
static int sdl_find(void) {
  if (sdl_make) return 1;

  void *sdl = sdl_library;
  if (!crusty || !sdl) return 0;
  sdl_get_t window = (sdl_get_t)dlsym(sdl, "SDL_GL_GetCurrentWindow"), current = (sdl_get_t)dlsym(sdl, "SDL_GL_GetCurrentContext");
  sdl_make_t make = (sdl_make_t)dlsym(sdl, "SDL_GL_MakeCurrent");
  if (!window || !current || !make) return 0;
  sdl_window = window(); sdl_context = current();
  if (rt_on > 1) dprintf(2, "[render thread] crusty: SDL window %p, context %p on thread %d\n", sdl_window, sdl_context, gettid());
  if (sdl_window && sdl_context) sdl_make = make;
  return sdl_make != 0;
}
static swap_t crusty_swap; /* Godot's there. SDL's own call inside it must not wait: SDL puts the picture on the screen only after that. */
static unsigned swap(void *display, void *surface) { return crusty_swap ? next_swap(display, surface) : show(next_swap, display, surface); }
static unsigned swap_crusty(void *display, void *surface) { return show(crusty_swap, display, surface); }
static unsigned make_current(void *display, void *draw, void *read, void *c) {
  if (rt_on > 1) dprintf(2, "[render thread] eglMakeCurrent(%p) on thread %d\n", c, gettid());
  if (c) context[0] = display, context[1] = draw, context[2] = read, context[3] = c, free_from = 0;
  else if (context[3] && !crusty) free_from = gettid();
  return next_current(display, draw, read, c);
}
/* What Godot gets there. */
static unsigned crusty_make(void *display, void *draw, void *read, void *c) {
  if (rt_on > 1) dprintf(2, "[render thread] Godot: eglMakeCurrent(%p) on thread %d\n", c, gettid());
  if (!c && !drawing_thread && sdl_find()) {
    int r = sdl_make(sdl_window, 0);
    free_from = gettid();
    if (rt_on > 1) dprintf(2, "[render thread] crusty: let go, %d\n", r);
  }
  return crusty(display, draw, read, c);
}
/* The drawing thread's first call is a look-up of the GL functions: take the context there. */
void rt_look(void) {
  if (!free_from || free_from == gettid()) return;
  free_from = 0;
  char *v = getenv("PORT_RENDER_HOLD");
  if (v) hold = atoi(v);
  if (!next_lock) next_lock = NEXT(lock_t, "pthread_mutex_lock");
  if (!next_unlock) next_unlock = NEXT(lock_t, "pthread_mutex_unlock");
  unsigned ok = sdl_make ? !sdl_make(sdl_window, sdl_context) : next_current(context[0], context[1], context[2], context[3]);
  drawing_thread = 1;
  dprintf(2, "[render thread] takes the graphics context: %u\n", ok);
}
/* Every look-up in a library passes here. The answer replaces "found" unless it is 0. Godot asks crusty's libEGL.so.1, a second copy of
 * the preloaded library; crusty asks SDL. */
void *rt_library(void *library, const char *name, void *found) {
  if (!found || !name) return 0;
  if (name[0] == 'S' && same(name, "SDL_GL_MakeCurrent")) sdl_library = library;
  int current = same(name, "eglMakeCurrent");
  if ((!current && !same(name, "eglSwapBuffers")) || !plain_dlsym(library, "backend_getProcAddress")) return 0;
  if (!current) { crusty_swap = (swap_t)found; return (void *)swap_crusty; }
  crusty = (current_t)found;
  if (rt_on > 1) dprintf(2, "[render thread] crusty: in front of its eglMakeCurrent\n");
  return (void *)crusty_make;
}
int rt_wants(const char *n) {
  return n && ((n[0] == 'e' && (same(n, "eglMakeCurrent") || same(n, "eglSwapBuffers"))) ||
               (n[0] == 'g' && n[1] == 'l' && n[2] == 'D' && (same(n, "glDrawArraysInstanced") || same(n, "glDrawElementsInstanced"))));
}
#define WRAP(next, kind, own) { if (next && next != (kind)found) return found; next = (kind)found; return (void *)own; }
void *rt_wrap(const char *n, void *found) { /* like wrap() in nodepth.c: in front of the first one found */
  if (!found) return found;
  if (n[3] == 'M') WRAP(next_current, current_t, make_current)
  if (n[3] == 'S') WRAP(next_swap, swap_t, swap)
  if (n[6] == 'A') WRAP(next_arrays, arrays_t, arrays)
  WRAP(next_elements, elements_t, elements)
}
