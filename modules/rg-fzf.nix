{ lib, pkgs, ... }:

let
  rg-fzf = pkgs.writeShellApplication {
    name = "rg-fzf";
    runtimeInputs = with pkgs; [
      ripgrep
      fd
      fzf
      bat
      helix
      coreutils
    ];
    text = ''
      export SHELL=${pkgs.bash}/bin/bash
      fd_cmd="fd --type f --color=always"
      rg_cmd="rg --with-filename --column --line-number --no-heading --color=always --smart-case"

      out="$(
        fzf --ansi --disabled \
          --delimiter : \
          --expect=tab \
          --prompt 'rg> ' \
          --header 'Enter: open in hx · Tab: insert · Ctrl-U/D: scroll preview' \
          --bind "start:reload:$fd_cmd" \
          --bind "change:reload:sleep 0.05; if [ -n {q} ]; then $rg_cmd -- {q} || true; else $fd_cmd; fi" \
          --bind 'ctrl-d:preview-half-page-down,ctrl-u:preview-half-page-up,alt-down:preview-down,alt-up:preview-up' \
          --preview 'if [ -n {2} ]; then bat --style=numbers --color=always --highlight-line {2} -- {1}; elif [ -n {1} ]; then bat --style=numbers --color=always -- {1}; fi' \
          --preview-window 'up,60%,border-bottom,+{2}+3/3,~3' \
          </dev/null
      )" || exit 0

      mapfile -t lines <<< "$out"
      key="''${lines[0]:-}"
      match="''${lines[1]:-}"
      [[ -n "$match" ]] || exit 0

      target="$(printf '%s\n' "$match" | cut -d: -f1,2)"
      if [[ "$key" = "tab" ]]; then
        printf '%s\n' "$target"
      else
        hx "$target" </dev/tty >/dev/tty 2>&1
      fi
    '';
  };
in
{
  home.packages = [ rg-fzf ];

  programs.bash.initExtra = lib.mkAfter ''
    _rg_fzf_widget() {
      local result
      result="$(${rg-fzf}/bin/rg-fzf)"
      if [[ -n "$result" ]]; then
        READLINE_LINE="''${READLINE_LINE:0:$READLINE_POINT}''${result}''${READLINE_LINE:$READLINE_POINT}"
        READLINE_POINT=$(( READLINE_POINT + ''${#result} ))
      fi
    }
    bind -m emacs -x '"\et": _rg_fzf_widget'
    bind -m vi-insert -x '"\et": _rg_fzf_widget'
  '';

  programs.zsh.initContent = lib.mkAfter ''
    if [[ $options[zle] = on ]]; then
      _rg_fzf_widget() {
        local result
        result="$(${rg-fzf}/bin/rg-fzf)"
        if [[ -n "$result" ]]; then
          LBUFFER+="$result"
        fi
        zle reset-prompt
      }
      zle -N _rg_fzf_widget
      bindkey -M emacs '\et' _rg_fzf_widget
      bindkey -M viins '\et' _rg_fzf_widget
      bindkey -M vicmd '\et' _rg_fzf_widget
    fi
  '';

  programs.fish.interactiveShellInit = lib.mkAfter ''
    function _rg_fzf_widget
      set -l result (${rg-fzf}/bin/rg-fzf)
      if test -n "$result"
        commandline -i -- (string escape -- $result)
      end
      commandline -f repaint
    end

    if string match -q '4.*' $version
      bind alt-t _rg_fzf_widget
      bind -M insert alt-t _rg_fzf_widget
    else
      bind \et _rg_fzf_widget
      bind -M insert \et _rg_fzf_widget
    end
  '';
}
