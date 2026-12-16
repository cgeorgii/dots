# The disk, declared for disko: the installer's `install-alethiometer`
# partitions and formats it from this, and the system mounts it from the same
# declaration. A GPT disk with an EFI partition and a LUKS container holding
# btrfs. The subvolumes split what a wiped root would keep (/nix, /home,
# /persist) from what it would lose (@root); see [ref:1.1-ephemeral-root].
let
  mountOptions = [
    "compress=zstd"
    "noatime"
  ];
in
{
  disko.devices.disk.main = {
    type = "disk";
    # The internal NVMe drive on every Framework laptop
    device = "/dev/nvme0n1";
    content = {
      type = "gpt";
      partitions = {
        ESP = {
          size = "1G";
          type = "EF00";
          content = {
            type = "filesystem";
            format = "vfat";
            mountpoint = "/boot";
            mountOptions = [ "umask=0077" ];
          };
        };
        luks = {
          size = "100%";
          content = {
            type = "luks";
            name = "cryptroot";
            # No passwordFile: formatting asks for the passphrase.
            settings.allowDiscards = true;
            content = {
              type = "btrfs";
              extraArgs = [ "-f" ];
              subvolumes = {
                "@root" = {
                  mountpoint = "/";
                  inherit mountOptions;
                };
                "@nix" = {
                  mountpoint = "/nix";
                  inherit mountOptions;
                };
                "@home" = {
                  mountpoint = "/home";
                  inherit mountOptions;
                };
                "@persist" = {
                  mountpoint = "/persist";
                  inherit mountOptions;
                };
                # A swapfile needs its own subvolume (no snapshots, no CoW);
                # disko creates it with compression and CoW off.
                "@swap" = {
                  mountpoint = "/.swapvol";
                  swap.swapfile.size = "16G";
                };
              };
            };
          };
        };
      };
    };
  };

  # Mounted in the initrd, so a wiped root can later bind state from it
  fileSystems."/persist".neededForBoot = true;
}
