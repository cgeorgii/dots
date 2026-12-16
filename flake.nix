{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    nixpkgs-for-claude.url = "github:NixOS/nixpkgs/nixos-unstable-small";
    nixpkgs-for-herdr.url = "github:NixOS/nixpkgs/nixos-unstable-small";
    nixpkgs-for-signal.url = "github:NixOS/nixpkgs/nixos-unstable";
    nixpkgs-for-spotify.url = "github:NixOS/nixpkgs/nixos-unstable";
    nixpkgs-for-discord.url = "github:NixOS/nixpkgs/nixos-unstable";
    nixpkgs-for-element-desktop.url = "github:NixOS/nixpkgs/nixos-unstable";
    nixpkgs-for-firefox.url = "github:NixOS/nixpkgs/nixos-unstable";
    nixpkgs-for-keepassxc.url = "github:NixOS/nixpkgs/nixos-unstable";
    nixpkgs-for-niri.url = "github:NixOS/nixpkgs/nixos-unstable";
    nixos-hardware.url = "github:NixOS/nixos-hardware/master";
    pre-commit-hooks.url = "github:cachix/git-hooks.nix";

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # The cachix branch only points at commits already in noctalia.cachix.org,
    # and its own nixpkgs keeps the hashes matching the cache.
    noctalia.url = "github:noctalia-dev/noctalia/cachix";

    schemes.url = "github:tinted-theming/schemes";
    schemes.flake = false;
    flake-parts.url = "github:hercules-ci/flake-parts";
    import-tree.url = "github:vic/import-tree";
    wrapper-modules = {
      url = "github:nix-community/nix-wrapper-modules";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Declarative VMs for coding agents [ref:1.2-agent-vms]
    microvm = {
      url = "github:microvm-nix/microvm.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Rust toolchains with the wasm32-wasip1 standard library, for zellij plugins
    fenix = {
      url = "github:nix-community/fenix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = inputs: inputs.flake-parts.lib.mkFlake { inherit inputs; } (inputs.import-tree ./modules);
}
