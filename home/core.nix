{ config, osConfig, lib, pkgs, llm-agents, autolith, atuin, ... }:

let
  llmAgentPackages = llm-agents.packages.${pkgs.stdenv.hostPlatform.system};
  nonoProfile = import ../packages/nono-profile.nix { inherit config osConfig pkgs lib; };
  mkSandbox = import ../packages/mk-sandbox.nix {
    inherit pkgs lib nonoProfile;
    nono = llmAgentPackages.nono;
    sshSettings = config.programs.ssh.settings;
  };
  mkNonoSandbox = import ../packages/mk-nono-sandbox.nix {
    inherit pkgs lib nonoProfile;
    nono = llmAgentPackages.nono;
  };
  claude-sandbox = import ../packages/claude-sandbox.nix { inherit pkgs; };
  opencode-sandbox = import ../packages/opencode-sandbox.nix { inherit pkgs llmAgentPackages; };
  codex-sandbox = import ../packages/codex-sandbox.nix { inherit pkgs llmAgentPackages; };
  codex-sandbox-v2 = mkSandbox {
    name = "codex-sandbox-v2";
    stateDirs = [ ".codex" ];
    command = [ "${llmAgentPackages.codex}/bin/codex" "--no-daemon" "--dangerously-bypass-approvals-and-sandbox" ];
  };
  codex-sandbox-nono = mkNonoSandbox {
    name = "codex-sandbox-nono";
    stateDirs = [ ".codex" ];
    command = [ "${llmAgentPackages.codex}/bin/codex" "--no-daemon" "--dangerously-bypass-approvals-and-sandbox" ];
  };
  pi-sandbox = import ../packages/pi-sandbox.nix { inherit pkgs llmAgentPackages; };
  agy-sandbox = import ../packages/agy-sandbox.nix { inherit pkgs llmAgentPackages; };
