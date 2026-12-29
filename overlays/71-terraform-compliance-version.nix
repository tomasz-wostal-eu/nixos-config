final: prev: {
  # Upstream's release CI fills the '{{VERSION}}' placeholder in __init__.py;
  # the GitHub tag tarball keeps it, so the wheel reports 0.0.0 and
  # pythonMetadataCheckPhase fails. Remove once nixpkgs patches it itself.
  terraform-compliance = prev.terraform-compliance.overridePythonAttrs (old: {
    postPatch = (old.postPatch or "") + ''
      substituteInPlace terraform_compliance/__init__.py \
        --replace-fail '{{VERSION}}' '${old.version}'
    '';
  });
}
