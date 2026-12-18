{ osConfig, pkgs, lib }:

{
  defaults = [
    (import ../home/nono/base.nix)
    (import ../home/nono/gitlab.nix { inherit osConfig; })
    (import ../home/nono/github.nix { inherit osConfig pkgs; })
    (import ../home/nono/cloudflare.nix { inherit osConfig; })
    (import ../home/nono/posthog.nix { inherit osConfig; })
    (import ../home/nono/google-analytics.nix { inherit osConfig pkgs; })
  ];

  merge = profiles:
    let
      merged = lib.foldl' lib.recursiveUpdate { } profiles;
      domains = lib.concatMap (p: p.network.allow_domain or [ ]) profiles;
    in
    {
      profile = {
        network = merged.network // { allow_domain = lib.unique domains; };
        credential_capture = merged.credential_capture or { };
      };

      # Host-side checks stay out of the generated nono profile.
      available = name:
        let path = merged.requiredFiles.${name} or null;
        in if path == null then "true" else "[ -r ${lib.escapeShellArg path} ]";
    };
}
