# Antigravity IDE (VS Code fork) wrapped with FHS, GNOME keyring, SSH FHS fix,
# and declarative extensions. The base `pkgs.antigravity-ide` is pinned via
# `nixpkgs-antigravity` in flake.nix so it can be bumped independently.
{ pkgs, ... }:

let
  # Select the GNOME keyring explicitly in Wayland sessions, and run in FHS so
  # extensions' generic-Linux binaries work. ~/.ssh/config is a symlink into the
  # root-owned Nix store; inside the FHS (bubblewrap) namespace root maps to
  # "nobody", so OpenSSH's implicit user-config ownership check fails with
  # "Bad owner or permissions". Passing -F explicitly skips that check.
  antigravity-fhs = (pkgs.antigravity-ide.override {
    commandLineArgs = "--password-store=gnome-libsecret";
    buildVscode = args: pkgs.buildVscode (args // {
      customizeFHSEnv = fhsArgs: fhsArgs // {
        profile = (fhsArgs.profile or "") + ''
          export GIT_SSH_COMMAND="ssh -F $HOME/.ssh/config"
        '';
      };
    });
  }).fhs;
in
pkgs.vscode-with-extensions.override {
  vscode = antigravity-fhs;
  vscodeExtensions = with pkgs.vscode-extensions; [
    mkhl.direnv
    rust-lang.rust-analyzer
  ];
}
