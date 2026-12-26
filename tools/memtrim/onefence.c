/* Part of memtrim.so. Godot 4.3 (OpenGL) asks for a fence after every canvas layer it draws, about 11 in a frame, only to know later whether
 * a buffer is free again. On a GPU that draws in tiles each fence ends the drawing pass: the whole picture goes to memory and is read back
 * for the next layer. Here all fences of a frame are one, made just before the picture is shown. Until then it counts as not reached,
 * which is what Godot would see anyway. ONEFENCE=0 turns it off. */
typedef void *(*fence_t)(unsigned, unsigned);
typedef void (*status_t)(void *, unsigned, int, int *, int *);
typedef unsigned (*wait_t)(void *, unsigned, unsigned long);
typedef void (*delete_t)(void *);
typedef unsigned (*swap_t)(void *, void *);
extern char *getenv(const char *);
struct frame { void *real; int users; };
static struct frame frames[64], *now;  /* now: the frame that is being drawn, once it has a fence */
static fence_t next_fence;
static status_t next_status;
static wait_t next_wait;
static delete_t next_delete;
static swap_t next_swap;
static int same(const char *a, const char *b) { while (*a && *a == *b) a++, b++; return *a == *b; }
static struct frame *ours(void *f) { return (struct frame *)f >= frames && (struct frame *)f < frames + 64 ? f : 0; }
static void make_real(void) {
  if (now && now->users && !now->real) now->real = next_fence(0x9117, 0); /* GL_SYNC_GPU_COMMANDS_COMPLETE */
  now = 0;
}
static void *fence(unsigned condition, unsigned flags) {
  if (!next_swap || !next_status || !next_wait || !next_delete) return next_fence(condition, flags);
  for (int i = 0; i < 64 && !now; i++)
    if (!frames[i].users) now = &frames[i], now->real = 0;
  if (!now) return next_fence(condition, flags);
  now->users++;
  return now;
}
static void status(void *f, unsigned what, int room, int *length, int *value) {
  struct frame *o = ours(f);
  if (o && !o->real) {
    if (length) *length = 1;
    if (room > 0) *value = what == 0x9114 ? 0x9118 : 0; /* GL_SYNC_STATUS: GL_UNSIGNALED */
  } else next_status(o ? o->real : f, what, room, length, value);
}
static unsigned wait(void *f, unsigned flags, unsigned long time) {
  struct frame *o = ours(f);
  if (o && !o->real) make_real();
  return next_wait(o ? o->real : f, flags, time);
}
static void delete(void *f) {
  struct frame *o = ours(f);
  if (!o) { next_delete(f); return; }
  if (--o->users) return;
  if (o->real) next_delete(o->real);
  o->real = 0;
}
static unsigned swap(void *display, void *surface) { make_real(); return next_swap(display, surface); }
int of_wants(const char *n) { return n && n[0] == 'e' && same(n, "eglSwapBuffers"); }
#define WRAP(name, next, kind, own) if (same(n, name)) { if (next && next != (kind)found) return found; next = (kind)found; return (void *)own; }
void *of_wrap(const char *n, void *found) { /* like wrap() in nodepth.c: in front of the first one found */
  static int on = -1;
  if (on < 0) { char *v = getenv("ONEFENCE"); on = !(v && *v == '0'); }
  if (!on || !found || !n) return found;
  WRAP("glFenceSync", next_fence, fence_t, fence)
  WRAP("glGetSynciv", next_status, status_t, status)
  WRAP("glClientWaitSync", next_wait, wait_t, wait)
  WRAP("glDeleteSync", next_delete, delete_t, delete)
  WRAP("eglSwapBuffers", next_swap, swap_t, swap)
  return found;
}
