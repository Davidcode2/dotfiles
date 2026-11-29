{ config, pkgs, ... }: {
  programs.zsh = {
    enable = true;
    dotDir = "${config.xdg.configHome}/zsh";
    enableCompletion = true;
    history = {
      size = 1000000;
      save = 1000000;
      path = "$HOME/.zhistory";
      ignoreAllDups = true;
      ignoreSpace = true;
    };
    shellAliases = {
      vi = "nvim";
      "cd.." = "cd ..";
      "cd..." = "cd ../..";
      ls = "ls --color=auto --group-directories-first";
      ll = "ls -lh";
      la = "ls -A";
      grep = "grep --color=auto";
      notes = "nvim $HOME/documents/notes/index.md";
      todo = "nvim $HOME/documents/notes/todo.md";
      mux = "tmuxinator";
    };
    initContent = ''
      setopt autocd
      bindkey -v
      setopt prompt_subst
      function prompt_git_branch {
        local branch
        branch=$(git symbolic-ref --quiet --short HEAD 2>/dev/null) || return 0
        # Escape percent signs so branch names can't inject prompt formatting.
        printf '%%F{cyan} %s%%f ' "''${branch//\%/%%}"
      }
      PROMPT='$(prompt_git_branch)%F{magenta}%m%f:%B%~%b %(?.%F{green}.%F{red})%#%f '
      zstyle ':completion:*' list-colors "''${(s.:.)LS_COLORS}"
      autoload -U edit-command-line
      zle -N edit-command-line
      bindkey -M vicmd '^v' edit-command-line
      function zle-keymap-select {
        case $KEYMAP in
          vicmd) printf '\e[1 q' ;;
          main|viins) printf '\e[5 q' ;;
        esac
      }
      zle -N zle-keymap-select
      function zle-line-init { printf '\e[5 q'; }
      zle -N zle-line-init
      function y. { pwd | wl-copy; }
      function cdp { local dir; dir="$(wl-paste --no-newline)" && cd -- "$dir"; }
      [[ -r "$HOME/.config/zsh/local.zsh" ]] && source "$HOME/.config/zsh/local.zsh"
    '';
  };
  programs.dircolors.enable = true;
  programs.fzf.enable = true;
  programs.fzf.defaultOptions = [ "--layout=reverse" "--height=40%" ];
  home.packages = [ pkgs.zsh ];
}
