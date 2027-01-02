{...}: {
  imports = [
    ./disko.nix
    ./llm.nix
    ./hermes.nix
    ./backup-schedule.nix
  ];

  networking.hostName = "desktop";

  services.xserver.videoDrivers = ["amdgpu"];
}
