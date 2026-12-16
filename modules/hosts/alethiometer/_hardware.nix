# Framework Laptop 13, Ryzen AI 300 series. The nixos-hardware module covers
# the CPU, GPU and firmware quirks; this holds what a generated hardware
# configuration adds on top. disko declares the filesystems, so they don't
# belong here.
{
  config,
  lib,
  modulesPath,
  ...
}:

{
  imports = [
    # Turns on redistributable firmware (wifi, GPU, microcode)
    (modulesPath + "/installer/scan/not-detected.nix")
  ];

  boot.initrd.availableKernelModules = [
    "nvme"
    "xhci_pci"
    "thunderbolt"
    "usb_storage"
    "usbhid"
    "sd_mod"
  ];

  boot.kernelModules = [ "kvm-amd" ];
  hardware.cpu.amd.updateMicrocode = lib.mkDefault config.hardware.enableRedistributableFirmware;

  # BIOS and peripheral updates come through LVFS (fwupd, enabled by the
  # peripherals feature); Framework publishes there.

  networking.useDHCP = lib.mkDefault true;
  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
}
