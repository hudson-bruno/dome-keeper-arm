/* Preloaded into the game: gives memory that the game has freed, but that the C library still holds, back to the system.
 * Every MEMTRIM_SECONDS (default 10) it looks how much is held and returns it when that is more than MEMTRIM_MB (default 16).
 * Built without system headers or libraries; the few functions come from the device's own C library. */
typedef unsigned long size_t;
struct mallinfo { int arena, ordblks, smblks, hblks, hblkhd, usmblks, fsmblks, uordblks, fordblks, keepcost; };
struct timespec { long s, ns; };
extern struct mallinfo mallinfo(void);
extern int malloc_trim(size_t), dprintf(int, const char *, ...), unsetenv(const char *);
extern int pthread_create(unsigned long *, const void *, void *(*)(void *), void *) __attribute__((weak));
extern int atoi(const char *), clock_gettime(int, struct timespec *);
extern int pthread_detach(unsigned long) __attribute__((weak));
extern unsigned sleep(unsigned);
extern char *getenv(const char *);
static int number(const char *n, int d) { char *v = getenv(n); return v && *v ? atoi(v) : d; }
static void *loop(void *unused) {
  int every = number("MEMTRIM_SECONDS", 10), limit = number("MEMTRIM_MB", 16), log = number("MEMTRIM_LOG", 0), last = 0;
  for (;;) {
    sleep(every);
    struct mallinfo a = mallinfo();
    int held = (unsigned)a.fordblks >> 20; struct timespec t0, t1;
    if (held < limit || held - last < limit / 2) { if (held < last) last = held; continue; }
    clock_gettime(1, &t0); malloc_trim(0); clock_gettime(1, &t1);
    last = held; /* fordblks still counts returned pages, so wait until clearly more is free */
    if (log) dprintf(2, "[memtrim] heap %d MB, in use %d, free %d, large %d; %ld ms\n", (unsigned)a.arena >> 20, (unsigned)a.uordblks >> 20, held,
                     (unsigned)a.hblkhd >> 20, (t1.s - t0.s) * 1000 + (t1.ns - t0.ns) / 1000000);
  }
  return unused;
}
__attribute__((constructor)) static void start(void) {
  unsigned long t;
  unsetenv("LD_PRELOAD"); /* only the game itself, not the programs that it starts */
  if (pthread_create && !pthread_create(&t, 0, loop, 0) && pthread_detach) pthread_detach(t);
}
