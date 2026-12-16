{ self, inputs, ... }:

{
  flake.nixosConfigurations.alethiometer = inputs.nixpkgs.lib.nixosSystem {
    system = "x86_64-linux";
    modules = [
      self.modules.nixos.alethiometer
    ];
  };
}
