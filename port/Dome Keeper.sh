#!/bin/bash

XDG_DATA_HOME=${XDG_DATA_HOME:-$HOME/.local/share}

if [ -d "/opt/system/Tools/PortMaster/" ]; then
  controlfolder="/opt/system/Tools/PortMaster"
elif [ -d "/opt/tools/PortMaster/" ]; then
  controlfolder="/opt/tools/PortMaster"
elif [ -d "$XDG_DATA_HOME/PortMaster/" ]; then
  controlfolder="$XDG_DATA_HOME/PortMaster"
else
  controlfolder="/roms/ports/PortMaster"
fi

source $controlfolder/control.txt
[ -f "${controlfolder}/mod_${CFW_NAME}.txt" ] && source "${controlfolder}/mod_${CFW_NAME}.txt"
get_controls

# PortMaster releases from before 2025 lack some of the names used below
[ -z "$DISPLAY_WIDTH" ] && [ -f "$controlfolder/device_info.txt" ] && source "$controlfolder/device_info.txt"
DEVICE_ARCH=${DEVICE_ARCH:-aarch64}
DISPLAY_WIDTH=${DISPLAY_WIDTH:-640}
DISPLAY_HEIGHT=${DISPLAY_HEIGHT:-480}
old_portmaster=""
if [ -z "$GPTOKEYB2" ]; then
  old_portmaster=1
  pm_message() { echo "$*"; echo "$*" 2>/dev/null > /dev/tty0; }
  pm_finish() {
    $ESUDO kill -9 $(pidof gptokeyb) 2>/dev/null
    $ESUDO systemctl restart oga_events 2>/dev/null &
    printf "\033c" 2>/dev/null > /dev/tty0
  }
fi

GAMEDIR=/$directory/ports/domekeeper
CONFDIR="$GAMEDIR/conf"
godot_runtime="godot_4.3"
godot_executable="godot43.$DEVICE_ARCH"
weston_runtime="weston_pkg_0.2"
weston_dir=/tmp/weston
godot_dir=/tmp/godot
pck="$GAMEDIR/gamedata/domekeeper.pck"

# Diagnostic build: keep the log of the previous run too
[ -f "$GAMEDIR/log.txt" ] && mv -f "$GAMEDIR/log.txt" "$GAMEDIR/log.previous.txt"
exec > >(tee "$GAMEDIR/log.txt") 2>&1

if [ ! -f "$pck" ]; then
  pm_message "Converted game not found. Copy domekeeper.pck to ports/domekeeper/gamedata first."
  sleep 5
  exit 1
fi

$ESUDO mkdir -p "$CONFDIR"

mount_runtime() {
  local file="$controlfolder/libs/$1.squashfs" dir
  $ESUDO mkdir -p "$2"
  # also accept the runtime from a second PortMaster folder (ArkOS can have one in tools and one in ports)
  # or, on devices without Wi-Fi, from the port's own runtimes folder
  for dir in "/$directory/tools/PortMaster/libs" "/$directory/ports/PortMaster/libs" "$GAMEDIR/runtimes"; do
    [ -f "$file" ] && break
    [ -f "$dir/$1.squashfs" ] && file="$dir/$1.squashfs"
  done
  if [ ! -f "$file" ]; then
    if [ ! -f "$controlfolder/harbourmaster" ]; then
      pm_message "This port requires the latest PortMaster to run, please go to https://portmaster.games/ for more info."
      sleep 5
      exit 1
    fi
    $ESUDO $controlfolder/harbourmaster --quiet --no-check runtime_check "$1.squashfs"
  fi
  if [[ "$PM_CAN_MOUNT" != "N" ]]; then
    $ESUDO umount "$2" 2>/dev/null
  fi
  $ESUDO mount "$file" "$2" || echo "== could not mount $file"
}
mount_runtime "$weston_runtime" "$weston_dir"
mount_runtime "$godot_runtime" "$godot_dir"

