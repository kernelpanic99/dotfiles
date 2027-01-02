{
  config,
  lib,
  pkgs,
  ...
}: let
in {
  # Local LLM runtime. Imported only by hosts that should run models locally.
  # Expand this module as the local-LLM setup grows.

  services.ollama = {
    enable = true;
    package = pkgs.ollama-rocm;

    environmentVariables = {
      # 128K serves both pulled models at their max while leaving ~5 GB of
      # VRAM headroom (qwen3.5 uses ~9.4 GiB at this window). Must match
      # model.context_length in hermes.nix.
      OLLAMA_CONTEXT_LENGTH = "131072";

      # Keep the active model resident instead of unloading after 5m idle.
      OLLAMA_KEEP_ALIVE = "24h";
    };
  };

  environment.systemPackages = with pkgs; [
    oterm
  ];
}
