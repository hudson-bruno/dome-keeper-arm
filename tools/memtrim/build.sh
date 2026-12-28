#!/bin/bash
# Usage: [TARGET=hy320] build.sh <output.so> [aarch64|x86_64]. TARGET=hy320 adds what only the HY320 uses. Needs clang and lld; no headers or libraries of the device.
# x86_64 (tests on a PC) has two kinds of pthread_cond_wait: the version script makes ours stand in for the newer one only.
[ "$2" = x86_64 ] && v="-Wl,--version-script=$(dirname "$0")/pc.ver"
d=$(dirname "$0"); [ "$TARGET" = hy320 ] && more="-DHY320 $d/hy320/straight.c"
exec clang --target=${2:-aarch64}-linux-gnu -Os -Wall -fPIC -shared -nostdlib -fno-stack-protector -fuse-ld=lld -Wl,-soname,memtrim.so $v "$d"/*.c $more -o "$1"