# Diagnostic build: device facts, then one memory line every 5 seconds until the game or this script ends
echo "== device: $CFW_NAME / $DEVICE_NAME / $DEVICE_CPU / RAM $DEVICE_RAM / ${DISPLAY_WIDTH}x${DISPLAY_HEIGHT}"
uname -a
echo "== memory before the start"
free -m
cat /proc/swaps
# Compressed swap in memory (zram), only while the game runs: a margin for the moments when a map is loaded.
# Nothing is written to the system's files. To compare a run without it, create an empty file named no-zram here.
# Size: at about 1.8 to 1, 512 MB cost up to 290 MB when full. With 384 MB the largest map was closed by the system on a 1 GB device.
ZRAM_MB=512
zram_sys=${ZRAM_SYS:-/sys/block/zram0}
zram_dev=${ZRAM_DEV:-/dev/zram0}
zram_swaps=${ZRAM_SWAPS:-/proc/swaps}
zram_mark=/tmp/domekeeper.zram # there while a zram of ours is on, also after a run that could not clean up
zram_put() { echo "$2" | $ESUDO tee "$zram_sys/$1" > /dev/null; }
zram_on() {
  local algorithm
  [ -e "$GAMEDIR/no-zram" ] && { echo "== zram: switched off by the file no-zram"; return; }
  if [ "$(wc -l < "$zram_swaps")" -gt 1 ]; then
    if [ -e "$zram_mark" ] && grep -q "^$zram_dev " "$zram_swaps"; then echo "== zram: still on from the last run"
    else echo "== zram: not used, the system has a swap already"; fi
    return
  fi
  [ -e "$zram_sys" ] || $ESUDO modprobe zram 2>/dev/null
  [ -e "$zram_sys/disksize" ] || { echo "== zram: not used, this kernel has none"; return; }
  [ "$(cat "$zram_sys/disksize")" = 0 ] || { echo "== zram: not used, somebody else set it up"; return; }
  algorithm=lzo
  grep -qw lz4 "$zram_sys/comp_algorithm" && algorithm=lz4
  touch "$zram_mark"
  if zram_put comp_algorithm $algorithm && zram_put disksize $((ZRAM_MB * 1024 * 1024)) &&
     $ESUDO mkswap "$zram_dev" > /dev/null && $ESUDO swapon -p 100 "$zram_dev"; then
    echo "== zram: on, $ZRAM_MB MB, $(cat "$zram_sys/comp_algorithm")"
  else
    echo "== zram: could not be set up, going on without it"
    zram_put reset 1
    rm -f "$zram_mark"
  fi
}
zram_off() {
  local i
  [ -e "$zram_mark" ] || return
  # What is in the swap has to fit into memory again: wait until the game is really gone
  for i in $(seq 20); do pidof "$godot_executable" > /dev/null || break; sleep 0.5; done
  echo "== zram: at the end $(zram_use)"
  for i in 1 2 3; do
    if $ESUDO swapoff "$zram_dev"; then
      zram_put reset 1 && rm -f "$zram_mark" && echo "== zram: off"
      return
    fi
    sleep 2
  done
  echo "== zram: could not be turned off; a restart of the device does it"
}
# original and compressed size of what is in the swap, and the memory it takes
zram_use() { [ -e "$zram_mark" ] && awk '{printf "zram_kB=%d>%d(%d)", $1/1024, $2/1024, $3/1024}' "$zram_sys/mm_stat" 2>/dev/null; }

