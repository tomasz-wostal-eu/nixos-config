# Bump sesh to 2.36.0 (Rex terminal support).
#
# Drop this overlay once nixpkgs reaches sesh >= 2.36.

self: super: {
  sesh = super.sesh.overrideAttrs (old: rec {
    version = "2.36.0";

    src = super.fetchFromGitHub {
      owner = "joshmedeski";
      repo = "sesh";
      rev = "v${version}";
      hash = "sha256-55M+bOQv8XzeHsoqZ/Z8NcutX0XK1EUb8kzdNwJCoLM=";
    };

    # The rex package tests probe /Applications/Rex.app, which makes them fail
    # when Rex is installed on the build host.
    doCheck = false;

    vendorHash = "sha256-l7q2N97OYcb8ycUzyt2R40Tg6DXE1SQwjydUOlOgRZo=";
  });
}
