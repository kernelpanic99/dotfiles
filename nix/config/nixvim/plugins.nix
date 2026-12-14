{
  pkgs,
  config,
  ...
}: let
  # Not packaged in nixvim or nixpkgs. Owns everything Ballerina: filetype
  # detection, syntax highlighting, indent, LSP and `bal` subcommands.
  ballerina-nvim = pkgs.vimUtils.buildVimPlugin {
    pname = "ballerina.nvim";
    version = "0.2.4";
    src = pkgs.fetchFromGitHub {
      owner = "redpierrot";
      repo = "ballerina.nvim";
      rev = "c7d3b63d70c3091cb922fb130a8f87c741b949a1";
      hash = "sha256-p1Nbhh56/U/49LV6//gUjRBuB8LSCYv6TPuKE7AQAzU=";
    };
  };

  marimo-nvim = pkgs.vimUtils.buildVimPlugin {
    pname = "marimo.nvim";
    version = "0-unstable-2026-12-08";
    src = pkgs.fetchFromGitHub {
      owner = "manzt";
      repo = "marimo.nvim";
      rev = "a26f0d16e27e35fc171a9a9e5f9b4d9d4372d9bc";
      hash = "sha256-dSfB2SUoq6fjr0yvQPP/EClUpcv4lT4cpTX8E4Zw43k=";
    };

    postPatch = ''
      substituteInPlace lua/marimo/discovery.lua \
        --replace-fail '"/bin/ps"' '"${pkgs.procps}/bin/ps"'
    '';

    # Annotation-only module that errors when required.
    nvimSkipModules = ["marimo.protocol.types"];
  };
in {
  extraPlugins =
    (with pkgs.vimPlugins; [
      nvim-web-devicons
      nvim-config-local
    ])
    ++ [ballerina-nvim marimo-nvim];

  extraPackages = with pkgs; [
    stylua
    prettier
    biome
    ruff
    mdformat
    gofumpt
    alejandra
    typstyle

    # Rust editor tooling only; suffixed on PATH, so a project's
    # devenv toolchain (earlier on PATH) takes precedence when present.
    rustc
    cargo
    rustfmt

    ballerina

    # marimo.nvim starts notebook hosts with `uvx marimo`.
    uv
  ];

  # Give rust-analyzer a std source for untooled projects, but don't
  # clobber a value already provided by a project shell.
  extraConfigLua = ''
    vim.env.RUST_SRC_PATH = vim.env.RUST_SRC_PATH or "${pkgs.rustPlatform.rustLibSrc}"

    require("ballerina").setup({
      format_on_save = false,
    })

    require("config-local").setup({})
  '';

  plugins = {
    snacks = {
      enable = true;
      settings = {
        notifier = {enabled = true;};
        lazygit = {enabled = true;};
        indent = {enabled = true;};
        bigfile = {enabled = true;};
        picker = {
          enabled = true;
          win = {
            list = {wo = {wrap = true;};};
          };
        };
        statuscolumn = {enabled = true;};
        input = {enabled = true;};
        terminal = {enabled = true;};
      };
    };

    lualine = {
      enable = true;
      settings.options.globalstatus = true;
    };
    barbar.enable = true;
    tmux-navigator.enable = true;

    neo-tree = {
      enable = true;
      settings = {
        filesystem = {
          window = {
            mappings = {
              O = "system_open";
            };
          };
          follow_current_file = {
            enabled = true;
            leave_dirs_open = false;
          };
        };

        commands = {
          system_open.__raw = ''
            function(state)
                local node = state.tree:get_node()
                local path = node:get_id()

                vim.fn.jobstart({ "xdg-open", path }, { detach = true })
            end
          '';
        };
      };
    };

    lspconfig.enable = true;
    gitsigns.enable = true;

    blink-cmp = {
      enable = true;
      settings = {
        sources.default = ["lsp" "path" "snippets" "buffer"];
        completion.documentation = {
          auto_show = false;
          auto_show_delay_ms = 500;
        };
      };
    };

    which-key = {
      enable = true;
      settings.spec = [
        {
          "__unkeyed-1" = "<leader>b";
          group = "[B]uffer";
        }
        {
          "__unkeyed-1" = "<leader>c";
          group = "[C]ode";
        }
        {
          "__unkeyed-1" = "<leader>g";
          group = "[G]it";
        }
        {
          "__unkeyed-1" = "<leader>l";
          group = "[L]SP";
        }
        {
          "__unkeyed-1" = "<leader>s";
          group = "[S]earch";
        }
        {
          "__unkeyed-1" = "<leader>a";
          group = "[A]I";
        }
      ];
    };

    venv-selector = {
      enable = true;
      settings.options.picker = "snacks";
    };

    mini-pairs.enable = true;
    mini-ai.enable = true;

    render-markdown.enable = true;

    typst-preview = {
      enable = true;
      settings = {
        open_cmd = "brave --app=%s --user-data-dir=/tmp/typst-preview --class=typst-preview";
      };
    };

    # AI CLI integration. NES (Next Edit Suggestions) is disabled since it
    # requires the Copilot language server; only the terminal CLI is used.
    sidekick = {
      enable = true;
      settings = {
        nes.enabled = false;
        cli = {
          watch = true;
          tools.crush = {};
          tools.claude = {};
        };
      };
    };

    treesitter = {
      enable = true;
      highlight.enable = true;
      indent.enable = true;
      folding.enable = true;

      grammarPackages = with config.plugins.treesitter.package.builtGrammars; [
        bash
        fish
        json
        lua
        markdown
        nix
        regex
        toml
        yaml
        ini
        vim
        vimdoc
        xml
        typescript
        javascript
        tsx
        rust
        go
        dockerfile
        python
        astro
        terraform
        latex
        typst
        elixir
        graphql
        sql
        svelte
      ];
    };

    conform-nvim = {
      enable = true;
      settings = {
        formatters = {
          # `bal format` rewrites the file in place and ignores stdin, so
          # conform hands it a temp file and reads the result back. The temp
          # file lives outside the project because `bal format` refuses a
          # single file that sits inside a Ballerina package.
          balfmt = {
            command = "bal";
            args = ["format" "$FILENAME"];
            stdin = false;
            tmpfile_format.__raw = ''vim.fs.joinpath(vim.fn.stdpath("run"), "balfmt.$RANDOM.$FILENAME")'';
          };
        };
        lsp_format = "fallback";
        formatters_by_ft = {
          lua = ["stylua"];
          python = ["ruff_organize_imports" "ruff_format"];
          markdown = ["mdformat"];
          nix = ["alejandra"];
          javascript = ["biome"];
          javascriptreact = ["biome"];
          typescript = ["biome"];
          typescriptreact = ["biome"];
          json = ["biome"];
          jsonc = ["biome"];
          css = ["prettier"];
          scss = ["prettier"];
          html = ["prettier"];
          svelte = ["prettier"];
          astro = ["prettier"];
          jsx = ["prettier"];
          tsx = ["prettier"];
          yaml = ["prettier"];
          rust = ["rustfmt"];
          go = ["gofumpt"];
          typst = ["typstyle"];
          elixir = ["mix"];
          ballerina = ["balfmt"];
        };
      };
    };
  };
}
