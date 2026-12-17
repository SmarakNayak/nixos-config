{
  description = "A simple NixOS flake";

  inputs = {
    # NixOS official package source, using the nixos-25.05 branch here
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    # Separate nixpkgs pin for antigravity-ide so it can be bumped independently
    # (`nix flake update nixpkgs-antigravity`) without updating the whole system.
    nixpkgs-antigravity.url = "github:NixOS/nixpkgs/nixos-unstable";
    # Temporary Waybar master pin for Lua-aware Hyprland workspace IPC.
    # Remove this input and its overlays once nixpkgs ships Waybar >= 0.15.1.
    waybar = {
      url = "github:Alexays/Waybar";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Temporary Atuin main pin for Google Antigravity CLI (agy) thread capture
    # (atuinsh/atuin#4851). Remove once nixpkgs ships a release containing it.
    atuin = {
      url = "github:atuinsh/atuin";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    agenix = {
      url = "github:ryantm/agenix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    hermes-agent = {
      url = "github:NousResearch/hermes-agent";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    home-manager = {
      url = "github:nix-community/home-manager/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-flatpak = {
      url = "github:gmodena/nix-flatpak/?ref=v0.6.0";
    };

    claude-code = {
      url = "github:sadjow/claude-code-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    llm-agents = {
      url = "github:numtide/llm-agents.nix";
      # Keep llm-agents on its own pinned nixpkgs so Codex matches Numtide's
      # binary cache. Following the root nixpkgs changes the Codex store path
      # and forces slow local Rust builds on laptops.
      # inputs.nixpkgs.follows = "nixpkgs";
    };

    autolith = {
      url = "github:lambda-symbolics/autolith";
    };

    ghostty = {
      url = "github:ghostty-org/ghostty";
    };

    comfyui-nix = {
      url = "github:utensils/comfyui-nix";
    };

    stability-matrix-nix = {
      url = "github:SmarakNayak/stability-matrix-nix";
    };

    janestreet-agent-skills = {
      url = "github:janestreet/agent_skills";
      flake = false;
    };

  };

  outputs = { self, nixpkgs, nixpkgs-antigravity, waybar, atuin, agenix, hermes-agent, home-manager, nix-flatpak, claude-code, llm-agents, autolith, ghostty, comfyui-nix, stability-matrix-nix, janestreet-agent-skills, ... }@inputs:
    let
      antigravityOverlay = final: _prev: {
        antigravity-ide = (import nixpkgs-antigravity {
          system = final.stdenv.hostPlatform.system;
          config.allowUnfree = true;
        }).antigravity-ide;
      };
    in
    {
    nixosConfigurations= {
      louqe-pc = nixpkgs.lib.nixosSystem {
        specialArgs = { inherit self; };
        modules = [
          ./hosts/louqe-pc/configuration.nix
          nix-flatpak.nixosModules.nix-flatpak
          ./modules/flatpak.nix
          agenix.nixosModules.default
          ./modules/agenix.nix
          home-manager.nixosModules.home-manager
          {
            nixpkgs.overlays = [
              antigravityOverlay
              waybar.overlays.default
              claude-code.overlays.default
              ghostty.overlays.default
              comfyui-nix.overlays.default
              stability-matrix-nix.overlays.default
            ];
            home-manager.useGlobalPkgs = true;
            home-manager.useUserPackages = true;
            home-manager.users.miltu = import ./home/home.nix;
            home-manager.backupFileExtension = "backup";
            home-manager.sharedModules = [ agenix.homeManagerModules.default ./modules/agenix.nix ];
            home-manager.extraSpecialArgs = {
              inherit llm-agents autolith atuin janestreet-agent-skills;
              hostType = "desktop";
            };
          }
        ];
      };
      antec-pc = nixpkgs.lib.nixosSystem {
        specialArgs = { inherit self; };
        modules = [
          ./hosts/antec-pc/configuration.nix
          agenix.nixosModules.default
          ./modules/agenix.nix
          hermes-agent.nixosModules.default
          home-manager.nixosModules.home-manager
          {
            nixpkgs.overlays = [
              claude-code.overlays.default
              hermes-agent.overlays.default
              ghostty.overlays.default
              comfyui-nix.overlays.default
              stability-matrix-nix.overlays.default
            ];
            home-manager.useGlobalPkgs = true;
            home-manager.useUserPackages = true;
            home-manager.users.miltu = import ./home/home-server.nix;
            home-manager.backupFileExtension = "backup";
            home-manager.sharedModules = [ agenix.homeManagerModules.default ./modules/agenix.nix ];
            home-manager.extraSpecialArgs = { inherit llm-agents autolith atuin janestreet-agent-skills; };
          }
        ];
      };
      test-vm = nixpkgs.lib.nixosSystem {
        system = "x86_64-linux";
        modules = [
          ./hosts/test-vm/configuration.nix
        ];
      };
      msi-laptop = nixpkgs.lib.nixosSystem {
        specialArgs = { inherit self; };
        modules = [
          ./hosts/msi-laptop/configuration.nix
          nix-flatpak.nixosModules.nix-flatpak
          ./modules/flatpak.nix
          agenix.nixosModules.default
          ./modules/agenix.nix
          home-manager.nixosModules.home-manager
          {
            nixpkgs.overlays = [
              antigravityOverlay
              waybar.overlays.default
              claude-code.overlays.default
              ghostty.overlays.default
              stability-matrix-nix.overlays.default
            ];
            home-manager.useGlobalPkgs = true;
            home-manager.useUserPackages = true;
            home-manager.users.miltu = import ./home/home.nix;
            home-manager.backupFileExtension = "backup";
            home-manager.sharedModules = [ agenix.homeManagerModules.default ./modules/agenix.nix ];
            home-manager.extraSpecialArgs = {
              inherit llm-agents autolith atuin janestreet-agent-skills;
              hostType = "laptop";
            };
          }
        ];
      };
    };
    packages.x86_64-linux.test-vm = self.nixosConfigurations.test-vm.config.system.build.vm;
  };
}
