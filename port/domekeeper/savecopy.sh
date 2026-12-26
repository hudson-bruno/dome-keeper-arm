# Keeps a copy of the last good save, for the case that the power goes while the game writes. Read by the start script.
#   save_restore            before the game starts: puts the copy back where the current save is empty or damaged
#   save_copy               at any time: renews the copy when there is a newer, complete save
# Needs: save_data = the game's data folder, save_copies = where the copies go. ESUDO may be set.
# A save that is not there at all is left alone: the game removes it when a run is over.
save_sets="singleplayer/savegame_0.json,singleplayer/savegame_0_map.scn,singleplayer/savegame_0_map_replay.scn
multiplayer/savegame_0.json,multiplayer/savegame_0_map.scn,multiplayer/savegame_0_map_replay.scn
savegame4_full0.json"

# Complete? Encrypted file: "GDEC", length of the text at byte 20, 44 bytes in front of blocks of 16. Scene: "RSRC" at both ends.
save_whole() {
  local size length
  [ -s "$1" ] || return 1
  size=$(($(wc -c < "$1")))
  case "$1" in
    *.scn) [ "$(head -c 4 "$1" | tr -d '\0')" = RSRC ] && [ "$(tail -c 4 "$1" | tr -d '\0')" = RSRC ];;
    *) [ "$(head -c 4 "$1" | tr -d '\0')" = GDEC ] || return 1
       length=$(od -An -tu4 -j20 -N4 "$1" | tr -d ' ')
       [ "$size" -eq $((44 + (length + 15) / 16 * 16)) ];;
  esac
}
# save_set_whole FOLDER SET
save_set_whole() { local f; for f in ${2//,/ }; do save_whole "$1/$f" || return 1; done; }

save_same() { [ -f "$1" ] && [ -f "$2" ] && [ "$(cksum < "$1")" = "$(cksum < "$2")" ]; }
save_seen=""

save_copy() {
  local set main f now
  [ -d "$save_data" ] || return 0
  for set in $save_sets; do
    main=${set%%,*}
    [ -f "$save_data/$main" ] || continue
    # Looked at already? By time and size, not "newer": the clock of these consoles can jump back at a restart.
    now="$(stat -c '%Y %s' "$save_data/$main")"
    case "$save_seen" in *"|$main $now|"*) continue;; esac
    if save_same "$save_data/$main" "$save_copies/$main"; then save_seen="$save_seen|$main $now|"; continue; fi
    ls "$save_data/${main%/*}"/savegame_90* > /dev/null 2>&1 && continue # the game is saving right now
    save_set_whole "$save_data" "$set" || continue
    $ESUDO rm -rf "${save_copies:?}/new"
    for f in ${set//,/ }; do
      $ESUDO mkdir -p "$save_copies/new/$(dirname "$f")" && $ESUDO cp "$save_data/$f" "$save_copies/new/$f" || return 1
    done
    # saved again meanwhile? Then the files may not belong together: next time
    for f in ${set//,/ }; do save_same "$save_data/$f" "$save_copies/new/$f" || continue 2; done
    sync
    for f in ${set//,/ }; do
      $ESUDO mkdir -p "$save_copies/$(dirname "$f")"
      [ -f "$save_copies/$f" ] && $ESUDO mv -f "$save_copies/$f" "$save_copies/$f.old"
      $ESUDO mv -f "$save_copies/new/$f" "$save_copies/$f"
    done
    sync
  done
}

save_restore() {
  local set main f from
  for set in $save_sets; do
    main=${set%%,*}
    [ -e "$save_data/$main" ] || continue
    ls "$save_data/${main%/*}"/savegame_90* > /dev/null 2>&1 && continue # the game puts this right itself
    save_set_whole "$save_data" "$set" && continue
    from=""
    save_set_whole "$save_copies" "$set" && from=1
    [ -n "$from" ] || { echo "== save: $main is damaged and there is no good copy"; continue; }
    for f in ${set//,/ }; do
      $ESUDO mkdir -p "$save_copies/damaged/$(dirname "$f")"
      [ -e "$save_data/$f" ] && $ESUDO mv -f "$save_data/$f" "$save_copies/damaged/$f"
      $ESUDO cp "$save_copies/$f" "$save_data/$f"
    done
    sync
    echo "== save: $main was damaged, the last good copy is back in its place"
  done
}
