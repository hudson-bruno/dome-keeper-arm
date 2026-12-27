/* While a level runs, Linux drops most of the engine's program code from memory (41 MB after loading, 11 MB some minutes later), because the game
 * and its pictures need the room. Whatever is used again, such as the upgrades menu, then has to come back from the card, about 8 ms a piece, while the
 * game stands still. This keeps the parts of the engine that are in memory, and those used from then on, for as long as PORT_KEEP_CODE is 1.
 * The start script sets it to 0, the game's side (PortStart.gd) to 1 in a level and back to 0 after it. Without the variable nothing is done.
 * The variable always exists before the threads start, so changing it only exchanges one pointer. */
typedef unsigned long size_t;
extern long syscall(long, ...), read(int, void *, size_t);
extern int open(const char *, int, ...), close(int), dprintf(int, const char *, ...);
extern int pthread_create(unsigned long *, const void *, void *(*)(void *), void *) __attribute__((weak)), pthread_detach(unsigned long) __attribute__((weak));
extern unsigned sleep(unsigned);
extern char *getenv(const char *);
extern unsigned long getauxval(unsigned long);
#ifdef __aarch64__
enum { MLOCK2 = 284, MUNLOCK = 229 };
#else
enum { MLOCK2 = 325, MUNLOCK = 150 };
#endif
static unsigned long from, to; /* the engine's code: the mapping that holds the program's entry point */

static unsigned long hex(const char **s) {
  unsigned long v = 0;
  for (;; ++*s) { char c = **s; if (c >= '0' && c <= '9') v = v * 16 + c - '0'; else if (c >= 'a' && c <= 'f') v = v * 16 + c - 'a' + 10; else return v; }
}
static int find_code(void) {
  unsigned long entry = getauxval(9 /* AT_ENTRY */); static char buf[4096]; char line[64]; int f = open("/proc/self/maps", 0), n = 0; long got;
  if (f < 0) return 0;
  while (!to && (got = read(f, buf, sizeof buf)) > 0)
    for (long i = 0; i < got && !to; i++) {
      if (buf[i] != '\n') { if (n < 63) line[n++] = buf[i]; continue; }
      line[n] = 0; n = 0; const char *s = line; unsigned long a = hex(&s), b = 0;
      if (*s == '-') { s++; b = hex(&s); }
      if (entry >= a && entry < b) from = a, to = b;
    }
  close(f); return to != 0;
}
static void *watch(void *unused) {
  int now = 0; char *v;
  while ((v = getenv("PORT_KEEP_CODE"))) {
    int want = *v == '1';
    if (want != now) {
      long r = want ? syscall(MLOCK2, from, to - from, 1L /* only what is or gets loaded */) : syscall(MUNLOCK, from, to - from);
      dprintf(2, "[keepcode] %s %d MB of program code%s\n", want ? "keeping what is used of" : "released", (int)((to - from) >> 20), r ? ": refused" : "");
      if (r) return unused; /* not allowed here: the game runs as before */
      now = want;
    }
    sleep(1);
  }
  return unused;
}
__attribute__((constructor)) static void start(void) {
  unsigned long t; char *v = getenv("PORT_KEEP_CODE");
  if (v && *v && pthread_create && find_code() && !pthread_create(&t, 0, watch, 0) && pthread_detach) pthread_detach(t);
}
