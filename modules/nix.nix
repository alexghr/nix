{
  inputs,
  lib,
  ...
}: let
  # Populated after creating the `main` Attic cache (`attic cache info main`).
  # Setting `atticPublicKey` enables `https://cache.alexghr.me/main` for pulls
  # across all hosts (trip, palpatine, palpatine's forgejo-ci VM, and mackey).
  atticCacheUrl = "https://cache.alexghr.me/main";
  atticPublicKey = null; # e.g. "main:<base64-public-key>"

  module = {pkgs, ...}: {
    nixpkgs.config.allowUnfree = lib.mkDefault true;
    nixpkgs.overlays = [
      (final: prev: {
        unstable = import inputs.nixpkgs-unstable {
          system = prev.stdenv.hostPlatform.system;
          inherit (prev) config;
        };
        neovim-nightly = inputs.neovim-nightly.packages.${prev.stdenv.hostPlatform.system}.default;
        # re-import with "unfree" settings
        agents = prev.callPackage "${inputs.agents}/default.nix" {};
        agenix = inputs.agenix.packages.${prev.stdenv.hostPlatform.system}.default;
      })
    ];
    nix = {
      package = lib.mkDefault pkgs.nixVersions.stable;
      settings = {
        experimental-features = ["nix-command" "flakes"];
        extra-substituters =
          [
            "https://devenv.cachix.org"
            "https://alexghr.cachix.org"
          ]
          ++ lib.optional (atticPublicKey != null) atticCacheUrl;
        extra-trusted-public-keys =
          [
            "devenv.cachix.org-1:w1cLUi8dv3hnoSPGAuibQv+f9TZLr6cv/Hm9XgU50cw="
            "alexghr.cachix.org-1:F8zCrUqEm3m4ThJWsMe+d2RTXGmGNKpM1anvMTQdBP4="
          ]
          ++ lib.optional (atticPublicKey != null) atticPublicKey;
      };
      registry = {
        nixpkgs.flake = inputs.nixpkgs;
        nixpkgs-unstable.flake = inputs.nixpkgs-unstable;
      };

      gc = {
        automatic = true;
        options = "--delete-older-than 30d";
      };
    };
  };
in {
  flake.nixosModules.nix = {...}: {
    imports = [module];
    nix.gc.dates = "monthly";
    nix.nixPath = [
      "nixpkgs=/etc/nixpkgs/channels/nixpkgs"
      "nixpkgs-unstable=/etc/nixpkgs/channels/nixpkgs-unstable"
      "/nix/var/nix/profiles/per-user/root/channels"
    ];
    systemd.tmpfiles.rules = [
      "L+ /etc/nixpkgs/channels/nixpkgs - - - - ${inputs.nixpkgs}"
      "L+ /etc/nixpkgs/channels/nixpkgs-unstable - - - - ${inputs.nixpkgs-unstable}"
    ];
  };
  flake.darwinModules.nix = {...}: {
    imports = [module];
    nix.gc.interval = {
      Hour = 12;
      Minute = 0;
      Day = 1; # Monthly
    };
  };
}
