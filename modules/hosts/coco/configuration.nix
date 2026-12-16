{ self, inputs, ... }:

{
  # The ThinkPad X1 Carbon Gen 9: everything specific to this machine.
  flake.modules.nixos.coco = {
    imports = [
      ./_hardware-configuration.nix
      inputs.nixos-hardware.nixosModules.lenovo-thinkpad-x1-9th-gen
    ]
    ++ (with self.modules.nixos; [
      workstation
      coco-power
      dev-vms
    ]);

    home-manager.users.cgeorgii.imports = [ self.modules.homeManager.dev-vms ];

    networking.hostName = "coco"; # The codependent computer

    boot.initrd.luks.devices."luks-d80ba783-00e7-4805-b96f-bb0205ee56aa".device =
      "/dev/disk/by-uuid/d80ba783-00e7-4805-b96f-bb0205ee56aa";

    # Run `captive-browser` from the terminal
    programs.captive-browser = {
      enable = true;

      # Replace "wlan0" with your actual wireless interface name
      # To find out the interface name, run `ip a`
      interface = "wlp0s20f3";

      # # Browser to use for the captive portal
      # browser = lib.getExe pkgs.firefox;
    };

    # Don't suspend when lid is closed (using external monitors)
    services.logind.settings.Login = {
      HandleLidSwitch = "ignore";
      HandleLidSwitchExternalPower = "ignore";
    };

    # This value determines the NixOS release from which the default
    # settings for stateful data, like file locations and database versions
    # on your system were taken. It‘s perfectly fine and recommended to leave
    # this value at the release version of the first install of this system.
    # Before changing this value read the documentation for this option
    # (e.g. man configuration.nix or on https://nixos.org/nixos/options.html).
    system.stateVersion = "24.05"; # Did you read the comment?
  };
}
