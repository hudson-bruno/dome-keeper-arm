/* Part of memtrim.so. Godot gives every off-screen picture (SubViewport) a depth buffer as large as the picture itself. A 2D game
 * never uses it. This leaves out the empty depth textures and their attachment; every other call goes through unchanged.
 * NODEPTH=0 turns it off, NODEPTH=2 also prints what was left out. */
typedef unsigned long size_t;
typedef void *(*lookup_t)(const char *);
typedef void (*image_t)(unsigned, int, int, int, int, int, unsigned, unsigned, const void *);
typedef void (*attach_t)(unsigned, unsigned, unsigned, unsigned, int);
extern void *dlvsym(void *, const char *, const char *) __attribute__((weak));
extern int dprintf(int, const char *, ...), atoi(const char *);
extern char *getenv(const char *);
#ifdef __aarch64__
#define FIRST_VERSION "GLIBC_2.17"
#else
#define FIRST_VERSION "GLIBC_2.2.5"
#endif
static void *(*next_dlsym)(void *, const char *);
static lookup_t next_lookup;
static image_t next_image;
static attach_t next_attach;
static int mode = 1;
static int same(const char *a, const char *b) { while (*a && *a == *b) a++, b++; return *a == *b; }
static int is_depth(unsigned format) { return format == 0x1902 || format == 0x84F9; } /* GL_DEPTH_COMPONENT, GL_DEPTH_STENCIL */
static void image(unsigned target, int level, int inner, int w, int h, int border, unsigned format, unsigned type, const void *data) {
  if (target == 0x0DE1 && !data && is_depth(format)) { /* GL_TEXTURE_2D */
    if (mode > 1) dprintf(2, "[nodepth] left out %d x %d\n", w, h);
    return;
  }
  next_image(target, level, inner, w, h, border, format, type, data);
}
static void attach(unsigned target, unsigned where, unsigned kind, unsigned texture, int level) {
  if (texture && kind == 0x0DE1 && (where == 0x8D00 || where == 0x821A)) return; /* GL_DEPTH_ATTACHMENT, GL_DEPTH_STENCIL_ATTACHMENT */
  next_attach(target, where, kind, texture, level);
}
extern void *rt_wrap(const char *, void *), rt_look(void); /* renderthread.c */
extern int rt_on, rt_wants(const char *);
extern void *rt_library(void *, const char *, void *);
extern void *of_wrap(const char *, void *); /* onefence.c */
extern int of_wants(const char *);
extern void *li_wrap(const char *, void *); /* lighter.c */
#ifdef HY320
extern void *st_wrap(const char *, void *); /* hy320/straight.c */
extern int st_wants(const char *);
void *gl_find(const char *name) { return next_lookup ? next_lookup(name) : 0; }
#define ST_WRAP(name, found) st_wrap(name, found)
#define ST_WANTS(name) st_wants(name)
#else
#define ST_WRAP(name, found) (found)
#define ST_WANTS(name) 0
#endif
static void *wrap(const char *name, void *found) {
  if (!found || !name) return found;
  found = li_wrap(name, of_wrap(name, ST_WRAP(name, found)));
  if (rt_on && rt_wants(name)) return rt_wrap(name, found);
  if (!mode) return found;
  /* Another preloaded library may wrap the same call. Stay in front of the first one found; a different one later is asked for by
   * that library, or reaches it, and goes through unchanged. Otherwise its wrapper would be left out, or both would call each other. */
  if (same(name, "glTexImage2D") && (!next_image || next_image == (image_t)found)) { next_image = (image_t)found; return (void *)image; }
  if (same(name, "glFramebufferTexture2D") && (!next_attach || next_attach == (attach_t)found)) { next_attach = (attach_t)found; return (void *)attach; }
  return found;
}
static void *lookup(const char *name) { rt_look(); return wrap(name, next_lookup(name)); }
void *plain_dlsym(void *library, const char *name) { return next_dlsym ? next_dlsym(library, name) : 0; } /* not wrapped */
void *dlsym(void *library, const char *name) {
  if (!next_dlsym) {
    char *v = getenv("NODEPTH");
    if (v && *v) mode = atoi(v);
    v = getenv("PORT_RENDER_THREAD");
    if (v) rt_on = atoi(v);
    if (dlvsym) next_dlsym = (void *(*)(void *, const char *))dlvsym((void *)-1l, "dlsym", FIRST_VERSION); /* RTLD_NEXT */
    if (!next_dlsym) return 0;
  }
  if (library == (void *)-1l) __attribute__((musttail)) return next_dlsym(library, name); /* RTLD_NEXT: a wrapper looks for the real one */
  if (rt_on && name && (name[0] == 'e' || name[0] == 'S') && library) {
    void *own = rt_library(library, name, next_dlsym(library, name));
    if (own) return own;
  }
  if (rt_on && rt_wants(name)) return rt_wrap(name, of_wrap(name, ST_WRAP(name, next_dlsym(library, name))));
  if (of_wants(name) || ST_WANTS(name)) return of_wrap(name, ST_WRAP(name, next_dlsym(library, name)));
  if (name && name[0] == 'e' && same(name, "eglGetProcAddress")) {
    void *found = next_dlsym(library, name);
    if (!found || found == (void *)lookup || (next_lookup && next_lookup != (lookup_t)found)) return found;
    next_lookup = (lookup_t)found;
    return (void *)lookup;
  }
  if (mode && name && name[0] == 'g' && name[1] == 'l' && (same(name, "glTexImage2D") || same(name, "glFramebufferTexture2D")))
    return wrap(name, next_dlsym(library, name));
  __attribute__((musttail)) return next_dlsym(library, name); /* a tail call: the C library looks at who is asking */
}
