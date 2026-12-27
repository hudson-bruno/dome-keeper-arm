#!/bin/bash
# Usage: build.sh <output.so> [aarch64|x86_64]. Needs clang and lld; no headers or libraries of the device.
# x86_64 (tests on a PC) has two kinds of pthread_cond_wait: the version script makes ours stand in for the newer one only.
[ "$2" = x86_64 ] && v="-Wl,--version-script=$(dirname "$0")/pc.ver"
exec clang --target=${2:-aarch64}-linux-gnu -Os -Wall -fPIC -shared -nostdlib -fno-stack-protector -fuse-ld=lld -Wl,-soname,memtrim.so $v "$(dirname "$0")"/*.c -o "$1"
