#!/usr/bin/env sh
# (portable shebang; the script is POSIX. NixOS caveat: when llama-swap execs
# this from its systemd unit, the unit's PATH is minimal (coreutils/findutils/
# gnugrep/gnused/systemd only) -- ai.nix fixes that via systemd.services.
# llama-swap.path = [bash sh podman gawk passt]; the PATH line below is a
# belt-and-braces fallback for the system profile.)
# llama-swap entry for Qwen4-35B-A3B on Gufo (gufo-org/gufo, Strix-Halo engine), since 2026-12-21.
# usage: llamaswap-gufo-qwen4.sh <port> [stock|heretic]   (default stock)
# stock   = the gufo-pinned unsloth UD-Q4_K_XL pair (gufo model install qwen4-35b-a3b-q4)
# heretic = OS-Software/Qwen4-35B-A3B-Uncensored-Heretic-v3-GGUF UD-Q4_K_XL, same sizes/format/
#           2026-12-07 MTP revision; shard 2 is BIT-IDENTICAL to stock (sha256 419b9385...), so
#           only shard 1 (24.7 GB) is new; it lives in ~/models/gufo/heretic/ with the exact
#           release filenames (gufo insists on the -00001-of-00002 naming). mmproj + DFlash2
#           drafter are shared from the stock install: the heretic mmproj is unsloth's byte for
#           byte (same sha256 db3ccef7...) and v3 touches 0 routed experts + keeps blk.40 MTP
#           bit-identical, so the suffix drafter still drafts it. Separate container name and
#           separate disk-cache volume: checkpoints from one model's weights are invalid for the other.
# Model comes from `gufo model install qwen4-35b-a3b-q4` into ~/models/gufo/models (GUFO_MODELS_DIR):
# the extension pins UD-Q4_K_XL by revision/SHA and its qwen4_35b_a3b provider REFUSES other files --
# (verified on zbook 2026-12-22: the HF-cache unsloth UD-Q4_K_M shards load "No text provider found";
#  probe chain says qwen4-35b-a3b-q4 "skipped for files with unsized tensors", so only the pinned
#  XL pair is served. Concatenating the shards does not help either: gufo rejects non -NNNNN-of-NNNNN names.)
# 2026-12-22: mmproj + DFlash2 drafter now come from the same installed dir (gufo installed its own copies).
# Hardened like Strata, except networking: the image has no python/socat for a unix-socket bridge, so the port is
# published on 127.0.0.1 only via pasta. Read-only root, all caps dropped, no-new-privileges, --memory cap,
# explicit RAM cache (no auto sizing), no memlock change. guard.sh (copy of Strata's) kills it near the memory edge.
# 2026-12-29: 1 session x full 262144, per user request. History: kernel 7.4
# (gen 48+) shrank amdgpu's GTT pool 56 -> 44.6 GiB, killing the old 4x262144
# ("request-state claim exceeds state capacity: ... only 12.9 GiB available";
# gufo preallocates request state, ~8.0 GiB per 262144 session, at startup).
# 1x262144 verified to load: 34.9/44.6 GiB device used, ~5.9 GiB spare, 6.3 s.
# Concurrency is 1; gufo queues the rest (--max-pending, default 16) and a
# session frees as soon as its request finishes.
# 2026-12-22: restart-safe disk cache (volume gufo-qwen4-cache, 8 GiB, 512 MiB staging, 7d max age), RAM cache stays 2 GiB.
# Measured 2026-12-21 vs strix llama.cpp + MTP: decode 1.6-2.3x, prefill 1.4-2x, agentic quality on par.
#
# Nix note: home-manager links this directory (this script + guard.sh) to
# ~/.llama/gufo from the read-only nix store (see ../ai.nix), so unlike the
# hand-run original this version keeps $D as the script dir, works from
# ~/.llama (writable, holds guard-llamaswap.log) and calls "$D/guard.sh".
# One-time host prereqs, NOT in Nix:
#   - the pinned image: tag ghcr.io/gufo-org/toolboxes/gufo-runtime (2026-12-20 build) as localhost/gufo-runtime:6dec3d07
#   - the model:    podman run --rm -v $HOME/models/gufo/models:/data -e GUFO_MODELS_DIR=/data \
#       localhost/gufo-runtime:6dec3d07 gufo model install qwen4-35b-a3b-q4   (37.4 GB, pins XL+mmproj+drafter)
#   - the heretic variant (only if used): download
#       https://huggingface.co/OS-Software/Qwen4-35B-A3B-Uncensored-Heretic-v3-GGUF/resolve/main/Qwen4-35B-A3B-Uncensored-Heretic-v3-UD-Q4_K_XL-00001-of-00002.gguf
#     to $HOME/models/gufo/heretic/ under exactly that filename, and link/copy the stock
#     shard 2 (blobs/419b9385...) next to it as ...-00002-of-00002.gguf.
#   - (old llama.cpp entries still use the HF cache unsloth snapshot; untouched)
set -u
# guard against a PATH-less caller (systemd units get a minimal PATH; the
# system profile is where podman/awk/pasta live).
# /run/wrappers/bin MUST come FIRST: it is the only place newuidmap/newgidmap
# carry privileges (file caps cap_setuid,cap_setpcap=ep on this box). The
# /run/current-system/sw/bin copies are plain store symlinks on a nosuid mount,
# and crun resolves the helpers via PATH: with only the store on PATH, rootless
# podman dies with "newuidmap: write to uid_map failed: Operation not permitted"
# (bit live 2026-12-29; it only surfaces when podman must create a FRESH rootless
# userns -- a still-live "podman pause" process lets it reuse the old namespace
# and hides the broken lookup, which is why it looked intermittent).
PATH="/run/wrappers/bin:$PATH:/run/current-system/sw/bin"
export PATH
# podman + crun need XDG_RUNTIME_DIR pointing at a dir this uid can write,
# and it must EXIST: users cannot mkdir /run/user/<uid> under root-owned
# /run/user (that was "mkdir /run/user/...: permission denied"). Systemd
# units get no XDG_RUNTIME_DIR at all, and Environment= cannot use %U (in
# system units %U = the manager's uid 0, not User= -- the /run/user/0 bug).
# linger=true (ai.nix) makes logind create /run/user/<uid> at boot; if it is
# somehow absent, fall back to a private dir under ~/.llama (always ours).
RD="/run/user/$(id -u)"
[ -d "$RD" ] || RD="$HOME/.llama/run"
mkdir -p "$RD" 2>/dev/null || { RD="$HOME/.llama/run"; mkdir -p "$RD"; }
export XDG_RUNTIME_DIR="$RD"
D=$(dirname "$(readlink -f "$0")")
# $D resolves into the read-only nix store (home-manager symlink), so run and
# write guard-llamaswap.log from ~/.llama instead.
cd "$HOME/.llama" 2>/dev/null || cd "$D"
PORT=$1; VARIANT=${2:-stock}
IMG=localhost/gufo-runtime:6dec3d07 # pinned local tag of ghcr.io/gufo-org/toolboxes/gufo-runtime (2026-12-20 build)
GM=/gufo/models/qwen4-35b-a3b-q4 # GUFO_MODELS_DIR=$HOME/models/gufo/models installed via gufo model install
case $VARIANT in
stock)
  NAME=gufo-qwen4-ls; LOG=guard-llamaswap.log; CACHE=gufo-qwen4-cache
  MODEL=$GM/UD-Q4_K_XL/Qwen4-35B-A3B-UD-Q4_K_XL-00001-of-00002.gguf
  SERVED=Qwen4-35B-A3B
  ;;