kb() { awk -v k="$1:" '$1 == k {print $2}' "$2" 2>/dev/null; }
cleanup() {
  zram_off
  $ESUDO $weston_dir/westonwrap.sh cleanup
  if [[ "$PM_CAN_MOUNT" != "N" ]]; then
    $ESUDO umount "$weston_dir"
    $ESUDO umount "$godot_dir"
  fi
}
# temperature in thousandths of a degree, clock of the processor in kHz, battery in microvolts; empty where a device has no such file
heat() { echo "temp=$(cat /sys/class/thermal/thermal_zone0/temp 2>/dev/null) clock=$(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_cur_freq 2>/dev/null) battery=$(cat /sys/class/power_supply/battery/voltage_now 2>/dev/null)"; }
# gptokeyb looks for the game once when SELECT + START is pressed, and then ends. It does not find a game that waits for the card at that
# moment, as while loading, and the buttons would do nothing from then on. So when it has ended by itself, make sure that the game has too.
stop_game() {
  local i
  for i in $(seq 40); do
    kill -0 $$ 2>/dev/null || return # this run is over: a game that runs now is another one
    pgrep -x "${godot_executable:0:15}" > /dev/null || return
    [ "$i" = 1 ] && echo "== SELECT + START: the game was still there, closing it"
    $ESUDO pkill -9 -x "${godot_executable:0:15}"
    sleep 0.5
  done
}
monitor() {
  local start=$SECONDS pid="" seen=""
  while kill -0 $$ 2>/dev/null; do
    # pidof does not see a process that waits for the card, so keep the number once it is known
    [ -n "$pid" ] && [ -d "/proc/$pid" ] || pid=$(pidof "$godot_executable" | awk '{print $1}')
    [ -n "$seen" ] && [ -z "$pid" ] && break
    if [ -n "$pid" ] && [ -z "$seen" ]; then
      # if memory runs out, the kernel should stop the game and not the system
      echo 1000 | $ESUDO tee "/proc/$pid/oom_score_adj" > /dev/null
      seen=1
    fi
    echo "[mem] t=$((SECONDS - start)) VmRSS=$(kb VmRSS "/proc/$pid/status") VmHWM=$(kb VmHWM "/proc/$pid/status") VmSwap=$(kb VmSwap "/proc/$pid/status") MemAvailable=$(kb MemAvailable /proc/meminfo) SwapFree=$(kb SwapFree /proc/meminfo) kB $(zram_use) $(heat)"
    save_copy
    sync
    sleep 5
  done
  # this script was killed while the game was running: stop the game and clean up here
  if ! kill -0 $$ 2>/dev/null; then
    [ -n "$pid" ] && $ESUDO kill -9 "$pid"
    sleep 1
    cleanup
    pm_finish
  fi
}
# Size of the menus and the HUD: 1 is the original size, 1.35 the largest at which every window still fits 640x480.
# To change it, put a number in the file ui-scale.txt next to log.txt.
# No vibration: on the R36S that output may switch the 5 V of the USB port, which must stay off while a computer is connected.
export PORT_NO_RUMBLE=1
PORT_ONE_PAD=
export PORT_UI_SCALE=1.35
if [ -s "$GAMEDIR/ui-scale.txt" ]; then
  # "1.2" and "1,2" are fine; anything else than a number from 1 to 1.35 keeps the usual size
  scale=$(head -n 1 "$GAMEDIR/ui-scale.txt" | tr ',' '.' | tr -d '[:space:]')
  if [[ "$scale" =~ ^1(\.[0-9]+)?$ ]] && awk -v s="$scale" 'BEGIN {exit !(s <= 1.35)}'; then PORT_UI_SCALE=$scale
  else echo "== ui-scale.txt: not a number from 1 to 1.35, using $PORT_UI_SCALE"; fi
