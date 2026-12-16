{ self, inputs, ... }:

{
  # A Framework Laptop 13 with a Ryzen AI 9 HX 370. Installed from the USB stick built by the installer
  # host: [file:docs/manual/src/installing.md] [ref:1.7-alethiometer-host]
  flake.modules.nixos.alethiometer = {
    imports = [
      ./_disko.nix
      inputs.disko.nixosModules.disko
      inputs.nixos-hardware.nixosModules.framework-amd-ai-300-series
    ]
    ++ (with self.modules.nixos; [
      workstation
    ]);

    networking.hostName = "alethiometer";
    hardware.facter.reportPath = ./facter.json;

    # Run `captive-browser` from the terminal
    programs.captive-browser = {
      enable = true;
      interface = "wlp192s0";
    };

    # See coco's comment; set once, at the first install.
    system.stateVersion = "26.11";
  };
}
