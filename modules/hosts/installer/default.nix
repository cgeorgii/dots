{ self, inputs, ... }:

{
  # A USB installer for alethiometer, as an ISO image:
  # `nix build .#nixosConfigurations.installer.config.system.build.isoImage`.
  # How to write and use it: [file:docs/manual/src/installing.md]
  flake.nixosConfigurations.installer = inputs.nixpkgs.lib.nixosSystem {
    system = "x86_64-linux";
    modules = [
      "${inputs.nixpkgs}/nixos/modules/installer/cd-dvd/installation-cd-minimal.nix"
      self.modules.nixos.installer
    ];
  };
}
