/* Part of memtrim.so. On the R36S the vibration output (GPIO0_B7) may be the switch for the USB port's 5 V, so nothing may drive it
 * while a computer is connected. With PORT_NO_RUMBLE=1 every pad looks as if it cannot vibrate, and effects are refused.
 * All other device calls go through unchanged. */
extern void *dlsym(void *, const char *);
extern char *getenv(const char *);
extern int *__errno_location(void);
typedef int (*ioctl_t)(int, unsigned long, ...);
/* gptokeyb copies every press of the console's own pad to an "Xbox" pad that it creates, so the game would count each press twice.
 * With PORT_ONE_PAD=1 that copy cannot be opened as a pad by the game. A real Xbox pad is on a USB port, says so, and still works. */
static int second_pad(ioctl_t next, int fd) {
  static const char copy[] = "Microsoft X-Box 360 pad", usb[] = "usb-";
  volatile char name[64], phys[64];
  for (int i = 0; i < 64; i++) name[i] = phys[i] = 0;
  if (next(fd, 0x80404506ul, name) < 0) return 0;  /* EVIOCGNAME(64) */
  for (unsigned i = 0; i < sizeof copy; i++) if (name[i] != copy[i]) return 0;
  next(fd, 0x80404507ul, phys);                    /* EVIOCGPHYS(64), fails for a pad made by a program */
  for (unsigned i = 0; i < 4; i++) if (phys[i] != usb[i]) return 1;
  return 0;
}
int ioctl(int fd, unsigned long request, ...) {
  static ioctl_t next;
  static int off = -1, one = -1;
  __builtin_va_list list;
  __builtin_va_start(list, request);
  void *data = __builtin_va_arg(list, void *);
  __builtin_va_end(list);
  if (!next) next = (ioctl_t)dlsym((void *)-1L, "ioctl"); /* RTLD_NEXT */
  if (off < 0) { const char *v = getenv("PORT_NO_RUMBLE"); off = v && *v == '1'; }
  if (one < 0) { const char *v = getenv("PORT_ONE_PAD"); one = v && *v == '1'; }
  unsigned kind = request >> 8 & 0xff, number = request & 0xff, size = request >> 16 & 0x3fff;
  if (one && kind == 'E' && number == 0x20 && request >> 30 == 2 && second_pad(next, fd)) { *__errno_location() = 19; return -1; } /* EVIOCGBIT(0): ENODEV */
  if (off && kind == 'E') {
    if (number == 0x80 && request >> 30 == 1) { *__errno_location() = 38; return -1; } /* EVIOCSFF: ENOSYS */
    if (number == 0x20 + 0x15 && request >> 30 == 2) { /* EVIOCGBIT(EV_FF): no effects */
      int got = next(fd, request, data);
      for (unsigned i = 0; got >= 0 && i < size; i++) ((volatile char *)data)[i] = 0;
      return got;
    }
  }
  return next(fd, request, data);
}
