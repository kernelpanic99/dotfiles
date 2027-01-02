{
  pkgs,
  osConfig,
  ...
}: let
  # Same wrapper as config/claude/default.nix builds; both embed the identical
  # pii-redact.py, which stays the single source of truth for the rules.
  pii-redact = pkgs.writeScriptBin "pii-redact" ''
    #!${pkgs.python3}/bin/python3 -I
    ${builtins.readFile ./claude/pii-redact.py}
  '';
in {
  enable = true;

  settings = {
    # Main config -> ~/.config/opencode/opencode.json ($schema added automatically)
    model = "opencode-go/glm-5.3-flash";

    # Claude rules, single-sourced from config/claude/rules.
    instructions = [
      "${./claude/rules/general.md}"
      "${./claude/rules/code-style.md}"
      "${./claude/rules/data-handling.md}"
      "${./claude/rules/documentation-style.md}"
    ];

    # Same language servers as config/claude/default.nix, overriding the
    # built-in entries with nix store paths.
    lsp = {
      gopls = {
        command = ["${pkgs.gopls}/bin/gopls" "serve"];
        extensions = [".go"];
      };

      typescript = {
        command = ["${pkgs.vtsls}/bin/vtsls" "--stdio"];
        extensions = [".ts" ".tsx" ".mts" ".cts" ".js" ".jsx" ".mjs" ".cjs"];
      };

      rust = {
        command = ["${pkgs.rust-analyzer}/bin/rust-analyzer"];
        extensions = [".rs"];
      };
    };

    # Port of the Claude Code pii-redact hooks. Disable it per project by
    # adding "-kp.pii-redact" to `plugins` in that project's opencode.json(c).
    plugins = [
      {
        package = "${./opencode/pii-redact-plugin}";
        options.redactor = "${pii-redact}/bin/pii-redact";
      }
    ];

    agents = {
      commit-specialist = {
        description = "Reviews current git changes and commits atomically";
        mode = "subagent";
        model =
          if osConfig.networking.hostName == "desktop"
          then "ollama/qwen3.5:latest"
          else "opencode-go/hy4.1-flash";
        permissions = [
          {
            action = "edit";
            resource = "*";
            effect = "deny";
          }
        ];
        system = ''
          - review the current git tree and gather necessary information to understand the change being made
          - look at previous commits and understand conventions
          - if AND ONLY IF the convention is '<JIRA-TICKET>: message', look at the current branch it likely includes the ticket number, otherwise ask
          - commit the changes, breaking them down in atomic commits. Use best effort heuristics to do so, no need to verify that individual commits are fully functional
        '';
      };
    };

    # /commit invokes the commit-specialist directly. `subagent = true` keeps
    # it in a background child session; the result returns to the parent.
    commands.commit = {
      description = "Review git changes and create atomic commits";
      agent = "commit-specialist";
      subagent = true;
      template = ''
        Review the current git changes and commit them atomically.
        $ARGUMENTS
      '';
    };
  };

  cli = {
    # Terminal/TUI config -> ~/.config/opencode/cli.json
    theme = {
      name = "catppuccin-macchiato";
      mode = "dark";
    };

    keybinds = {
      # Claude keybindings.json: alt+g = scroll:bottom
      "session.last" = "alt+g";
    };
  };

  # Schema-check the generated files against the installed OpenCode's schemas.
  validateFiles = {
    config = true;
    cli = true;
  };
}
