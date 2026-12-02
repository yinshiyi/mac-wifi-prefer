#!/bin/zsh
# wifi-prefer.sh: if the Mac is on a fallback Wi-Fi (for example a phone hotspot) and a
# preferred network is in range, switch to the preferred one. Meant to be run by
# launchd every few minutes and on every network change, including wake (see
# install.sh). When not on a fallback network it exits without scanning.
#
#   wifi-prefer.sh           normal run (switches if needed)
#   wifi-prefer.sh --check   report what it sees, never switches
#
# Log: ~/Library/Logs/wifi-prefer.log      switch attempts only, trimmed past 200 KB
#      ~/Library/Logs/wifi-prefer.lastrun  time and network of the last run

# ---- edit these -------------------------------------------------------------
PREFERRED=("YourHomeWiFi")           # networks to move to; first one in range wins
FALLBACK=("YourPhoneHotspot")        # only leave these networks
COOLDOWN=600                         # seconds to wait after a failed switch
# -----------------------------------------------------------------------------

LOG="$HOME/Library/Logs/wifi-prefer.log"
STATE="$HOME/Library/Caches/wifi-prefer.lastfail"
PATH=/usr/sbin:/usr/bin:/bin:/sbin

# Wi-Fi device (usually en0)
IFACE=$(networksetup -listallhardwareports | awk '/^Hardware Port: (Wi-Fi|AirPort)$/ { getline; print $2; exit }')
IFACE=${IFACE:-en0}

LASTRUN="$HOME/Library/Logs/wifi-prefer.lastrun"   # one line, overwritten each run
MAXLOG=200000                                      # bytes; trim the log past this

log() {
  print -r -- "$(date '+%F %T') $*" >> "$LOG"
  if (( $(stat -f %z "$LOG") > MAXLOG )); then     # keep the newest 1000 lines
    tail -n 1000 "$LOG" > "$LOG.tmp" && mv "$LOG.tmp" "$LOG"
  fi
}

current_ssid() {
  local out
  out=$(networksetup -getairportnetwork $IFACE 2>/dev/null)
  [[ $out == "Current Wi-Fi Network: "* ]] && print -r -- "${out#Current Wi-Fi Network: }"
}

# SSIDs in range other than the current one (system_profiler triggers a scan, ~6 s)
visible_ssids() {
  system_profiler SPAirPortDataType 2>/dev/null | awk '
    /Other Local Wi-Fi Networks:/ { f = 1; next }
    f { match($0, /^ */); if (RLENGTH <= 10) { f = 0; next } }
    f && RLENGTH == 12 && /:$/ { s = substr($0, 13); sub(/:$/, "", s); print s }
  ' | sort -u
}

pick_target() {   # $1 = newline-separated visible SSIDs
  local p
  for p in $PREFERRED; do
    grep -qxF -- "$p" <<< "$1" && { print -r -- "$p"; return 0; }
  done
  return 1
}

wait_for() {      # wait up to $2 s until connected to $1
  local i
  for i in {1..$2}; do
    [[ $(current_ssid) == "$1" ]] && return 0
    sleep 1
  done
  return 1
}

cur=$(current_ssid)

if [[ $1 == --check ]]; then
  vis=$(visible_ssids)
  print -r -- "Wi-Fi device    : $IFACE"
  print -r -- "current network : ${cur:-<not connected>}"
  print -r -- "on fallback     : $( (( ${FALLBACK[(Ie)$cur]} )) && echo yes || echo no )"
  print -r -- "networks seen   : $(grep -c . <<< "$vis")"
  for p in $PREFERRED; do
    grep -qxF -- "$p" <<< "$vis" && print -r -- "in range        : $p" || print -r -- "not in range    : $p"
  done
  exit 0
fi

print -r -- "$(date '+%F %T') on: ${cur:-<not connected>}" > "$LASTRUN"

(( ${FALLBACK[(Ie)$cur]} )) || exit 0   # not on a fallback network: nothing to do

if [[ -f $STATE ]] && (( $(date +%s) - $(<$STATE) < COOLDOWN )); then
  exit 0                                # recent failed attempt, back off
fi

target=$(pick_target "$(visible_ssids)") || exit 0

log "on '$cur', '$target' in range: switching"

# 1) join by name (works only if networksetup can use the saved password)
out=$(networksetup -setairportnetwork $IFACE "$target" 2>&1)
if wait_for "$target" 5; then
  log "switched to '$target' (join by name)"
  rm -f "$STATE"; exit 0
fi
log "join by name failed: ${out//$'\n'/ }"

# 2) turn Wi-Fi off/on so macOS auto-join picks again (put the target first in the saved list)
networksetup -setairportpower $IFACE off
sleep 2
networksetup -setairportpower $IFACE on
if wait_for "$target" 30; then
  log "switched to '$target' (Wi-Fi off/on)"
  rm -f "$STATE"
else
  log "still not on '$target' (now: '$(current_ssid)'); retry in ${COOLDOWN}s"
  date +%s > "$STATE"
fi
