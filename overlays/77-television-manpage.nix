final: prev: {
  # television's build.rs writes tv.1 four directories above OUT_DIR, which
  # assumes the old cargo target layout. With the current cargo it lands
  # elsewhere under target/, so nixpkgs' postInstall cannot find it. Locate
  # the generated page instead; remove once nixpkgs fixes television.
  television = prev.television.overrideAttrs (old: {
    postInstall =
      builtins.replaceStrings
        [ "installManPage target/${final.stdenv.hostPlatform.rust.cargoShortTarget}/assets/tv.1" ]
        [ "installManPage \"$(find target -path '*/assets/tv.1' -print -quit)\"" ]
        old.postInstall;
  });
}
