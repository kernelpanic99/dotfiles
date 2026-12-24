{
  config,
  lib,
  pkgs,
  ...
}: let
  lmstudioModels = "/home/kp/.lmstudio/models/unsloth";
  hfCache = "/home/kp/.cache/huggingface";
in {
  # Local LLM runtime. Imported only by hosts that should run models locally.
  # Expand this module as the local-LLM setup grows.

  services.llama-cpp = {
    enable = true;
    package = pkgs.llama-cpp-vulkan;
    settings.models-dir = lmstudioModels;
  };

  # LM Studio model entries are symlinks into the Hugging Face cache, so both
  # paths are bound read-only into the sandbox at their original locations.
  systemd.services.llama-cpp.serviceConfig = {
    ProtectHome = lib.mkForce "tmpfs";
    BindReadOnlyPaths = [
      lmstudioModels
      hfCache
    ];
  };

  environment.systemPackages = with pkgs; [
    config.services.llama-cpp.package
    lmstudio
  ];
}
