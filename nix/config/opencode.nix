{pkgs, ...}: {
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

    # Secret/PII redaction: gitleaks-derived rules, fail-closed, scanning
    # prompts, tool results and assembled model requests. Disable it per
    # project by adding "-gitdamnit.stranger-danger" to `plugins` in that
    # project's opencode.json(c).
    plugins = [
      "@gitdamnit/opencode-stranger-danger@0.2.2"

      # Delegates each task to a fast/medium/heavy tier subagent. Tier models
      # for the opencode-go preset live in model-router.overrides.jsonc, which
      # home.nix deploys next to the generated opencode.json.
      "opencode-model-router@2.18.0"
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
