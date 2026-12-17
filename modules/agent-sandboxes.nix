{ ... }:

# Bubblewrap coding-agent sandboxes (packages/mk-sandbox.nix) for miltu, together
# with the kernel setting they depend on.
{
  # The sandboxes skip bwrap --new-session (it breaks terminal resize), so TIOCSTI
  # terminal injection has to stay disabled kernel-wide.
  boot.kernel.sysctl."dev.tty.legacy_tiocsti" = 0;

  home-manager.users.miltu = { config, osConfig, lib, pkgs, llm-agents, ... }:
    let
      llmAgentPackages = llm-agents.packages.${pkgs.stdenv.hostPlatform.system};
      nonoProfile = import ../packages/nono-profile.nix { inherit config osConfig pkgs lib; };
      mkSandbox = import ../packages/mk-sandbox.nix {
        inherit pkgs lib nonoProfile;
        nono = llmAgentPackages.nono;
        sshSettings = config.programs.ssh.settings;
      };
      sandboxes = [
        (import ../packages/claude-sandbox.nix { inherit pkgs mkSandbox; })
        (import ../packages/opencode-sandbox.nix { inherit llmAgentPackages mkSandbox; })
        (import ../packages/codex-sandbox.nix { inherit llmAgentPackages mkSandbox; })
        (import ../packages/pi-sandbox.nix { inherit llmAgentPackages mkSandbox; })
        (import ../packages/agy-sandbox.nix { inherit llmAgentPackages mkSandbox; })
      ];
    in
    {
      home.packages = lib.concatMap (s: [ s.plain s.creds ]) sandboxes;
    };
}
