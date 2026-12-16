# Pin/override the netbird version used by nixpkgs (same idea as the nvidia
# driver version override). The version + hashes live in netbird-version.json
# next to this file — bump them (or run ./overlay/netbird-bump.sh <version>)
# and everything (netbird client, netbird-ui, the NixOS module) rebuilds
# against that version automatically.
#
# netbird-ui in nixpkgs is `netbird.override { componentName = "ui"; }`,
# so it picks up the overlaid netbird automatically — nothing else needed.
#
# Usage in a host:
#   nixpkgs.overlays = [ (import ../../overlay/netbird-version-override.nix) ];
final: prev: let
  cfg = builtins.fromJSON (builtins.readFile ./netbird-version.json);
in {
  netbird = prev.netbird.overrideAttrs (old: rec {
    version = cfg.version;

    src = final.fetchFromGitHub {
      owner = "netbirdio";
      repo = "netbird";
      tag = "v${version}";
      hash = cfg.srcHash;
    };

    vendorHash = cfg.vendorHash;

    # only used by netbird-ui (componentName = "ui")
    pnpmDeps = final.fetchPnpmDeps {
      pname = "netbird";
      inherit version src;
      sourceRoot = "${src.name}/client/ui/frontend";
      pnpm = final.pnpm_11;
      fetcherVersion = 4;
      hash = cfg.pnpmHash;
    };
  });
}
