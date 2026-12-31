{
  pkgs,
  darwinModules,
  ...
}: {
  imports = [
    darwinModules.nix
    darwinModules.agenix
    darwinModules.system-tools
    darwinModules.home-manager
  ];

  networking.hostName = "mackey";
  system.primaryUser = "ag";
  system.stateVersion = 4;

  users.users.ag = {
    home = "/Users/ag";
    shell = pkgs.bashInteractive;
  };
  environment.shells = [pkgs.bashInteractive];
  programs.bash.completion.enable = true;
  fonts.packages = [pkgs.monaspace];
  home-manager.users.ag.imports = [../../home/mackey.nix];
}
