#!/usr/bin/env sh
# (portable shebang; the script is POSIX. NixOS caveat: when llama-swap execs
# this from its systemd unit, the unit's PATH is minimal (coreutils/findutils/
# gnugrep/gnused/systemd only) -- ai.nix fixes that via systemd.services.
# llama-swap.path = [bash sh podman gawk passt]; the PATH line below is a
# belt-and-braces fallback for the system profile.)
# llama-swap entry for Qwen3.8 Flash-Next EXL3 on Gufo, since 2026-12-30.
# usage: llamaswap-gufo-flash-next.sh <port>
#
# Model: turboderp's EXL3 2.05 bpw checkpoint of Qwen3.8 Flash-Next
# (flash-next-exl3-2bpw = 2.05bpw_h4_ng4, 63.6 GB), served through Gufo's
# qwen38_flash_next runtime via the qwen38_flash_next_exl3 extension. This is
# the path gufo-org/gufo#454 was closed with: the UD-Q4_K_XL GGUF (104 GiB)
# never fits this 64 GB box, but the EXL3 2.05 bpw checkpoint does -- the
# 26.2 GB n-gram table is read from disk per token and never enters GPU
# memory. The gufo maintainer's own note on #454: "On 64 GB, even 2.05 bpw
# is at the limit" -- true at the DEFAULT 16 GiB BIOS VRAM carve, but fixed
# by dropping the carve. VERDICT (measured live 2026-12-30): WORKS, and with
# the DESKTOP UP once the BIOS carve is lowered. The catch: on Strix Halo
# the GTT pool and host RAM are the same physical memory, and the BIOS
# "dedicated video memory" carve removes RAM from the host entirely. At the
# default 16 GiB carve, host MemTotal is only 46.8 GiB; the model's ~42.6 GiB
# GTT allocation + gufo 0.37.0's hardcoded 4 GiB host reserve (not
# configurable until gufo 0.41+'s --cache-ram-reserve-bytes, which this
# extension's pinned headers preclude) leaves ~0.2 GiB, so the desktop's
# ~4.3 GiB footprint pushed host_available to ~1.3 GiB and every request was
# rejected 503 insufficient_memory. Dropping the BIOS carve to 4 GiB lifts
# host MemTotal to 58.6 GiB: the model now serves WITH the desktop up at
# ~80 tok/s decode with --speculative mtp / ~274 tok/s prefill, host_available
# ~5.7-10.8 GiB depending on context -- comfortable, not razor-thin.
# (Headless at the 16 GiB carve also worked, ~3.4 GiB available, but that
# was a workaround, not the fix.)
# REQUIRES: BIOS "dedicated video memory" <= 4 GiB (4 GiB verified working;
# lower = more host RAM = more headroom). ttm.pages_limit=55 GiB is fine and
# needs no change -- the model's 42.6 GiB GTT fits well under it, and host
# RAM is the real bound. CAVEATS: (1) llama-swap swaps it against the
# Qwen4-35B-A3B entries (one at a time, as intended); (2) context 229376,
# the largest that fits with margin (measured 2026-12-30: 245760 misses by
# ~1.7 MiB of device state, 262144 is a coin-flip at the boundary -- the
# request-state claim scales ~39 KiB/token and only ~9.0-9.6 GiB of device
# memory is left after weights+mmproj+MTP). --speculative mtp is ON and is
# a clear win (~80 vs ~41 tok/s, see NOTE 3).
#
# Runtime: ghcr.io/gufo-org/toolboxes/gufo-runtime:0.37.0 (gufo 0.37.0,
# 684b716, Extension API 0.3.47). Pinned, NOT :edge and NOT :latest:
# - the EXL3 extension 0.1.3 is pinned to Gufo 831c55d3 (2026-11-24) and
#   builds cleanly on 0.37.0 (2026-11-25); the :edge image (ae1cae7,
#   2026-12-22, API 0.3.125) drifted the flash_next Stages/WeightSource
#   headers and the extension build FAILS there (live 2026-12-30).
# - the extension is installed in the persistent gufo home below (built
#   live 2026-12-30: gufo extension install qwen38_flash_next_exl3).
# One-time prereqs, NOT in Nix (all done on zbook 2026-12-30):
#   mkdir -p ~/models/gufo/gufo-home
#   podman pull ghcr.io/gufo-org/toolboxes/gufo-runtime:0.37.0
#   podman run --rm --network pasta --userns=keep-id:uid=1000,gid=1000 \
#     --group-add keep-groups -v $HOME/models/gufo/gufo-home:/home/gufo \
#     ghcr.io/gufo-org/toolboxes/gufo-runtime:0.37.0 \
#     gufo extension install qwen38_flash_next_exl3
#   same podman run shape with: gufo model install flash-next-exl3-2bpw
# (keep-id:uid=1000 is required: the bind-mounted home is owned by the host
# uid 1000 and plain rootless podman maps container uid 1000 into the subuid
# range, which the mount rejects with EACCES.)
# Hardened like the qwen4 entry: read-only root, all caps dropped,
# no-new-privileges, --memory cap, explicit RAM cache, guard.sh watchdog.
# Networking: pasta publishes 127.0.0.1:${PORT} -> container :8080 (the image
# has no socat for a unix bridge).
#
# Nix note: home-manager links this directory (this script + guard.sh) to
# ~/.llama/gufo from the read-only nix store (see ../ai.nix); $D stays the
# script dir, runs from ~/.llama (writable, holds guard-llamaswap-flash-next.log).
set -u
# /run/wrappers/bin MUST come FIRST: it is the only place newuidmap/newgidmap
# carry privileges (file caps cap_setuid,cap_setpcap=ep on this box); the
# store copies sit on a nosuid mount (see the qwen4 script's comment block).
PATH="/run/wrappers/bin:$PATH:/run/current-system/sw/bin"
export PATH
# podman + crun need XDG_RUNTIME_DIR pointing at an existing writable dir.
# Systemd units get none; linger=true makes logind create /run/user/<uid> at
# boot, with a ~/.llama fallback if it is somehow absent.
RD="/run/user/$(id -u)"
[ -d "$RD" ] || RD="$HOME/.llama/run"
mkdir -p "$RD" 2>/dev/null || { RD="$HOME/.llama/run"; mkdir -p "$RD"; }
export XDG_RUNTIME_DIR="$RD"
D=$(dirname "$(readlink -f "$0")")
cd "$HOME/.llama" 2>/dev/null || cd "$D"
PORT=$1
NAME=gufo-flash-next-ls
LOG=guard-llamaswap-flash-next.log
CACHE=gufo-flash-next-cache
SERVED=Qwen3.8-Flash-Next-EXL3
IMG=ghcr.io/gufo-org/toolboxes/gufo-runtime:0.37.0
GH=$HOME/models/gufo/gufo-home
podman rm -f $NAME >/dev/null 2>&1
cleanup() { podman stop -t 20 $NAME >/dev/null 2>&1; kill $GUARD 2>/dev/null; }
trap cleanup EXIT
trap 'exit 0' TERM INT
echo "$(date "+%F %T") start (port $PORT), XDG=$XDG_RUNTIME_DIR, MemAvailable $(awk '/MemAvailable/{print int($2/2^20)}' /proc/meminfo) GiB" >> $LOG
# FLOOR 1.0 GiB / HARD 0.3 GiB: measured 2026-12-30, the load dips
# MemAvailable to ~1.4 GiB and steady state sits at ~2.5-3.0 GiB on the
# 46.8 GiB MemTotal box; the qwen4 entry's 1.5 GiB floor would trip the
# guard mid-load here. The engine's own 4 GiB host reserve is the primary
# protection (it rejects requests when short); the guard is the backstop.
CONTAINER=$NAME FLOOR_GIB=1.0 PSI_FULL=10 HARD_GIB=0.3 "$D/guard.sh" >> $LOG 2>&1 & GUARD=$!
podman run --rm --pull=missing --name $NAME --init \
 --network pasta -p 127.0.0.1:$PORT:8080 \
 --cap-drop=ALL --security-opt no-new-privileges \
 --read-only --tmpfs /tmp \
 --userns=keep-id:uid=1000,gid=1000 --group-add keep-groups \
 --device /dev/kfd --device /dev/dri \
 --memory 40g --memory-swap 40g \
 -v $GH:/home/gufo:ro \
 -v $CACHE:/cache \
 $IMG gufo serve llm \
 --model flash-next-exl3-2bpw \
 --served-model-name $SERVED \
 --speculative mtp \
 --host 0.0.0.0 --port 8080 --context 229376 --sessions 1 \
 --cache-ram-bytes off \
 --cache-disk /cache --cache-disk-bytes 8589934592 &
