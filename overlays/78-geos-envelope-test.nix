final: prev: {
  # geos 3.14.1: the unit-geom-Envelope test fails on aarch64-darwin with the
  # current toolchain (507/508 pass). It pulls in via marimo -> shapely.
  # Exclude that one ctest; remove once nixpkgs fixes it.
  geos = prev.geos.overrideAttrs (old: {
    checkFlags = (old.checkFlags or [ ]) ++ [ "ARGS=-E unit-geom-Envelope" ];
  });
}
