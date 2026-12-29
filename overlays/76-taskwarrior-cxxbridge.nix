final: prev:
let
  # taskwarrior 3.6.0's CMake (via corrosion) runs `cargo install --locked
  # cxxbridge-cmd@1.0.205`, whose own lockfile wants clap 4.6.7, but the
  # vendored crates only carry 4.6.6, so the offline build fails. Corrosion
  # skips that step when a cxxbridge of the exact version is on PATH, and
  # nixpkgs' cxx-rs is older (1.0.194), so provide 1.0.205 here. Keep the
  # version equal to cxx in taskwarrior's Cargo.lock; remove once nixpkgs
  # fixes taskwarrior3.
  cxxbridge-cmd = final.rustPlatform.buildRustPackage (finalAttrs: {
    pname = "cxxbridge-cmd";
    version = "1.0.205";
    src = final.fetchCrate {
      inherit (finalAttrs) pname version;
      hash = "sha256-FoJLgJM+rBwOZasK5XdwTERE94Amm6wXQgCaa4+kTZ0=";
    };
    cargoHash = "sha256-EivjOBEm3C46dv5uxRul6QbHKKfH9zNvlNN+wOIVFRo=";
  });
in
{
  taskwarrior3 = prev.taskwarrior3.overrideAttrs (old: {
    nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [ cxxbridge-cmd ];
  });
}
