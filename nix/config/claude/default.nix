# Claude Code profiles. Each profile is a separate CLAUDE_CONFIG_DIR with its
# own login, settings, MCP servers, history and memory. The `claude` launcher
# picks the profile named in the nearest `.claude-profile` file above the
# working directory and falls back to `personal` (~/.claude).
{
  config,
  lib,
  pkgs,
  ...
}: let
  claudeDir = "${config.home.homeDirectory}/.claude";
  jsonFormat = pkgs.formats.json {};

  medusa-agent-skills = pkgs.fetchFromGitHub {
    owner = "medusajs";
    repo = "medusa-agent-skills";
    rev = "42b9afd28b22ee6077d3c0ea8b5444a8c9bee1bc";
    hash = "sha256-y5ZlIcteaYjubJIenvF+VLe/ZS1pO6X8ZySjFs8oEOI=";
  };

  pii-redact = pkgs.writeScriptBin "pii-redact" ''
    #!${pkgs.python3}/bin/python3 -I
    ${builtins.readFile ./pii-redact.py}
  '';

  statusline = pkgs.writeShellScript "claude-statusline" ''
    ${pkgs.jq}/bin/jq -r --arg profile "''${CLAUDE_PROFILE:-personal}" \
      '"[\($profile)] \(.model.display_name) · \(.workspace.current_dir | split("/") | last)"'
  '';

  launcher = pkgs.writeShellScript "claude" ''
    if [ -z "''${CLAUDE_CONFIG_DIR:-}" ]; then
      profile=personal
      dir=$PWD

      while [ "$dir" != / ]; do
        if [ -f "$dir/.claude-profile" ]; then
          profile=$(head -n1 "$dir/.claude-profile" | tr -d '[:space:]')
          break
        fi

        dir=$(dirname "$dir")
      done

      if [ "$profile" != personal ]; then
        target=${claudeDir}/profiles/$profile

        if [ ! -d "$target" ]; then
          echo "claude: unknown profile '$profile' from $dir/.claude-profile" >&2
          exit 1
        fi

        export CLAUDE_CONFIG_DIR=$target
      fi

      export CLAUDE_PROFILE=$profile
    fi

    exec ${pkgs.claude-code}/bin/claude "$@"
  '';

  package = pkgs.symlinkJoin {
    name = "claude-code-${pkgs.claude-code.version}";
    paths = [pkgs.claude-code];
    postBuild = ''
      rm $out/bin/claude
      install -Dm755 ${launcher} $out/bin/claude
    '';
  };

  baseSettings = {
    attribution = {
      commit = "";
      pr = "";
      sessionUrl = false;
    };
    tui = "fullscreen";
    theme = "dark";
    model = "opus";
    statusLine = {
      type = "command";
      command = "${statusline}";
    };
  };

  redactHook = {
    type = "command";
    command = "${pii-redact}/bin/pii-redact --hook";
  };

  workSettings =
    baseSettings
    // {
      disableClaudeAiConnectors = true;
      hooks = {
        PreToolUse = [
          {
            matcher = "Bash";
            hooks = [redactHook];
          }
        ];

        PostToolUse = [
          {
            matcher = "*";
            hooks = [redactHook];
          }
        ];
      };
    };

  profiles = {
    work-a = workSettings;
    work-b = workSettings;
  };

  keybindings = builtins.toJSON (import ./keybindings.nix);

  profileFiles = name: {
    ".claude/profiles/${name}/rules" = {
      source = ./rules;
      recursive = true;
    };
    ".claude/profiles/${name}/skills".source = config.lib.file.mkOutOfStoreSymlink "${claudeDir}/skills";
    ".claude/profiles/${name}/keybindings.json".text = keybindings;
  };

  mergeProfileSettings = name: settings:
    lib.hm.generators.mkImpureConfigMerger {
      inherit pkgs;
      path = "${claudeDir}/profiles/${name}/settings.json";
      staticSettings = jsonFormat.generate "claude-code-${name}-settings.json" (
        settings // {"$schema" = "https://json.schemastore.org/claude-code-settings.json";}
      );
      jqOperation = ''if ($dynamic | type) == "object" and ($static | type) == "object" then $dynamic * $static else error("expected JSON objects") end'';
      format = "json";
      empty = "{}";
      mode = "600";
    };
in {
  programs.claude-code = {
    enable = true;
    inherit package;
    enableMcpIntegration = false;
    mutableSettings = true;
    settings = baseSettings;
    rulesDir = ./rules;

    plugins = {
      medusa-dev = "${medusa-agent-skills}/plugins/medusa-dev";
      learn-medusa = "${medusa-agent-skills}/plugins/learn-medusa";
      ecommerce-storefront = "${medusa-agent-skills}/plugins/ecommerce-storefront";
    };

    lspServers = {
      go = {
        command = "${pkgs.gopls}/bin/gopls";
        args = ["serve"];
        extensionToLanguage = {
          ".go" = "go";
        };
      };

      typescript = {
        command = "${pkgs.vtsls}/bin/vtsls";
        args = ["--stdio"];
        extensionToLanguage = {
          ".ts" = "typescript";
          ".tsx" = "typescriptreact";
          ".mts" = "typescript";
          ".cts" = "typescript";
          ".js" = "javascript";
          ".jsx" = "javascriptreact";
          ".mjs" = "javascript";
          ".cjs" = "javascript";
        };
      };

      rust = {
        command = "${pkgs.rust-analyzer}/bin/rust-analyzer";
        extensionToLanguage = {
          ".rs" = "rust";
        };
      };
    };
  };

  home.packages = [pii-redact];

  home.file =
    {".claude/keybindings.json".text = keybindings;}
    // lib.concatMapAttrs (name: _: profileFiles name) profiles;

  home.activation.claudeProfileSettings = lib.hm.dag.entryAfter ["linkGeneration"] (
    lib.concatStringsSep "\n" (lib.mapAttrsToList mergeProfileSettings profiles)
  );
}
