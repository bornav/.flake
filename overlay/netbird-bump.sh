#!/usr/bin/env bash
# netbird-bump.sh — point the netbird overlay at a new upstream release.
#
#   overlay/netbird-bump.sh 0.85.2          # explicit version
#   overlay/netbird-bump.sh latest          # newest GitHub release
#
# Grabs all three hashes and rewrites overlay/netbird-version.json:
#   - srcHash:    nix-prefetch-url of the GitHub tag tarball
#   - vendorHash: Go modules — taken from nixpkgs master if it already has
#                 this version, otherwise computed by building the goModules
#                 fixed-output drv with a bogus hash and reading the "got:" hash
#   - pnpmHash:   same trick for the netbird-ui frontend deps
#
# NETBIRD_FORCE_FETCH=1 skips the nixpkgs-master shortcut and always computes.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
JSON="$REPO/overlay/netbird-version.json"
FAKE='sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA='

VERSION="${1:-}"
case "$VERSION" in
  "") echo "usage: $(basename "$0") <version|latest>   (e.g. 0.85.2)" >&2; exit 1 ;;
  latest) VERSION=$(curl -fsS https://api.github.com/repos/netbirdio/netbird/releases/latest | grep -m1 '"tag_name"' | cut -d'"' -f4 | sed 's/^v//') ;;
esac
case "$VERSION" in
  [0-9]*.[0-9]*.[0-9]*) ;;
  *) echo "bad version: $VERSION (expected X.Y.Z or 'latest')" >&2; exit 1 ;;
esac
echo "netbird target version: $VERSION"

write_json() { # version srcHash vendorHash pnpmHash
  printf '{\n  "version": "%s",\n  "srcHash": "%s",\n  "vendorHash": "%s",\n  "pnpmHash": "%s"\n}\n' \
    "$1" "$2" "$3" "$4" > "$JSON"
}

# --- 1) src hash: fetch the tag tarball -------------------------------------
SRC_HASH=$(nix hash convert --to sri --hash-algo sha256 \
  "$(nix-prefetch-url --unpack "https://github.com/netbirdio/netbird/archive/refs/tags/v$VERSION.tar.gz" | tail -n1)")
echo "srcHash:    $SRC_HASH"

# --- 2) vendor + pnpm hash: shortcut via nixpkgs master ----------------------
VENDOR_HASH="" PNPM_HASH=""
MASTER_PKG=$(curl -fsS https://raw.githubusercontent.com/NixOS/nixpkgs/master/pkgs/by-name/ne/netbird/package.nix || true)
if [ -n "${MASTER_PKG:-}" ] && [ -z "${NETBIRD_FORCE_FETCH:-}" ] \
   && grep -q "version = \"$VERSION\";" <<<"$MASTER_PKG"; then
  VENDOR_HASH=$(awk '/vendorHash = "/{match($0,/"sha256-[^"]+"/); print substr($0,RSTART+1,RLENGTH-2); exit}' <<<"$MASTER_PKG")
  SRC_MASTER=$(awk '/src = fetchFromGitHub/{f=1} f && /hash = "/{match($0,/"sha256-[^"]+"/); print substr($0,RSTART+1,RLENGTH-2); exit}' <<<"$MASTER_PKG")
  PNPM_HASH=$(awk '/pnpmDeps = fetchPnpmDeps/{f=1} f && /hash = "/{match($0,/"sha256-[^"]+"/); print substr($0,RSTART+1,RLENGTH-2); exit}' <<<"$MASTER_PKG")
  [ "$SRC_MASTER" = "$SRC_HASH" ] || { echo "warning: master src hash differs, recomputing go/pnpm hashes"; VENDOR_HASH=""; PNPM_HASH=""; }
  [ -n "$VENDOR_HASH" ] && echo "vendorHash: $VENDOR_HASH  (nixpkgs master)"
  [ -n "$PNPM_HASH" ]   && echo "pnpmHash:   $PNPM_HASH  (nixpkgs master)"
fi

# --- 3) fallback: build the fixed-output drvs with a bogus hash, read "got:" --
got_hash_of() { # drvPath -> sri
  local drv="$1" out got
  out=$(nix-store --realise "$drv" 2>&1) || true
  got=$(grep -oE 'got:[[:space:]]*(sha256:[0-9a-f]{64}|sha256-[A-Za-z0-9+/]{43}=)' <<<"$out" | head -n1 | sed 's/got:[[:space:]]*//')
  [ -n "$got" ] || { echo "ERROR: could not extract hash from build of $drv" >&2; echo "$out" >&2; return 1; }
  nix hash convert --to sri --hash-algo sha256 "$got"
}

if [ -z "$VENDOR_HASH" ] || [ -z "$PNPM_HASH" ]; then
  write_json "$VERSION" "$SRC_HASH" "${VENDOR_HASH:-$FAKE}" "${PNPM_HASH:-$FAKE}"
  git -C "$REPO" add -N overlay/netbird-version.json 2>/dev/null || true
  if [ -z "$VENDOR_HASH" ]; then
    echo "computing vendorHash (go modules, needs network, ~1-2 min)..."
    drv=$(nix eval --raw --no-warn-dirty "$REPO#nixosConfigurations.vallium.config.services.netbird.package.goModules.drvPath" 2>/dev/null \
        || nix eval --raw "$REPO#nixosConfigurations.vallium.config.services.netbird.package.goModules.drvPath")
    VENDOR_HASH=$(got_hash_of "$drv")
    echo "vendorHash: $VENDOR_HASH  (computed)"
  fi
  if [ -z "$PNPM_HASH" ]; then
    echo "computing pnpmHash (frontend deps, ~1 min)..."
    drv=$(nix eval --raw --no-warn-dirty "$REPO#nixosConfigurations.vallium.config.services.netbird.ui.package.pnpmDeps.drvPath" 2>/dev/null \
        || nix eval --raw "$REPO#nixosConfigurations.vallium.config.services.netbird.ui.package.pnpmDeps.drvPath")
    PNPM_HASH=$(got_hash_of "$drv")
    echo "pnpmHash:   $PNPM_HASH  (computed)"
  fi
fi

write_json "$VERSION" "$SRC_HASH" "$VENDOR_HASH" "$PNPM_HASH"
echo
echo "==> wrote $JSON:"
cat "$JSON"
echo
echo "next: git add overlay/netbird-version.json && git commit -m 'netbird: bump to $VERSION'"
echo "      ./rebuild.sh"