in
{
  imports = [
    ../scripts.nix
    ../packages/quick-ask.nix
    ../modules/yazi-open-with.nix
    ../modules/rg-fzf.nix
    ../modules/agent-skills.nix
  ];

  home.username = "miltu";
  home.homeDirectory = "/home/miltu";
  home.stateVersion = "24.11";

  home.sessionVariables = {
    EDITOR = "hx";
    VISUAL = "hx";
  };

  home.packages = with pkgs; [
    curl
    git-agecrypt
    claude-sandbox
    claude-code
    opencode-sandbox
    llmAgentPackages.opencode
    codex-sandbox
    codex-sandbox-v2
    codex-sandbox-nono
    llmAgentPackages.codex
    llmAgentPackages.nono
    pi-sandbox
    llmAgentPackages.pi
    llmAgentPackages.gemini-cli
    agy-sandbox
    llmAgentPackages.antigravity-cli
    autolith.packages.${pkgs.stdenv.hostPlatform.system}.default
    speedtest-go
    procs
    sd
    fastfetch
    unzip
    file
    tree
    glab
  ];

  programs.home-manager.enable = true;

  programs.bash = {
    enable = true;
    enableCompletion = true;
    shellAliases = {
      rebuild = "sudo nixos-rebuild switch --flake ~/nixos-config";
      rebuild-antec = "nixos-rebuild switch --flake ~/nixos-config#antec-pc --target-host antec-pc --sudo --ask-sudo-password";
      rebuild-antec-local = "nixos-rebuild switch --flake ~/nixos-config#antec-pc --target-host antec-pc-local --sudo --ask-sudo-password";
      ssh-antec = "ssh -t antec-pc fish -l";
      ssh-antec-local = "ssh -t antec-pc-local fish -l";
      vm-run = "nix run ~/nixos-config#test-vm";
    };
    initExtra = lib.mkMerge [
      ''
        export SHELL=${pkgs.bash}/bin/bash

        bind '"\t":menu-complete'
        bind '"\e[Z":menu-complete-backward'
        bind 'set show-all-if-ambiguous on'
        bind 'set menu-complete-display-prefix on'

        function ? {
          if command -v ollama >/dev/null 2>&1; then
            ollama run qwen3:8b --think=false "$*"
          else
            echo "ollama is not installed in this profile" >&2
            return 127
          fi
        }

        function ?? {
          if [ -z "$CLAUDE_SHELL_SESSION" ]; then
            export CLAUDE_SHELL_SESSION=$(uuidgen 2>/dev/null || cat /proc/sys/kernel/random/uuid)
            claude --print --verbose --output-format stream-json --include-partial-messages --session-id "$CLAUDE_SHELL_SESSION" "$@" | jq --unbuffered -j 'select(.event.type == "content_block_delta") | if .event.delta.type == "text_delta" then .event.delta.text elif .event.delta.type == "input_json_delta" and .event.delta.partial_json == "" then "\n🔧 " elif .event.delta.type == "input_json_delta" then .event.delta.partial_json + if (.event.delta.partial_json | endswith("}")) then "\n" else "" end else "" end'
            echo
          else
            claude --print --verbose --output-format stream-json --include-partial-messages --resume "$CLAUDE_SHELL_SESSION" "$@" | jq --unbuffered -j 'select(.event.type == "content_block_delta") | if .event.delta.type == "text_delta" then .event.delta.text elif .event.delta.type == "input_json_delta" and .event.delta.partial_json == "" then "\n🔧 " elif .event.delta.type == "input_json_delta" then .event.delta.partial_json + if (.event.delta.partial_json | endswith("}")) then "\n" else "" end else "" end'
            echo
          fi
        }
      ''
      (lib.mkAfter ''
        if declare -F atuin-bind >/dev/null 2>&1; then
          atuin-bind -m emacs      '\er' atuin-ai-resume-emacs
          atuin-bind -m vi-insert  '\er' atuin-ai-resume-viins
          atuin-bind -m vi-command '\er' atuin-ai-resume-vicmd
        fi
      '')
    ];
  };

  programs.zsh = {
    enable = true;
    enableCompletion = true;
    autosuggestion.enable = true;
    syntaxHighlighting.enable = true;
    shellAliases = {
      rebuild = "sudo nixos-rebuild switch --flake ~/nixos-config";
      rebuild-antec = "nixos-rebuild switch --flake ~/nixos-config#antec-pc --target-host antec-pc --sudo --ask-sudo-password";
      rebuild-antec-local = "nixos-rebuild switch --flake ~/nixos-config#antec-pc --target-host antec-pc-local --sudo --ask-sudo-password";
      ssh-antec = "ssh -t antec-pc fish -l";
      ssh-antec-local = "ssh -t antec-pc-local fish -l";
      vm-run = "nix run ~/nixos-config#test-vm";
    };
    history = {
      size = 10000;
      path = "${config.xdg.dataHome}/zsh/history";
    };
    initContent = lib.mkMerge [
      ''
        export SHELL=${pkgs.zsh}/bin/zsh
        zstyle ':completion:*' menu select

        function q {
          if command -v ollama >/dev/null 2>&1; then
            ollama run qwen3:8b --think=false "$*"
          else
            echo "ollama is not installed in this profile" >&2
            return 127
          fi
        }

        function qq {
          if [ -z "$CLAUDE_SHELL_SESSION" ]; then
            export CLAUDE_SHELL_SESSION=$(uuidgen 2>/dev/null || cat /proc/sys/kernel/random/uuid)
            claude --print --verbose --output-format stream-json --include-partial-messages --session-id "$CLAUDE_SHELL_SESSION" "$@" | jq --unbuffered -j 'select(.event.type == "content_block_delta") | if .event.delta.type == "text_delta" then .event.delta.text elif .event.delta.type == "input_json_delta" and .event.delta.partial_json == "" then "\n🔧 " elif .event.delta.type == "input_json_delta" then .event.delta.partial_json + if (.event.delta.partial_json | endswith("}")) then "\n" else "" end else "" end'
            echo
          else
            claude --print --verbose --output-format stream-json --include-partial-messages --resume "$CLAUDE_SHELL_SESSION" "$@" | jq --unbuffered -j 'select(.event.type == "content_block_delta") | if .event.delta.type == "text_delta" then .event.delta.text elif .event.delta.type == "input_json_delta" and .event.delta.partial_json == "" then "\n🔧 " elif .event.delta.type == "input_json_delta" then .event.delta.partial_json + if (.event.delta.partial_json | endswith("}")) then "\n" else "" end else "" end'
            echo
          fi
        }
      ''
      (lib.mkAfter ''
        if [[ $options[zle] = on ]]; then
          bindkey -M emacs '\er' atuin-ai-resume
          bindkey -M viins '\er' atuin-ai-resume-viins
          bindkey -M vicmd '\er' atuin-ai-resume-vicmd
        fi
      '')
    ];
  };

  programs.fzf = {
    enable = true;
    enableBashIntegration = true;
    enableZshIntegration = true;
    enableFishIntegration = true;
    historyWidget.command = ""; # atuin owns Ctrl-R
  };

  programs.atuin = {
    enable = true;
    package = atuin.packages.${pkgs.stdenv.hostPlatform.system}.default;
    enableBashIntegration = true;
    enableZshIntegration = true;
    enableFishIntegration = true;
    flags = [ "--disable-up-arrow" "--disable-ai" ];
    forceOverwriteSettings = true;
    daemon.enable = true;
    settings = {
      sync_address = "http://antec-pc:8888";
      auto_sync = true;
      sync_frequency = "5m";
      update_check = false;
      sync.records = true;
      threads = {
        capture = true;
        capture_tools = true;
        filter_mode = "directory";
        resume = {
          claude = "claude-sandbox --resume {id}";
          codex = "codex-sandbox resume {id}";
          opencode = "opencode-sandbox --session {id}";
          pi = "pi-sandbox --session {id}";
          antigravity = "agy-sandbox --conversation {id}";
        };
      };
    };
  };

  programs.zoxide = {
    enable = true;
    enableBashIntegration = true;
    enableZshIntegration = true;
    enableFishIntegration = true;
  };

  programs.eza = {
    enable = true;
    enableBashIntegration = true;
    enableZshIntegration = true;
    enableFishIntegration = true;
    git = true;
    icons = "auto";
  };

  programs.bat.enable = true;

  programs.yazi = {
    enable = true;
    enableBashIntegration = true;
    enableZshIntegration = true;
    enableFishIntegration = true;
    shellWrapperName = "y";

    settings = {
      mgr = {
        show_hidden = true;
        linemode = "size";
      };
    };

    keymap = {
      mgr.prepend_keymap = [
        {
          on = [ "e" ];
          run = "shell 'yazi-open-with %s' --orphan";
          desc = "Open with...";
        }
      ];
    };
  };

  programs.direnv = {
    enable = true;
    enableBashIntegration = true;
    enableZshIntegration = true;
    nix-direnv.enable = true;
  };

  programs.lazygit.enable = true;
  programs.btop.enable = true;
  programs.tmux.enable = true;
  programs.ripgrep.enable = true;
  programs.fd.enable = true;
  programs.gh.enable = true;
  programs.jq.enable = true;

  programs.starship = {
    enable = true;
    enableBashIntegration = false;
    enableZshIntegration = true;
    enableFishIntegration = true;
  };

  programs.helix = {
    enable = true;
    extraPackages = with pkgs; [
      typescript-language-server
      rust-analyzer
      vscode-langservers-extracted
      nil
      nixd
      python312Packages.python-lsp-server
      ruff
      ty
    ];
  };

  programs.fish = {
    enable = true;
    plugins = [
      {
        name = "fzf-fish";
        src = pkgs.fishPlugins.fzf-fish.src;
      }
      {
        name = "fifc";
        src = pkgs.fishPlugins.fifc.src;
      }
    ];
    shellAliases = {
      rebuild = "sudo nixos-rebuild switch --flake ~/nixos-config";
      rebuild-antec = "nixos-rebuild switch --flake ~/nixos-config#antec-pc --target-host antec-pc --sudo --ask-sudo-password";
      rebuild-antec-local = "nixos-rebuild switch --flake ~/nixos-config#antec-pc --target-host antec-pc-local --sudo --ask-sudo-password";
      ssh-antec = "ssh -t antec-pc fish -l";
      ssh-antec-local = "ssh -t antec-pc-local fish -l";
      vm-run = "nix run ~/nixos-config#test-vm";
    };
    shellInit = ''
      set -g SHELL ${pkgs.fish}/bin/fish
      set -U fifc_editor hx

      function ?
        if command -q ollama
          ollama run qwen3:8b --think=false $argv
        else
          echo "ollama is not installed in this profile" >&2
          return 127
        end
      end

      function ??
        if test -z "$CLAUDE_SHELL_SESSION"
          set -gx CLAUDE_SHELL_SESSION (uuidgen 2>/dev/null; or cat /proc/sys/kernel/random/uuid)
          claude --print --verbose --output-format stream-json --include-partial-messages --session-id "$CLAUDE_SHELL_SESSION" "$argv" | jq --unbuffered -j 'select(.event.type == "content_block_delta") | if .event.delta.type == "text_delta" then .event.delta.text elif .event.delta.type == "input_json_delta" and .event.delta.partial_json == "" then "\n🔧 " elif .event.delta.type == "input_json_delta" then .event.delta.partial_json + if (.event.delta.partial_json | endswith("}")) then "\n" else "" end else "" end'
          echo
        else
          claude --print --verbose --output-format stream-json --include-partial-messages --resume "$CLAUDE_SHELL_SESSION" "$argv" | jq --unbuffered -j 'select(.event.type == "content_block_delta") | if .event.delta.type == "text_delta" then .event.delta.text elif .event.delta.type == "input_json_delta" and .event.delta.partial_json == "" then "\n🔧 " elif .event.delta.type == "input_json_delta" then .event.delta.partial_json + if (.event.delta.partial_json | endswith("}")) then "\n" else "" end else "" end'
          echo
        end
      end
    '';
    interactiveShellInit = lib.mkAfter ''
      if string match -q '4.*' $version
        bind alt-r _atuin_ai_resume
        bind -M insert alt-r _atuin_ai_resume
      else
        bind \er _atuin_ai_resume
        bind -M insert \er _atuin_ai_resume
      end
    '';
  };

  programs.git = {
    enable = true;
    lfs.enable = true;
    settings = {
      user.name = "Smarak Nayak";
      user.email = "miltu.s.nayak@gmail.com";
      init.defaultBranch = "main";
      "git-agecrypt \"config\"" = {
        identity = "${config.home.homeDirectory}/.config/age/master.key";
      };
    };
    includes = [{
      condition = "hasconfig:remote.*.url:*github.com*SmarakNayak/nixos-config.git";
      contents = {
        "filter \"git-agecrypt\"" = {
          required = true;
          smudge = "${pkgs.git-agecrypt}/bin/git-agecrypt smudge -f %f";
          clean = "${pkgs.git-agecrypt}/bin/git-agecrypt clean -f %f";
        };
        "diff \"git-agecrypt\"" = {
          textconv = "${pkgs.git-agecrypt}/bin/git-agecrypt textconv";
        };
      };
    }];
  };

  age.secrets.smarak-agent-github-app = {
    file = ../secrets/smarak-agent-github-app.age;
    path = "${config.home.homeDirectory}/.config/smarak-agent/smarak-agent-github-app.pem";
    mode = "600";
  };
  age.secrets.atuin-password = {
    file = ../secrets/atuin-password.age;
    mode = "600";
  };
  age.secrets.atuin-key = {
    file = ../secrets/atuin-key.age;
    mode = "600";
  };

  # Log in to the self-hosted Atuin sync server on antec-pc automatically using
  # the shared Agenix-encrypted password and E2E key, so every host syncs
  # without manual `atuin register` or `atuin login`.
  systemd.user.services.atuin-login = {
    Unit = {
      Description = "Log in to self-hosted Atuin sync server";
      Requires = [ "agenix.service" ];
      After = [ "agenix.service" "network-online.target" ];
    };
    Service = {
      Type = "simple";
      ExecStart = pkgs.writeShellScript "atuin-login" ''
        set -euo pipefail
        export ATUIN_PASSWORD="$(${pkgs.coreutils}/bin/cat ${config.age.secrets.atuin-password.path})"
        export ATUIN_ENCRYPTION_KEY="$(${pkgs.coreutils}/bin/cat ${config.age.secrets.atuin-key.path})"
        out="$(${config.programs.atuin.package}/bin/atuin login -u miltu 2>&1)"
        printf '%s\n' "$out"
        if printf '%s\n' "$out" | ${pkgs.gnugrep}/bin/grep -q "Logged in!"; then
          ${pkgs.systemd}/bin/systemctl --user try-restart atuin-daemon.service || true
        fi
      '';
      Restart = "on-failure";
      RestartSec = "30s";
    };
    Install.WantedBy = [ "default.target" ];
  };
  # symlink = false makes agenix write the decrypted key as a real file at
  # `path` instead of a symlink into $XDG_RUNTIME_DIR/agenix. The bubblewrap
  # sandboxes bind the config dir but not the runtime secrets dir, so a symlink
  # would dangle inside the sandbox; a real file binds through cleanly.
  age.secrets.deepseek-api-key = {
    file = ../secrets/deepseek-api-key.age;
    path = "${config.home.homeDirectory}/.config/opencode/deepseek-api-key";
    symlink = false;
  };
  age.secrets.zai-api-key = {
    file = ../secrets/zai-api-key.age;
    path = "${config.home.homeDirectory}/.config/opencode/zai-api-key";
    mode = "600";
    symlink = false;
  };
  age.secrets.pi-deepseek-api-key = {
    file = ../secrets/deepseek-api-key.age;
    path = "${config.home.homeDirectory}/.pi/agent/deepseek-api-key";
    mode = "600";
    symlink = false;
  };
  age.secrets.pi-zai-api-key = {
    file = ../secrets/zai-api-key.age;
    path = "${config.home.homeDirectory}/.pi/agent/zai-api-key";
    mode = "600";
    symlink = false;
  };

  home.file.".claude/settings.json".source = ../dotfiles/claude/settings.json;
  # agy overwrites this symlink with a regular file via atomic rename on startup/save;
  # force = true avoids Home Manager failing on stale settings.json.backup files.
  home.file.".gemini/antigravity-cli/settings.json" = {
    source = ../dotfiles/antigravity-cli/settings.json;
    force = true;
  };
  home.file.".gemini/GEMINI.md".source = ../dotfiles/antigravity-cli/GEMINI.md;
  home.file.".pi/agent/auth.json".text = builtins.toJSON {
    deepseek = {
      type = "api_key";
      key = "!cat ${config.age.secrets.pi-deepseek-api-key.path}";
    };
    zai = {
      type = "api_key";
      key = "!cat ${config.age.secrets.pi-zai-api-key.path}";
    };
  };
  home.file.".pi/agent/mcp.json".text = builtins.toJSON {
    mcpServers.atuin = {
      command = "${config.programs.atuin.package}/bin/atuin";
      args = [ "mcp" ];
    };
  };
  xdg.configFile."opencode/opencode.json".text = builtins.toJSON {
    "$schema" = "https://opencode.ai/config.json";
    mcp.atuin = {
      type = "local";
      command = [ "${config.programs.atuin.package}/bin/atuin" "mcp" ];
      enabled = true;
    };
    provider.deepseek.options.apiKey = "{file:${config.age.secrets.deepseek-api-key.path}}";
    provider.zai.options.apiKey = "{file:${config.age.secrets.zai-api-key.path}}";
    provider.zai.models."glm-5.2" = {
      name = "GLM-5.2";
      family = "glm";
      attachment = false;
      reasoning = true;
      tool_call = true;
      interleaved.field = "reasoning_content";
      temperature = true;
      release_date = "2026-06-13";
      modalities = {
        input = [ "text" ];
        output = [ "text" ];
      };
      limit = {
        context = 1000000;
        output = 131072;
      };
      cost = {
        input = 1.4;
        output = 4.4;
        cache_read = 0.26;
        cache_write = 0;
      };
    };
  };

}