fi
# memtrim.so (our own code, source in tools/memtrim) gives the holes inside the game's heap back to the system every few
# seconds, about 150 MB in a level. It also leaves out depth buffers that this 2D game never uses.
# To compare a run without it, create an empty file named no-memtrim here.
# Adds a library to those that the system already preloads: same order, no empty entry, never twice.
preload_with() { case ":${LD_PRELOAD//[[:space:]]/:}:" in *":$1:"*) echo "$LD_PRELOAD";; *) echo "${LD_PRELOAD:+$LD_PRELOAD:}$1";; esac; }
preload="$LD_PRELOAD"
[ -f "$GAMEDIR/memtrim.so" ] && [ ! -e "$GAMEDIR/no-memtrim" ] && preload="$(preload_with "$GAMEDIR/memtrim.so")"
# Godot keeps its compiled shaders; making one takes 0.3 to 1.6 seconds, in which the game stands still. memtrim.so changes their text
# (lighter.c, nodepth.c): raise the number below whenever that changes, so that all are made again.
stamp="$([ "$preload" != "$LD_PRELOAD" ] && echo shaders-1) ${LIGHTER:-1}"
shaders="$CONFDIR/godot/app_userdata/Dome Keeper/shader_cache"
[ "$(cat "$shaders/port.stamp" 2>/dev/null)" = "$stamp" ] || {
  $ESUDO rm -rf "${CONFDIR:?}/godot/app_userdata/Dome Keeper/shader_cache"
  $ESUDO mkdir -p "$shaders"; echo "$stamp" | $ESUDO tee "$shaders/port.stamp" > /dev/null; echo "== new shader cache"
}
# Larger mines keep the game's own drawing: the finished picture would take about 25 MB more on the largest map.
export PORT_BAKE_PIXELS=6000000
# The game draws on a second processor core, 33 frames a second instead of 20 in a late wave. memtrim.so repairs what Godot 4.3
# needs for it (source in tools/memtrim/renderthread.c), so without that library it stays off. An empty file named no-second-core here
# turns it off too.
PORT_RENDER_THREAD="" thread_option=""
[ ! -e "$GAMEDIR/no-second-core" ] && [ "$preload" != "$LD_PRELOAD" ] && PORT_RENDER_THREAD=1 thread_option="--render-thread separate"
echo "== second core: ${PORT_RENDER_THREAD:-off}"
# In a level the engine's own program code stays in memory (tools/memtrim/keepcode.c); else opening a menu can wait for the card.
# An empty file named no-keep-code here turns it off.
PORT_KEEP_CODE=""; [ ! -e "$GAMEDIR/no-keep-code" ] && [ "$preload" != "$LD_PRELOAD" ] && PORT_KEEP_CODE=0
# Spreading the work of a broken tile over three frames gains nothing on the R36S (measured), so tiles break as in the game.
export DK_SPREAD=0
# The largest map keeps the game's own rock shaders: our ready-made picture of it needs 17 MB more than there is.
export DK_BAND=0
# A copy of the last good save in the folder save-copy, for the case that the battery goes while the game writes.
if [ -f "$GAMEDIR/savecopy.sh" ]; then
  save_data="$CONFDIR/godot/app_userdata/Dome Keeper"
  save_copies="$GAMEDIR/save-copy"
  source "$GAMEDIR/savecopy.sh"
  save_restore
else
  save_copy() { :; }
fi
zram_on
monitor &
monitor_pid=$!

cd "$GAMEDIR" || exit 1
if [ -n "$old_portmaster" ]; then
  # gptokeyb is needed to close the game with SELECT + START. It also copies every press to an Xbox pad of its own, which made
  # each press count twice, so the game reads only the console's own pad. That one must be a pad that Godot knows.
  grep -q '"GO-Super Gamepad"' /proc/bus/input/devices && PORT_ONE_PAD=1
  echo "== old PortMaster: gptokeyb as an Xbox pad, hidden from the game: ${PORT_ONE_PAD:-no}"
  { $GPTOKEYB "$godot_executable" xbox360 && stop_game; } &
else
  { $GPTOKEYB2 "$godot_executable" -x && stop_game; } &
fi

# The MALLOC settings give freed memory back at once; without them up to 180 MB stay with the game after a loading screen
$ESUDO env CRUSTY_BLOCK_INPUT=1 $weston_dir/westonwrap.sh headless noop kiosk crusty_x11egl \
${preload:+"LD_PRELOAD=$preload"} MEMTRIM_LOG=1 MEMTRIM_SECONDS=4 MALLOC_ARENA_MAX=1 MALLOC_MMAP_THRESHOLD_=65536 MALLOC_TRIM_THRESHOLD_=131072 XDG_DATA_HOME="$CONFDIR" XDG_CONFIG_HOME="$CONFDIR" XDG_CACHE_HOME="$CONFDIR" PORT_UI_SCALE="$PORT_UI_SCALE" PORT_NO_RUMBLE=1 PORT_ONE_PAD="$PORT_ONE_PAD" PORT_BAKE_PIXELS="$PORT_BAKE_PIXELS" DK_SPREAD="$DK_SPREAD" DK_BAND="$DK_BAND" PORT_KEEP_CODE="$PORT_KEEP_CODE" PORT_RENDER_THREAD="$PORT_RENDER_THREAD" $godot_dir/$godot_executable \
--resolution ${DISPLAY_WIDTH}x${DISPLAY_HEIGHT} -f $thread_option \
--rendering-driver opengl3_es --audio-driver ALSA --main-pack "$pck"
echo "== game ended with code $?"
kill "$monitor_pid" 2>/dev/null # from here on this script cleans up itself

save_copy
echo "== memory after the game"
free -m
$ESUDO dmesg 2>/dev/null | grep -iE 'out of memory|oom-kill|killed process|mali.*(fault|error)' | tail -n 20

cleanup
pm_finish
