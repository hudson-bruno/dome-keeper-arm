#!/bin/bash
# Dome Keeper on the HY320 console: stock Godot 4.3 inside the compositor cage (Godot has no KMS driver of its own).
# Runs as console through hy320-game-mode, which has the driver and the clocks ready. Log: state/user.log.
# No game files here: gamedata/domekeeper.pck is the player's own copy, converted on a PC with tools/convert.sh.
R=/roms/ports/domekeeper
cd "$R/state" || exit 1
[ -w . ] && { [ -f user.log ] && mv -f user.log previous.log; exec > >(trap '' TERM INT HUP; cat > user.log || cat > /dev/null) 2>&1; log=$!; } # the game must not wait when the storage is busy
pck=${DK_PCK:-$R/gamedata/domekeeper.pck}
[ -f "$pck" ] || { echo "no converted game: copy domekeeper.pck to $R/gamedata"; exit 3; }

export XDG_DATA_HOME=$R/state XDG_CONFIG_HOME=$R/state XDG_CACHE_HOME=$R/state
# First start only: half resolution for the game world (640x360), and no online features.
save="$R/state/godot/app_userdata/Dome Keeper"
[ -f "$save/options.txt" ] || { mkdir -p "$save"; cp "$R/options.default.txt" "$save/options.txt"; }

# Give freed memory back to the system at once; the default keeps up to 180 MB after loading a level.
export MALLOC_ARENA_MAX=1 MALLOC_MMAP_THRESHOLD_=65536 MALLOC_TRIM_THRESHOLD_=131072
# memtrim.so (tools/memtrim, our own code) also returns the holes inside the heap.
# Libraries for the game's process only, after those that the system already preloads: no empty entry, never twice.
preload=$LD_PRELOAD
add_preload() { [ -e "$1" ] && case ":${preload//[[:space:]]/:}:" in *":$1:"*) ;; *) preload=${preload:+$preload:}$1;; esac; }
# Keystone and the other picture settings: the menu gives their file in CONSOLE_PICTURE. game-env.sh is for games without a compositor.
[ -n "${CONSOLE_PICTURE:-}" ] && export CONSOLE_PICTURE && add_preload /usr/local/lib/hy320/libpicture-hook.so
so=${MEMTRIM_SO:-$R/memtrim.so}
[ -e "$so" ] && export MEMTRIM_LOG=1 && add_preload "$so"

# Godot keeps its compiled shaders, and memtrim.so changes their text (lighter.c): start afresh whenever the library or its setting is another.
stamp="$(cksum < "$so" 2>/dev/null) ${LIGHTER:-1}"; shaders="$save/shader_cache"
[ "$(cat "$shaders/port.stamp" 2>/dev/null)" = "$stamp" ] || { rm -rf "$shaders"; mkdir -p "$shaders"; echo "$stamp" > "$shaders/port.stamp"; echo "new shader cache"; }

for c in /sys/class/drm/card*-LVDS-1; do [ -e "$c" ] && kms=${c##*/} && kms=${kms%-LVDS-1}; done
[ -n "$kms" ] || { echo "no display"; exit 4; }
# hy320-game-mode says which GPU driver is loaded: ARM's needs its own libraries, Mesa's the name of the display driver.
if [ "${CONSOLE_GPU_DRIVER:-panfrost}" = mali ]; then export LD_LIBRARY_PATH=/usr/local/lib/hy320/mali/lib
else export MESA_LOADER_DRIVER_OVERRIDE=sun4i-drm; fi
export LIBSEAT_BACKEND=noop
export WLR_BACKENDS=drm,libinput WLR_LIBINPUT_NO_DEVICES=1 WLR_DRM_DEVICES=/dev/dri/$kms WLR_RENDERER=gles2
run=$(mktemp -d "${XDG_RUNTIME_DIR:-/tmp}/dk.XXXXXX") && chmod 700 "$run" && export XDG_RUNTIME_DIR=$run

kb() { awk -v k="$1:" '$1 == k {print $2}' "$2" 2>/dev/null; }
echo "== memory before the start"; free -m
# One memory line every 5 seconds, until this script ends. It stays in the script's process group.
( while kill -0 $$ 2>/dev/null; do
    [ -d "/proc/$pid" ] && [ -n "$pid" ] || pid=$(pgrep -o -f "^$R/godot43.aarch64 ")
    s=/proc/$pid/status
    [ -n "$pid" ] && echo "[mem] VmRSS=$(kb VmRSS $s) VmHWM=$(kb VmHWM $s) VmSwap=$(kb VmSwap $s) MemAvailable=$(kb MemAvailable /proc/meminfo) SwapFree=$(kb SwapFree /proc/meminfo) kB temp=$(cat /sys/class/thermal/thermal_zone0/temp)"
    sleep 5 > /dev/null 2>&1
  done ) &
mon=$!
# Menus, HUD and text are drawn at the panel's 1280x720, the world inside a run at the game's own 640x360 (options.txt).
# PORT_RENDER_SIZE=640x360 draws everything small and enlarges it once: faster, but small text is hard to read.
export PORT_RENDER_SIZE=${PORT_RENDER_SIZE-} PORT_UI_SCALE=${PORT_UI_SCALE-1.2}
# Draw on a second core while the game's scripts run on the first. memtrim.so repairs what Godot 4.3 misses for this (renderthread.c).
[ "${PORT_RENDER_THREAD:=1}" != 0 ] && [ -e "$so" ] && threads="--render-thread separate"
export PORT_RENDER_THREAD
# The game never waits for the display (cage shows only whole pictures anyway): PORT_VSYNC=0 is for the game (PortInterface.gd), vblank_mode=0 for Mesa.
export PORT_VSYNC=${PORT_VSYNC-0}
# The first start prepares every effect and then ends with code 75, for a start with all the memory (PortEffects.gd); the last try goes on without that.
trap 'stop=1; kill $cage 2>/dev/null' TERM INT
for again in 120 120 120 120 120 ""; do
export PORT_EFFECTS_AGAIN=$again
cage ${CAGE_DEBUG:+-d} -- env ${preload:+"LD_PRELOAD=$preload"} ${PORT_VSYNC:+"vblank_mode=$PORT_VSYNC"} \
    "$R/godot43.aarch64" --main-pack "$pck" --display-driver wayland --rendering-driver opengl3_es \
    --audio-driver ALSA --fullscreen $threads &
cage=$!
wait $cage; code=$?
while kill -0 $cage 2>/dev/null; do wait $cage; code=$?; done
[ "$code" = 75 ] && [ -z "$stop" ] || break
echo "== effects prepared, starting again"
done
kill $mon 2>/dev/null
rm -rf "$run"
echo "== game ended with code $code"
[ -n "$log" ] && { exec > /dev/null 2>&1; wait "$log"; }
exit $code
