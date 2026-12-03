{ config, lib, pkgs, ... }:

let
  port = 8888;
  atuinServer = lib.getExe' config.services.atuin.package "atuin-server";

  # Idempotently ensures the single `miltu` account exists in PostgreSQL before
  # `atuin-server start` begins serving. Runs as the same DynamicUser (`atuin`)
  # with the same ATUIN_DB_URI, using systemd LoadCredential to read the
  # Agenix-decrypted password without relaxing any unit hardening.
  bootstrapUser = pkgs.writeShellScript "atuin-bootstrap-user" ''
    set -euo pipefail
    out=""
    if ! out="$(printf '%s\n' "$(${pkgs.coreutils}/bin/cat "$CREDENTIALS_DIRECTORY/atuin-password")" | ${atuinServer} admin user create --email miltu@local miltu 2>&1)"; then
      if printf '%s\n' "$out" | ${pkgs.gnugrep}/bin/grep -qiE "username_unique_idx|already exists|duplicate key"; then
        exit 0
      fi
      printf '%s\n' "$out" >&2
      exit 1
    fi
  '';
in
{
  age.secrets.atuin-password.file = ../../secrets/atuin-password.age;

  # Self-hosted Atuin sync server for shell history and AI agent threads.
  # Uses a local PostgreSQL database under /var/lib/postgresql (already on the
  # Snapper-backed Btrfs subvolume). All records are E2E-encrypted client-side,
  # and access is restricted to the Tailscale WireGuard interface.
  services.atuin = {
    enable = true;
    host = "0.0.0.0";
    inherit port;
    openFirewall = false;
    openRegistration = false;
  };

  systemd.services.atuin.serviceConfig = {
    LoadCredential = [ "atuin-password:${config.age.secrets.atuin-password.path}" ];
    ExecStartPre = [ bootstrapUser ];
  };

  # Keep miltu's user systemd services (notably atuin-daemon) running on this
  # headless host even after SSH disconnects so detached/tmux agent sessions
  # continue capturing and syncing threads.
  users.users.miltu.linger = true;

  # Reachable only over the tailnet (plus localhost via lo); not exposed on LAN
  # Wi-Fi or other interfaces.
  networking.firewall.interfaces.${config.services.tailscale.interfaceName}.allowedTCPPorts = [ port ];
}
