{
  inputs,
  ...
}: {
  # Hermes Agent CLI backed by the local Ollama service (llm.nix).
  # The substituter serves the upstream flake's uv2nix closure; without it
  # every Python dependency builds from source.
  nix.settings = {
    substituters = ["https://hermes-agent.cachix.org"];
    trusted-public-keys = ["hermes-agent.cachix.org-1:jN3pjR50Mxi4SESKC/FIMNM6/LCosvPk2VUwzVvebzU="];
  };

  home-manager.users.kp = {
    imports = [inputs.hermes-agent.homeManagerModules.default];

    # Puts the hermes CLI on PATH and exports HERMES_HOME.
    programs.hermes-agent.enable = true;

    services.hermes-agent = {
      enable = true;

      # CLI/TUI only; drops the messaging/voice dependency groups.
      package = inputs.hermes-agent.packages.x86_64-linux.minimal;

      settings.model = {
        default = "qwen3.5:latest";
        provider = "custom";
        base_url = "http://localhost:11434/v1";

        # Matches OLLAMA_CONTEXT_LENGTH in llm.nix so Hermes compacts
        # before the served window fills.
        context_length = 131072;
      };

      environment = {
        # Local inference turns can take minutes on a consumer GPU.
        HERMES_API_TIMEOUT = "1800";
      };
    };
  };
}