# NOTE 1: --cache-ram-bytes off is REQUIRED on this box, not a preference:
# with the 2 GiB request the load fails at RAM-cache admission ("1 session
# leaves 824 MiB for the RAM cache above the 4096 MiB host reserve"); off
# keeps no RAM checkpoints (disk cache still works) -- the same setting the
# EXL3 extension's own Strix Halo benchmarks use.
# NOTE 2: no --cache-disk-max-age -- that flag exists on newer gufo images
# but NOT on the pinned 0.37.0 runtime (it aborts with "Unknown option");
# --cache-disk-staging-bytes is likewise ignored by 0.37.0 (option_ignored
# warning, 8 MiB staging default), so both are left out.
# NOTE 3: --speculative mtp is ON (re-enabled 2026-12-30 after the BIOS carve
# fix). Measured: with the 4 GiB carve the MTP draft head fits comfortably
# (device 46.6 GiB, host_available ~9.5 GiB during generation) and nearly
# DOUBLES throughput -- 80.7 tok/s decode with MTP (draft acceptance 94/108)
# vs ~41 tok/s without. At the old 16 GiB carve MTP inflated the device
# allocation under the 4 GiB reserve and broke admissions; with the carve
# dropped it is a clear win. The 40g --memory cap and guard.sh
# FLOOR_GIB=1.0/HARD_GIB=0.3 remain as a backstop: the guard stops the
# container before the kernel OOM-killer does if something beside the model
# eats the headroom it needs to serve.
wait $!
