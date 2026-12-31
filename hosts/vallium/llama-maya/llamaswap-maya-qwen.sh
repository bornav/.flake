#!/bin/sh
# (absolute /bin/sh shebang, NOT /usr/bin/env sh: the kernel resolves the
# shebang before the script's own PATH line can help, and llama-swap's unit
# PATH is minimal - "env: 'sh': No such file or directory" on model load when
# the unit path is wrong (seen 2026-12-23). NixOS always symlinks /bin/sh.
# The script itself is POSIX, same contract as zbook's llama-gufo.)
# llama-swap entry for Qwen3.8-Flash-Next (IQ3_S pack) on the project-maya `maya`
# engine, in Docker. usage: llamaswap-maya-qwen.sh <port>
#
# The zbook gufo pattern, ported to vallium (docker instead of podman):
# - the whole hardened launch lives HERE, not in the yaml. The yaml entry is
#   cmd: <this script> ${PORT} + proxy + checkEndpoint + unloadTimeout.
# - the container publishes 127.0.0.1:${PORT}; the server inside listens on 8080
#   (the maya server binds the port only once the model is loaded, so llama-swap's
#   health check polls /health through the load; healthCheckTimeout 600 covers it).
# - unload: llama-swap SIGTERMs this script; the trap runs `docker stop -t 25`
#   (the maya server turns SIGTERM into a clean engine shutdown) + kills guard.sh.
#   unloadTimeout 30 in the yaml gives that room. `docker rm -f` at the top
#   recovers a container that lingered from a force-kill.
# - GPU: --device nvidia.com/gpu=all (CDI). `--gpus all` FAILS on this host's
#   docker ("AMD CDI spec not found") - the nvidia runtime hook is not wired,
#   only the CDI spec at /run/cdi/nvidia-container-toolkit.json (docker.nix:
#   hardware.nvidia-container-toolkit). Verified 2026-12-23.
# - --ulimit memlock=-1: the engine page-locks the experts it pins in RAM (the
#   llama-swap unit already runs with LimitMEMLOCK=infinity, and dockerd inherits
#   it, so the container can take it).
# - Hardening as on zbook: cap-drop ALL, no-new-privileges, read-only root, tmpfs
#   /tmp, models mounted ro; none of that blocks CDI or memlock (verified with
#   nvidia-smi + ulimit -l in the exact flag set, as root and as --user).
# - --user: with --cap-drop=ALL the container's uid-0 has no CAP_DAC_OVERRIDE,
#   so it could NOT write /logs (755 dir owned by 1001) - seen 2026-12-23. Run
#   as the host uid:gid instead: /logs files land owned by the user, models +
#   config (644) and the /dev/nvidia* nodes (0666, + CDI's render gid) are all
#   world-readable, so nothing else changes (verified: nvidia-smi + memlock
#   unlimited as uid 1001 with the full hardened flag set).
# - guard.sh: the same memory-edge watchdog contract as Strata/gufo, docker
#   edition. MAYA_EXPERT_RAM_GB caps the engine's RAM expert tier up front so the
#   guard should never fire; if it does, the box was already in trouble.
# - ai.nix gives the llama-swap unit path = [bash docker gawk ...] (service-level
#   option, NOT inside serviceConfig - there systemd drops it as an unknown key);
#   the PATH line below is only the fallback for manual runs from a login shell.
#
# Model files: the SAME artifacts the running unbiased-strata entry
# "Qwen3.8-flash-next-iq3_s_v" uses (/home/user/projects/ai/models/GGUF/QWEN/38FN/IQ3_S/new:
# pack, mtp-bf16/rt, expert-profile; shards beside them). The pack/index/expert-
# profile formats were verified readable by maya 1.2.36 (same iq_pack.py lineage,
# STRP v1 48x512 profile, 19-field index rows).
#
# The engine config maya-qwen-iq3s.json beside this script: strict JSON (the
# server reads it with json.loads - no comments). Same Qwen-path settings as
# the strata entry, minus --ple-io ram (maya: direct|mmap only) and --kv-grow
# (no maya equivalent); sampling/effort = the model card's defaults (maya_quants
# MODEL_DEFAULTS "qwen"). Keep it world-readable (644): the nix store copy is
# world-readable anyway, and with --cap-drop=ALL a 600 file owned by 1001 was
# unreadable for the container when it still ran as root (seen 2026-12-23).
#
# First-run note: the $DATA bind mount is created by dockerd as root; chown it
# once (docker run --rm -v ~/.llama:/x --entrypoint sh <img> -c 'chown -R
# 1001:100 /x') or the log writes below fail. Done on vallium 2026-12-23.
#
# Prereq, NOT in Nix (like zbook's pinned image):
#   the image: project-maya:1.2.36-cuda13, built with docker/build.sh --ref v1.2.36 --cuda 13 --archs 89
#   (text only: no maya-vision in the image, so no pictures from this entry).
set -u
# llama-swap's systemd unit gets a minimal PATH; ai.nix adds bash/docker/awk/
# coreutils to the unit, this line is the belt-and-braces fallback.
PATH="$PATH:/run/current-system/sw/bin"
export PATH
D=$(dirname "$(readlink -f "$0")")   # resolves into the read-only nix store (home-manager dir link)
PORT=$1
NAME=maya-qwen-ls
IMG=project-maya:1.2.36-cuda13
MODELS=$HOME/projects/ai/models
DATA=$HOME/.llama/maya-data
LOG=$DATA/guard-llamaswap-maya.log
CFG=$D/maya-qwen-iq3s.json
mkdir -p "$DATA"
cd "$DATA"

# One container per port: refuse a second entry rather than fight over $PORT.
docker ps -q --filter "name=^${NAME}$" | grep -q . && { echo "$NAME already running" >&2; exit 1; }

docker rm -f $NAME >/dev/null 2>&1
cleanup() { docker stop -t 25 $NAME >/dev/null 2>&1; kill $GUARD 2>/dev/null; }
trap cleanup EXIT
trap 'exit 0' TERM INT
echo "$(date "+%F %T") start (port $PORT), MemAvailable $(awk '/MemAvailable/{print int($2/2^20)}' /proc/meminfo) GiB" >> $LOG
CONTAINER=$NAME FLOOR_GIB=1.5 PSI_FULL=10 HARD_GIB=0.5 "$D/guard.sh" >> $LOG 2>&1 & GUARD=$!
# MAYA_SAVINGS_PATH: the server keeps its token-savings counter beside the
# config, and /opt/maya-run is the read-only mount point -> point it at /logs
# (seen 2026-12-23: "could not save the token count ... Read-only file
# system", kept in memory only). (No comments inside the docker run below:
# a # mid-continuation would comment out the rest of the command.)
docker run --rm --pull never --name $NAME --init \
 -p 127.0.0.1:$PORT:8080 \
 --user "$(id -u):$(id -g)" \
 --device nvidia.com/gpu=all \
 --ulimit memlock=-1 \
 --cap-drop=ALL --security-opt no-new-privileges \
 --read-only --tmpfs /tmp \
 -e MAYA_EXPERT_RAM_GB=${MAYA_EXPERT_RAM_GB:-56} \
 -e MAYA_SAVINGS_PATH=/logs/token-savings.json \
 -v $MODELS:/models:ro \
 -v $DATA:/logs \
 -v $CFG:/opt/maya-run/maya-qwen-iq3s.json:ro \
 $IMG \
 /opt/maya/.venv/bin/python /opt/maya/serve/server.py \
   --engine maya --config /opt/maya-run/maya-qwen-iq3s.json --host 0.0.0.0 --port 8080 &
wait $!
