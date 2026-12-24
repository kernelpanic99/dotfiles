{pkgs}: {
  enable = true;

  plugins = with pkgs.fishPlugins; [
    {
      name = "done";
      src = done.src;
    }
    {
      name = "hydro";
      src = hydro.src;
    }
  ];

  # Runs the command named by _T_RUN in a pane started by `t` once the project
  # environment is loaded. A devenv hook spawns its own shell here, which
  # inherits _T_RUN and runs the command; the parent shell drops the marker once
  # that returns.
  interactiveShellInit = ''
    function _t_run --on-event fish_prompt
        if not set -q _T_RUN
            return
        end

        if functions -q __direnv_export_eval
            __direnv_export_eval
        end

        if test -z "$DEVENV_ROOT"; and test -n "$(devenv hook-should-activate 2>/dev/null)"
            if test "$_DEVENV_HOOK_ACTIVATED" = "$PWD"
                set -e _T_RUN
            end

            return
        end

        set -l cmd $_T_RUN
        set -e _T_RUN
        eval $cmd
    end
  '';

  functions = {
    t = ''
      if set -q argv[1]
          set dir (realpath $argv[1])
      else
          set dir $PWD
      end
      set session (string replace -ra '[^a-zA-Z0-9_-]' '_' (basename $dir))

      if not tmux has-session -t $session 2>/dev/null
          tmux new-session -d -s $session -c $dir -e _T_RUN=nvim
          tmux set-environment -t $session -u _T_RUN
          tmux split-window -t "$session:0" -v -c $dir -e _T_RUN="claude --resume; or claude"
          tmux split-window -t "$session:0.1" -h -c $dir
          tmux select-pane -t "$session:0.1"
      end

      if set -q TMUX
          tmux switch-client -t $session
      else
          tmux attach-session -t $session
      end
    '';
  };

  shellAliases = {
    tw = "timew";
    tws = "timew start";
    twp = "timew stop";
    twi = "timew summary :ids";
    twc = "timew continue";
    twd = "timew delete";

    nt = "t ~/Documents/Notes";

    nxr = "sudo nixos-rebuild switch --flake ~/dotfiles#(hostname)";

    ytaud = "yt-dlp --extract-audio --audio-format m4a --audio-quality best --embed-metadata";
    ytdl = "yt-dlp -f 'bestvideo[height>=720]+bestaudio/best[height>=720]' -S '+size,+br,vcodec:av1:vp9:h265:h264'";

    stencil = "npx -y -p @bigcommerce/stencil-cli@10 stencil";
  };
}
