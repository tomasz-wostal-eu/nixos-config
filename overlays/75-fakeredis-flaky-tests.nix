final: prev:
let
  # fakeredis 2.41.0 (pulled in by marimo via narwhals/sqlframe) has two
  # flaky tests on darwin: a float-rounding assert (2.4000000000000004 vs
  # 2.4) and a timing-sensitive hash-field expiry test. Remove once nixpkgs
  # disables or fixes them.
  fakeredisOverrides = pyfinal: pyprev: {
    fakeredis = pyprev.fakeredis.overridePythonAttrs (old: {
      disabledTests = (old.disabledTests or [ ]) ++ [
        "test_increx_byfloat_bounds"
        "test_hash_fields_expire_in_order_and_once"
      ];
    });
  };
in
{
  python314 = prev.python314.override (old: {
    self = final.python314;
    packageOverrides =
      prev.lib.composeExtensions (old.packageOverrides or (_: _: { })) fakeredisOverrides;
  });
}
