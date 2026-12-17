# Edit this configuration file to define what should be installed on
# your system. Help is available in the configuration.nix(5) man page, on
# https://search.nixos.org/options and in the NixOS manual (`nixos-help`).

{ config, lib, pkgs, self, ... }:

{
  imports =
    [ # Include the results of the hardware scan.
      ./hardware-configuration.nix
      ../../modules/btrfs.nix
      ../../modules/agent-secrets.nix
      ../../modules/agent-sandboxes.nix
      ../../modules/niri.nix
      ../../modules/hyprland.nix
      ../../modules/ssh.nix
      ../../modules/caches.nix
      ../../modules/localsend.nix
      ../../modules/mdns.nix
      ../../modules/tailscale-client.nix
      ../../modules/syncthing.nix
      ../../modules/kdeconnect.nix
      ../../modules/antec-mount.nix
    ];
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;
  networking.hostName = "louqe-pc"; # Define your hostname.
  networking.networkmanager.enable = true;  # Easiest to use and most distros use this by default.
  time.timeZone = "Australia/Sydney";
  users.users.miltu = {
    isNormalUser = true;
    extraGroups = [ "wheel" "networkmanager" ]; # Enable 'sudo' for the user. networkmanager for ProtonVPN.
  };

  # Increase sudo password timeout to 300 minutes
  security.sudo.extraConfig = ''
    Defaults timestamp_timeout=300
  '';
  programs.firefox.enable = true;
  programs.steam.enable = true;
  programs.fish.enable = true; # Enable system package completions
  programs.zsh.enable = true; # Enable system package completions
  nix.settings.experimental-features = [ "nix-command" "flakes" ];
  nixpkgs.config.allowUnfree = true;
  environment.systemPackages = with pkgs; [
    git
    android-tools  # Provides adb command (replaces programs.adb)
    resources      # Task manager with force-kill support
    (import ../../packages/stability-matrix.nix { inherit pkgs; })
  ];
  # nvidia settings
  hardware.graphics.enable = true;
  services.xserver.videoDrivers = [ "nvidia" ];
  hardware.nvidia = {
    open = false; # for anything prior to 2000 series (1660ti)
    modesetting.enable = true;
    nvidiaSettings = true;
  };
  system.stateVersion = "25.05"; # Did you read the comment?

  virtualisation.podman.enable = true;
  hardware.nvidia-container-toolkit.enable = true;

  # Bluetooth with blueman applet
  hardware.bluetooth.enable = true;
  hardware.bluetooth.powerOnBoot = true;  # Auto-start bluetooth for immediate availability
  services.blueman.enable = true;

  # AppImage support (double-click to run)
  programs.appimage.enable = true;
  programs.appimage.binfmt = true;

  # Ollama service with GPU acceleration
  services.ollama = {
    enable = true;
    package = pkgs.ollama-cuda; # NVIDIA GPU acceleration
  };

  # Ly TUI login manager
  services.displayManager.ly = {
    enable = true;
    settings = {
      # Minimal replacement of default setup_cmd xsession-wrapper. Source env vars once at login manager instead of multiple times later.
      setup_cmd = "${pkgs.writeShellScript "graphical-session-wrapper" ''
        source /etc/profile

        if [[ -f "$HOME/.profile" ]]; then
          source "$HOME/.profile"
        fi

        cd "$HOME"
        eval exec "$@"
      ''}";

      xinitrc = "";   # Hide xinitrc option (X11 not configured)
      save = true;    # Save selected session as default
      load = true;    # Load saved session on startup
    };
  };

  hardware.ledger.enable = true;
  # Allow Oryx/Wally to access and flash ZSA keyboards over WebUSB.
  hardware.keyboard.zsa.enable = true;

  # Keystone hardware wallet udev rules
  services.udev.extraRules = ''
    SUBSYSTEM=="usb", ATTRS{idVendor}=="1209", ATTRS{idProduct}=="3001", MODE="0666", TAG+="uaccess"
    # SUBSYSTEM=="hidraw", ATTRS{idVendor}=="1209", ATTRS{idProduct}=="3001", MODE="0666", TAG+="uaccess"
  '';

  # Firewall configuration
  networking.firewall.allowedTCPPorts = [ 8081 ]; # For Expo

  miltu.btrfs.snapshots.enable = true;

  # Independently snapshotted Btrfs subvolumes. They are nested beneath the
  # filesystem root but mounted explicitly so the on-disk layout is declared.
  fileSystems."/home" = {
    device = "/dev/disk/by-uuid/9d666b6e-5d4e-4f0c-a367-36a7fd8ac320";
    fsType = "btrfs";
    options = [ "subvol=home" ];
  };

  # Keep the large, frequently changing Steam library out of /home snapshots.
  fileSystems."/home/miltu/.local/share/Steam" = {
    device = "/dev/disk/by-uuid/9d666b6e-5d4e-4f0c-a367-36a7fd8ac320";
    fsType = "btrfs";
    options = [ "subvol=home/miltu/.local/share/Steam" ];
  };

  fileSystems."/var/lib" = {
    device = "/dev/disk/by-uuid/9d666b6e-5d4e-4f0c-a367-36a7fd8ac320";
    fsType = "btrfs";
    options = [ "subvol=var/lib" ];
  };

  # Windows partition mounts (read-only)
  fileSystems."/mnt/winboot" = {
    device = "/dev/disk/by-uuid/1692E45D92E4433B";
    fsType = "ntfs3";
    options = [ "ro" "nofail" ];
  };

  fileSystems."/mnt/winbigdisk" = {
    device = "/dev/disk/by-uuid/1664C08164C06559";
    fsType = "ntfs3";
    options = [ "ro" "nofail" ];
  };
}
