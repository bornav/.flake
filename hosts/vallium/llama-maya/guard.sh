#!/bin/sh
# (absolute /bin/sh shebang, not /usr/bin/env sh - the kernel resolves it
# before any PATH in play, and llama-swap's unit PATH is minimal; the script
# is POSIX. PATH comes from the launching
# script, which prepends the system profile, so docker/awk/date resolve.)
# Memory-edge watchdog for one docker container: stops the container when the
# box runs out of headroom, instead of letting the kernel OOM-killer pick.
# Interface (env vars, as set by llamaswap-gufo-qwen4.sh -- same contract as
# the Strata guard):
#   CONTAINER  name of the container to stop (required)
#   FLOOR_GIB  stop when MemAvailable (GiB) drops below this
#   HARD_GIB   stop when MemAvailable drops below this, unconditionally
#   PSI_FULL   stop when PSI memory "full" avg10 (%) stays at/above this for
#              PSI_STRIKES consecutive samples
# Optional: INTERVAL (s, default 5), PSI_STRIKES (default 3).
# NOTE: reconstructed here from that documented interface -- if you have
# Strata's original guard.sh, drop it in over this file byte for byte.
# 2026-12-22 fix: the guard used to exit instantly ("not running") because
# it started before `docker run` had created the container (race seen 3x in
# guard-llamaswap.log). Added a startup grace phase: wait up to GRACE_GIB...
# GRACE_SECS for the container to appear, only then watch it.
set -u
CONTAINER=${CONTAINER:?"CONTAINER must be set"}
FLOOR_GIB=${FLOOR_GIB:-1.5}
PSI_FULL=${PSI_FULL:-10}
HARD_GIB=${HARD_GIB:-0.5}
INTERVAL=${INTERVAL:-5}
PSI_STRIKES=${PSI_STRIKES:-3}
GRACE_SECS=${GRACE_SECS:-180}
ts() { date "+%F %T"; }
stop() { # $1 = reason
  echo "$(ts) guard: $1 -> stopping $CONTAINER"
  docker stop -t 20 "$CONTAINER" >/dev/null 2>&1
  exit 0
}
strikes=0
# startup grace: docker run needs a few seconds to create+start the
# container; the guard must not treat that window as "gone".
waited=0
while :; do
  docker ps -q --filter "name=^${CONTAINER}$" | grep -q . && break
  [ "$waited" -ge "$GRACE_SECS" ] && { echo "$(ts) guard: $CONTAINER never appeared within ${GRACE_SECS}s, exiting"; exit 0; }
  sleep "$INTERVAL"; waited=$((waited + INTERVAL))
done
echo "$(ts) guard: watching $CONTAINER (appeared after ${waited}s), floor ${FLOOR_GIB} GiB / hard ${HARD_GIB} GiB / PSI ${PSI_FULL}%"
while :; do
  # container gone (llama-swap unloaded it, or it died) -> guard retires
  docker ps -q --filter "name=^${CONTAINER}$" | grep -q . || { echo "$(ts) guard: $CONTAINER not running, exiting"; exit 0; }
  mem_mib=$(awk '/MemAvailable/{print int($2/1024)}' /proc/meminfo)
  psi_full=$(awk '/^full /{for(i=1;i<=NF;i++) if($i ~ /^avg10=/){sub(/^avg10=/,"",$i); sub(/%/,"",$i); print $i}}' /proc/pressure/memory)
  # hard floor: unconditional
  awk -v m="$mem_mib" -v h="$HARD_GIB" 'BEGIN{exit !(m < h*1024)}' && stop "MemAvailable ${mem_mib} MiB < hard floor ${HARD_GIB} GiB"
  # soft floor: the memory edge itself
  awk -v m="$mem_mib" -v f="$FLOOR_GIB" 'BEGIN{exit !(m < f*1024)}' && stop "MemAvailable ${mem_mib} MiB < floor ${FLOOR_GIB} GiB"
  # sustained memory pressure
  if awk -v p="$psi_full" -v t="$PSI_FULL" 'BEGIN{exit !(p+0 >= t+0)}'; then
    strikes=$((strikes+1))
    [ "$strikes" -ge "$PSI_STRIKES" ] && stop "memory PSI full avg10 ${psi_full}% >= ${PSI_FULL}% for ${PSI_STRIKES} samples (MemAvailable ${mem_mib} MiB)"
  else
    strikes=0
  fi
  sleep "$INTERVAL"
done
