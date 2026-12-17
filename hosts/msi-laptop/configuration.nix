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
      ./power-management.nix
      ../../modules/caches.nix
      ../../modules/localsend.nix
      ../../modules/niri.nix
      ../../modules/hyprland.nix
      ../../modules/ssh.nix
      ../../modules/mdns.nix
      ../../modules/tailscale-client.nix
      ../../modules/syncthing.nix
      ../../modules/kdeconnect.nix
      ../../modules/antec-mount.nix
    ];
  boot.loader.systemd-boot.enable = true;
  boot.loader.systemd-boot.configurationLimit = 50;
  boot.loader.efi.canTouchEfiVariables = true;

  networking.hostName = "msi-laptop"; # Define your hostname.
  # These persistent-data directories are independent Btrfs subvolumes so
  # Snapper can snapshot them without also snapshotting the reproducible root.
  fileSystems."/home" = {
    device = "/dev/disk/by-uuid/ce9d6127-ce90-4480-8a86-b9d075e5e943";
    fsType = "btrfs";
    options = [ "subvol=home" ];
  };

  # Keep the large, frequently changing Steam library out of /home snapshots.
  fileSystems."/home/miltu/.local/share/Steam" = {
    device = "/dev/disk/by-uuid/ce9d6127-ce90-4480-8a86-b9d075e5e943";
    fsType = "btrfs";
    options = [ "subvol=home/miltu/.local/share/Steam" ];
  };

  fileSystems."/var/lib" = {
    device = "/dev/disk/by-uuid/ce9d6127-ce90-4480-8a86-b9d075e5e943";
    fsType = "btrfs";
    options = [ "subvol=var/lib" ];
  };

  miltu.btrfs.snapshots.enable = true;

  networking.networkmanager.enable = true;  # Easiest to use and most distros use this by default.
  time.timeZone = "Australia/Sydney";
  users.users.miltu = {
    isNormalUser = true;
    extraGroups = [ "wheel" ]; # Enable 'sudo' for the user.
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
    powerstat
    intel-gpu-tools
    nvtopPackages.intel
    pulseaudio   # For pactl - better mute LED support
    brightnessctl  # For laptop brightness control
    playerctl    # For media playback control
  ];
  # Grant CAP_PERFMON to intel_gpu_top for GPU monitoring
  security.wrappers.intel_gpu_top = {
    owner = "root";
    group = "root";
    capabilities = "cap_perfmon=ep";
    source = "${pkgs.intel-gpu-tools}/bin/intel_gpu_top";
  };

  # nvidia settings
  hardware.graphics.enable = true;

  services.xserver.videoDrivers = [ "nvidia" ];
  hardware.nvidia = {
    package = config.boot.kernelPackages.nvidiaPackages.beta;
    open = false; # RTX 3050 Ti Mobile - using proprietary driver
    modesetting.enable = true;
    nvidiaSettings = true;
  };
  system.stateVersion = "25.05"; # Did you read the comment?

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

  # Allow Oryx/Wally to access and flash ZSA keyboards over WebUSB.
  hardware.keyboard.zsa.enable = true;

  virtualisation.podman.enable = true;

  services.ollama = {
    enable = true;
    package = pkgs.ollama-cuda; # NVIDIA GPU acceleration
  };

  # Bluetooth with blueman applet
  hardware.bluetooth.enable = true;
  hardware.bluetooth.powerOnBoot = false;  # Don't auto-start bluetooth (saves power)
  services.blueman.enable = true;


  # Firewall configuration
  networking.firewall.allowedTCPPorts = [ 8081 ]; # For Expo

  swapDevices = [{
    device = "/swap/swapfile";
    size = 32 * 1024; # Creates a 32GB swap file
  }];

  # Hibernation configuration
  boot.resumeDevice = "/dev/disk/by-uuid/ce9d6127-ce90-4480-8a86-b9d075e5e943";
  boot.kernelParams = [
    "resume_offset=11837774"
  ];

  # Lid and power button behavior
  services.logind.settings.Login = {
    HandleLidSwitch = "hibernate";              # Close lid → hibernate
    HandleLidSwitchExternalPower = "suspend";   # Close lid on AC → suspend
    HandlePowerKey = "hibernate";
  };

  # Performance specialisation - disables power-management optimizations
  specialisation.performance = {
    inheritParentConfig = true;
    configuration = {
      # Disable the power-management module
      disabledModules = [ ./power-management.nix ];
    };
  };
}