heretic)
  NAME=gufo-qwen4-heretic-ls; LOG=guard-llamaswap-heretic.log; CACHE=gufo-qwen4-heretic-cache
  MODEL=/gufo/heretic/Qwen4-35B-A3B-Uncensored-Heretic-v3-UD-Q4_K_XL-00001-of-00002.gguf
  SERVED=Qwen4-35B-A3B-Heretic
  ;;
*)
  echo "unknown variant: $VARIANT (stock|heretic)" >&2; exit 2
  ;;
esac
podman rm -f $NAME >/dev/null 2>&1
cleanup() { podman stop -t 20 $NAME >/dev/null 2>&1; kill $GUARD 2>/dev/null; }
trap cleanup EXIT
trap 'exit 0' TERM INT
echo "$(date "+%F %T") start (port $PORT, variant $VARIANT), XDG=$XDG_RUNTIME_DIR, MemAvailable $(awk '/MemAvailable/{print int($2/2^20)}' /proc/meminfo) GiB" >> $LOG
CONTAINER=$NAME FLOOR_GIB=1.5 PSI_FULL=10 HARD_GIB=0.5 "$D/guard.sh" >> $LOG 2>&1 & GUARD=$!
podman run --rm --pull=never --name $NAME --init \
--network pasta -p 127.0.0.1:$PORT:8080 \
--cap-drop=ALL --security-opt no-new-privileges \
--read-only --tmpfs /tmp --tmpfs /home/gufo \
--userns=keep-id:uid=1000,gid=1000 --group-add keep-groups \
--device /dev/kfd --device /dev/dri \
--memory 54g --memory-swap 54g \
 -v $HOME/models/gufo:/gufo:ro \
 -v $CACHE:/cache \
 $IMG gufo serve llm \
 --model $MODEL \
 --mmproj $GM/mmproj-BF16.gguf \
 --served-model-name $SERVED \
 --speculative dflash2 --dflash-model $GM/Qwen4-35B-A3B-DFlash2-Q4_K_M.gguf \
--host 0.0.0.0 --port 8080 --context 262144 --sessions 1 \
--cache-ram-bytes 2147483648 \
--cache-disk /cache --cache-disk-bytes 8589934592 --cache-disk-staging-bytes 536870912 --cache-disk-max-age 7d &
wait $!
