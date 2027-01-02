{
  pkgs,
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
    model = "opencode-go/glm-5.3";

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
