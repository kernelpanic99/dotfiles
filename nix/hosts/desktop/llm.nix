{pkgs, ...}: {
  # Local LLM runtime. Imported only by hosts that should run models locally.
  # Expand this module as the local-LLM setup grows.

  services.llama-cpp = {
    enable = true;
    package = pkgs.llama-cpp-vulkan;
  };

  environment.systemPackages = with pkgs; [
    lmstudio
  ];
}
