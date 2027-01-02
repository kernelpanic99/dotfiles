{
  inputs,
  pkgs,
  osConfig,
  ...
}: rec {
  imports = [./config/restic.nix ./config/claude];
  home = {
    username = "kp";
    homeDirectory = "/home/kp";
    stateVersion = "26.11"; # TLDR: Don't touch

    sessionVariables = {
      QT_AUTO_SCREEN_SCALE_FACTOR = "1";
      QT_QPA_PLATFORM = "wayland;xcb";
      GDK_BACKEND = "wayland,x11,*";
      _JAVA_AWT_WM_NONREPARENTING = "1";
      OBSIDIAN_USE_WAYLAND = "1";
      NIXOS_OZONE_WL = "1";
    };

    packages = with pkgs; [
      # Core CLI
      ripgrep
      fd
      jq
      lsof

      # Dev tooling
      tree-sitter
      gnumake
      python3
      bruno
      lazygit
      nodejs
      vtsls
      rust-analyzer
      nixd
      flyctl
      go
      gopls
      awscli2
      ssm-session-manager-plugin
      beamPackages.elixir
      inotify-tools
      cargo
      ballerina
      pnpm
      dig

      # Terminal UX
      fzf
      grc
      ouch

      # Desktop / Wayland
      xwayland-satellite
      wl-clipboard
      cliphist
      brightnessctl
      pavucontrol
      libappindicator
      gobject-introspection
      mesa-demos

      # Apps
      brave
      libreoffice-stable
      seahorse
      stress-ng
      furmark
      guvcview
      telegram-desktop
      chromium
      zathura
      mdfried
      krita
      networkmanagerapplet
      firefox
      guvcview
      lutris
      protontricks

      # Media
      mpv
      mpc
      playerctl
      yt-dlp

      # Infra / backup
      docker-compose

      # Personal workflow
      timewarrior
      (callPackage ./pkgs/ecoflow {})
      inputs.tuwiki.packages.${stdenv.hostPlatform.system}.default

      # Security
      gnupg
    ];
  };

  xdg = {
    enable = true;
    userDirs = {
      enable = true;
      createDirectories = true;
    };

    configFile = {
      "niri/config.kdl".source = ./config/niri/config.kdl;
      "xdg-desktop-portal-termfilechooser/config".source = ./config/termfilechooser.conf;
      "eilmeldung/save-article.sh" = {
        source = ./config/save-article.sh;
        executable = true;
      };

      # Tier models for the opencode-model-router plugin; the plugin reads it
      # from ~/.config/opencode next to the generated opencode.json.
      "opencode/opencode-model-router.overrides.jsonc".source = ./config/opencode/model-router.overrides.jsonc;
    };

    desktopEntries.nvim = {
      name = "Neovim";
      genericName = "Text Editor";
      exec = "foot -e nvim %F";
      terminal = false;
      categories = ["TextEditor" "Development"];
      mimeType = [
        "text/plain"
        "text/markdown"
        "text/x-shellscript"
        "text/x-c"
        "text/x-c++"
        "text/x-python"
        "text/x-rust"
        "text/x-javascript"
        "text/x-nix"
        "text/css"
      ];
    };

    mimeApps = {
      enable = true;

      defaultApplications = {
        "text/html" = "brave-browser.desktop";
        "x-scheme-handler/http" = "brave-browser.desktop";
        "x-scheme-handler/https" = "brave-browser.desktop";
        "application/pdf" = "org.pwmt.zathura-pdf-mupdf.desktop";
        "video/mp4" = "mpv.desktop";
        "video/x-matroska" = "mpv.desktop";
        "audio/mpeg" = "mpv.desktop";
        "audio/flac" = "mpv.desktop";
        "x-scheme-handler/telegram" = "telegram-desktop.desktop";
        "text/plain" = "nvim.desktop";
        "text/markdown" = "nvim.desktop";
        "text/x-shellscript" = "nvim.desktop";
        "text/x-c" = "nvim.desktop";
        "text/x-c++" = "nvim.desktop";
        "text/x-python" = "nvim.desktop";
        "text/x-rust" = "nvim.desktop";
        "text/x-javascript" = "nvim.desktop";
        "text/x-nix" = "nvim.desktop";
        "text/css" = "nvim.desktop";
      };
    };
  };

  programs = {
    opencode = import ./config/opencode.nix {inherit pkgs;};
    eilmeldung = import ./config/eilmeldung.nix;
    foot = import ./config/foot.nix;
    noctalia = import ./config/noctalia/noctalia.nix;
    fish = import ./config/fish.nix {inherit pkgs;};
    tmux = import ./config/tmux.nix {inherit pkgs;};
    yazi = import ./config/yazi.nix {inherit pkgs;};
    rmpc = import ./config/rmpc.nix;
    btop = import ./config/btop.nix {inherit pkgs;};
    nixvim.imports = [./config/nixvim/init.nix];

    fastfetch = import ./config/fastfetch.nix;

    devenv = {
      enable = true;
      enableFishIntegration = true;
    };

    obs-studio = {
      enable = true;
    };

    git = {
      enable = true;
      lfs.enable = true;
      settings = {
        user.name = "Arthur Nikolaienko";
      };
    };

    delta = {
      enable = true;
      enableGitIntegration = true;
    };

    dircolors = {
      enable = true;
      enableFishIntegration = true;
    };

    keepassxc = {
      enable = true;

      settings = {
        GUI = {
          Language = "en_US";
          MinimizeOnClose = true;
          MinimizeToTray = true;
          ShowTrayIcon = true;
          TrayIconAppearance = "monochrome-light";
          ApplicationTheme = "dark";
        };

        Security = {
          LockDatabaseIdle = false;
        };
      };
    };

    zoxide = {
      enable = true;
      enableFishIntegration = true;
    };

    direnv = {
      enable = true;
      nix-direnv.enable = true;
      enableFishIntegration = true;

      config = {
        global = {
          hide_env_diff = true;
        };
      };
    };
  };

  gtk = {
    enable = true;

    theme = {
      name = "catppuccin-macchiato-peach-standard";
      package = pkgs.catppuccin-gtk.override {
        accents = ["peach"];
        variant = "macchiato";
      };
    };

    iconTheme = {
      name = "Papirus-Dark";
      package = pkgs.papirus-icon-theme;
    };

    gtk3.extraConfig = {
      gtk-application-prefer-dark-mode = true;
      gtk-cursor-theme-size = 24;
      gtk-xft-antialias = 1;
      gtk-xft-hinting = 1;
      gtk-xft-hintstyle = "hintslight";
      gtk-xft-rgba = "rgb";
    };

    gtk4.extraConfig = {
      gtk-application-prefer-dark-mode = true;
    };
  };

  qt = {
    enable = true;
    platformTheme.name = "gtk3";
  };

  home.pointerCursor = {
    enable = true;
    name = "Bibata-Modern-Classic";
    package = pkgs.bibata-cursors;
    size = 24;
    gtk.enable = true;
  };

  services = {
    udiskie.enable = true;

    flatpak = {
      enable = true;
      update.onActivation = true;

      remotes = [
        {
          name = "flathub";
          location = "https://dl.flathub.org/repo/flathub.flatpakrepo";
        }
      ];

      packages = [
        "io.wavebox.Wavebox"
      ];

      overrides = {
        global = {
          "Session Bus Policy"."org.kde.StatusNotifierWatcher" = "talk";
          Environment.TZ = "Europe/Athens";
        };

        # Chromium names its tray item org.freedesktop.StatusNotifierItem-<pid>-<n>;
        # flatpak wildcards only match on dot boundaries, so the namespace is the
        # narrowest grant that covers it.
        "io.wavebox.Wavebox"."Session Bus Policy"."org.freedesktop.*" = "own";
      };
    };

    mpd = {
      enable = true;
      musicDirectory = "${home.homeDirectory}/Music";
      network.startWhenNeeded = true;
      extraConfig = ''
        audio_output {
          type "pipewire"
          name "Pipewire Sound Server"
        }
      '';
    };

    mpd-mpris.enable = true;

    playerctld.enable = true;
  };

  systemd.user.services.eilmeldung-sync = {
    Service.ExecStart = "${pkgs.eilmeldung}/bin/eilmeldung --sync";
  };

  systemd.user.timers.eilmeldung-sync-timer = {
    Unit.Description = "Hourly eilmeldung sync";
    Timer = {
      OnCalendar = "hourly";
      Persistent = true;
      Unit = "eilmeldung-sync.service";
    };
    Install.WantedBy = ["timers.target"];
  };
}
